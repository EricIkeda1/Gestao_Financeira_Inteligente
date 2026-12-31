import 'package:material_ui/material_ui.dart';

import '../dados/modelos.dart';
import '../escopo.dart';
import '../importacao/arquivo.dart';
import '../importacao/detector.dart';
import '../importacao/planilha.dart';
import '../importacao/sugestao.dart';
import '../tema.dart';
import '../widgets/comuns.dart';
import '../widgets/icone_categoria.dart';
import 'planos.dart';

String quantosLancamentos(BuildContext context, int n) =>
    n == 1 ? context.t('1 lançamento', '1 entry') : context.t('$n lançamentos', '$n entries');

/// Mostra o que foi encontrado na planilha. Nada é salvo antes da confirmação.
class TelaConferirPlanilha extends StatefulWidget {
  const TelaConferirPlanilha({super.key, required this.arquivo});
  final ArquivoRecebido arquivo;

  @override
  State<TelaConferirPlanilha> createState() => _TelaConferirPlanilhaState();
}

class _TelaConferirPlanilhaState extends State<TelaConferirPlanilha> {
  List<Tabela> _tabelas = const [];
  late SugestaoDeCategoria _sugestao;
  Leitura? _leitura;
  List<ItemImportado> _itens = const [];
  Set<int> _repetidos = const {};
  Set<int> _marcados = {};
  Object? _erro;
  bool _salvando = false;

