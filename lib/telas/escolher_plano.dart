import 'package:material_ui/material_ui.dart';

import '../dados/pro.dart';
import '../escopo.dart';
import '../tema.dart';
import '../widgets/comuns.dart';
import '../widgets/itens_opcoes.dart';
import '../widgets/transicoes.dart';
import 'pagamento.dart';
import 'planos.dart';

/// Escolha entre os planos. Preços e limites vêm do banco.
class TelaEscolherPlano extends StatefulWidget {
  const TelaEscolherPlano({super.key});

  @override
  State<TelaEscolherPlano> createState() => _TelaEscolherPlanoState();
}

class _TelaEscolherPlanoState extends State<TelaEscolherPlano> {
  late Periodo _periodo = context.repositorio.assinatura?.periodo ?? Periodo.mensal;
  late String _escolhido = context.repositorio.assinatura?.planoId ?? 'familia';

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: Cabecalho(titulo: context.t('Escolha seu plano', 'Choose your plan')),
    body: Coluna(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(margem, 8, margem, 24),
        children: [
          Carregador<List<Plano>>(
            chave: 0,
            buscar: () async {
              final repositorio = context.repositorio;
              await repositorio.preparar();
              return repositorio.planos;
            },
            construir: _conteudo,
          ),
        ],
      ),
    ),
    bottomNavigationBar: BarraDeAcao(
      texto: context.t('Continuar', 'Continue'),
      iconeFinal: Icons.arrow_forward_rounded,
      aoTocar: () {
        final plano = context.repositorio.plano(_escolhido);
        if (plano == null) return;
        Navigator.push(
          context,
          MaterialPageRoute<void>(
            builder: (_) => TelaPagamento(plano: plano, periodo: _periodo),
          ),
        );
      },
    ),
  );

  Widget _conteudo(BuildContext context, List<Plano> planos) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      EntradaSuave(
        child: _SeletorDePeriodo(
          anual: _periodo == Periodo.anual,
          desconto: planos.first.descontoAnual,
          aoMudar: (anual) =>
              setState(() => _periodo = anual ? Periodo.anual : Periodo.mensal),
        ),
      ),
      for (final (i, plano) in planos.indexed) ...[
        const SizedBox(height: 24),
        _cartao(
          plano,
          ordem: i + 1,
          icone: plano.familia ? Icons.groups_rounded : Icons.person_rounded,
          texto: plano.familia
              ? context.t(
                  'Compartilhe a mesma carteira com até ${plano.maxPessoas} pessoas.',
                  'Share the same wallet with up to ${plano.maxPessoas} people.',
                )
              : context.t('Ideal para uso pessoal.', 'Great for personal use.'),
          itens: plano.familia
              ? [
                  context.t('Tudo do plano Individual', 'Everything in Individual'),
                  context.t(
                    'Até ${plano.maxPessoas} pessoas na mesma carteira',
                    'Up to ${plano.maxPessoas} people in one wallet',
                  ),
                  context.t(
                    'Controle por perfil (Admin, Editor, Leitura)',
                    'Profile control (Admin, Editor, Viewer)',
                  ),
                  context.t('Histórico unificado', 'Unified history'),
                ]
              : [
                  context.t(
                    'Até ${plano.maxCarteiras} carteiras separadas',
                    'Up to ${plano.maxCarteiras} separate wallets',
                  ),
                  context.t('Ler notas fiscais com a câmera', 'Scan receipts with the camera'),
                  context.t('Exportar em Excel e SQLite', 'Export to Excel and SQLite'),
                  context.t('Relatórios avançados por categoria', 'Advanced reports by category'),
                  context.t('Operações automáticas', 'Automatic entries'),
                  context.t('Metas e objetivos', 'Goals'),
                ],
          etiqueta: plano.id == context.repositorio.assinatura?.planoId
              ? context.t('Seu plano', 'Your plan')
              : plano.familia
              ? context.t('Recomendado', 'Recommended')
              : null,
        ),
      ],
    ],
  );

  Widget _cartao(
    Plano plano, {
    required int ordem,
    required IconData icone,
    required String texto,
    required List<String> itens,
    String? etiqueta,
  }) {
    final c = context.cores;
    final f = context.formatos;
    final anual = _periodo == Periodo.anual;
    final escolhido = plano.id == _escolhido;
    final porMes = plano.centavosPorMes(_periodo);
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
            onTap: () => setState(() => _escolhido = plano.id),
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
                              nomeDoPlano(context, plano.id),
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
                                  text: f.reais(valor),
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
                              texto: anual
                                  ? context.t(
                                      '${f.reais(plano.centavosAno)} por ano',
                                      '${f.reais(plano.centavosAno)} per year',
                                    )
                                  : null,
                            ),
                          ],
                        ),
                      ),
                      BolinhaDeEscolha(marcada: escolhido),
                    ],
                  ),
                  _ListaQueAbre(aberta: escolhido, itens: itens),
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

/// Os benefícios aparecem só no plano escolhido.
class _ListaQueAbre extends StatelessWidget {
  const _ListaQueAbre({required this.aberta, required this.itens});
  final bool aberta;
  final List<String> itens;

  @override
  Widget build(BuildContext context) {
    final c = context.cores;
    final conteudo = !aberta
        ? const SizedBox(width: double.infinity)
        : Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Column(
              children: [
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
          );
    if (MediaQuery.disableAnimationsOf(context)) return conteudo;
    return AnimatedSize(
      duration: duracaoTransicao,
      curve: Curves.easeInOutCubic,
      alignment: Alignment.topCenter,
      child: conteudo,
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
  const _SeletorDePeriodo({
    required this.anual,
    required this.desconto,
    required this.aoMudar,
  });
  final bool anual;
  final int desconto;
  final ValueChanged<bool> aoMudar;

  @override
  Widget build(BuildContext context) {
    final c = context.cores;
    final duracao = duracaoPara(context);

    Widget opcao(bool valor, String nome, {bool mostrarDesconto = false}) {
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
                    if (mostrarDesconto) ...[
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                        decoration: const ShapeDecoration(
                          color: Color(0xFF0A7F08),
                          shape: StadiumBorder(),
                        ),
                        child: Text(
                          '-$desconto%',
                          style: const TextStyle(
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
                opcao(true, context.t('Anual', 'Yearly'), mostrarDesconto: true),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
