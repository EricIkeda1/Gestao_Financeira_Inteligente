import 'package:material_ui/material_ui.dart';

import '../dados/recursos_pro.dart';
import '../escopo.dart';
import '../tema.dart';
import '../widgets/campo_formulario.dart';
import '../widgets/campo_valor.dart';
import '../widgets/comuns.dart';
import '../widgets/icone_categoria.dart';
import '../widgets/transicoes.dart';
import 'planos.dart';
import 'recurso_pro.dart';

/// Os objetivos da carteira e quanto falta para cada um.
class TelaMetas extends StatelessWidget {
  const TelaMetas({super.key});

  @override
  Widget build(BuildContext context) => SoNoPro(
    icone: Icons.flag_outlined,
    nome: context.t('Metas e objetivos', 'Goals'),
    texto: context.t(
      'Diga quanto quer juntar e até quando. O app mostra quanto guardar por mês e o quanto '
          'você já conquistou.',
      'Say how much you want to save and by when. The app shows how much to set aside each month '
          'and how far you have come.',
    ),
    tela: (context) => Scaffold(
      appBar: Cabecalho(titulo: context.t('Metas e objetivos', 'Goals')),
      body: Coluna(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(margem, 4, margem, 24),
          children: [
            Carregador<List<Meta>>(
              chave: context.repositorio.carteira?.id ?? '',
              buscar: context.repositorio.metas,
              construir: (context, metas) => metas.isEmpty
                  ? Recado(
                      icone: Icons.flag_outlined,
                      texto: context.t(
                        'Nenhuma meta ainda. Que tal uma viagem, uma reserva ou um celular novo?',
                        'No goals yet. How about a trip, an emergency fund or a new phone?',
                      ),
                    )
                  : Column(children: [for (final m in metas) _Cartao(meta: m)]),
            ),
          ],
        ),
      ),
      bottomNavigationBar: BarraDeAcao(
        texto: context.t('Nova meta', 'New goal'),
        icone: Icons.add_rounded,
        aoTocar: () => _editar(context),
      ),
    ),
  );
}

Future<void> _editar(BuildContext context, [Meta? meta]) async {
  if (!podeEditar(context)) return;
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _FolhaMeta(meta: meta),
  );
}

/// "Guarde R$ 250,00 por mês até Março 2027", ou o que fizer sentido no momento.
String planoDaMeta(BuildContext context, Meta m) {
  final f = context.formatos;
  final prazo = m.prazo;
  if (m.conquistada) return context.t('Meta conquistada! 🎉', 'Goal reached! 🎉');
  final falta = context.t('Faltam ${f.dinheiro(m.falta)}', '${f.dinheiro(m.falta)} to go');
  if (prazo == null) return falta;
  if (m.venceu(context.agora)) {
    return context.t(
      '$falta. O prazo era ${f.dataCompleta(prazo)}.',
      '$falta. It was due ${f.dataCompleta(prazo)}.',
    );
  }
  final porMes = f.dinheiro(m.porMes(context.agora)!);
  return context.t(
    'Guarde $porMes por mês até ${f.mesAno(prazo).toLowerCase()}',
    'Save $porMes a month until ${f.mesAno(prazo)}',
  );
}

class _Progresso extends StatelessWidget {
  const _Progresso({required this.meta, this.altura = 10});
  final Meta meta;
  final double altura;

  @override
  Widget build(BuildContext context) {
    final c = context.cores;
    return ExcludeSemantics(
      child: ClipRRect(
        borderRadius: BorderRadius.circular(altura / 2),
        child: NumeroSuave(
          valor: meta.parte,
          construir: (context, parte) => LinearProgressIndicator(
            value: parte,
            minHeight: altura,
            color: meta.conquistada ? c.verde : c.destaque,
            backgroundColor: c.campo,
          ),
        ),
      ),
    );
  }
}

class _Cartao extends StatelessWidget {
  const _Cartao({required this.meta});
  final Meta meta;

