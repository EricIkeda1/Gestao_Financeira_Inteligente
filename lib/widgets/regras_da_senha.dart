import 'package:material_ui/material_ui.dart';

import '../escopo.dart';
import '../tema.dart';

/// O que uma senha nova precisa ter.
enum RegraDaSenha {
  tamanho,
  maiuscula,
  numero,
  especial;

  bool cumprida(String senha) => switch (this) {
    tamanho => senha.length >= 8,
    maiuscula => RegExp(r'\p{Lu}', unicode: true).hasMatch(senha),
    numero => RegExp(r'\d').hasMatch(senha),
    especial => RegExp(r'[^\p{L}\p{N}\s]', unicode: true).hasMatch(senha),
  };

  String texto(BuildContext context) => switch (this) {
    tamanho => context.t('Pelo menos 8 caracteres', 'At least 8 characters'),
    maiuscula => context.t('Uma letra maiúscula', 'One uppercase letter'),
    numero => context.t('Um número', 'One number'),
    especial => context.t(
      'Um caractere especial (ex.: ! @ # \$)',
      'One special character (e.g. ! @ # \$)',
    ),
  };
}

/// Nulo quando a senha cumpre tudo.
String? erroDaSenhaNova(BuildContext context, String senha) =>
    RegraDaSenha.values.every((r) => r.cumprida(senha))
    ? null
    : context.t(
        'A senha precisa ter todos os itens da lista.',
        'The password needs every item on the list.',
      );

/// A lista que vai sendo marcada enquanto a pessoa digita.
class RegrasDaSenha extends StatelessWidget {
  const RegrasDaSenha({super.key, required this.senha});
  final TextEditingController senha;

  @override
  Widget build(BuildContext context) {
    final c = context.cores;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
      decoration: BoxDecoration(
        color: c.destaque.withValues(alpha: .08),
        borderRadius: BorderRadius.circular(16),
      ),
      child: ListenableBuilder(
        listenable: senha,
        builder: (context, _) => Column(
          children: [
            for (final regra in RegraDaSenha.values)
              _linha(context, regra, regra.cumprida(senha.text)),
          ],
        ),
      ),
    );
  }

  Widget _linha(BuildContext context, RegraDaSenha regra, bool cumprida) {
    final c = context.cores;
    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: [
            Icon(
              cumprida ? Icons.check_rounded : Icons.circle_outlined,
              size: 20,
              color: cumprida ? c.verdeTexto : c.textoSuave,
              semanticLabel: cumprida ? context.t('Certo', 'Done') : context.t('Falta', 'Missing'),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                regra.texto(context),
                style: TextStyle(fontSize: 14, color: cumprida ? c.texto : c.textoSuave),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
