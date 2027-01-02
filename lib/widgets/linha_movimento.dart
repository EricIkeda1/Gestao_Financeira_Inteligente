import 'package:material_ui/material_ui.dart';

import '../dados/modelos.dart';
import '../escopo.dart';
import '../tema.dart';
import '../telas/formulario.dart';
import 'icone_categoria.dart';

/// Um lançamento na lista. Tocar abre a edição.
class LinhaMovimento extends StatelessWidget {
  const LinhaMovimento({super.key, required this.movimento, this.resumida = false});

  final Movimento movimento;

  /// Na tela Início: seta de entrada ou saída no lugar do ícone da categoria,
  /// e o dia junto da hora ("23 nov, 12:29").
  final bool resumida;

  @override
  Widget build(BuildContext context) {
    final c = context.cores;
    final f = context.formatos;
    final categoria = context.repositorio.categoria(movimento.categoriaId);
    final titulo = categoria?.nome ?? context.t('Sem categoria', 'No category');
    final suave = TextStyle(fontSize: 13, color: c.textoSuave);

    return MergeSemantics(
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => abrirFormulario(context, movimento.tipo, movimento: movimento),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 9),
          child: Row(
            children: [
              if (resumida) _Seta(tipo: movimento.tipo) else IconeCategoria.de(categoria),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      titulo,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                    ),
                    if (movimento.descricao.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        movimento.descricao,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: suave,
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    f.comSinal(movimento.comSinal),
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: movimento.tipo == Tipo.receita ? c.verdeTexto : c.vermelhoTexto,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (context.repositorio.estaPendente(movimento.id)) ...[
                        Icon(
                          Icons.cloud_upload_outlined,
                          size: 15,
                          color: c.textoSuave,
                          semanticLabel: context.t('Falta enviar', 'Not synced yet'),
                        ),
                        const SizedBox(width: 4),
                      ],
                      Text(
                        resumida ? f.diaEHora(movimento.quando) : f.hora(movimento.quando),
                        style: suave,
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Seta extends StatelessWidget {
  const _Seta({required this.tipo});
  final Tipo tipo;

  @override
  Widget build(BuildContext context) {
    final c = context.cores;
    final entrada = tipo == Tipo.receita;
    final cor = entrada ? c.verdeTexto : c.vermelhoTexto;
    return CircleAvatar(
      radius: 23,
      backgroundColor: c.escuro
          ? Color.alphaBlend(cor.withValues(alpha: .2), c.fundo)
          : entrada
          ? c.faixaVerde
          : c.faixaRosa,
      child: Icon(
        entrada ? Icons.north_east_rounded : Icons.south_east_rounded,
        size: 26,
        color: cor,
      ),
    );
  }
}
