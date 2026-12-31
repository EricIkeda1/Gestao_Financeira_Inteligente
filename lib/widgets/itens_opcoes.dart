import 'package:material_ui/material_ui.dart';

import '../tema.dart';
import 'transicoes.dart';

/// Faixa com o título de um grupo de opções.
class SecaoOpcoes extends StatelessWidget {
  const SecaoOpcoes(this.texto, {super.key});
  final String texto;

  @override
  Widget build(BuildContext context) {
    final c = context.cores;
    return Container(
      margin: const EdgeInsets.only(top: 16, bottom: 6),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
      decoration: BoxDecoration(color: c.destaqueSuave, borderRadius: BorderRadius.circular(14)),
      child: Semantics(
        header: true,
        child: Text(
          texto,
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: c.textoDestaque),
        ),
      ),
    );
  }
}

enum EstiloItem { normal, cartao, perigo }

/// Uma linha de opção: ícone em quadro, nome, detalhe e seta.
class ItemOpcao extends StatelessWidget {
  const ItemOpcao({
    super.key,
    this.icone,
    this.marca,
    required this.nome,
    this.detalhe,
    this.selo,
    this.aoTocar,
    this.estilo = EstiloItem.normal,
    this.ultimo = false,
  });

  final IconData? icone;

  /// Usado no lugar do ícone, como "R$" ou a coroa.
  final Widget? marca;
  final String nome;
  final String? detalhe;
  final Widget? selo;

  /// Sem ação, a linha só informa e não mostra a seta.
  final VoidCallback? aoTocar;
  final EstiloItem estilo;

  /// O último do grupo não tem linha embaixo.
  final bool ultimo;

  @override
  Widget build(BuildContext context) {
    final c = context.cores;
    final perigo = estilo == EstiloItem.perigo;
    final vermelho = c.escuro ? c.erro : const Color(0xFFC00707);
    final corIcone = perigo
        ? vermelho
        : c.escuro
        ? c.texto
        : Color.lerp(c.destaque, c.texto, .6)!;
    final fundo = switch (estilo) {
      EstiloItem.normal => Colors.transparent,
      EstiloItem.cartao => c.destaqueSuave,
      EstiloItem.perigo => c.escuro ? const Color(0xFF43202B) : const Color(0xFFFEE3E5),
    };

    return Column(
      children: [
        Padding(
          padding: EdgeInsets.symmetric(vertical: estilo == EstiloItem.normal ? 0 : 5),
          child: Material(
            color: fundo,
            borderRadius: BorderRadius.circular(18),
            clipBehavior: Clip.antiAlias,
            child: MergeSemantics(
              child: InkWell(
                onTap: aoTocar,
                child: Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: estilo == EstiloItem.normal ? 7 : 12,
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: perigo
                              ? Colors.transparent
                              : Color.alphaBlend(
                                  c.destaque.withValues(alpha: c.escuro ? .16 : .11),
                                  c.fundo,
                                ),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: ExcludeSemantics(
                          child: marca == null
                              ? Icon(icone, size: 25, color: corIcone)
                              : DefaultTextStyle.merge(
                                  style: TextStyle(color: corIcone),
                                  child: marca!,
                                ),
                        ),
                      ),
                      const SizedBox(width: 18),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              nome,
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                                color: perigo ? vermelho : c.texto,
                              ),
                            ),
                            if (detalhe != null) ...[
                              const SizedBox(height: 2),
                              Text(
                                detalhe!,
                                style: TextStyle(fontSize: 13, height: 1.3, color: c.textoSuave),
                              ),
                            ],
                          ],
                        ),
                      ),
                      if (selo != null) ...[const SizedBox(width: 8), selo!],
                      if (aoTocar != null) ...[
                        const SizedBox(width: 6),
                        Icon(
                          Icons.chevron_right_rounded,
                          size: 26,
                          color: perigo ? vermelho : corIcone,
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
        if (!ultimo && estilo == EstiloItem.normal) const Divider(indent: 60, endIndent: 12),
      ],
    );
  }
}

/// Etiqueta em cápsula, como "PRO".
class Selo extends StatelessWidget {
  const Selo(this.texto, {super.key, this.discreto = false});
  final String texto;
  final bool discreto;

  @override
  Widget build(BuildContext context) {
    final c = context.cores;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
      decoration: BoxDecoration(
        color: discreto ? c.destaqueSuave : c.destaque,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        texto,
        textScaler: TextScaler.noScaling,
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w700,
          color: discreto ? c.texto : c.sobreDestaque,
        ),
      ),
    );
  }
}

/// Cartão de escolha única, com ícone, texto e a bolinha à direita.
class OpcaoMarcavel extends StatelessWidget {
  const OpcaoMarcavel({
    super.key,
    required this.marca,
    required this.nome,
    required this.texto,
    required this.marcada,
    required this.aoTocar,
  });

  final Widget marca;
  final String nome;
  final String texto;
  final bool marcada;
  final VoidCallback aoTocar;

  @override
  Widget build(BuildContext context) {
    final c = context.cores;
    final duracao = duracaoPara(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: MergeSemantics(
        child: Semantics(
          button: true,
          inMutuallyExclusiveGroup: true,
          checked: marcada,
          child: AnimatedContainer(
            duration: duracao,
            decoration: BoxDecoration(
              color: marcada ? c.destaqueSuave : c.barra,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: marcada ? c.destaque : c.borda, width: 2),
            ),
            child: Material(
              type: MaterialType.transparency,
              child: InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: aoTocar,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 44,
                        child: Center(child: ExcludeSemantics(child: marca)),
                      ),
                      const SizedBox(width: 12),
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
                              style: TextStyle(fontSize: 13, height: 1.3, color: c.textoSuave),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      BolinhaDeEscolha(marcada: marcada),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class BolinhaDeEscolha extends StatelessWidget {
  const BolinhaDeEscolha({super.key, required this.marcada});
  final bool marcada;

  @override
  Widget build(BuildContext context) {
    final c = context.cores;
    return AnimatedSwitcher(
      duration: duracaoPara(context),
      child: Icon(
        marcada ? Icons.radio_button_checked_rounded : Icons.radio_button_unchecked_rounded,
        key: ValueKey(marcada),
        size: 28,
        color: marcada ? c.destaque : c.textoSuave,
      ),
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
