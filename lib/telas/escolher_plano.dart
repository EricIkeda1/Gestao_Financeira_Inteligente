import 'package:material_ui/material_ui.dart';

import '../escopo.dart';
import '../formatos.dart';
import '../preferencias.dart';
import '../tema.dart';
import '../widgets/comuns.dart';
import '../widgets/transicoes.dart';
import 'planos.dart';

const descontoAnual = 20;

enum PlanoPro {
  individual(990),
  familia(1490);

  const PlanoPro(this.centavosPorMes);
  final int centavosPorMes;

  /// Doze meses com o desconto anual.
  int get centavosPorAno => centavosPorMes * 12 * (100 - descontoAnual) ~/ 100;
}

/// Escolha entre os planos. A compra ainda não existe: o botão explica isso e
/// não cobra nada.
class TelaEscolherPlano extends StatefulWidget {
  const TelaEscolherPlano({super.key});

  @override
  State<TelaEscolherPlano> createState() => _TelaEscolherPlanoState();
}

class _TelaEscolherPlanoState extends State<TelaEscolherPlano> {
  bool _anual = false;
  PlanoPro _plano = PlanoPro.familia;

  String _nome(PlanoPro plano) => switch (plano) {
    PlanoPro.individual => context.t('PRO Individual', 'PRO Individual'),
    PlanoPro.familia => context.t('PRO Família', 'PRO Family'),
  };

  /// O preço é sempre em reais, mesmo se a pessoa usa outra moeda no app.
  String _reais(int centavos) => Formatos(
    idioma: context.preferencias.idioma,
    moeda: Moeda.real,
    data: FormatoData.mesPorExtenso,
    relogio24h: true,
  ).dinheiro(centavos);

