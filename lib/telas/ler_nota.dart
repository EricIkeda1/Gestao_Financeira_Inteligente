import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../dados/modelos.dart';
import '../escopo.dart';
import '../importacao/detector.dart';
import '../importacao/sugestao.dart';
import '../notas/leitor.dart';
import '../notas/nota.dart';
import '../tema.dart';
import '../widgets/campo_formulario.dart';
import '../widgets/campo_valor.dart';
import '../widgets/comuns.dart';
import '../widgets/itens_da_nota.dart';
import 'formulario.dart';

/// Aponta a câmera, busca os itens na página oficial e mostra para conferir.
Future<void> lerNotaFiscal(
  BuildContext context, {
  LeitorDeNota leitor = const LeitorDeNota(),
}) async {
  if (!podeEditar(context)) return;
  final String? texto;
  try {
    texto = await leitor.camera();
  } on FalhaDaCamera catch (falha) {
    if (!context.mounted) return;
    avisar(
      context,
      falha == FalhaDaCamera.baixando
          ? context.t(
              'O Google está baixando o leitor de QR Code. Tente de novo em um minuto.',
              'Google is downloading the QR code reader. Try again in a minute.',
            )
          : context.t(
              'Não foi possível abrir a câmera. Você pode colar o link da nota.',
              'Could not open the camera. You can paste the receipt link.',
            ),
    );
    return;
  }
  if (texto == null || !context.mounted) return;
  await abrirNota(context, texto, leitor: leitor);
}

/// Usa o link que a pessoa copiou, quando a câmera não lê.
Future<void> colarNotaFiscal(
  BuildContext context, {
  LeitorDeNota leitor = const LeitorDeNota(),
}) async {
  if (!podeEditar(context)) return;
  final texto = (await Clipboard.getData(Clipboard.kTextPlain))?.text ?? '';
  if (context.mounted) await abrirNota(context, texto, leitor: leitor);
}

Future<void> abrirNota(
  BuildContext context,
  String texto, {
  LeitorDeNota leitor = const LeitorDeNota(),
}) async {
  final codigo = CodigoDaNota.ler(texto);
  if (codigo == null) {
    await informar(
      context,
      context.t('Não é uma nota fiscal', 'Not a receipt'),
      context.t(
        'Aponte para o QR Code do cupom fiscal, que costuma ficar no fim dele. O da maquininha de '
            'cartão não serve.',
        'Point at the QR code on the store receipt, usually at the bottom. The one on the card '
            'machine slip does not work.',
      ),
    );
    return;
  }
  NotaFiscal? nota;
  if (codigo.endereco case final endereco?) {
    try {
      final lido = await leitor.pagina(
        endereco,
        buscando: context.t(
          'Buscando os itens na Secretaria da Fazenda…',
          'Fetching the items from the tax office…',
        ),
        demorando: context.t(
          'Está demorando. Se a página pedir uma confirmação, faça por aqui. Ou volte para '
              'digitar só o total.',
          'This is taking a while. If the page asks for a confirmation, do it here. Or go back to '
              'type only the total.',
        ),
      );
      if (lido != null) nota = NotaFiscal.daPagina(codigo.chave, lido);
    } catch (erro) {
      // Sem os itens, ainda dá para guardar o total.
      debugPrint('Nota não lida: $erro');
    }
  }
  if (!context.mounted) return;
  await Navigator.push(
    context,
    MaterialPageRoute<void>(
      builder: (_) => TelaConferirNota(
        nota:
            nota ??
            NotaFiscal(
              chave: codigo.chave,
              loja: '',
              quando: codigo.quando,
              centavos: codigo.centavos ?? 0,
            ),
      ),
    ),
  );
}

/// Mostra o que foi lido. Um toque guarda a despesa com os itens.
class TelaConferirNota extends StatefulWidget {
  const TelaConferirNota({super.key, required this.nota});
  final NotaFiscal nota;

  @override
  State<TelaConferirNota> createState() => _TelaConferirNotaState();
}

class _TelaConferirNotaState extends State<TelaConferirNota> {
  late int _centavos = widget.nota.centavos;
  late DateTime _quando = widget.nota.quando ?? context.agora;
  late final _descricao = TextEditingController(text: nomeCurtoDaLoja(widget.nota.loja));
  String? _categoriaId;
  bool _tentouSalvar = false;
  bool _ocupado = false;