  // Correções feitas pela pessoa.
  Map<Campo, int>? _colunas;
  DateTime? _mes;
  bool _inverter = false;
  String? _tabela;
  bool? _emCentavos;
  int _pedido = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _iniciar());
  }

  Future<void> _iniciar() async {
    if (!mounted) return;
    setState(() => _erro = null);
    final repositorio = context.repositorio;
    try {
      _tabelas = lerTabelas(widget.arquivo.bytes);
      await repositorio.preparar();
      final historico = await repositorio.movimentos(const FiltroMovimentos(), limite: 500);
      _sugestao = SugestaoDeCategoria(repositorio.categorias, historico);
      await _analisar();
    } catch (erro) {
      if (mounted) setState(() => _erro = erro);
    }
  }

  Future<void> _analisar() async {
    if (!mounted) return;
    final pedido = ++_pedido;
    final leitura = detectar(
      _tabelas,
      arquivo: widget.arquivo.nome,
      hoje: context.agora,
      colunas: _colunas,
      mes: _mes,
      inverter: _inverter,
      tabela: _tabela,
      emCentavos: _emCentavos,
    );
    final itens = [for (final l in leitura.lancamentos) _sugestao.aplicar(l)];
    final repetidos = itens.isEmpty ? <int>{} : await context.repositorio.repetidos(itens);
    if (!mounted || pedido != _pedido) return;
    setState(() {
      _leitura = leitura;
      _itens = itens;
      _repetidos = repetidos;
      _marcados = _novos;
    });
  }

  /// O que já está na carteira não pode ser marcado.
  Set<int> get _novos => {
    for (var i = 0; i < _itens.length; i++)
      if (!_repetidos.contains(i)) i,
  };

  Future<void> _refazer(VoidCallback mudar) async {
    setState(mudar);
    try {
      await _analisar();
    } catch (erro) {
      if (mounted) avisar(context, explicarErro(context, erro));
    }
  }

  Future<void> _corrigirColunas(TabelaLida tabela) async {
    final novas = await showModalBottomSheet<Map<Campo, int>>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _FolhaColunas(tabela: tabela),
    );
    if (novas != null) await _refazer(() => _colunas = novas);
  }

  Future<void> _trocarTabela(Leitura leitura) async {
    final atual = leitura.tabelas.map((t) => t.tabela.nome).firstOrNull ?? '';
    final escolhida = await escolherOpcao<String>(
      context,
      titulo: context.t('Onde estão os lançamentos?', 'Where are the entries?'),
      atual: atual,
      opcoes: {
        for (final MapEntry(key: nome, value: linhas) in leitura.tabelasDoBanco.entries)
          nome: context.t('$nome ($linhas linhas)', '$nome ($linhas rows)'),
      },
    );
    if (escolhida == null) return;
    await _refazer(() {
      _tabela = escolhida;
      _colunas = null;
      _emCentavos = null;
    });
  }

  Widget _botaoDaTabela(BuildContext context, Leitura leitura) => TextButton.icon(
    onPressed: () => _trocarTabela(leitura),
    icon: const Icon(Icons.storage_rounded),
    label: Text(
      context.t(
        'Tabela: ${leitura.tabelas.map((t) => t.tabela.nome).join(', ')}',
        'Table: ${leitura.tabelas.map((t) => t.tabela.nome).join(', ')}',
      ),
    ),
  );

  Future<void> _importar() async {
    if (!podeEditar(context)) return;
    setState(() => _salvando = true);
    try {
      final gravados = await context.repositorio.importar(widget.arquivo.nome, _itens, _marcados);
      if (!mounted) return;
      avisar(
        context,
        gravados == 0
            ? context.t(
                'Nada foi importado: tudo já estava na carteira.',
                'Nothing was imported: it was all in the wallet already.',
              )
            : context.t(
                'Pronto: ${quantosLancamentos(context, gravados)}. Dá para desfazer em Importar dados.',
                'Done: ${quantosLancamentos(context, gravados)}. You can undo it in Import data.',
              ),
      );
      Navigator.pop(context);
    } catch (erro) {
      if (!mounted) return;
      setState(() => _salvando = false);
      avisar(context, explicarErro(context, erro));
    }
  }

  @override
  Widget build(BuildContext context) {
    final leitura = _leitura;
    final erro = _erro;
    return Scaffold(
      appBar: Cabecalho(titulo: context.t('Conferir', 'Review')),
      body: Coluna(
        child: erro != null
            ? _telaDeErro(context, erro)
            : leitura == null
            ? const Center(child: CircularProgressIndicator())
            : _itens.isEmpty
            ? _nadaEncontrado(context, leitura)
            : ListView.builder(
                padding: const EdgeInsets.fromLTRB(margem, 4, margem, 24),
                itemCount: _itens.length + 1,
                itemBuilder: (context, i) => i == 0 ? _resumo(context, leitura) : _linha(context, i - 1),
              ),
      ),
      bottomNavigationBar: erro != null || _marcados.isEmpty
          ? null
          : BarraDeAcao(
              texto: context.t(
                'Importar ${quantosLancamentos(context, _marcados.length)}',
                'Import ${quantosLancamentos(context, _marcados.length)}',
              ),
              icone: Icons.check_rounded,
              ocupado: _salvando,
              aoTocar: _importar,
            ),
    );
  }

  Widget _telaDeErro(BuildContext context, Object erro) {
    if (erro is! ArquivoIlegivel) {
      return Recado(
        icone: Icons.cloud_off_rounded,
        texto: explicarErro(context, erro),
        botao: context.t('Tentar de novo', 'Try again'),
        aoTocar: _iniciar,
      );
    }
    return Recado(
      icone: Icons.error_outline_rounded,
      texto: switch (erro) {
        ArquivoIlegivel.excelAntigo => context.t(
          'Este Excel está no formato antigo (.xls) ou tem senha. No Excel, use '
              '"Salvar como" e escolha .xlsx ou CSV, sem senha.',
          'This Excel file is in the old format (.xls) or has a password. In Excel, use '
              '"Save as" and pick .xlsx or CSV, without a password.',
        ),
        ArquivoIlegivel.pdf => context.t(
          'PDF ainda não dá para ler. No app do banco, exporte o extrato em OFX, CSV ou Excel.',
          'PDF cannot be read yet. In your bank app, export the statement as OFX, CSV or Excel.',
        ),
        ArquivoIlegivel.grande => context.t(
          'O arquivo passa de 50 MB. Divida em partes menores.',
          'The file is over 50 MB. Split it into smaller parts.',
        ),
        ArquivoIlegivel.vazio => context.t(
          'Não há nada escrito neste arquivo.',
          'This file is empty.',
        ),
        ArquivoIlegivel.desconhecido => context.t(
          'Não reconheci este arquivo. Use Excel (.xlsx), CSV, OFX ou banco SQLite. '
              'Um banco protegido por senha também não abre.',
          'I did not recognize this file. Use Excel (.xlsx), CSV, OFX or an SQLite database. '
              'A password-protected database will not open either.',
        ),
      },
    );
  }

  Widget _nadaEncontrado(BuildContext context, Leitura leitura) {
    final principal = leitura.principal;
    return ListView(
      children: [
        Recado(
          icone: Icons.search_off_rounded,
          texto: principal == null
              ? context.t('Não encontrei lançamentos.', 'I found no entries.')
              : context.t(
                  'Não reconheci as colunas sozinho. Mostre qual é a data e qual é o valor.',
                  'I could not recognize the columns. Show me which one is the date and the amount.',
                ),
          botao: principal == null ? null : context.t('Escolher colunas', 'Choose columns'),
          aoTocar: principal == null ? null : () => _corrigirColunas(principal),
        ),
        if (leitura.tabelasDoBanco.length > 1) Center(child: _botaoDaTabela(context, leitura)),
      ],
    );
  }

  Widget _resumo(BuildContext context, Leitura leitura) {
    final c = context.cores;
    final f = context.formatos;
    var receitas = 0;
    var despesas = 0;
    for (final i in _marcados) {
      final item = _itens[i];
      item.tipo == Tipo.receita ? receitas += item.centavos : despesas += item.centavos;
    }
    // A lista vem do mais novo para o mais antigo.
    final (de, ate) = (f.mesAno(_itens.last.quando), f.mesAno(_itens.first.quando));
    final novas = {
      for (final i in _marcados)
        if (_itens[i].categoria case final nome?)
          if (!context.repositorio.categorias.any(
            (k) => k.tipo == _itens[i].tipo && k.nome.toLowerCase() == nome.toLowerCase(),
          ))
            nome,
    };
    final principal = leitura.principal;
    final novos = _novos;
    final notas = [
      if (_repetidos.length == _itens.length)
        context.t(
          'Tudo isto já está na carteira. Não há nada para importar.',
          'All of this is already in the wallet. There is nothing to import.',
        )
      else if (_repetidos.isNotEmpty)
        context.t(
          '${_repetidos.length} já estão na carteira e não serão importados de novo.',
          '${_repetidos.length} are already in the wallet and will not be imported again.',
        ),
      if (leitura.ignoradas > 0)
        context.t(
          '${leitura.ignoradas} linhas ficaram de fora, como totais e saldos.',
          '${leitura.ignoradas} rows were left out, such as totals and balances.',
        ),
      if (novas.isNotEmpty)
        context.t(
          'Categorias que serão criadas: ${novas.take(6).join(', ')}'
              '${novas.length > 6 ? '…' : ''}.',
          'Categories to be created: ${novas.take(6).join(', ')}${novas.length > 6 ? '…' : ''}.',
        ),
      if (leitura.semSinal)
        context.t(
          'A planilha não diz o que é receita ou despesa. Confira a lista.',
          'The spreadsheet does not say what is income or expense. Check the list.',
        ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          widget.arquivo.nome,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(color: c.textoSuave),
        ),
        const SizedBox(height: 4),
        Text(
          context.t(
            '${quantosLancamentos(context, _itens.length)} na planilha',
            '${quantosLancamentos(context, _itens.length)} in the spreadsheet',
          ),
          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 2),
        Text(de == ate ? de : context.t('De $de a $ate', 'From $de to $ate')),
        const SizedBox(height: 14),
        Row(
          children: [
            _Total(nome: context.t('Receitas', 'Income'), valor: receitas, cor: c.verdeTexto),
            const SizedBox(width: 10),
            _Total(nome: context.t('Despesas', 'Expenses'), valor: despesas, cor: c.vermelhoTexto),
          ],
        ),
        const SizedBox(height: 6),
        for (final nota in notas)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.info_outline_rounded, size: 18, color: c.textoDestaque),
                const SizedBox(width: 8),
                Expanded(child: Text(nota, style: const TextStyle(height: 1.35))),
              ],
            ),
          ),
        if (leitura.semData) ...[
          const SizedBox(height: 14),
          Text(
            context.t(
              'A planilha não tem datas. De que mês ela é?',
              'The spreadsheet has no dates. Which month is it from?',
            ),
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 8),
          SeletorDeMes(
            mes: _mes ?? inicioDoMes(context.agora),
            aoMudar: (mes) => _refazer(() => _mes = mes),
          ),
        ],
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(context.t('Trocar receitas por despesas', 'Swap income and expenses')),
          value: _inverter,
          onChanged: (v) => _refazer(() => _inverter = v),
        ),
        if (leitura.emCentavos case final emCentavos?)
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(context.t('Valores em centavos', 'Amounts in cents')),
            subtitle: Text(
              context.t('Ligado, 4590 vira 45,90.', 'When on, 4590 becomes 45.90.'),
            ),
            value: emCentavos,
            onChanged: (v) => _refazer(() => _emCentavos = v),
          ),
        if (leitura.tabelasDoBanco.length > 1)
          Align(alignment: Alignment.centerLeft, child: _botaoDaTabela(context, leitura)),
        if (principal != null)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () => _corrigirColunas(principal),
              icon: const Icon(Icons.view_column_outlined),
              label: Text(context.t('Corrigir colunas', 'Fix columns')),
            ),
          ),
        const Divider(),
        if (novos.isNotEmpty)
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            title: Text(context.t('Marcar todos', 'Select all')),
            tristate: true,
            value: _marcados.length == novos.length
                ? true
                : _marcados.isEmpty
                ? false
                : null,
            onChanged: (_) => setState(
              () => _marcados = _marcados.length == novos.length ? {} : novos,
            ),
          ),
      ],
    );
  }

  Widget _linha(BuildContext context, int i) {
    final c = context.cores;
    final f = context.formatos;
    final item = _itens[i];
    final receita = item.tipo == Tipo.receita;
    final marcado = _marcados.contains(i);
    final trocar = _repetidos.contains(i)
        ? null
        : () => setState(() => marcado ? _marcados.remove(i) : _marcados.add(i));
    return MergeSemantics(
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: trocar,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(
            children: [
              Checkbox(value: marcado, onChanged: trocar == null ? null : (_) => trocar()),
              IconeCategoria(icone: item.icone ?? 'etiqueta', tamanho: 38),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.descricao.isNotEmpty
                          ? item.descricao
                          : item.categoria ?? context.t('Sem descrição', 'No description'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      [
                        f.dataCompleta(item.quando),
                        item.categoria ?? context.t('Sem categoria', 'No category'),
                        if (_repetidos.contains(i)) context.t('já existe', 'already added'),
                      ].join(' • '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 13, color: c.textoSuave),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                f.comSinal(receita ? item.centavos : -item.centavos),
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  color: receita ? c.verdeTexto : c.vermelhoTexto,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Total extends StatelessWidget {
  const _Total({required this.nome, required this.valor, required this.cor});
  final String nome;
  final int valor;
  final Color cor;

  @override
  Widget build(BuildContext context) => Expanded(
    child: Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: context.cores.barra,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: context.cores.linha),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(nome, style: const TextStyle(fontSize: 13)),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              context.formatos.dinheiro(valor),
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: cor),
            ),
          ),
        ],
      ),
    ),
  );
}

