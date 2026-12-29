import 'package:material_ui/material_ui.dart';

import '../tema.dart';

/// Ícone redondo à esquerda, rótulo em cima e o campo embaixo.
class LinhaCampo extends StatelessWidget {
  const LinhaCampo({
    super.key,
    required this.marca,
    required this.rotulo,
    required this.campo,
    this.obrigatorio = false,
  });

  final Widget marca;
  final String rotulo;
  final Widget campo;
  final bool obrigatorio;

  @override
  Widget build(BuildContext context) {
    final c = context.cores;
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 42,
            height: 42,
            margin: const EdgeInsets.only(top: 22, right: 14),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: c.escuro ? c.campo : c.destaqueSuave,
              shape: BoxShape.circle,
            ),
            child: ExcludeSemantics(
              child: IconTheme.merge(
                data: IconThemeData(size: 22, color: c.texto),
                child: marca,
              ),
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text.rich(
                  TextSpan(
                    text: rotulo,
                    children: [
                      if (obrigatorio)
                        TextSpan(
                          text: ' *',
                          style: TextStyle(color: c.erro),
                        ),
                    ],
                  ),
                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
                ),
                const SizedBox(height: 6),
                campo,
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Parece um campo de texto, mas abre uma escolha.
class CampoEscolha extends StatelessWidget {
  const CampoEscolha({
    super.key,
    required this.texto,
    required this.aoTocar,
    this.vazio = false,
    this.erro,
  });

  final String texto;
  final VoidCallback aoTocar;
  final bool vazio;
  final String? erro;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    child: InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: aoTocar,
      child: InputDecorator(
        decoration: InputDecoration(
          errorText: erro,
          suffixIcon: const Icon(Icons.keyboard_arrow_down_rounded),
          suffixIconConstraints: const BoxConstraints(minWidth: 44, minHeight: 24),
        ),
        child: Text(
          texto,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 16,
            color: vazio ? context.cores.textoSuave : context.cores.texto,
          ),
        ),
      ),
    ),
  );
}

/// Botão largo que mostra a espera enquanto grava.
class BotaoSalvar extends StatelessWidget {
  const BotaoSalvar({
    super.key,
    required this.texto,
    required this.ocupado,
    required this.aoTocar,
    this.icone = Icons.check_rounded,
  });

  final String texto;
  final bool ocupado;
  final VoidCallback aoTocar;
  final IconData? icone;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: double.infinity,
    child: FilledButton.icon(
      onPressed: ocupado ? null : aoTocar,
      icon: ocupado
          ? const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2.5))
          : icone == null
          ? null
          : Icon(icone),
      label: Text(texto),
    ),
  );
}
