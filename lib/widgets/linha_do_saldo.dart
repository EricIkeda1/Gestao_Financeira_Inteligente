import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../dados/modelos.dart';
import '../escopo.dart';
import '../tema.dart';

/// Curva do saldo de cada mês. O último ponto é o mês que está na tela.
class LinhaDoSaldo extends StatelessWidget {
  const LinhaDoSaldo({super.key, required this.meses, this.altura = 44});

  final List<ResumoMes> meses;
  final double altura;

  @override
  Widget build(BuildContext context) {
    final f = context.formatos;
    final semAnimacao = MediaQuery.disableAnimationsOf(context);
    return Semantics(
      label: [
        context.t('Saldo de cada mês', 'Balance by month'),
        for (final m in meses) '${f.mesAno(m.mes)}: ${f.dinheiro(m.saldo)}',
      ].join(', '),
      child: TweenAnimationBuilder<double>(
        // A curva se desenha de novo ao trocar de mês.
        key: ValueKey(meses.last.mes),
        tween: Tween(begin: 0, end: 1),
        duration: semAnimacao ? Duration.zero : const Duration(milliseconds: 700),
        curve: Curves.easeOutCubic,
        builder: (context, parte, _) => CustomPaint(
          size: Size(double.infinity, altura),
          painter: _PintorDaLinha(
            valores: [for (final m in meses) m.saldo],
            cor: context.cores.vivo,
            parte: parte,
          ),
        ),
      ),
    );
  }
}

class _PintorDaLinha extends CustomPainter {
  const _PintorDaLinha({required this.valores, required this.cor, required this.parte});

  final List<int> valores;
  final Color cor;
  final double parte;

  @override
  void paint(Canvas canvas, Size size) {
    if (valores.length < 2 || size.isEmpty) return;
    const espessura = 2.5;
    final menor = valores.reduce(math.min);
    final faixa = valores.reduce(math.max) - menor;
    final altura = size.height - 2 * espessura;
    Offset ponto(int i) => Offset(
      size.width * i / (valores.length - 1),
      // Sem variação, a linha fica reta embaixo.
      espessura + altura * (1 - (faixa == 0 ? 0 : (valores[i] - menor) / faixa)),
    );

    // Cada trecho sai e chega na horizontal, então a curva não passa dos pontos.
    final caminho = Path()..moveTo(0, ponto(0).dy);
    for (var i = 1; i < valores.length; i++) {
      final (a, b) = (ponto(i - 1), ponto(i));
      final meio = (a.dx + b.dx) / 2;
      caminho.cubicTo(meio, a.dy, meio, b.dy, b.dx, b.dy);
    }

    final pincel = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = espessura
      ..strokeCap = StrokeCap.round
      ..shader = LinearGradient(
        colors: [cor.withValues(alpha: .35), cor],
      ).createShader(Offset.zero & size);
    for (final trecho in caminho.computeMetrics()) {
      canvas.drawPath(trecho.extractPath(0, trecho.length * parte), pincel);
    }
  }

  @override
  bool shouldRepaint(_PintorDaLinha antigo) =>
      antigo.parte != parte || antigo.cor != cor || antigo.valores != valores;
}
