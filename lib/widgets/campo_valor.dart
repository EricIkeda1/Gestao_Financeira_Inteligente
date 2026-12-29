import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../escopo.dart';
import '../formatos.dart';

/// Digitação de dinheiro como nos apps de banco: os números entram pela direita
/// e viram centavos ("1", "12", "1234" → 0,01 / 0,12 / 12,34).
class CampoValor extends StatefulWidget {
  const CampoValor({super.key, required this.inicial, required this.aoMudar, this.erro});

  final int inicial;
  final ValueChanged<int> aoMudar;
  final String? erro;

  @override
  State<CampoValor> createState() => _CampoValorState();
}

class _CampoValorState extends State<CampoValor> {
  TextEditingController? _controle;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _controle ??= TextEditingController(
      text: widget.inicial == 0 ? '' : context.formatos.numero(widget.inicial),
    );
  }

  @override
  void dispose() {
    _controle?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final f = context.formatos;
    return TextField(
      controller: _controle,
      keyboardType: TextInputType.number,
      textInputAction: TextInputAction.done,
      inputFormatters: [FormatadorDeCentavos(f)],
      onChanged: (texto) => widget.aoMudar(centavosDoTexto(texto)),
      decoration: InputDecoration(hintText: f.numero(0), errorText: widget.erro),
    );
  }
}

int centavosDoTexto(String texto) => int.tryParse(texto.replaceAll(RegExp(r'\D'), '')) ?? 0;

class FormatadorDeCentavos extends TextInputFormatter {
  const FormatadorDeCentavos(this.formatos);
  final Formatos formatos;

  @override
  TextEditingValue formatEditUpdate(TextEditingValue antigo, TextEditingValue novo) {
    final digitos = novo.text.replaceAll(RegExp(r'\D'), '');
    // Até 999.999.999,99.
    if (digitos.replaceFirst(RegExp('^0+'), '').length > 11) return antigo;
    final centavos = int.tryParse(digitos) ?? 0;
    final texto = centavos == 0 ? '' : formatos.numero(centavos);
    return TextEditingValue(
      text: texto,
      selection: TextSelection.collapsed(offset: texto.length),
    );
  }
}
