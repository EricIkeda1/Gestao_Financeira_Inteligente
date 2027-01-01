import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../dados/pro.dart';
import '../escopo.dart';
import '../tema.dart';
import '../widgets/comuns.dart';
import '../widgets/coroa.dart';
import '../widgets/itens_opcoes.dart';
import 'analise.dart';
import 'automaticas.dart';
import 'carteira_compartilhada.dart';
import 'escolher_plano.dart';
import 'exportar.dart';
import 'metas.dart';
import 'notas.dart';

/// Apresenta o PRO; tocar em um recurso abre ele.
class TelaPlanos extends StatelessWidget {
  const TelaPlanos({super.key});

  void _abrir(BuildContext context, Widget tela) =>
      Navigator.push(context, MaterialPageRoute<void>(builder: (_) => tela));

  @override
  Widget build(BuildContext context) {
    final c = context.cores;
    final cor = context.preferencias.destaque.noClaro;
    final topo = Color.lerp(cor, const Color(0xFF120B22), .55)!;
    final assinatura = context.repositorio.assinatura;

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
                    Selo(
                      assinatura != null
                          ? context.t(
                              'Você é ${nomeDoPlano(context, assinatura.planoId)}',
                              'You are ${nomeDoPlano(context, assinatura.planoId)}',
                            )
                          : context.t('Assinaturas em breve', 'Subscriptions coming soon'),
                    ),
                    const SizedBox(height: 18),
                    _Recurso(
                      icone: Icons.groups_rounded,
                      nome: context.t('Carteira compartilhada', 'Shared wallet'),
                      texto: context.t(
                        'Adicione outras contas na mesma carteira.',
                        'Add other people to the same wallet.',
                      ),
                      emDestaque: true,
                      aoTocar: () => _abrir(context, const TelaCarteiraCompartilhada()),
                    ),
                    _Recurso(
                      icone: Icons.account_balance_wallet_outlined,
                      nome: context.t('Várias carteiras', 'Multiple wallets'),
                      texto: context.t(
                        'Separe pessoal, trabalho e viagem.',
                        'Keep personal, work and travel apart.',
                      ),
                    ),
                    _Recurso(
                      icone: Icons.ios_share_rounded,
                      nome: context.t('Exportar dados', 'Export data'),
                      texto: context.t(
                        'Em Excel ou SQLite, para onde você quiser.',
                        'As Excel or SQLite, wherever you want.',
                      ),
                      aoTocar: () => _abrir(context, const TelaExportar()),
                    ),
                    _Recurso(
                      icone: Icons.qr_code_scanner_rounded,
                      nome: context.t('Ler nota fiscal', 'Scan receipt'),
                      texto: context.t(
                        'Aponte a câmera e guarde cada item da compra.',
                        'Point the camera and save every item you bought.',
                      ),
                      aoTocar: () => _abrir(context, const TelaNotas()),
                    ),
                    _Recurso(
                      icone: Icons.query_stats_rounded,
                      nome: context.t('Relatórios avançados', 'Advanced reports'),
                      texto: context.t(
                        'Análises detalhadas por categoria.',
                        'Detailed analysis by category.',
                      ),
                      aoTocar: () => _abrir(context, const TelaAnalise()),
                    ),
                    _Recurso(
                      icone: Icons.event_repeat_outlined,
                      nome: context.t('Operações automáticas', 'Automatic entries'),
                      texto: context.t(
                        'Receitas e despesas recorrentes.',
                        'Recurring income and expenses.',
                      ),
                      aoTocar: () => _abrir(context, const TelaAutomaticas()),
                    ),
                    _Recurso(
                      icone: Icons.flag_outlined,
                      nome: context.t('Metas e objetivos', 'Goals'),
                      texto: context.t(
                        'Planeje e conquiste seus objetivos.',
                        'Plan and reach your goals.',
                      ),
                      aoTocar: () => _abrir(context, const TelaMetas()),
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
        texto: assinatura == null
            ? context.t('Escolher plano PRO', 'Choose a PRO plan')
            : context.t('Alterar plano', 'Change plan'),
        rodape: Text(
          context.t(
            'Seu plano hoje: ${nomeDoPlano(context, assinatura?.planoId)}',
            'Your plan today: ${nomeDoPlano(context, assinatura?.planoId)}',
          ),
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
  const BarraDeAcao({
    super.key,
    required this.texto,
    required this.aoTocar,
    this.rodape,
    this.icone,
    this.iconeFinal,
    this.ocupado = false,
  });

  final String texto;
  final VoidCallback aoTocar;
  final Widget? rodape;

  /// No lugar da coroa.
  final IconData? icone;
  final IconData? iconeFinal;
  final bool ocupado;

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
                    onPressed: ocupado ? null : aoTocar,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        if (ocupado)
                          const SizedBox.square(
                            dimension: 20,
                            child: CircularProgressIndicator(strokeWidth: 2.5),
                          )
                        else if (icone != null)
                          Icon(icone, size: 22)
                        else if (iconeFinal == null)
                          ExcludeSemantics(child: Coroa(cor: c.sobreDestaque, tamanho: 26)),
                        const SizedBox(width: 10),
                        Flexible(child: Text(texto, textAlign: TextAlign.center)),
                        if (iconeFinal != null) ...[
                          const SizedBox(width: 10),
                          Icon(iconeFinal, size: 22),
                        ],
                      ],
                    ),
                  ),
                ),
                if (rodape != null) ...[const SizedBox(height: 8), rodape!],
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

/// Plano da conta e a situação, como "PRO Família (ativo)" ou "Gratuito".
String planoDaConta(BuildContext context) {
  final assinatura = context.repositorio.assinatura;
  final nome = nomeDoPlano(context, assinatura?.planoId);
  if (assinatura == null) return nome;
  return assinatura.cancelada
      ? context.t('$nome (cancelado)', '$nome (canceled)')
      : context.t('$nome (ativo)', '$nome (active)');
}

/// "Vale até 31/Dez/2027", "Renovação: 23/Dez/2025" ou "Permanente".
String validadeDaAssinatura(BuildContext context, Assinatura a) {
  if (a.permanente) return context.t('Permanente', 'Lifetime');
  final data = context.formatos.dataCompleta(a.validaAte);
  return a.cancelada || a.deTeste || a.porPix
      ? context.t('Vale até $data', 'Valid until $data')
      : context.t('Renovação: $data', 'Renews: $data');
}

/// "PRO Família", "PRO Individual" ou "Gratuito".
String nomeDoPlano(BuildContext context, String? id) => switch (id) {
  'familia' => context.t('PRO Família', 'PRO Family'),
  'individual' => 'PRO Individual',
  _ => context.t('Gratuito', 'Free'),
};