/// Deixa a pessoa dizer qual coluna é cada coisa.
class _FolhaColunas extends StatefulWidget {
  const _FolhaColunas({required this.tabela});
  final TabelaLida tabela;

  @override
  State<_FolhaColunas> createState() => _FolhaColunasState();
}

class _FolhaColunasState extends State<_FolhaColunas> {
  late final _escolhas = {...widget.tabela.colunas};
  String? _erro;

  String _nomeDoCampo(Campo campo) => switch (campo) {
    Campo.data => context.t('Data', 'Date'),
    Campo.descricao => context.t('Descrição', 'Description'),
    Campo.valor => context.t('Valor', 'Amount'),
    Campo.entrada => context.t('Entradas', 'Money in'),
    Campo.saida => context.t('Saídas', 'Money out'),
    Campo.tipo => context.t('Receita ou despesa', 'Income or expense'),
    Campo.categoria => context.t('Categoria', 'Category'),
    Campo.hora => context.t('Hora', 'Time'),
  };

  /// "B: Valor (12,50 • 30,00)", com a letra igual à do Excel.
  String _nomeDaColuna(int i) {
    final letra = i < 26
        ? String.fromCharCode(65 + i)
        : '${String.fromCharCode(64 + i ~/ 26)}${String.fromCharCode(65 + i % 26)}';
    final titulos = widget.tabela.titulos;
    final titulo = i < titulos.length ? titulos[i] : '';
    final exemplo = widget.tabela.exemplo(i);
    return '$letra${titulo.isEmpty ? '' : ': $titulo'}${exemplo.isEmpty ? '' : ' ($exemplo)'}';
  }