  @override
  Widget build(BuildContext context) {
    final c = context.cores;
    final f = context.formatos;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: MergeSemantics(
        child: Material(
          color: c.barra,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: BorderSide(color: c.linha),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute<void>(builder: (_) => TelaMeta(id: meta.id!)),
            ),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      IconeCategoria(icone: meta.icone),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              meta.nome,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              context.t(
                                '${f.dinheiro(meta.guardado)} de ${f.dinheiro(meta.alvo)}',
                                '${f.dinheiro(meta.guardado)} of ${f.dinheiro(meta.alvo)}',
                              ),
                              style: TextStyle(fontSize: 14, color: c.textoSuave),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '${(meta.parte * 100).floor()}%',
                        style: TextStyle(fontWeight: FontWeight.w700, color: c.textoDestaque),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  _Progresso(meta: meta),
                  const SizedBox(height: 10),
                  Text(planoDaMeta(context, meta), style: const TextStyle(fontSize: 14)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

typedef _DadosDaMeta = ({Meta? meta, List<ValorDaMeta> valores});

/// Uma meta, com o que já foi guardado e retirado.
class TelaMeta extends StatelessWidget {
  const TelaMeta({super.key, required this.id});
  final String id;

  Future<_DadosDaMeta> _buscar(BuildContext context) async {
    final repositorio = context.repositorio;
    final metas = await repositorio.metas();
    return (
      meta: metas.where((m) => m.id == id).firstOrNull,
      valores: await repositorio.valoresDaMeta(id),
    );
  }

  Future<void> _mover(BuildContext context, Meta meta, {required bool guardar}) async {
    if (!podeEditar(context)) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _FolhaValor(meta: meta, guardar: guardar),
    );
  }

  Future<void> _excluir(BuildContext context, Meta meta) async {
    if (!podeEditar(context)) return;
    final confirmou = await confirmarExclusao(
      context,
      context.t('Excluir "${meta.nome}"?', 'Delete "${meta.nome}"?'),
      context.t(
        'A meta e o histórico dela serão apagados. O saldo da carteira não muda.',
        'The goal and its history will be deleted. The wallet balance does not change.',
      ),
    );
    if (!confirmou || !context.mounted) return;
    final navegador = Navigator.of(context);
    try {
      await context.repositorio.excluirMeta(meta.id!);
      navegador.pop();
    } catch (erro) {
      if (context.mounted) avisar(context, explicarErro(context, erro));
    }
  }

  Future<void> _excluirValor(BuildContext context, _DadosDaMeta dados, ValorDaMeta valor) async {
    if (!podeEditar(context)) return;
    // Sem este depósito, as retiradas passariam do que foi guardado.
    if (dados.meta!.guardado - valor.centavos < 0) {
      avisar(
        context,
        context.t(
          'Apague antes as retiradas que vieram depois.',
          'Delete the later withdrawals first.',
        ),
      );
      return;
    }
    try {
      await context.repositorio.excluirValorDaMeta(valor.id);
    } catch (erro) {
      if (context.mounted) avisar(context, explicarErro(context, erro));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: Cabecalho(titulo: context.t('Meta', 'Goal')),
    body: Coluna(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(margem, 8, margem, 24),
        children: [
          Carregador<_DadosDaMeta>(
            chave: id,
            buscar: () => _buscar(context),
            construir: _conteudo,
          ),
        ],
      ),
    ),
  );

  Widget _conteudo(BuildContext context, _DadosDaMeta dados) {
    final meta = dados.meta;
    if (meta == null) {
      return Recado(
        icone: Icons.flag_outlined,
        texto: context.t('Esta meta não existe mais.', 'This goal no longer exists.'),
      );
    }
    final c = context.cores;
    final f = context.formatos;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(child: IconeCategoria(icone: meta.icone, tamanho: 84)),
        const SizedBox(height: 12),
        Text(
          meta.nome,
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 14),
        Text(
          f.dinheiro(meta.guardado),
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 30,
            fontWeight: FontWeight.w700,
            color: meta.conquistada ? c.verdeTexto : c.textoDestaque,
          ),
        ),
        Text(
          context.t(
            'de ${f.dinheiro(meta.alvo)} (${(meta.parte * 100).floor()}%)',
            'of ${f.dinheiro(meta.alvo)} (${(meta.parte * 100).floor()}%)',
          ),
          textAlign: TextAlign.center,
          style: TextStyle(color: c.textoSuave),
        ),
        const SizedBox(height: 14),
        _Progresso(meta: meta, altura: 14),
        const SizedBox(height: 12),
        Text(
          planoDaMeta(context, meta),
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 18),
        Row(
          children: [
            Expanded(
              child: FilledButton.icon(
                onPressed: () => _mover(context, meta, guardar: true),
                icon: const Icon(Icons.add_rounded),
                label: Text(context.t('Guardar', 'Save')),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(50)),
                onPressed: meta.guardado > 0 ? () => _mover(context, meta, guardar: false) : null,
                icon: const Icon(Icons.remove_rounded),
                label: Text(context.t('Retirar', 'Withdraw')),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          context.t(
            'Serve para planejar: não muda o saldo da carteira.',
            'For planning only: it does not change the wallet balance.',
          ),
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 13, color: c.textoSuave),
        ),
        const SizedBox(height: 14),
        Wrap(
          alignment: WrapAlignment.center,
          children: [
            TextButton.icon(
              onPressed: () => _editar(context, meta),
              icon: const Icon(Icons.edit_outlined),
              label: Text(context.t('Editar meta', 'Edit goal')),
            ),
            TextButton.icon(
              style: TextButton.styleFrom(foregroundColor: c.erro),
              onPressed: () => _excluir(context, meta),
              icon: const Icon(Icons.delete_outline_rounded),
              label: Text(context.t('Excluir meta', 'Delete goal')),
            ),
          ],
        ),
        if (dados.valores.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(
            context.t('Histórico', 'History'),
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
          ),
          for (final v in dados.valores)
            ListTile(
              contentPadding: const EdgeInsets.only(left: 4),
              title: Text(
                f.comSinal(v.centavos),
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  color: v.centavos < 0 ? c.vermelhoTexto : c.verdeTexto,
                ),
              ),
              subtitle: Text(f.dataCompleta(v.data)),
              trailing: IconButton(
                icon: const Icon(Icons.delete_outline_rounded),
                tooltip: context.t('Excluir do histórico', 'Delete from history'),
                onPressed: () => _excluirValor(context, dados, v),
              ),
            ),
        ],
      ],
    );
  }
}