  bool get _semItens => widget.nota.itens.isEmpty;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _sugerirCategoria());
  }

  @override
  void dispose() {
    _descricao.dispose();
    super.dispose();
  }

  /// A que a pessoa já usou nesta loja; senão, uma pelo nome; senão, Mercado.
  Future<void> _sugerirCategoria() async {
    final repositorio = context.repositorio;
    Categoria? chamada(String nome) => repositorio.categorias
        .where((c) => c.tipo == Tipo.despesa && c.nome.toLowerCase() == nome.toLowerCase())
        .firstOrNull;
    String? sugerida;
    try {
      final historico = await repositorio.movimentos(
        const FiltroMovimentos(tipo: Tipo.despesa),
        limite: 300,
      );
      sugerida = SugestaoDeCategoria(repositorio.categorias, historico)
          .aplicar(
            Lancamento(
              tipo: Tipo.despesa,
              centavos: _centavos,
              descricao: _descricao.text,
              quando: _quando,
            ),
          )
          .categoria;
    } catch (_) {
      // Sem internet agora: a pessoa escolhe.
    }
    if (!mounted || _categoriaId != null) return;
    final categoria = chamada(sugerida ?? 'Mercado') ?? chamada('Mercado');
    if (categoria != null) setState(() => _categoriaId = categoria.id);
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

  Future<void> _salvar() async {
    FocusScope.of(context).unfocus();
    setState(() => _tentouSalvar = true);
    if (_centavos == 0 || _categoriaId == null) return;
    setState(() => _ocupado = true);
    final nota = widget.nota;
    try {
      await context.repositorio.guardarNota(
        NotaFiscal(
          chave: nota.chave,
          loja: nota.loja.isEmpty ? _descricao.text.trim() : nota.loja,
          quando: _quando,
          centavos: _centavos,
          desconto: nota.desconto,
          itens: nota.itens,
        ),
        descricao: _descricao.text.trim(),
        categoriaId: _categoriaId!,
      );
      if (!mounted) return;
      avisar(
        context,
        _semItens
            ? context.t('Despesa guardada.', 'Expense saved.')
            : context.t('Nota guardada com os itens.', 'Receipt saved with its items.'),
      );
      Navigator.pop(context);
    } catch (erro) {
      if (!mounted) return;
      setState(() => _ocupado = false);
      avisar(context, explicarErro(context, erro));
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.cores;
    final f = context.formatos;
    final nota = widget.nota;
    final categoria = context.repositorio.categoria(_categoriaId);
    return Scaffold(
      appBar: Cabecalho(titulo: context.t('Conferir nota', 'Review receipt')),
      body: SafeArea(
        child: Coluna(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(margem, 8, margem, 24),
            children: [
              if (_semItens)
                Container(
                  padding: const EdgeInsets.all(14),
                  margin: const EdgeInsets.only(bottom: 16),
                  decoration: BoxDecoration(
                    color: c.destaqueSuave,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Text(
                    context.t(
                      'Não consegui ler os itens desta nota. Confira o total e guarde assim mesmo.',
                      'I could not read the items on this receipt. Check the total and save anyway.',
                    ),
                    style: const TextStyle(height: 1.4),
                  ),
                )
              else ...[
                Text(
                  nota.loja,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: c.textoSuave),
                ),
                const SizedBox(height: 4),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    f.dinheiro(_centavos),
                    style: const TextStyle(fontSize: 32, fontWeight: FontWeight.w700),
                  ),
                ),
                const SizedBox(height: 18),
              ],
              if (_semItens)
                LinhaCampo(
                  marca: const Icon(Icons.payments_outlined),
                  rotulo: context.t('Total da nota', 'Receipt total'),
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
                  texto: categoria?.nome ?? context.t('Escolha uma categoria', 'Choose a category'),
                  vazio: categoria == null,
                  aoTocar: () async {
                    final id = await escolherCategoria(context, Tipo.despesa, _categoriaId);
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
                    hintText: context.t('Ex.: Mercado', 'E.g. Groceries'),
                  ),
                ),
              ),
              LinhaCampo(
                marca: const Icon(Icons.calendar_today_outlined),
                rotulo: context.t('Data', 'Date'),
                campo: CampoEscolha(
                  texto: '${f.dataCompleta(_quando)}, ${f.hora(_quando)}',
                  aoTocar: _escolherData,
                ),
              ),
              if (!_semItens) ItensDaNota(itens: nota.itens, desconto: nota.desconto),
            ],
          ),
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(margem, 8, margem, 12),
          child: BotaoSalvar(
            texto: context.t('Guardar despesa', 'Save expense'),
            ocupado: _ocupado,
            aoTocar: _salvar,
          ),
        ),
      ),
    );
  }
}
