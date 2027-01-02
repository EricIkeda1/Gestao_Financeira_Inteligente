import 'package:material_ui/material_ui.dart';

import '../dados/modelos.dart';
import '../dados/pro.dart';
import '../dados/repositorio.dart';
import '../escopo.dart';
import '../importacao/arquivo.dart';
import '../tema.dart';
import '../widgets/comuns.dart';
import '../widgets/faixa_de_envio.dart';
import '../widgets/transicoes.dart';
import 'atualizacao.dart';
import 'conferir_planilha.dart';
import 'formulario.dart';
import 'inicio.dart';
import 'movimentos.dart';
import 'opcoes.dart';
import 'plano_ativado.dart';
import 'relatorios.dart';

/// Abas principais e a barra inferior com o botão "+".
class Casca extends StatefulWidget {
  const Casca({super.key});

  @override
  State<Casca> createState() => _CascaState();
}

class _CascaState extends State<Casca> with WidgetsBindingObserver {
  int _aba = 0;
  final _visitadas = {0};
  late DateTime _mes = inicioDoMes(context.agora);

  void _irPara(int aba) => setState(() {
    _aba = aba;
    _visitadas.add(aba);
  });

  void _mudarMes(DateTime mes) => setState(() => _mes = mes);

  void _abrirMais() {
    Navigator.push(
      context,
      MaterialPageRoute<void>(builder: (_) => const VoltarArrastando(child: TelaOpcoes())),
    );
    _sincronizar();
    _procurarAtualizacao();
  }

