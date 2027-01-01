import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../dados/pro.dart';
import '../escopo.dart';
import '../tema.dart';
import '../widgets/comuns.dart';
import 'minha_assinatura.dart';
import 'planos.dart';

/// Comemora uma assinatura nova, uma única vez.
class TelaPlanoAtivado extends StatefulWidget {
  const TelaPlanoAtivado({super.key, required this.assinatura, this.devolvido = false});
  final Assinatura assinatura;

  /// Voltou de uma conta apagada, em vez de ser uma assinatura nova.
  final bool devolvido;

  @override
  State<TelaPlanoAtivado> createState() => _TelaPlanoAtivadoState();
}

class _TelaPlanoAtivadoState extends State<TelaPlanoAtivado>
    with SingleTickerProviderStateMixin {
  late final _controle = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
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
  Widget build(BuildContext context) {
    final c = context.cores;
    final nome = nomeDoPlano(context, widget.assinatura.planoId);
    final plano = context.repositorio.plano(widget.assinatura.planoId);
    final beneficios = [
      if (widget.assinatura.familia)
        context.t(
          'Carteira compartilhada (até ${plano?.maxPessoas ?? 5} pessoas)',
          'Shared wallet (up to ${plano?.maxPessoas ?? 5} people)',
        ),
      context.t(
        'Até ${plano?.maxCarteiras ?? 10} carteiras separadas',
        'Up to ${plano?.maxCarteiras ?? 10} separate wallets',
      ),
      context.t('Exportar em Excel e SQLite', 'Export to Excel and SQLite'),
      context.t('Relatórios avançados por categoria', 'Advanced reports by category'),
      context.t('Operações automáticas', 'Automatic entries'),
      context.t('Metas e objetivos', 'Goals'),
    ];

    return Scaffold(
      appBar: const Cabecalho(titulo: ''),
      body: Coluna(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(margem, 0, margem, 24),
          children: [
            ExcludeSemantics(
              child: SizedBox(
                height: 170,
                child: CustomPaint(
                  painter: _PintorDeConfete(_controle),
                  child: Center(
                    child: ScaleTransition(
                      scale: _controle.drive(
                        CurveTween(curve: const Interval(0, .6, curve: Curves.easeOutBack)),
                      ),
                      child: const CircleAvatar(
                        radius: 48,
                        backgroundColor: Color(0xFF2E9E43),
                        child: Icon(Icons.check_rounded, size: 64, color: Colors.white),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Text(
              widget.devolvido
                  ? context.t('Seu plano voltou! 🎉', 'Your plan is back! 🎉')
                  : context.t('Plano ativado com sucesso! 🎉', 'Plan activated! 🎉'),
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            Text(
              widget.devolvido
                  ? context.t(
                      'Você continua no $nome. ${validadeDaAssinatura(context, widget.assinatura)}.\n\n'
                          'Os dados da conta antiga foram apagados com ela e não voltam.',
                      'You are still on $nome. ${validadeDaAssinatura(context, widget.assinatura)}.\n\n'
                          'The data from your old account was deleted with it and cannot be recovered.',
                    )
                  : context.t('Você agora é $nome.', 'You are now $nome.'),
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 16),
            ),
            const SizedBox(height: 22),
            for (final beneficio in beneficios) ...[
              const Divider(),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 6),
                child: Row(
                  children: [
                    Icon(Icons.check_rounded, size: 22, color: c.verdeTexto),
                    const SizedBox(width: 14),
                    Expanded(child: Text(beneficio, style: const TextStyle(fontSize: 15))),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Align(
          heightFactor: 1,
          child: Container(
            constraints: const BoxConstraints(maxWidth: 560),
            padding: const EdgeInsets.fromLTRB(margem, 8, margem, 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                FilledButton(
                  style: FilledButton.styleFrom(shape: const StadiumBorder()),
                  onPressed: () => Navigator.pop(context),
                  child: Text(context.t('Começar a usar', 'Start using')),
                ),
                const SizedBox(height: 10),
                FilledButton(
                  style: FilledButton.styleFrom(
                    shape: const StadiumBorder(),
                    backgroundColor: c.destaqueSuave,
                    foregroundColor: c.texto,
                  ),
                  onPressed: () => Navigator.pushReplacement(
                    context,
                    MaterialPageRoute<void>(builder: (_) => const TelaMinhaAssinatura()),
                  ),
                  child: Text(context.t('Gerenciar assinatura', 'Manage subscription')),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PintorDeConfete extends CustomPainter {
  _PintorDeConfete(this.progresso) : super(repaint: progresso);
  final Animation<double> progresso;

  static const _cores = [
    Color(0xFFF5A800),
    Color(0xFF2E9E43),
    Color(0xFFE0457B),
    Color(0xFF7C22E6),
    Color(0xFF1F9ED1),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final centro = size.center(Offset.zero);
    final t = Curves.easeOutCubic.transform(progresso.value);
    for (var i = 0; i < 18; i++) {
      final angulo = 2 * math.pi * i / 18 + (i.isEven ? .12 : -.08);
      final distancia = 62 + (i % 3) * 16.0;
      canvas
        ..save()
        ..translate(
          centro.dx + math.cos(angulo) * distancia * 1.35 * t,
          centro.dy + math.sin(angulo) * distancia * .85 * t,
        )
        ..rotate(angulo * 2 + t * 2)
        ..drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(center: Offset.zero, width: 9, height: i % 4 == 0 ? 9 : 6),
            Radius.circular(i % 4 == 0 ? 5 : 1.5),
          ),
          Paint()..color = _cores[i % _cores.length].withValues(alpha: t.clamp(0, 1)),
        )
        ..restore();
    }
  }

  @override
  bool shouldRepaint(_PintorDeConfete antigo) => antigo.progresso != progresso;
}
