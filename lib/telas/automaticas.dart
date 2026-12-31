import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../dados/modelos.dart';
import '../dados/recursos_pro.dart';
import '../escopo.dart';
import '../tema.dart';
import '../widgets/campo_formulario.dart';
import '../widgets/campo_valor.dart';
import '../widgets/comuns.dart';
import '../widgets/filtros.dart';
import '../widgets/icone_categoria.dart';
import 'formulario.dart';
import 'planos.dart';
import 'recurso_pro.dart';

String nomeDaFrequencia(BuildContext context, Frequencia f) => switch (f) {
  Frequencia.semanal => context.t('Toda semana', 'Every week'),
  Frequencia.quinzenal => context.t('A cada 2 semanas', 'Every 2 weeks'),
  Frequencia.mensal => context.t('Todo mês', 'Every month'),
  Frequencia.anual => context.t('Todo ano', 'Every year'),
};

/// Receitas e despesas que se repetem e entram sozinhas na carteira.
class TelaAutomaticas extends StatelessWidget {
  const TelaAutomaticas({super.key});

  Future<void> _abrir(BuildContext context, [Automatica? automatica]) async {
    if (!podeEditar(context)) return;
    await Navigator.push(
      context,
      MaterialPageRoute<void>(builder: (_) => TelaAutomatica(automatica: automatica)),
    );
  }