  Repositorio? _repositorio;
  DateTime? _saiuEm;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_repositorio != null) return;
    final repositorio = context.repositorio..addListener(_aoMudar);
    _repositorio = repositorio;
    // Se falhar, a própria tela Início mostra o erro.
    repositorio.preparar().then((_) => _aoMudar(), onError: (_) {});
    _verCompartilhado();
    _procurarAtualizacao();
    _verNotificacao();
    _conferirPix();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _repositorio?.removeListener(_aoMudar);
    super.dispose();
  }

  /// Abre a planilha que outro app mandou pelo "Compartilhar".
  Future<void> _verCompartilhado() async {
    final arquivo = await pegarCompartilhado();
    if (arquivo == null || !mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute<void>(builder: (_) => TelaConferirPlanilha(arquivo: arquivo)),
    );
  }

  /// Quem tocou na notificação de versão nova já quer instalar.
  Future<void> _verNotificacao() async {
    final atualizacao = context.atualizacao;
    if (!await atualizacao.pedidaPelaNotificacao()) return;
    try {
      await atualizacao.verificar(agora: true);
    } catch (_) {
      // Sem internet: a tela de atualização explica ao tentar de novo.
    }
    if (!mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute<void>(builder: (_) => const TelaAtualizacao(instalarJa: true)),
    );
  }

  /// A novidade aparece no sino. Sem internet, tenta de novo na próxima vez.
  void _procurarAtualizacao() => context.atualizacao.verificar().catchError((_) {});

  /// Quem pagou o Pix e saiu do app antes da confirmação recebe o plano aqui.
  Future<void> _conferirPix() async {
    final preferencias = context.preferencias;
    final repositorio = context.repositorio;
    final id = preferencias.pixPendente;
    if (id == null) return;
    try {
      final situacao = await repositorio.verPix(id);
      if (situacao == SituacaoPix.aguardando || preferencias.pixPendente != id) return;
      preferencias.pixPendente = null;
      if (situacao == SituacaoPix.pago) await repositorio.recarregar();
    } catch (_) {
      // Tenta de novo na próxima vez que o app abrir.
    }
  }

  /// Busca de novo a carteira e o plano, se já faz um tempo. Sem internet, fica o que
  /// já estava.
  void _sincronizar() => _repositorio?.conferir().catchError((_) {});

  /// Ao voltar para o app, busca o que mudou fora dele, como o plano ou o que
  /// outras pessoas lançaram na carteira.
  @override
  void didChangeAppLifecycleState(AppLifecycleState estado) {
    // No navegador, trocar de guia só avisa "hidden", sem chegar a "paused".
    if (estado == AppLifecycleState.hidden) _saiuEm ??= DateTime.now();
    if (estado != AppLifecycleState.resumed) return;
    _verCompartilhado();
    _verNotificacao();
    final saiu = _saiuEm;
    _saiuEm = null;
    _procurarAtualizacao();
    _conferirPix();
    if (saiu == null || DateTime.now().difference(saiu).inSeconds < 5) return;
    _sincronizar();
  }

  void _aoMudar() {
    _comemorarPlano();
    _contarLancadas();
    _contarEnviados();
  }

  /// A internet voltou e o que estava no celular chegou ao banco.
  void _contarEnviados() {
    final quantos = _repositorio?.enviadosAgora ?? 0;
    if (!mounted || quantos == 0) return;
    _repositorio?.enviadosAgora = 0;
    avisar(
      context,
      quantos == 1
          ? context.t('1 lançamento guardado foi enviado.', '1 saved entry was synced.')
          : context.t(
              '$quantos lançamentos guardados foram enviados.',
              '$quantos saved entries were synced.',
            ),
    );
  }

  /// Avisa que as operações automáticas do dia entraram.
  void _contarLancadas() {
    final quantas = _repositorio?.lancadasAgora ?? 0;
    if (!mounted || quantas == 0) return;
    _repositorio?.lancadasAgora = 0;
    avisar(
      context,
      quantas == 1
          ? context.t('1 operação automática foi lançada.', '1 automatic entry was added.')
          : context.t(
              '$quantas operações automáticas foram lançadas.',
              '$quantas automatic entries were added.',
            ),
    );
  }

  /// Mostra a tela de "plano ativado" uma vez para cada assinatura nova ou que voltou.
  void _comemorarPlano() {
    if (!mounted) return;
    final assinatura = _repositorio?.assinatura;
    final devolvido = _repositorio?.planoDevolvido ?? false;
    final preferencias = context.preferencias;
    if (assinatura == null ||
        (assinatura.cancelada && !devolvido) ||
        preferencias.planoComemorado == assinatura.chave) {
      return;
    }
    preferencias.planoComemorado = assinatura.chave;
    _repositorio?.planoDevolvido = false;
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => TelaPlanoAtivado(assinatura: assinatura, devolvido: devolvido),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    void voltar() => _irPara(0);
    return PopScope(
      canPop: _aba == 0,
      onPopInvokedWithResult: (saiu, _) {
        if (!saiu) voltar();
      },
      child: Scaffold(
        body: AbasAnimadas(
          indice: _aba,
          aoMudar: _irPara,
          aoAproximar: (aba) {
            if (_visitadas.add(aba)) setState(() {});
          },
          aoPassarDoFim: _abrirMais,
          abas: [
            TelaInicio(mes: _mes, aoMudarMes: _mudarMes, aoAbrirAba: _irPara),
            if (_visitadas.contains(1)) TelaMovimentos(aoVoltar: voltar) else const SizedBox(),
            if (_visitadas.contains(2))
              TelaRelatorios(mes: _mes, aoMudarMes: _mudarMes, aoVoltar: voltar)
            else
              const SizedBox(),
          ],
        ),
        bottomNavigationBar: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const FaixaDeEnvio(),
            _BarraInferior(
              aba: _aba,
              aoEscolher: _irPara,
              aoAdicionar: () => _escolherLancamento(context),
              aoAbrirMais: _abrirMais,
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _escolherLancamento(BuildContext context) async {
    if (!podeEditar(context)) return;
    final c = context.cores;
    final tipo = await showModalBottomSheet<Tipo>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TituloDaFolha(context.t('O que você quer lançar?', 'What do you want to add?')),
              for (final tipo in Tipo.values)
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 4),
                  leading: CircleAvatar(
                    backgroundColor: tipo == Tipo.receita ? c.verde : c.rosa,
                    foregroundColor: Cores.sobreVivo,
                    child: Icon(tipo == Tipo.receita ? Icons.add : Icons.remove),
                  ),
                  title: Text(
                    tipo == Tipo.receita
                        ? context.t('Receita', 'Income')
                        : context.t('Despesa', 'Expense'),
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  onTap: () => Navigator.pop(context, tipo),
                ),
              const SizedBox(height: 12),
            ],
          ),
        ),
      ),
    );
    if (tipo != null && context.mounted) await abrirFormulario(context, tipo);
  }
}