  Future<void> _escolher(Campo campo) async {
    final largura = widget.tabela.tabela.linhas.fold(0, (m, l) => l.length > m ? l.length : m);
    final escolhida = await escolherOpcao<int>(
      context,
      titulo: _nomeDoCampo(campo),
      atual: _escolhas[campo] ?? -1,
      opcoes: {
        -1: context.t('Não tem', 'None'),
        for (var i = 0; i < largura; i++)
          if (widget.tabela.exemplo(i).isNotEmpty) i: _nomeDaColuna(i),
      },
    );
    if (escolhida == null || !mounted) return;
    setState(() {
      _erro = null;
      _escolhas.removeWhere((c, i) => c == campo || i == escolhida);
      if (escolhida >= 0) _escolhas[campo] = escolhida;
    });
  }

  void _aplicar() {
    final temValor = [Campo.valor, Campo.entrada, Campo.saida].any(_escolhas.containsKey);
    final temNome = _escolhas.containsKey(Campo.data) || _escolhas.containsKey(Campo.descricao);
    if (temValor && temNome) {
      Navigator.pop(context, _escolhas);
      return;
    }
    setState(
      () => _erro = context.t(
        'Escolha a coluna do valor e a da data ou da descrição.',
        'Pick the amount column and the date or description column.',
      ),
    );
  }

  @override
  Widget build(BuildContext context) => FolhaFormulario(
    titulo: context.t('Qual coluna é cada coisa?', 'Which column is which?'),
    filhos: [
      for (final campo in Campo.values)
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(_nomeDoCampo(campo), style: const TextStyle(fontWeight: FontWeight.w600)),
          subtitle: Text(
            _escolhas[campo] == null
                ? context.t('Não tem', 'None')
                : _nomeDaColuna(_escolhas[campo]!),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          trailing: const Icon(Icons.keyboard_arrow_down_rounded),
          onTap: () => _escolher(campo),
        ),
      if (_erro case final erro?)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(erro, style: TextStyle(color: context.cores.erro)),
        ),
      const SizedBox(height: 16),
      FilledButton(onPressed: _aplicar, child: Text(context.t('Aplicar', 'Apply'))),
    ],
  );
}
