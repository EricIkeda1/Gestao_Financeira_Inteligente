import 'package:material_ui/material_ui.dart';

import '../dados/pro.dart';
import '../escopo.dart';
import '../tema.dart';
import '../widgets/comuns.dart';
import '../widgets/coroa.dart';
import '../widgets/itens_opcoes.dart';
import 'pix.dart';
import 'planos.dart';

enum _Forma { pix, googlePlay }

/// Resumo do plano e forma de pagamento. O Pix já funciona; o Google Play
/// depende do app estar na Play Store, e o botão explica isso.
class TelaPagamento extends StatefulWidget {
  const TelaPagamento({super.key, required this.plano, required this.periodo});
  final Plano plano;
  final Periodo periodo;

  @override
  State<TelaPagamento> createState() => _TelaPagamentoState();
}

class _TelaPagamentoState extends State<TelaPagamento> {
  _Forma _forma = _Forma.pix;
  bool _ocupado = false;

  Future<void> _assinar() => _forma == _Forma.pix ? _gerarPix() : _emBreve();

  Future<void> _gerarPix() async {
    setState(() => _ocupado = true);
    final preferencias = context.preferencias;
    try {
      final pix = await context.repositorio.criarPix(widget.plano.id, widget.periodo);
      preferencias.pixPendente = pix.id;
      if (!mounted) return;
      await Navigator.push(
        context,
        MaterialPageRoute<void>(builder: (_) => TelaPix(pix: pix, plano: widget.plano)),
      );
    } catch (erro) {
      if (mounted) avisar(context, explicarErro(context, erro));
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  Future<void> _emBreve() => informar(
    context,
    context.t('Assinatura em breve', 'Subscriptions coming soon'),
    context.t(
      'O pagamento pelo Google Play será liberado quando o app estiver na Play Store. '
          'Nada foi cobrado.',
      'Google Play payment will be available once the app is on the Play Store. '
          'Nothing was charged.',
    ),
  );

  @override
  Widget build(BuildContext context) {
    final c = context.cores;
    final f = context.formatos;
    final plano = widget.plano;
    final anual = widget.periodo == Periodo.anual;
    Widget opcao(_Forma forma, IconData icone, String nome, String texto) => OpcaoMarcavel(
      marca: IconeRedondo(icone: icone, tamanho: 42),
      nome: nome,
      texto: texto,
      marcada: forma == _forma,
      aoTocar: () => setState(() => _forma = forma),
    );

    return Scaffold(
      appBar: Cabecalho(titulo: context.t('Pagamento', 'Payment')),
      body: Coluna(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(margem, 8, margem, 24),
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: c.barra,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: c.borda),
              ),
              child: Row(
                children: [
                  Container(
                    width: 60,
                    height: 60,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: c.destaqueSuave,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: ExcludeSemantics(child: Coroa(cor: c.destaque, tamanho: 38)),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          nomeDoPlano(context, plano.id),
                          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          anual
                              ? context.t(
                                  '${f.reais(plano.centavosAno)} por ano',
                                  '${f.reais(plano.centavosAno)} per year',
                                )
                              : context.t(
                                  '${f.reais(plano.centavosMes)} por mês',
                                  '${f.reais(plano.centavosMes)} per month',
                                ),
                          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 22),
            Text(
              context.t('Forma de pagamento', 'Payment method'),
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 12),
            opcao(
              _Forma.pix,
              Icons.pix_rounded,
              'Pix',
              context.t(
                'Copie o código ou leia o QR Code. O PRO é liberado na hora.',
                'Copy the code or scan the QR code. PRO is unlocked right away.',
              ),
            ),
            opcao(
              _Forma.googlePlay,
              Icons.shop_outlined,
              'Google Play',
              context.t('Em breve, também com cartão', 'Coming soon, also with cards'),
            ),
          ],
        ),
      ),
      bottomNavigationBar: BarraDeAcao(
        texto: _forma == _Forma.pix
            ? context.t('Pagar com Pix', 'Pay with Pix')
            : context.t('Assinar agora', 'Subscribe now'),
        icone: _forma == _Forma.pix ? Icons.pix_rounded : Icons.lock_rounded,
        ocupado: _ocupado,
        aoTocar: _assinar,
        rodape: Text(
          _forma == _Forma.googlePlay
              ? context.t(
                  'Em breve, com pagamento seguro via Google Play',
                  'Coming soon, with secure payment through Google Play',
                )
              : anual
              ? context.t(
                  'Vale por 1 ano. Não renova sozinho.',
                  'Valid for 1 year. It does not renew by itself.',
                )
              : context.t(
                  'Vale por 1 mês. Não renova sozinho.',
                  'Valid for 1 month. It does not renew by itself.',
                ),
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 13, color: c.textoSuave),
        ),
      ),
    );
  }
}
