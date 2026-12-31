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

/// Quanto arrastar, em partes da largura, e quão rápido, em pontos por segundo,
/// para a tela trocar ao soltar o dedo.
const _arrasteMinimo = .3;
const _arremesso = 350.0;

/// Mostra uma aba por vez e mantém o estado das outras, como o IndexedStack.
/// Tocar na barra desliza de leve; arrastar para o lado leva a tela com o dedo.
class AbasAnimadas extends StatefulWidget {
  const AbasAnimadas({
    super.key,
    required this.indice,
    required this.abas,
    required this.aoMudar,
    required this.aoAproximar,
    required this.aoPassarDoFim,
  });

  final int indice;
  final List<Widget> abas;

  /// A pessoa arrastou até esta aba.
  final ValueChanged<int> aoMudar;

  /// Esta aba começou a aparecer ao lado: é hora de montar o conteúdo dela.
  final ValueChanged<int> aoAproximar;

  /// Arrastou para além da última aba.
  final VoidCallback aoPassarDoFim;

  @override
  State<AbasAnimadas> createState() => _AbasAnimadasState();
}

class _AbasAnimadasState extends State<AbasAnimadas> with TickerProviderStateMixin {
  late final _controle = AnimationController(vsync: this, duration: duracaoTransicao, value: 1)
    ..addStatusListener((estado) {
      // Ao terminar, esconde a aba que saiu.
      if (estado.isCompleted && mounted) setState(() {});
    });
  late int _anterior = widget.indice;

  /// Deslocamento em larguras de tela: positivo mostra a aba da direita.
  late final _dedo = AnimationController(vsync: this, lowerBound: -1, upperBound: 1, value: 0)
    ..addListener(_aoMover);

  /// A aba que aparece ao lado durante o arraste.
  int? _vizinha;

  /// Onde a tela estava ao soltar, já contado a partir da aba nova.
  double? _soltaEm;

  /// Quanto o dedo andou além da primeira ou da última aba.
  double _alem = 0;

  int? _vizinhaEm(double posicao) => posicao == 0
      ? null
      : (posicao > 0 ? widget.indice + 1 : widget.indice - 1);

  void _aoMover() {
    final vizinha = _vizinhaEm(_dedo.value);
    if (vizinha == _vizinha) return;
    setState(() => _vizinha = vizinha);
    if (vizinha != null && vizinha >= 0 && vizinha < widget.abas.length) {
      widget.aoAproximar(vizinha);
    }
  }

  @override
  void didUpdateWidget(AbasAnimadas antigo) {
    super.didUpdateWidget(antigo);
    if (antigo.indice == widget.indice) return;
    final soltaEm = _soltaEm;
    _soltaEm = null;
    if (soltaEm != null) {
      // Veio do dedo: continua de onde a tela já está.
      _anterior = widget.indice;
      _controle.value = 1;
      _posicionar(soltaEm);
      _assentar();
      return;
    }
    _posicionar(0);
    _anterior = antigo.indice;
    if (MediaQuery.disableAnimationsOf(context)) {
      _controle.value = 1;
    } else {
      _controle.forward(from: 0);
    }
  }

  /// Muda a posição durante a construção da tela, sem pedir outra.
  void _posicionar(double posicao) {
    _vizinha = _vizinhaEm(posicao);
    _dedo.value = posicao;
  }

  void _assentar() {
    // Um toque comum também passa por aqui, com a tela já no lugar.
    if (_dedo.value == 0) return;
    if (MediaQuery.disableAnimationsOf(context)) {
      _posicionar(0);
    } else {
      _dedo.animateTo(0, duration: duracaoTransicao, curve: Curves.easeOutCubic);
    }
  }

  void _comecar(DragStartDetails _) {
    _controle.value = 1;
    _dedo.stop();
    _alem = 0;
  }

  void _arrastar(DragUpdateDetails d) {
    final passo = -(d.primaryDelta ?? 0) / context.size!.width;
    // Na ponta não há vizinha: a tela resiste e só cede um pouco.
    final fim = widget.indice == widget.abas.length - 1;
    final posicao = _dedo.value + passo;
    if (_alem != 0 || fim && posicao > 0 || widget.indice == 0 && posicao < 0) {
      final alem = _alem + passo;
      // Voltou para dentro: o arraste normal recomeça do zero.
      _alem = _alem != 0 && alem.sign != _alem.sign ? 0 : alem;
      _dedo.value = _alem * .25;
    } else {
      _dedo.value = posicao;
    }
  }