  Future<void> _assinar() => showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(context.t('Assinatura em breve', 'Subscriptions coming soon')),
      content: Text(
        context.t(
          'O ${_nome(_plano)} ainda não está à venda. Nada foi cobrado, '
              'e você continua no plano Gratuito.',
          '${_nome(_plano)} is not on sale yet. Nothing was charged, '
              'and you are still on the Free plan.',
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(context.t('Entendi', 'Got it')),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final c = context.cores;
    return Scaffold(
      appBar: Cabecalho(titulo: context.t('Escolha seu plano', 'Choose your plan')),
      body: Coluna(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(margem, 8, margem, 24),
          children: [
            EntradaSuave(
              child: _SeletorDePeriodo(
                anual: _anual,
                aoMudar: (v) => setState(() => _anual = v),
              ),
            ),
            const SizedBox(height: 20),
            _cartao(
              PlanoPro.individual,
              ordem: 1,
              icone: Icons.person_rounded,
              texto: context.t('Ideal para uso pessoal.', 'Great for personal use.'),
              itens: [
                context.t('Todos os recursos premium', 'All premium features'),
                context.t('Backup em nuvem', 'Cloud backup'),
                context.t('Relatórios avançados', 'Advanced reports'),
                context.t('Suporte prioritário', 'Priority support'),
              ],
            ),
            const SizedBox(height: 24),
            _cartao(
              PlanoPro.familia,
              ordem: 2,
              icone: Icons.groups_rounded,
              texto: context.t(
                'Compartilhe a mesma carteira com até 5 contas.',
                'Share the same wallet with up to 5 accounts.',
              ),
              itens: [
                context.t('Tudo do plano Individual', 'Everything in Individual'),
                context.t('Até 5 usuários na mesma carteira', 'Up to 5 users in one wallet'),
                context.t(
                  'Controle por perfil (Admin, Editor, Leitura)',
                  'Profile control (Admin, Editor, Viewer)',
                ),
                context.t(
                  'Histórico unificado e em tempo real',
                  'Unified, real-time history',
                ),
              ],
              etiqueta: context.t('Recomendado', 'Recommended'),
            ),
          ],
        ),
      ),
      bottomNavigationBar: BarraDeAcao(
        texto: context.t('Assinar agora', 'Subscribe now'),
        rodape: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.lock_outline_rounded, size: 17, color: c.textoSuave),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                context.t(
                  'Em breve, com pagamento pelo Google Play',
                  'Coming soon, with payment through Google Play',
                ),
                style: TextStyle(fontSize: 13, color: c.textoSuave),
              ),
            ),
          ],
        ),
        aoTocar: _assinar,
      ),
    );
  }

  Widget _cartao(
    PlanoPro plano, {
    required int ordem,
    required IconData icone,
    required String texto,
    required List<String> itens,
    String? etiqueta,
  }) {
    final c = context.cores;
    final escolhido = plano == _plano;
    final porMes = _anual ? plano.centavosPorAno ~/ 12 : plano.centavosPorMes;
    final duracao = duracaoPara(context);

    final cartao = Semantics(
      button: true,
      inMutuallyExclusiveGroup: true,
      checked: escolhido,
      child: AnimatedContainer(
        duration: duracao,
        curve: Curves.easeInOut,
        decoration: BoxDecoration(
          color: escolhido ? c.destaqueSuave : c.barra,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: escolhido ? c.destaque : c.borda, width: 2),
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: () => setState(() => _plano = plano),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 20, 16, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      IconeRedondo(icone: icone, tamanho: 48),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _nome(plano),
                              style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700),
                            ),
                            const SizedBox(height: 2),
                            Text(texto, style: TextStyle(height: 1.3, color: c.textoSuave)),
                            const SizedBox(height: 6),
                            // Os centavos correm até o novo preço.
                            TweenAnimationBuilder<int>(
                              tween: IntTween(begin: porMes, end: porMes),
                              duration: duracao,
                              curve: Curves.easeInOutCubic,
                              builder: (context, valor, _) => Text.rich(
                                TextSpan(
                                  text: _reais(valor),
                                  style: const TextStyle(
                                    fontSize: 23,
                                    fontWeight: FontWeight.w700,
                                    fontFeatures: [FontFeature.tabularFigures()],
                                  ),
                                  children: [
                                    TextSpan(
                                      text: context.t(' /mês', ' /month'),
                                      style: const TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.w400,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            _TextoQueAparece(
                              texto: _anual
                                  ? context.t(
                                      '${_reais(plano.centavosPorAno)} por ano',
                                      '${_reais(plano.centavosPorAno)} per year',
                                    )
                                  : null,
                            ),
                          ],
                        ),
                      ),
                      AnimatedSwitcher(
                        duration: duracao,
                        child: Icon(
                          escolhido
                              ? Icons.radio_button_checked_rounded
                              : Icons.radio_button_unchecked_rounded,
                          key: ValueKey(escolhido),
                          size: 28,
                          color: escolhido ? c.destaque : c.textoSuave,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  for (final item in itens)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(Icons.check_rounded, size: 21, color: c.destaque),
                          const SizedBox(width: 12),
                          Expanded(child: Text(item, style: const TextStyle(fontSize: 15))),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    if (etiqueta == null) return EntradaSuave(ordem: ordem, child: cartao);
    return EntradaSuave(
      ordem: ordem,
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.topCenter,
        children: [
          cartao,
          Positioned(
            top: -14,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
              decoration: ShapeDecoration(color: c.destaque, shape: const StadiumBorder()),
              child: Text(
                etiqueta,
                textScaler: TextScaler.noScaling,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: c.sobreDestaque,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Abre espaço e surge aos poucos; sem texto, some do mesmo jeito.
class _TextoQueAparece extends StatelessWidget {
  const _TextoQueAparece({required this.texto});
  final String? texto;

  @override
  Widget build(BuildContext context) {
    final conteudo = texto == null
        ? const SizedBox(width: double.infinity)
        : Text(
            texto!,
            style: TextStyle(fontSize: 13, color: context.cores.textoSuave),
          );
    if (MediaQuery.disableAnimationsOf(context)) return conteudo;
    return AnimatedSize(
      duration: duracaoTransicao,
      curve: Curves.easeInOutCubic,
      alignment: Alignment.topLeft,
      child: AnimatedSwitcher(
        duration: duracaoTransicao,
        layoutBuilder: (atual, anteriores) =>
            Stack(alignment: Alignment.topLeft, children: [...anteriores, ?atual]),
        child: KeyedSubtree(key: ValueKey(texto), child: conteudo),
      ),
    );
  }
}

class _SeletorDePeriodo extends StatelessWidget {
  const _SeletorDePeriodo({required this.anual, required this.aoMudar});
  final bool anual;
  final ValueChanged<bool> aoMudar;

  @override
  Widget build(BuildContext context) {
    final c = context.cores;
    final duracao = duracaoPara(context);

    Widget opcao(bool valor, String nome, {bool desconto = false}) {
      final ativo = valor == anual;
      return Expanded(
        child: Semantics(
          button: true,
          selected: ativo,
          child: InkWell(
            customBorder: const StadiumBorder(),
            onTap: () => aoMudar(valor),
            child: Container(
              constraints: const BoxConstraints(minHeight: 46),
              alignment: Alignment.center,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  children: [
                    AnimatedDefaultTextStyle(
                      duration: duracao,
                      style: DefaultTextStyle.of(context).style.copyWith(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: ativo ? c.sobreDestaque : c.texto,
                      ),
                      child: Text(nome),
                    ),
                    if (desconto) ...[
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                        decoration: const ShapeDecoration(
                          color: Color(0xFF0A7F08),
                          shape: StadiumBorder(),
                        ),
                        child: const Text(
                          '-$descontoAnual%',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: ShapeDecoration(
        color: c.campo,
        shape: StadiumBorder(side: BorderSide(color: c.borda)),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: Stack(
          children: [
            // A cápsula colorida desliza por baixo dos nomes.
            Positioned.fill(
              child: AnimatedAlign(
                duration: duracao,
                curve: Curves.easeInOutCubic,
                alignment: anual ? Alignment.centerRight : Alignment.centerLeft,
                child: FractionallySizedBox(
                  widthFactor: .5,
                  heightFactor: 1,
                  child: DecoratedBox(
                    key: const ValueKey('capsula-periodo'),
                    decoration: ShapeDecoration(color: c.destaque, shape: const StadiumBorder()),
                  ),
                ),
              ),
            ),
            Row(
              children: [
                opcao(false, context.t('Mensal', 'Monthly')),
                opcao(true, context.t('Anual', 'Yearly'), desconto: true),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
