import 'package:material_ui/material_ui.dart';

const duracaoTransicao = Duration(milliseconds: 320);

/// Quem desativa animações no aparelho troca de tela na hora.
Duration duracaoPara(BuildContext context) =>
    MediaQuery.disableAnimationsOf(context) ? Duration.zero : duracaoTransicao;

/// Telas que abrem por cima: surgem aos poucos, deslizando de leve da direita.
class TransicaoSuave extends PageTransitionsBuilder {
  const TransicaoSuave();

  @override
  Duration get transitionDuration => duracaoTransicao;

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (MediaQuery.disableAnimationsOf(context)) return child;
    return SlideTransition(
      // A tela que fica embaixo recua um pouco.
      position: secondaryAnimation.drive(
        Tween(
          begin: Offset.zero,
          end: const Offset(-.04, 0),
        ).chain(CurveTween(curve: Curves.easeInOutCubic)),
      ),
      child: FadeTransition(
        opacity: animation.drive(CurveTween(curve: const Interval(0, .75, curve: Curves.easeOut))),
        child: SlideTransition(
          position: animation.drive(
            Tween(
              begin: const Offset(.08, 0),
              end: Offset.zero,
            ).chain(CurveTween(curve: Curves.easeOutCubic)),
          ),
          child: child,
        ),
      ),
    );
  }
}

/// Mostra uma aba por vez e mantém o estado das outras, como o IndexedStack,
/// mas desliza no sentido da aba escolhida.
class AbasAnimadas extends StatefulWidget {
  const AbasAnimadas({super.key, required this.indice, required this.abas});

  final int indice;
  final List<Widget> abas;

  @override
  State<AbasAnimadas> createState() => _AbasAnimadasState();
}

class _AbasAnimadasState extends State<AbasAnimadas> with SingleTickerProviderStateMixin {
  late final _controle = AnimationController(vsync: this, duration: duracaoTransicao, value: 1)
    ..addStatusListener((estado) {
      // Ao terminar, esconde a aba que saiu.
      if (estado.isCompleted && mounted) setState(() {});
    });
  late int _anterior = widget.indice;

  @override
  void didUpdateWidget(AbasAnimadas antigo) {
    super.didUpdateWidget(antigo);
    if (antigo.indice == widget.indice) return;
    _anterior = antigo.indice;
    if (MediaQuery.disableAnimationsOf(context)) {
      _controle.value = 1;
    } else {
      _controle.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _controle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final sentido = widget.indice >= _anterior ? 1.0 : -1.0;
    final entrando = (
      opacidade: _controle.drive(CurveTween(curve: const Interval(.15, 1, curve: Curves.easeOut))),
      posicao: _controle.drive(
        Tween(
          begin: Offset(.06 * sentido, 0),
          end: Offset.zero,
        ).chain(CurveTween(curve: Curves.easeOutCubic)),
      ),
    );
    final saindo = (
      opacidade: _controle.drive(
        Tween(
          begin: 1.0,
          end: 0.0,
        ).chain(CurveTween(curve: const Interval(0, .45, curve: Curves.easeOut))),
      ),
      posicao: _controle.drive(
        Tween(
          begin: Offset.zero,
          end: Offset(-.06 * sentido, 0),
        ).chain(CurveTween(curve: Curves.easeOutCubic)),
      ),
    );

    return Stack(
      fit: StackFit.expand,
      children: [
        for (final (i, aba) in widget.abas.indexed)
          _aba(aba, ativa: i == widget.indice, efeito: i == widget.indice ? entrando : saindo,
            visivel: i == widget.indice || (i == _anterior && !_controle.isCompleted)),
      ],
    );
  }

  Widget _aba(
    Widget aba, {
    required bool ativa,
    required bool visivel,
    required ({Animation<double> opacidade, Animation<Offset> posicao}) efeito,
  }) => Offstage(
    offstage: !visivel,
    child: TickerMode(
      enabled: visivel,
      child: IgnorePointer(
        ignoring: !ativa,
        child: ExcludeFocus(
          excluding: !ativa,
          child: ExcludeSemantics(
            excluding: !ativa,
            child: FadeTransition(
              opacity: efeito.opacidade,
              child: SlideTransition(position: efeito.posicao, child: aba),
            ),
          ),
        ),
      ),
    ),
  );
}

/// Faz o conteúdo surgir subindo de leve quando a tela abre. Com [ordem]
/// crescente, os itens entram um depois do outro.
class EntradaSuave extends StatefulWidget {
  const EntradaSuave({super.key, this.ordem = 0, required this.child});
  final int ordem;
  final Widget child;

  @override
  State<EntradaSuave> createState() => _EntradaSuaveState();
}

class _EntradaSuaveState extends State<EntradaSuave> with SingleTickerProviderStateMixin {
  static const _passo = 90;
  static const _subida = 420;

  late final int _espera = 120 + widget.ordem * _passo;
  late final _controle = AnimationController(
    vsync: this,
    duration: Duration(milliseconds: _espera + _subida),
  );
  late final Animation<double> _curva = _controle.drive(
    CurveTween(curve: Interval(_espera / (_espera + _subida), 1, curve: Curves.easeOutCubic)),
  );
  bool _comecou = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_comecou) return;
    _comecou = true;
    if (MediaQuery.disableAnimationsOf(context)) {
      _controle.value = 1;
    } else {
      _controle.forward();
    }
  }

  @override
  void dispose() {
    _controle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
    opacity: _curva,
    child: SlideTransition(
      position: _curva.drive(Tween(begin: const Offset(0, .12), end: Offset.zero)),
      child: widget.child,
    ),
  );
}

const _duracaoDosGraficos = Duration(milliseconds: 600);

/// Leva um número do gráfico do valor antigo ao novo. Na primeira vez, sai de
/// [inicio].
class NumeroSuave extends StatelessWidget {
  const NumeroSuave({super.key, required this.valor, required this.construir, this.inicio = 0});

  final double valor;
  final double inicio;
  final Widget Function(BuildContext context, double valor) construir;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: inicio, end: valor),
    duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : _duracaoDosGraficos,
    curve: Curves.easeOutCubic,
    builder: (context, valor, _) => construir(context, valor),
  );
}

/// Troca o conteúdo com um leve deslize. Cada conteúdo precisa de uma chave.
class TrocaSuave extends StatelessWidget {
  const TrocaSuave({
    super.key,
    required this.child,
    this.desvio = const Offset(.04, 0),
    this.alinhamento = Alignment.topCenter,
  });

  final Widget child;
  final Offset desvio;
  final Alignment alinhamento;

  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
    duration: duracaoPara(context),
    switchInCurve: Curves.easeOutCubic,
    switchOutCurve: Curves.easeInCubic,
    layoutBuilder: (atual, anteriores) =>
        Stack(alignment: alinhamento, children: [...anteriores, ?atual]),
    transitionBuilder: (filho, animacao) => FadeTransition(
      opacity: animacao,
      child: SlideTransition(
        position: animacao.drive(Tween(begin: desvio, end: Offset.zero)),
        child: filho,
      ),
    ),
    child: child,
  );
}
