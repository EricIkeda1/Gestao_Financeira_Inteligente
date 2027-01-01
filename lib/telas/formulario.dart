import 'package:material_ui/material_ui.dart';

import '../dados/modelos.dart';
import '../escopo.dart';
import '../notas/leitor.dart';
import '../notas/nota.dart';
import '../tema.dart';
import '../widgets/campo_formulario.dart';
import '../widgets/campo_valor.dart';
import '../widgets/comuns.dart';
import '../widgets/icone_categoria.dart';
import '../widgets/itens_opcoes.dart';
import 'categorias.dart';
import 'ler_nota.dart';
import 'notas.dart';

Future<void> abrirFormulario(BuildContext context, Tipo tipo, {Movimento? movimento}) async {
  if (!podeEditar(context)) return;
  await Navigator.push(
    context,
    MaterialPageRoute<void>(
      builder: (_) => TelaFormulario(tipo: tipo, movimento: movimento),
    ),
  );
}

/// Adiciona ou edita uma receita ou despesa.
class TelaFormulario extends StatefulWidget {
  const TelaFormulario({super.key, required this.tipo, this.movimento});

  final Tipo tipo;
  final Movimento? movimento;

  @override
  State<TelaFormulario> createState() => _TelaFormularioState();
}

class _TelaFormularioState extends State<TelaFormulario> {
  late int _centavos = widget.movimento?.centavos ?? 0;
  late String? _categoriaId = widget.movimento?.categoriaId;
  late DateTime _quando = widget.movimento?.quando ?? context.agora;
  late final _descricao = TextEditingController(text: widget.movimento?.descricao);
  bool _tentouSalvar = false;
  bool _ocupado = false;

  bool get _receita => widget.tipo == Tipo.receita;

  @override
  void dispose() {
    _descricao.dispose();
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
    _executar(
      () => context.repositorio.salvarMovimento(
        Movimento(
          id: widget.movimento?.id,
          tipo: widget.tipo,
          centavos: _centavos,
          descricao: _descricao.text.trim(),
          quando: _quando,
          categoriaId: _categoriaId,
        ),
      ),
      _receita
          ? context.t('Receita salva.', 'Income saved.')
          : context.t('Despesa salva.', 'Expense saved.'),
    );
  }

  Future<void> _excluir() async {
    final confirmou = await confirmarExclusao(
      context,
      context.t('Excluir lançamento?', 'Delete entry?'),
      context.t('Essa ação não pode ser desfeita.', 'This cannot be undone.'),
    );
    if (!confirmou || !mounted) return;
    await _executar(
      () => context.repositorio.excluirMovimento(widget.movimento!.id!),
      context.t('Lançamento excluído.', 'Entry deleted.'),
    );
  }

  Future<void> _escolherCategoria() async {
    final id = await escolherCategoria(context, widget.tipo, _categoriaId);
    if (id != null && mounted) setState(() => _categoriaId = id);
  }

  Future<void> _escolherData() async {
    final data = await showDatePicker(
      context: context,
      initialDate: _quando,
      firstDate: DateTime(2000),
      lastDate: DateTime(2099, 12, 31),
    );
    if (data == null || !mounted) return;
    setState(
      () => _quando = DateTime(data.year, data.month, data.day, _quando.hour, _quando.minute),
    );
  }