class _BarraInferior extends StatelessWidget {
  const _BarraInferior({
    required this.aba,
    required this.aoEscolher,
    required this.aoAdicionar,
    required this.aoAbrirMais,
  });

  final int aba;
  final ValueChanged<int> aoEscolher;
  final VoidCallback aoAdicionar;
  final VoidCallback aoAbrirMais;

  @override
  Widget build(BuildContext context) {
    final c = context.cores;
    // O botão + passa um pouco do topo da barra. A sobra faz parte do widget,
    // para o toque funcionar no círculo inteiro.
    const sobra = 10.0;
    return Stack(
      children: [
        Positioned.fill(
          top: sobra,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: c.barra,
              border: Border(top: BorderSide(color: c.linha)),
            ),
          ),
        ),
        SafeArea(
          top: false,
          child: Align(
            // Sem isto, o Align cresceria até ocupar a tela inteira.
            heightFactor: 1,
            child: Container(
              height: 74 + sobra,
              constraints: const BoxConstraints(maxWidth: 560),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  _item(context, 0, Icons.home_outlined, context.t('Início', 'Home')),
                  _item(
                    context,
                    1,
                    Icons.format_list_bulleted_rounded,
                    context.t('Movimentos', 'Entries'),
                  ),
                  Expanded(
                    child: Align(
                      alignment: Alignment.topCenter,
                      child: Tooltip(
                        message: context.t('Adicionar', 'Add'),
                        child: Material(
                          color: c.vivo,
                          shape: const CircleBorder(),
                          clipBehavior: Clip.antiAlias,
                          child: InkWell(
                            onTap: aoAdicionar,
                            child: const SizedBox.square(
                              dimension: 62,
                              child: Icon(Icons.add_rounded, size: 34, color: Colors.white),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  _item(context, 2, Icons.bar_chart_rounded, context.t('Relatórios', 'Reports')),
                  _item(context, null, Icons.more_horiz_rounded, context.t('Mais', 'More')),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _item(BuildContext context, int? indice, IconData icone, String nome) {
    final c = context.cores;
    final ativo = indice == aba;
    final fundo = c.destaqueSuave;
    final cor = ativo ? c.textoDestaque : c.texto;
    return Expanded(
      child: SizedBox(
        height: 74,
        child: Semantics(
          button: true,
          selected: ativo,
          label: nome,
          excludeSemantics: true,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 7),
            child: TweenAnimationBuilder<Color?>(
              tween: ColorTween(end: !ativo ? fundo.withValues(alpha: 0) : fundo),
              duration: duracaoPara(context),
              builder: (context, cor, conteudo) => Material(
                color: cor,
                borderRadius: BorderRadius.circular(14),
                clipBehavior: Clip.antiAlias,
                child: conteudo,
              ),
              child: InkWell(
                onTap: indice == null ? aoAbrirMais : () => aoEscolher(indice),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      ativo && indice == 0 ? Icons.home_rounded : icone,
                      color: cor,
                      size: 26,
                    ),
                    const SizedBox(height: 4),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 2),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          nome,
                          textScaler: TextScaler.noScaling,
                          style: TextStyle(
                            fontSize: 12,
                            color: cor,
                            fontWeight: ativo ? FontWeight.w700 : FontWeight.w500,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
