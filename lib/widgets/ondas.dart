import 'package:material_ui/material_ui.dart';

import '../tema.dart';

/// Ondas suaves na cor do app, no alto e no pé das telas de login.
class FundoDeOndas extends StatelessWidget {
  const FundoDeOndas({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: _PintorDeOndas(context.cores),
    child: child,
  );
}

class _PintorDeOndas extends CustomPainter {
  const _PintorDeOndas(this.cores);
  final Cores cores;

  @override
  void paint(Canvas canvas, Size size) {
    final Size(width: l, height: a) = size;

    /// Preenche abaixo da curva, sumindo aos poucos até [fim].
    void onda(Path curva, double topo, double fim, double forca) {
      final cor = cores.destaque;
      canvas.drawPath(
        curva,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [cor.withValues(alpha: forca), cor.withValues(alpha: 0)],
          ).createShader(Rect.fromLTRB(0, topo, l, fim)),
      );
    }

    onda(
      Path()
        ..moveTo(0, 205)
        ..cubicTo(l * .22, 235, l * .32, 72, l * .64, 72)
        ..cubicTo(l * .82, 72, l * .9, 112, l, 150)
        ..lineTo(l, 330)
        ..lineTo(0, 330)
        ..close(),
      72,
      320,
      .17,
    );
    onda(
      Path()
        ..moveTo(l, 70)
        ..cubicTo(l * .84, 90, l * .8, 170, l * .6, 205)
        ..lineTo(l, 330)
        ..close(),
      70,
      300,
      .16,
    );
    onda(
      Path()
        ..moveTo(l * .06, a)
        ..cubicTo(l * .3, a - 52, l * .55, a - 48, l * .86, a)
        ..close(),
      a - 48,
      a + 50,
      .2,
    );
    onda(
      Path()
        ..moveTo(l * .42, a)
        ..cubicTo(l * .68, a - 14, l * .76, a - 78, l, a - 84)
        ..lineTo(l, a)
        ..close(),
      a - 84,
      a + 60,
      .32,
    );
  }

  @override
  bool shouldRepaint(_PintorDeOndas antigo) => antigo.cores.destaque != cores.destaque;
}