/// Guarda ou retira um valor.
class _FolhaValor extends StatefulWidget {
  const _FolhaValor({required this.meta, required this.guardar});
  final Meta meta;
  final bool guardar;

  @override
  State<_FolhaValor> createState() => _FolhaValorState();
}

class _FolhaValorState extends State<_FolhaValor> {
  int _centavos = 0;
  String? _erro;
  bool _ocupado = false;

  Future<void> _salvar() async {
    final erro = _centavos == 0
        ? context.t('Informe um valor.', 'Enter an amount.')
        : !widget.guardar && _centavos > widget.meta.guardado
        ? context.t(
            'Você guardou ${context.formatos.dinheiro(widget.meta.guardado)}.',
            'You have ${context.formatos.dinheiro(widget.meta.guardado)} saved.',
          )
        : null;
    setState(() => _erro = erro);
    if (erro != null) return;
    setState(() => _ocupado = true);
    try {
      await context.repositorio.guardarNaMeta(
        widget.meta.id!,
        widget.guardar ? _centavos : -_centavos,
        context.agora,
      );
      if (mounted) Navigator.pop(context);
    } catch (erro) {
      if (!mounted) return;
      setState(() {
        _ocupado = false;
        _erro = explicarErro(context, erro);
      });
    }
  }

  @override
  Widget build(BuildContext context) => FolhaFormulario(
    titulo: widget.guardar
        ? context.t('Quanto você guardou?', 'How much did you save?')
        : context.t('Quanto você retirou?', 'How much did you withdraw?'),
    filhos: [
      CampoValor(inicial: 0, aoMudar: (v) => _centavos = v, erro: _erro),
      const SizedBox(height: 20),
      BotaoSalvar(
        texto: context.t('Confirmar', 'Confirm'),
        ocupado: _ocupado,
        aoTocar: _salvar,
      ),
    ],
  );
}

const _iconesDeMeta = [
  'dinheiro',
  'viagem',
  'casa',
  'carro',
  'celular',
  'notebook',
  'educacao',
  'investimento',
  'saude',
  'presente',
  'pet',
  'lazer',
];

class _FolhaMeta extends StatefulWidget {
  const _FolhaMeta({this.meta});
  final Meta? meta;

