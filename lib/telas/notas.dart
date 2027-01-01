import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../escopo.dart';
import '../notas/leitor.dart';
import '../notas/nota.dart';
import '../tema.dart';
import '../widgets/comuns.dart';
import '../widgets/itens_da_nota.dart';
import 'ler_nota.dart';
import 'planos.dart';
import 'recurso_pro.dart';

/// As notas guardadas e a busca por produto.
class TelaNotas extends StatefulWidget {
  const TelaNotas({super.key, this.leitor = const LeitorDeNota()});

  /// Os testes trocam a câmera e a página.
  final LeitorDeNota leitor;

  @override
  State<TelaNotas> createState() => _TelaNotasState();
}

class _TelaNotasState extends State<TelaNotas> {
  final _campo = TextEditingController();
  Timer? _espera;
  String _busca = '';

  @override
  void dispose() {
    _espera?.cancel();
    _campo.dispose();
    super.dispose();
  }

  void _digitou(String texto) {
    _espera?.cancel();
    _espera = Timer(const Duration(milliseconds: 400), () {
      if (mounted) setState(() => _busca = texto.trim());
    });
  }

  @override
  Widget build(BuildContext context) => SoNoPro(
    icone: Icons.qr_code_scanner_rounded,
    nome: context.t('Ler nota fiscal', 'Scan receipt'),
    texto: context.t(
      'Aponte a câmera para o QR Code do cupom. O app guarda o valor, a loja e cada item que você '
          'comprou.',
      'Point the camera at the receipt QR code. The app saves the amount, the store and every item '
          'you bought.',
    ),
    tela: _tela,
  );

  Widget _tela(BuildContext context) => Scaffold(
    appBar: Cabecalho(titulo: context.t('Notas fiscais', 'Receipts')),
    body: Coluna(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(margem, 4, margem, 24),
        children: [
          TextField(
            controller: _campo,
            onChanged: _digitou,
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              hintText: context.t('Procurar um produto', 'Search for a product'),
              prefixIcon: const Icon(Icons.search_rounded),
            ),
          ),
          const SizedBox(height: 12),
          if (_busca.length < 2)
            Carregador<List<NotaGuardada>>(
              chave: context.repositorio.carteira?.id ?? '',
              buscar: context.repositorio.notas,
              construir: _lista,
            )
          else
            Carregador<List<ItemEncontrado>>(
              key: const ValueKey('busca'),
              chave: _busca,
              buscar: () => context.repositorio.buscarItens(_busca),
              construir: _encontrados,
            ),
        ],
      ),
    ),
    bottomNavigationBar: widget.leitor.suportado
        ? BarraDeAcao(
            texto: context.t('Ler nota fiscal', 'Scan receipt'),
            icone: Icons.qr_code_scanner_rounded,
            aoTocar: () => lerNotaFiscal(context, leitor: widget.leitor),
            rodape: TextButton(
              onPressed: () => colarNotaFiscal(context, leitor: widget.leitor),
              child: Text(context.t('Colar o link da nota', 'Paste the receipt link')),
            ),
          )
        : null,
  );

  Widget _lista(BuildContext context, List<NotaGuardada> notas) {
    final f = context.formatos;
    if (notas.isEmpty) {
      return Recado(
        icone: Icons.receipt_long_outlined,
        texto: widget.leitor.suportado
            ? context.t(
                'Nenhuma nota ainda. Aponte a câmera para o QR Code no fim do cupom.',
                'No receipts yet. Point the camera at the QR code at the end of the receipt.',
              )
            : context.t(
                'Nenhuma nota ainda. A leitura pela câmera funciona no app do Android.',
                'No receipts yet. Scanning works in the Android app.',
              ),
      );
    }
    return Column(
      children: [
        for (final n in notas) ...[
          InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute<void>(builder: (_) => TelaDaNota(movimentoId: n.movimentoId)),
            ),
            child: LinhaDoItem(
              nome: nomeCurtoDaLoja(n.loja),
              detalhe: [
                f.dataCompleta(n.quando),
                if (n.quantos > 0)
                  n.quantos == 1
                      ? context.t('1 item', '1 item')
                      : context.t('${n.quantos} itens', '${n.quantos} items'),
              ].join(' • '),
              valor: f.dinheiro(n.centavos),
            ),
          ),
          const Divider(),
        ],
      ],
    );
  }

  Widget _encontrados(BuildContext context, List<ItemEncontrado> itens) {
    final f = context.formatos;
    if (itens.isEmpty) {
      return Recado(
        icone: Icons.search_off_rounded,
        texto: context.t('Nenhum item com esse nome.', 'No items with that name.'),
      );
    }
    return Column(
      children: [
        for (final (:quando, :loja, :item) in itens) ...[
          LinhaDoItem(
            nome: item.nome,
            detalhe:
                '${nomeCurtoDaLoja(loja)} • ${f.dataCompleta(quando)}\n${contaDoItem(context, item)}',
            valor: f.dinheiro(item.centavos),
          ),
          const Divider(),
        ],
      ],
    );
  }
}

/// Os itens de uma compra já guardada.
class TelaDaNota extends StatelessWidget {
  const TelaDaNota({super.key, required this.movimentoId});
  final String movimentoId;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: Cabecalho(titulo: context.t('Itens da nota', 'Receipt items')),
    body: Coluna(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(margem, 8, margem, 24),
        children: [
          Carregador<DetalheDaNota?>(
            chave: movimentoId,
            buscar: () => context.repositorio.notaDoMovimento(movimentoId),
            construir: (context, nota) => nota == null
                ? Recado(
                    icone: Icons.receipt_long_outlined,
                    texto: context.t('Esta nota não existe mais.', 'This receipt no longer exists.'),
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        nota.loja,
                        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 14),
                      if (nota.itens.isEmpty)
                        Text(
                          context.t(
                            'Desta nota, só o total foi guardado.',
                            'Only the total was saved for this receipt.',
                          ),
                        )
                      else
                        ItensDaNota(itens: nota.itens, desconto: nota.desconto),
                    ],
                  ),
          ),
        ],
      ),
    ),
  );
}
