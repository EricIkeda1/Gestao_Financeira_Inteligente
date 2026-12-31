import 'package:material_ui/material_ui.dart';

import '../tema.dart';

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