  @override
  State<_FolhaMeta> createState() => _FolhaMetaState();
}

class _FolhaMetaState extends State<_FolhaMeta> {
  late final _nome = TextEditingController(text: widget.meta?.nome);
  late int _alvo = widget.meta?.alvo ?? 0;
  late String _icone = widget.meta?.icone ?? 'dinheiro';
  late DateTime? _prazo = widget.meta?.prazo;
  bool _tentouSalvar = false;
  bool _ocupado = false;
  String? _erro;

  @override
  void dispose() {
    _nome.dispose();
    super.dispose();
  }

  Future<void> _salvar() async {
    setState(() {
      _tentouSalvar = true;
      _erro = null;
    });
    final nome = _nome.text.trim();
    if (nome.isEmpty || _alvo == 0) return;
    setState(() => _ocupado = true);
    try {
      await context.repositorio.salvarMeta(
        Meta(id: widget.meta?.id, nome: nome, icone: _icone, alvo: _alvo, prazo: _prazo),
      );
      if (mounted) Navigator.pop(context);
    } catch (erro) {
      if (!mounted) return;
      setState(() {
        _ocupado = false;
        _erro = explicarErro(context, erro);
      });
    }
  }

  Future<void> _escolherPrazo() async {
    final agora = context.agora;
    final hoje = DateTime(agora.year, agora.month, agora.day);
    final atual = _prazo ?? DateTime(hoje.year + 1, hoje.month, hoje.day);
    final data = await showDatePicker(
      context: context,
      initialDate: atual.isBefore(hoje) ? hoje : atual,
      firstDate: hoje,
      lastDate: DateTime(2099, 12, 31),
    );
    if (data != null && mounted) setState(() => _prazo = data);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.cores;
    final prazo = _prazo;
    return FolhaFormulario(
      titulo: widget.meta == null
          ? context.t('Nova meta', 'New goal')
          : context.t('Editar meta', 'Edit goal'),
      filhos: [
        TextField(
          controller: _nome,
          maxLength: 40,
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(
            labelText: context.t('O que você quer conquistar?', 'What do you want to achieve?'),
            hintText: context.t('Ex.: Viagem para a praia', 'E.g. Trip to the beach'),
            counterText: '',
            errorText: _tentouSalvar && _nome.text.trim().isEmpty
                ? context.t('Dê um nome.', 'Enter a name.')
                : null,
          ),
        ),
        const SizedBox(height: 14),
        LinhaCampo(
          marca: const Icon(Icons.payments_outlined),
          rotulo: context.t('Quanto precisa juntar', 'How much you need'),
          obrigatorio: true,
          campo: CampoValor(
            inicial: _alvo,
            aoMudar: (v) => _alvo = v,
            erro: _tentouSalvar && _alvo == 0
                ? context.t('Informe um valor.', 'Enter an amount.')
                : null,
          ),
        ),
        LinhaCampo(
          marca: const Icon(Icons.calendar_today_outlined),
          rotulo: context.t('Até quando', 'By when'),
          campo: CampoEscolha(
            texto: prazo == null
                ? context.t('Sem prazo', 'No deadline')
                : context.formatos.dataCompleta(prazo),
            vazio: prazo == null,
            aoTocar: _escolherPrazo,
          ),
        ),
        if (prazo != null)
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: () => setState(() => _prazo = null),
              child: Text(context.t('Tirar o prazo', 'Remove deadline')),
            ),
          ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final icone in _iconesDeMeta)
              Semantics(
                button: true,
                selected: icone == _icone,
                label: icone,
                child: GestureDetector(
                  onTap: () => setState(() => _icone = icone),
                  child: Container(
                    padding: const EdgeInsets.all(3),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        width: 2,
                        color: icone == _icone ? c.destaque : Colors.transparent,
                      ),
                    ),
                    child: IconeCategoria(icone: icone, tamanho: 42),
                  ),
                ),
              ),
          ],
        ),
        if (_erro case final erro?)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text(erro, style: TextStyle(color: c.erro)),
          ),
        const SizedBox(height: 20),
        BotaoSalvar(texto: context.t('Salvar', 'Save'), ocupado: _ocupado, aoTocar: _salvar),
      ],
    );
  }
}
