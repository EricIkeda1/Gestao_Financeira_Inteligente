import 'package:material_ui/material_ui.dart';

import '../escopo.dart';
import '../notas/nota.dart';
import '../tema.dart';

/// "0,79 KG x R$ 2,98"
String contaDoItem(BuildContext context, ItemDaNota i) {
  final f = context.formatos;
  final quantidade = '${i.quantidade}'
      .replaceFirst(RegExp(r'\.0+$'), '')
      .replaceAll('.', f.moeda.decimal);
  return '$quantidade ${i.unidade} x ${f.dinheiro((i.unitario * 100).round())}';
}

/// A lista do que foi comprado, com o desconto no fim.
class ItensDaNota extends StatelessWidget {
  const ItensDaNota({super.key, required this.itens, required this.desconto});
  final List<ItemDaNota> itens;
  final int desconto;

  @override
  Widget build(BuildContext context) {
    final c = context.cores;
    final f = context.formatos;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          itens.length == 1
              ? context.t('1 item', '1 item')
              : context.t('${itens.length} itens', '${itens.length} items'),
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 4),
        for (final i in itens) ...[
          LinhaDoItem(nome: i.nome, detalhe: contaDoItem(context, i), valor: f.dinheiro(i.centavos)),
          const Divider(),
        ],
        if (desconto > 0)
          LinhaDoItem(
            nome: context.t('Descontos', 'Discounts'),
            valor: f.comSinal(-desconto),
            cor: c.verdeTexto,
          ),
      ],
    );
  }
}

class LinhaDoItem extends StatelessWidget {
  const LinhaDoItem({super.key, required this.nome, required this.valor, this.detalhe, this.cor});
  final String nome;
  final String? detalhe;
  final String valor;
  final Color? cor;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 9),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(nome, style: const TextStyle(fontWeight: FontWeight.w500)),
                if (detalhe case final detalhe?)
                  Text(
                    detalhe,
                    style: TextStyle(fontSize: 13, color: context.cores.textoSuave),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Text(valor, style: TextStyle(fontWeight: FontWeight.w600, color: cor)),
        ],
      ),
    ),
  );
}
