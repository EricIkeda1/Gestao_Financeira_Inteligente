import 'package:material_ui/material_ui.dart';

import '../dados/modelos.dart';
import '../tema.dart';

/// Desenhos que o usuário pode dar a uma categoria. "vendas" é a seta verde.
const figuras = <String, String>{
  'etiqueta': '🏷️',
  'vendas': '',
  'dinheiro': '💰',
  'notebook': '💻',
  'servico': '👷',
  'carrinho': '🛒',
  'comida': '🍽️',
  'carro': '🚗',
  'casa': '🏠',
  'conta': '🧾',
  'celular': '📱',
  'ferramenta': '🔧',
  'saude': '💊',
  'educacao': '📚',
  'lazer': '🎮',
  'viagem': '✈️',
  'roupa': '👕',
  'pet': '🐾',
  'presente': '🎁',
  'investimento': '📈',
};

class IconeCategoria extends StatelessWidget {
  const IconeCategoria({super.key, required this.icone, this.tamanho = 44});

  /// Ícone da categoria; sem categoria, usa a etiqueta.
  IconeCategoria.de(Categoria? categoria, {super.key, this.tamanho = 44})
    : icone = categoria?.icone ?? 'etiqueta';

  final String icone;
  final double tamanho;

  @override
  Widget build(BuildContext context) {
    final c = context.cores;
    final seta = icone == 'vendas';
    return ExcludeSemantics(
      child: Container(
        width: tamanho,
        height: tamanho,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: seta
              ? (c.escuro ? const Color(0xFF26402A) : const Color(0xFFE2F8D6))
              : c.destaqueSuave,
        ),
        child: seta
            ? Icon(
                Icons.call_made_rounded,
                size: tamanho * .58,
                color: c.escuro ? const Color(0xFF6BF05A) : const Color(0xFF1FA81A),
              )
            : Text(
                figuras[icone] ?? figuras['etiqueta']!,
                textScaler: TextScaler.noScaling,
                style: TextStyle(fontSize: tamanho * .46, height: 1.15),
              ),
      ),
    );
  }
}