  @override
  Widget build(BuildContext context) => SoNoPro(
    icone: Icons.event_repeat_outlined,
    nome: context.t('Operações automáticas', 'Automatic entries'),
    texto: context.t(
      'Cadastre uma vez o salário, o aluguel ou a internet, e o app lança sozinho quando chega '
          'o dia.',
      'Set up your salary, rent or internet once, and the app adds them when the day comes.',
    ),
    tela: (context) => Scaffold(
      appBar: Cabecalho(titulo: context.t('Operações automáticas', 'Automatic entries')),
      body: Coluna(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(margem, 4, margem, 24),
          children: [
            Carregador<List<Automatica>>(
              chave: context.repositorio.carteira?.id ?? '',
              buscar: context.repositorio.automaticas,
              construir: _lista,
            ),
          ],
        ),
      ),
      bottomNavigationBar: BarraDeAcao(
        texto: context.t('Nova operação', 'New entry'),
        icone: Icons.add_rounded,
        aoTocar: () => _abrir(context),
      ),
    ),
  );

  Widget _lista(BuildContext context, List<Automatica> todas) {
    final c = context.cores;
    final f = context.formatos;
    if (todas.isEmpty) {
      return Recado(
        icone: Icons.event_repeat_outlined,
        texto: context.t(
          'Nada automático ainda. Cadastre o que se repete, como salário, aluguel e assinaturas.',
          'Nothing automatic yet. Add what repeats, such as salary, rent and subscriptions.',
        ),
      );
    }
    int porMes(Tipo tipo) => todas
        .where((a) => a.tipo == tipo && !a.pausada && !a.concluida)
        .fold(0, (s, a) => s + a.centavosPorMes);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          context.t('Por mês, em média', 'Per month, on average'),
          style: TextStyle(color: c.textoSuave),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Totalzinho(
              nome: context.t('Receitas', 'Income'),
              valor: f.dinheiro(porMes(Tipo.receita)),
              cor: c.verdeTexto,
            ),
            const SizedBox(width: 10),
            Totalzinho(
              nome: context.t('Despesas', 'Expenses'),
              valor: f.dinheiro(porMes(Tipo.despesa)),
              cor: c.vermelhoTexto,
            ),
          ],
        ),
        const SizedBox(height: 12),
        for (final a in todas) ...[_linha(context, a), const Divider()],
      ],
    );
  }

  Widget _linha(BuildContext context, Automatica a) {
    final c = context.cores;
    final f = context.formatos;
    final categoria = context.repositorio.categoria(a.categoriaId);
    final parada = a.pausada || a.concluida;
    final situacao = a.concluida
        ? context.t('Terminou', 'Finished')
        : a.pausada
        ? context.t('Pausada', 'Paused')
        : context.t(
            'Próxima: ${f.dataCompleta(a.proxima!)}',
            'Next: ${f.dataCompleta(a.proxima!)}',
          );
    return MergeSemantics(
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => _abrir(context, a),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 11),
          child: Opacity(
            opacity: parada ? .6 : 1,
            child: Row(
              children: [
                IconeCategoria.de(categoria),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        a.descricao.isNotEmpty
                            ? a.descricao
                            : categoria?.nome ?? context.t('Sem descrição', 'No description'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        [
                          nomeDaFrequencia(context, a.frequencia),
                          if (!a.concluida && a.faltam != null)
                            context.t('faltam ${a.faltam}', '${a.faltam} left'),
                        ].join(' • '),
                        style: TextStyle(fontSize: 13, color: c.textoSuave),
                      ),
                      Text(situacao, style: TextStyle(fontSize: 13, color: c.textoSuave)),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  f.comSinal(a.tipo == Tipo.receita ? a.centavos : -a.centavos),
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: a.tipo == Tipo.receita ? c.verdeTexto : c.vermelhoTexto,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Quadro com um nome e um valor; dois cabem lado a lado.
class Totalzinho extends StatelessWidget {
  const Totalzinho({super.key, required this.nome, required this.valor, this.cor});
  final String nome;
  final String valor;
  final Color? cor;

  @override
  Widget build(BuildContext context) => Expanded(
    child: MergeSemantics(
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
                valor,
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: cor),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Cria ou edita uma operação automática.
class TelaAutomatica extends StatefulWidget {
  const TelaAutomatica({super.key, this.automatica});
  final Automatica? automatica;

  @override
  State<TelaAutomatica> createState() => _TelaAutomaticaState();
}

class _TelaAutomaticaState extends State<TelaAutomatica> {
  Automatica? get _antes => widget.automatica;
  late Tipo _tipo = _antes?.tipo ?? Tipo.despesa;
  late int _centavos = _antes?.centavos ?? 0;
  late String? _categoriaId = _antes?.categoriaId;
  late Frequencia _frequencia = _antes?.frequencia ?? Frequencia.mensal;
  late DateTime _proxima = _antes?.proxima ?? _hoje;
  late final _descricao = TextEditingController(text: _antes?.descricao);
  late final _faltam = TextEditingController(
    text: _antes?.concluida ?? true ? '' : '${_antes?.faltam ?? ''}',
  );
  bool _tentouSalvar = false;
  bool _ocupado = false;

  DateTime get _hoje {
    final agora = context.agora;
    return DateTime(agora.year, agora.month, agora.day);
  }

  @override
  void dispose() {
    _descricao.dispose();
    _faltam.dispose();
    super.dispose();
  }

  Future<void> _executar(Future<void> Function() acao, String sucesso) async {
    setState(() => _ocupado = true);
    try {
      await acao();
      if (!mounted) return;
      avisar(context, sucesso);
      Navigator.pop(context);
    } catch (erro) {
      if (!mounted) return;
      setState(() => _ocupado = false);
      avisar(context, explicarErro(context, erro));
    }
  }

  void _salvar() {
    FocusScope.of(context).unfocus();
    setState(() => _tentouSalvar = true);
    if (_centavos == 0 || _categoriaId == null) return;
    final antes = _antes;
    final digitado = int.tryParse(_faltam.text) ?? 0;
    final faltam = digitado == 0 ? null : digitado;
    // Sem mexer na data, a contagem continua de onde estava.
    final continua =
        antes != null && antes.proxima == _proxima && antes.frequencia == _frequencia;
    _executar(
      () => context.repositorio.salvarAutomatica(
        Automatica(
          id: antes?.id,
          tipo: _tipo,
          centavos: _centavos,
          descricao: _descricao.text.trim(),
          categoriaId: _categoriaId,
          frequencia: _frequencia,
          inicio: continua ? antes.inicio : _proxima,
          vezes: faltam == null
              ? null
              : continua
              ? antes.feitas + faltam
              : faltam,
        ),
      ),
      context.t('Operação automática salva.', 'Automatic entry saved.'),
    );
  }

  Future<void> _excluir() async {
    final confirmou = await confirmarExclusao(
      context,
      context.t('Excluir operação automática?', 'Delete automatic entry?'),
      context.t(
        'Ela para de se repetir. O que já foi lançado continua na carteira.',
        'It stops repeating. Entries already added stay in the wallet.',
      ),
    );
    if (!confirmou || !mounted) return;
    await _executar(
      () => context.repositorio.excluirAutomatica(_antes!.id!),
      context.t('Operação automática excluída.', 'Automatic entry deleted.'),
    );
  }

  Future<void> _escolherData() async {
    final data = await showDatePicker(
      context: context,
      initialDate: _proxima.isBefore(_hoje) ? _hoje : _proxima,
      firstDate: _hoje,
      lastDate: DateTime(2099, 12, 31),
    );
    if (data != null && mounted) setState(() => _proxima = data);
  }

  @override
  Widget build(BuildContext context) {
    final f = context.formatos;
    final antes = _antes;
    final categoria = context.repositorio.categoria(_categoriaId);
    return Scaffold(
      appBar: Cabecalho(
        titulo: antes == null
            ? context.t('Nova operação', 'New entry')
            : context.t('Editar operação', 'Edit entry'),
        acoes: [
          if (antes != null)
            IconButton(
              icon: const Icon(Icons.delete_outline_rounded),
              tooltip: context.t('Excluir', 'Delete'),
              onPressed: _ocupado ? null : _excluir,
            ),
        ],
      ),
      body: SafeArea(
        child: Coluna(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(margem, 8, margem, 24),
            child: Column(
              children: [
                if (antes == null) ...[
                  Segmentado<Tipo>(
                    opcoes: {
                      Tipo.despesa: context.t('Despesa', 'Expense'),
                      Tipo.receita: context.t('Receita', 'Income'),
                    },
                    escolhida: _tipo,
                    aoEscolher: (t) => setState(() {
                      if (t != _tipo) _categoriaId = null;
                      _tipo = t;
                    }),
                  ),
                  const SizedBox(height: 18),
                ],
                LinhaCampo(
                  marca: const Icon(Icons.payments_outlined),
                  rotulo: context.t('Valor', 'Amount'),
                  obrigatorio: true,
                  campo: CampoValor(
                    inicial: _centavos,
                    aoMudar: (v) => setState(() => _centavos = v),
                    erro: _tentouSalvar && _centavos == 0
                        ? context.t('Informe um valor.', 'Enter an amount.')
                        : null,
                  ),
                ),
                LinhaCampo(
                  marca: const Icon(Icons.sell_outlined),
                  rotulo: context.t('Categoria', 'Category'),
                  obrigatorio: true,
                  campo: CampoEscolha(
                    texto:
                        categoria?.nome ?? context.t('Escolha uma categoria', 'Choose a category'),
                    vazio: categoria == null,
                    aoTocar: () async {
                      final id = await escolherCategoria(context, _tipo, _categoriaId);
                      if (id != null && mounted) setState(() => _categoriaId = id);
                    },
                    erro: _tentouSalvar && _categoriaId == null
                        ? context.t('Escolha uma categoria.', 'Choose a category.')
                        : null,
                  ),
                ),
                LinhaCampo(
                  marca: const Icon(Icons.edit_outlined),
                  rotulo: context.t('Descrição', 'Description'),
                  campo: TextField(
                    controller: _descricao,
                    maxLength: 140,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: InputDecoration(
                      counterText: '',
                      hintText: _tipo == Tipo.receita
                          ? context.t('Ex.: Salário', 'E.g. Salary')
                          : context.t('Ex.: Aluguel, Internet', 'E.g. Rent, Internet'),
                    ),
                  ),
                ),
                LinhaCampo(
                  marca: const Icon(Icons.event_repeat_outlined),
                  rotulo: context.t('Repetir', 'Repeat'),
                  campo: CampoEscolha(
                    texto: nomeDaFrequencia(context, _frequencia),
                    aoTocar: () async {
                      final nova = await escolherOpcao<Frequencia>(
                        context,
                        titulo: context.t('Repetir', 'Repeat'),
                        atual: _frequencia,
                        opcoes: {
                          for (final x in Frequencia.values) x: nomeDaFrequencia(context, x),
                        },
                      );
                      if (nova != null && mounted) setState(() => _frequencia = nova);
                    },
                  ),
                ),
                LinhaCampo(
                  marca: const Icon(Icons.calendar_today_outlined),
                  rotulo: antes == null
                      ? context.t('Primeira vez em', 'First time on')
                      : context.t('Próxima vez em', 'Next time on'),
                  campo: CampoEscolha(texto: f.dataCompleta(_proxima), aoTocar: _escolherData),
                ),
                LinhaCampo(
                  marca: const Icon(Icons.numbers_rounded),
                  rotulo: antes == null
                      ? context.t('Quantas vezes', 'How many times')
                      : context.t('Quantas vezes faltam', 'How many times left'),
                  campo: TextField(
                    controller: _faltam,
                    keyboardType: TextInputType.number,
                    inputFormatters: [
                      FilteringTextInputFormatter.digitsOnly,
                      LengthLimitingTextInputFormatter(3),
                    ],
                    decoration: InputDecoration(
                      hintText: context.t('Vazio: não tem fim', 'Empty: never ends'),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                BotaoSalvar(
                  texto: context.t('Salvar', 'Save'),
                  ocupado: _ocupado,
                  aoTocar: _salvar,
                ),
                if (antes != null && !antes.concluida) ...[
                  const SizedBox(height: 8),
                  TextButton.icon(
                    onPressed: _ocupado
                        ? null
                        : () => _executar(
                            () => context.repositorio.pausarAutomatica(
                              antes.id!,
                              pausada: !antes.pausada,
                            ),
                            antes.pausada
                                ? context.t('Voltou a repetir.', 'Repeating again.')
                                : context.t('Pausada.', 'Paused.'),
                          ),
                    icon: Icon(antes.pausada ? Icons.play_arrow_rounded : Icons.pause_rounded),
                    label: Text(
                      antes.pausada
                          ? context.t('Voltar a repetir', 'Resume')
                          : context.t('Pausar', 'Pause'),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