  void _soltar(DragEndDetails d) {
    final posicao = _alem != 0 ? _alem : _dedo.value;
    final velocidade = -(d.primaryVelocity ?? 0);
    final sentido = posicao.sign;
    // Um arremesso de volta desiste da troca.
    final troca =
        sentido != 0 &&
        velocidade * sentido > -_arremesso &&
        (posicao.abs() > _arrasteMinimo || velocidade * sentido > _arremesso);
    if (troca && _alem == 0) {
      _soltaEm = posicao - sentido;
      widget.aoMudar(widget.indice + sentido.toInt());
      return;
    }
    _assentar();
    if (troca && _alem > 0) widget.aoPassarDoFim();
    _alem = 0;
  }

  @override
  void dispose() {
    _controle.dispose();
    _dedo.dispose();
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

    const parada = (
      opacidade: AlwaysStoppedAnimation(1.0),
      posicao: AlwaysStoppedAnimation(Offset.zero),
    );

    return GestureDetector(
      onHorizontalDragStart: _comecar,
      onHorizontalDragUpdate: _arrastar,
      onHorizontalDragEnd: _soltar,
      onHorizontalDragCancel: _assentar,
      child: ClipRect(
        child: Stack(
          fit: StackFit.expand,
          children: [
            for (final (i, aba) in widget.abas.indexed)
              _aba(
                i,
                aba,
                ativa: i == widget.indice,
                visivel:
                    i == widget.indice ||
                    i == _vizinha ||
                    (i == _anterior && !_controle.isCompleted),
                efeito: i == widget.indice
                    ? entrando
                    : i == _vizinha
                    ? parada
                    : saindo,
              ),
          ],
        ),
      ),
    );
  }

  Widget _aba(
    int indice,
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
              child: SlideTransition(
                position: efeito.posicao,
                child: AnimatedBuilder(
                  animation: _dedo,
                  builder: (context, conteudo) => FractionalTranslation(
                    translation: Offset(
                      // Só a aba atual e a vizinha acompanham o dedo.
                      ativa || indice == _vizinha ? indice - widget.indice - _dedo.value : 0,
                      0,
                    ),
                    child: conteudo,
                  ),
                  child: aba,
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// Arrastar a tela inteira para a direita volta para a anterior.
class VoltarArrastando extends StatefulWidget {
  const VoltarArrastando({super.key, required this.child});
  final Widget child;

  @override
  State<VoltarArrastando> createState() => _VoltarArrastandoState();
}

class _VoltarArrastandoState extends State<VoltarArrastando>
    with SingleTickerProviderStateMixin {
  /// Deslocamento em larguras de tela.
  late final _dedo = AnimationController(vsync: this);

  void _assentar() {
    if (_dedo.value == 0) return;
    _dedo.animateTo(0, duration: duracaoPara(context), curve: Curves.easeOutCubic);
  }

  @override
  void dispose() {
    _dedo.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => GestureDetector(
    onHorizontalDragStart: (_) => _dedo.stop(),
    onHorizontalDragUpdate: (d) =>
        _dedo.value += (d.primaryDelta ?? 0) / context.size!.width,
    onHorizontalDragCancel: _assentar,
    onHorizontalDragEnd: (d) {
      final velocidade = d.primaryVelocity ?? 0;
      if (velocidade > _arremesso || _dedo.value > _arrasteMinimo && velocidade > -_arremesso) {
        Navigator.maybePop(context);
      } else {
        _assentar();
      }
    },
    // O Android não desenha a tela de baixo: sem a cor, apareceria preto ao lado.
    child: ColoredBox(
      color: Theme.of(context).scaffoldBackgroundColor,
      child: AnimatedBuilder(
        animation: _dedo,
        builder: (context, conteudo) =>
            FractionalTranslation(translation: Offset(_dedo.value, 0), child: conteudo),
        child: widget.child,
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
