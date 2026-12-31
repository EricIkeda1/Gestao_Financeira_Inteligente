import 'package:material_ui/material_ui.dart';

/// Coroa do plano PRO (os ícones do Material não têm uma).
class Coroa extends StatelessWidget {
  const Coroa({super.key, required this.cor, this.tamanho = 28});
  final Color cor;
  final double tamanho;

  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size.square(tamanho), painter: _PintorDaCoroa(cor));
}

class _PintorDaCoroa extends CustomPainter {
  const _PintorDaCoroa(this.cor);
  final Color cor;

  @override
  void paint(Canvas canvas, Size size) {
    final n = size.width;
    final pincel = Paint()..color = cor;
    canvas
      ..drawPath(
        Path()
          ..moveTo(n * .09, n * .34)
          ..lineTo(n * .31, n * .50)
          ..lineTo(n * .50, n * .20)
          ..lineTo(n * .69, n * .50)
          ..lineTo(n * .91, n * .34)
          ..lineTo(n * .82, n * .72)
          ..lineTo(n * .18, n * .72)
          ..close(),
        pincel,
      )
      ..drawRRect(
        RRect.fromLTRBR(n * .18, n * .77, n * .82, n * .87, Radius.circular(n * .04)),
        pincel,
      );
    for (final (x, y) in const [(.08, .30), (.50, .16), (.92, .30)]) {
      canvas.drawCircle(Offset(n * x, n * y), n * .07, pincel);
    }
  }

  @override
  bool shouldRepaint(_PintorDaCoroa antigo) => antigo.cor != cor;
}