  Future<void> _escolherHora() async {
    final relogio24h = context.preferencias.relogio24h;
    final hora = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_quando),
      builder: (context, tela) => MediaQuery(
        data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: relogio24h),
        child: tela!,
      ),
    );
    if (hora == null || !mounted) return;
    setState(
      () => _quando = DateTime(_quando.year, _quando.month, _quando.day, hora.hour, hora.minute),
    );
  }

  /// Na despesa nova, o atalho para ler a nota; na que veio de uma, os itens dela.
  Widget _nota(BuildContext context) {
    final pro = context.repositorio.temPro;
    final id = widget.movimento?.id;
    final estilo = OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(50));
    Widget botao(IconData icone, String texto, VoidCallback aoTocar) => Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: OutlinedButton.icon(
        style: estilo,
        onPressed: aoTocar,
        icon: Icon(icone),
        label: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(child: Text(texto)),
            if (!pro) ...[const SizedBox(width: 10), const Selo('PRO')],
          ],
        ),
      ),
    );
    if (id == null) {
      if (!const LeitorDeNota().suportado) return const SizedBox.shrink();
      return botao(
        Icons.qr_code_scanner_rounded,
        context.t('Ler nota fiscal', 'Scan receipt'),
        () async {
          final navegador = Navigator.of(context);
          if (!pro) {
            await navegador.push(MaterialPageRoute<void>(builder: (_) => const TelaNotas()));
            return;
          }
          final antes = context.repositorio.notasGuardadas;
          await lerNotaFiscal(context);
          // Guardou pela nota: este formulário vazio não serve mais.
          if (context.mounted && context.repositorio.notasGuardadas != antes) navegador.pop();
        },
      );
    }
    if (!pro) return const SizedBox.shrink();
    return FutureBuilder<DetalheDaNota?>(
      future: _notaLida ??= context.repositorio.notaDoMovimento(id),
      builder: (context, dados) => (dados.data?.itens.isEmpty ?? true)
          ? const SizedBox.shrink()
          : botao(
              Icons.receipt_long_outlined,
              context.t(
                'Ver itens da nota (${dados.data!.itens.length})',
                'See receipt items (${dados.data!.itens.length})',
              ),
              () => Navigator.push(
                context,
                MaterialPageRoute<void>(builder: (_) => TelaDaNota(movimentoId: id)),
              ),
            ),
    );
  }

  Future<DetalheDaNota?>? _notaLida;

  @override
  Widget build(BuildContext context) {
    final c = context.cores;
    final f = context.formatos;
    final editando = widget.movimento != null;
    final categoria = context.repositorio.categoria(_categoriaId);
    final titulo = switch ((editando, _receita)) {
      (false, true) => context.t('Adicionar receita', 'Add income'),
      (false, false) => context.t('Adicionar despesa', 'Add expense'),
      (true, true) => context.t('Editar receita', 'Edit income'),
      (true, false) => context.t('Editar despesa', 'Edit expense'),
    };

    return Scaffold(
      appBar: Cabecalho(
        titulo: titulo,
        acoes: [
          if (editando)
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
                Container(
                  height: 76,
                  width: double.infinity,
                  margin: const EdgeInsets.only(bottom: 20),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: _receita
                        ? (c.escuro ? const Color(0xFF26402A) : c.faixaVerde)
                        : c.faixaRosa,
                    borderRadius: BorderRadius.circular(26),
                  ),
                  child: Icon(
                    _receita ? Icons.savings_rounded : Icons.shopping_cart_rounded,
                    size: 46,
                    color: _receita
                        ? (c.escuro ? c.verde : const Color(0xFF3E9A1C))
                        : const Color(0xFFE8557F),
                  ),
                ),
                if (!_receita) _nota(context),
                LinhaCampo(
                  marca: Text(
                    f.moeda.simbolo,
                    textScaler: TextScaler.noScaling,
                    style: TextStyle(
                      fontSize: f.moeda.simbolo.length > 2 ? 13 : 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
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
                    aoTocar: _escolherCategoria,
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
                      hintText: _receita
                          ? context.t('Ex.: Salário, Venda...', 'E.g. Salary, Sale...')
                          : context.t('Ex.: Mercado, Transporte...', 'E.g. Groceries, Bus...'),
                    ),
                  ),
                ),
                LinhaCampo(
                  marca: const Icon(Icons.calendar_today_outlined),
                  rotulo: context.t('Data', 'Date'),
                  campo: CampoEscolha(texto: f.dataCompleta(_quando), aoTocar: _escolherData),
                ),
                LinhaCampo(
                  marca: const Icon(Icons.schedule_rounded),
                  rotulo: context.t('Hora', 'Time'),
                  campo: CampoEscolha(texto: f.hora(_quando), aoTocar: _escolherHora),
                ),
                const SizedBox(height: 8),
                BotaoSalvar(
                  texto: context.t('Salvar', 'Save'),
                  ocupado: _ocupado,
                  aoTocar: _salvar,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Lista as categorias do tipo e permite criar uma na hora.
Future<String?> escolherCategoria(BuildContext context, Tipo tipo, String? atual) =>
    showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * .7),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TituloDaFolha(context.t('Categoria', 'Category')),
              Flexible(
                child: Carregador<List<Categoria>>(
                  chave: tipo,
                  buscar: context.repositorio.carregarCategorias,
                  construir: (context, todas) => ListView(
                    shrinkWrap: true,
                    children: [
                      for (final c in todas)
                        if (c.tipo == tipo)
                          ListTile(
                            contentPadding: const EdgeInsets.symmetric(horizontal: 24),
                            leading: IconeCategoria(icone: c.icone, tamanho: 38),
                            title: Text(c.nome),
                            selected: c.id == atual,
                            trailing: c.id == atual ? const Icon(Icons.check_rounded) : null,
                            onTap: () => Navigator.pop(context, c.id),
                          ),
                      ListTile(
                        contentPadding: const EdgeInsets.symmetric(horizontal: 24),
                        leading: const SizedBox(width: 38, child: Icon(Icons.add_rounded)),
                        title: Text(
                          context.t('Nova categoria', 'New category'),
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        onTap: () => editarCategoria(context, tipo: tipo),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
