import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../escopo.dart';
import '../tema.dart';
import '../widgets/comuns.dart';
import '../widgets/coroa.dart';
import '../widgets/itens_opcoes.dart';
import 'carteira_compartilhada.dart';
import 'escolher_plano.dart';

/// Apresenta o PRO. Ele ainda não está à venda, então a tela diz que os
/// recursos são planejados e mostra o plano atual.
class TelaPlanos extends StatelessWidget {
  const TelaPlanos({super.key});

  void _abrir(BuildContext context, Widget tela) =>
      Navigator.push(context, MaterialPageRoute<void>(builder: (_) => tela));

  @override
  Widget build(BuildContext context) {
    final c = context.cores;
    final cor = context.preferencias.destaque.noClaro;
    final topo = Color.lerp(cor, const Color(0xFF120B22), .55)!;

    return Scaffold(
      body: CustomScrollView(
        slivers: [
          SliverAppBar(
            pinned: true,
            toolbarHeight: 60,
            expandedHeight: 210,
            backgroundColor: topo,
            foregroundColor: Colors.white,
            surfaceTintColor: Colors.transparent,
            systemOverlayStyle: SystemUiOverlayStyle.light,
            leading: IconButton(
              icon: const Icon(Icons.arrow_back_rounded),
              tooltip: context.t('Voltar', 'Back'),
              onPressed: () => Navigator.maybePop(context),
            ),
            titleSpacing: 4,
            title: Text(
              context.t('Gestão Financeira PRO', 'Smart Finance PRO'),
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
            ),
            flexibleSpace: FlexibleSpaceBar(
              background: ExcludeSemantics(
                child: CustomPaint(
                  painter: _PintorDeOndas(topo: topo, cor: cor, fundo: c.fundo),
                  child: Align(
                    alignment: Alignment.bottomCenter,
                    child: Container(
                      width: 84,
                      height: 84,
                      margin: const EdgeInsets.only(bottom: 12),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Color.lerp(cor, Colors.white, .86),
                        border: Border.all(color: Colors.white, width: 2),
                      ),
                      child: Coroa(cor: Color.lerp(cor, Colors.black, .25)!, tamanho: 50),
                    ),
                  ),
                ),
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: Coluna(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(margem, 8, margem, 20),
                child: Column(
                  children: [
                    Text(
                      context.t('Mais controle, juntos! 💜', 'More control, together! 💜'),
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      context.t(
                        'Recursos avançados para você, sua família ou equipe, '
                            'em uma única carteira.',
                        'Advanced features for you, your family or team, in a single wallet.',
                      ),
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 15, height: 1.4),
                    ),
                    const SizedBox(height: 14),
                    Selo(context.t('Em breve: recursos planejados', 'Coming soon: planned features')),
                    const SizedBox(height: 18),
                    _Recurso(
                      icone: Icons.groups_rounded,
                      nome: context.t('Carteira compartilhada', 'Shared wallet'),
                      texto: context.t(
                        'Adicione outras contas (ex.: família, cônjuge ou sócio) na mesma carteira.',
                        'Add other people (family, partner or associate) to the same wallet.',
                      ),
                      emDestaque: true,
                      aoTocar: () => _abrir(context, const TelaCarteiraCompartilhada()),
                    ),
                    _Recurso(
                      icone: Icons.cloud_sync_outlined,
                      nome: context.t('Sincronização em tempo real', 'Real-time sync'),
                      texto: context.t(
                        'Seus dados em todos os dispositivos.',
                        'Your data on every device.',
                      ),
                    ),
                    _Recurso(
                      icone: Icons.bar_chart_rounded,
                      nome: context.t('Relatórios avançados', 'Advanced reports'),
                      texto: context.t(
                        'Análises detalhadas, por categoria, conta e usuário.',
                        'Detailed analysis by category, account and user.',
                      ),
                    ),
                    _Recurso(
                      icone: Icons.event_repeat_outlined,
                      nome: context.t(
                        'Operações automáticas ilimitadas',
                        'Unlimited automatic entries',
                      ),
                      texto: context.t(
                        'Receitas e despesas recorrentes sem limite.',
                        'Recurring income and expenses without limits.',
                      ),
                    ),
                    _Recurso(
                      icone: Icons.lock_outline_rounded,
                      nome: context.t('Backup em nuvem', 'Cloud backup'),
                      texto: context.t(
                        'Segurança e recuperação de dados.',
                        'Data safety and recovery.',
                      ),
                    ),
                    _Recurso(
                      icone: Icons.sell_outlined,
                      nome: context.t(
                        'Categorias e metas ilimitadas',
                        'Unlimited categories and goals',
                      ),
                      texto: context.t(
                        'Organize do seu jeito, sem restrições.',
                        'Organize your way, without restrictions.',
                      ),
                      ultimo: true,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: BarraDeAcao(
        texto: context.t('Escolher plano PRO', 'Choose a PRO plan'),
        rodape: Text(
          context.t('Seu plano hoje: Gratuito', 'Your plan today: Free'),
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 13, color: c.textoSuave),
        ),
        aoTocar: () => _abrir(context, const TelaEscolherPlano()),
      ),
    );
  }
}

/// Botão com a coroa, preso no fim da tela, e uma linha embaixo.
class BarraDeAcao extends StatelessWidget {
  const BarraDeAcao({super.key, required this.texto, required this.rodape, required this.aoTocar});

  final String texto;
  final Widget rodape;
  final VoidCallback aoTocar;

  @override
  Widget build(BuildContext context) {
    final c = context.cores;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: c.fundo,
        border: Border(top: BorderSide(color: c.linha)),
      ),
      child: SafeArea(
        top: false,
        child: Align(
          heightFactor: 1,
          child: Container(
            constraints: const BoxConstraints(maxWidth: 560),
            padding: const EdgeInsets.fromLTRB(margem, 12, margem, 10),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // O mesmo botão "viaja" entre as telas do PRO.
                Hero(
                  tag: 'acao-pro',
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(52),
                      shape: const StadiumBorder(),
                    ),
                    onPressed: aoTocar,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        ExcludeSemantics(child: Coroa(cor: c.sobreDestaque, tamanho: 26)),
                        const SizedBox(width: 10),
                        Flexible(child: Text(texto, textAlign: TextAlign.center)),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                rodape,
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Recurso extends StatelessWidget {
  const _Recurso({
    required this.icone,
    required this.nome,
    required this.texto,
    this.emDestaque = false,
    this.ultimo = false,
    this.aoTocar,
  });

  final IconData icone;
  final String nome;
  final String texto;
  final bool emDestaque;
  final bool ultimo;
  final VoidCallback? aoTocar;

  @override
  Widget build(BuildContext context) {
    final c = context.cores;
    return Column(
      children: [
        Material(
          color: emDestaque ? c.destaqueSuave : Colors.transparent,
          borderRadius: BorderRadius.circular(18),
          clipBehavior: Clip.antiAlias,
          child: MergeSemantics(
            child: InkWell(
              onTap: aoTocar,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 11),
                child: Row(
                  children: [
                    IconeRedondo(icone: icone),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            nome,
                            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            texto,
                            style: TextStyle(fontSize: 14, height: 1.3, color: c.textoSuave),
                          ),
                        ],
                      ),
                    ),
                    if (aoTocar != null) Icon(Icons.chevron_right_rounded, color: c.texto),
                  ],
                ),
              ),
            ),
          ),
        ),
        if (!ultimo && !emDestaque) const Divider(indent: 76, endIndent: 8),
      ],
    );
  }
}

/// Ícone dentro de um círculo na cor do app.
class IconeRedondo extends StatelessWidget {
  const IconeRedondo({super.key, required this.icone, this.tamanho = 52});
  final IconData icone;
  final double tamanho;

  @override
  Widget build(BuildContext context) {
    final c = context.cores;
    return ExcludeSemantics(
      child: Container(
        width: tamanho,
        height: tamanho,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: Color.alphaBlend(c.destaque.withValues(alpha: c.escuro ? .2 : .13), c.fundo),
        ),
        child: Icon(icone, size: tamanho * .52, color: c.destaque),
      ),
    );
  }
}

class _PintorDeOndas extends CustomPainter {
  const _PintorDeOndas({required this.topo, required this.cor, required this.fundo});
  final Color topo;
  final Color cor;
  final Color fundo;

  @override
  void paint(Canvas canvas, Size size) {
    final area = Offset.zero & size;
    final l = size.width;
    final a = size.height;
    canvas.drawRect(
      area,
      Paint()..shader = ui.Gradient.linear(Offset.zero, Offset(0, a), [topo, cor]),
    );

    void onda(double inicio, double alto, double baixo, double fim, double opacidade) {
      canvas.drawPath(
        Path()
          ..moveTo(0, a * inicio)
          ..cubicTo(l * .25, a * alto, l * .45, a * baixo, l * .68, a * (alto + baixo) / 2)
          ..cubicTo(l * .82, a * alto, l * .92, a * alto, l, a * fim)
          ..lineTo(l, a)
          ..lineTo(0, a)
          ..close(),
        Paint()..color = Colors.white.withValues(alpha: opacidade),
      );
    }

    onda(.62, .34, .78, .44, .10);
    onda(.78, .52, .92, .60, .14);
    onda(.92, .74, .98, .80, .18);

    // Desaparece na cor da página.
    canvas.drawRect(
      area,
      Paint()
        ..shader = ui.Gradient.linear(Offset(0, a * .55), Offset(0, a), [
          fundo.withValues(alpha: 0),
          fundo,
        ]),
    );
  }

  @override
  bool shouldRepaint(_PintorDeOndas antigo) =>
      antigo.topo != topo || antigo.cor != cor || antigo.fundo != fundo;
}
