import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../dados/pro.dart';
import '../escopo.dart';
import '../tema.dart';
import '../widgets/comuns.dart';
import '../widgets/itens_opcoes.dart';
import 'planos.dart';

/// Mostra o código e espera o pagamento. Enquanto a tela está aberta, confere
/// sozinha; se a pessoa sair, quem confere é a `Casca`, ao abrir o app.
class TelaPix extends StatefulWidget {
  const TelaPix({super.key, required this.pix, required this.plano});
  final CobrancaPix pix;
  final Plano plano;

  @override
  State<TelaPix> createState() => _TelaPixState();
}

class _TelaPixState extends State<TelaPix> {
  static const _intervalo = Duration(seconds: 5);

  Timer? _relogio;
  late final AppLifecycleListener _ciclo;
  bool _conferindo = false;
  bool _vencido = false;

  @override
  void initState() {
    super.initState();
    _relogio = Timer.periodic(_intervalo, (_) => _conferir());
    // Volta do app do banco: confere na hora.
    _ciclo = AppLifecycleListener(
      onHide: () => _relogio?.cancel(),
      onResume: () {
        _relogio?.cancel();
        if (_vencido) return;
        _relogio = Timer.periodic(_intervalo, (_) => _conferir());
        _conferir();
      },
    );
  }

  @override
  void dispose() {
    _relogio?.cancel();
    _ciclo.dispose();
    super.dispose();
  }

  Future<void> _conferir({bool pedido = false}) async {
    if (_conferindo || !mounted) return;
    setState(() => _conferindo = true);
    final repositorio = context.repositorio;
    final preferencias = context.preferencias;
    final navegador = Navigator.of(context);
    try {
      final situacao = await repositorio.verPix(widget.pix.id);
      if (situacao != SituacaoPix.aguardando) {
        _relogio?.cancel();
        preferencias.pixPendente = null;
      }
      if (situacao == SituacaoPix.pago) {
        if (mounted) navegador.popUntil((rota) => rota.isFirst);
        // A tela de "plano ativado" abre sozinha quando a assinatura chega.
        await repositorio.recarregar();
        return;
      }
      if (!mounted) return;
      setState(() => _vencido = situacao == SituacaoPix.vencido);
      if (pedido && !_vencido) {
        avisar(
          context,
          context.t(
            'O pagamento ainda não chegou. Costuma levar alguns segundos.',
            'The payment has not arrived yet. It usually takes a few seconds.',
          ),
        );
      }
    } catch (erro) {
      // Sozinho, tenta de novo daqui a pouco, sem incomodar.
      if (mounted && pedido) avisar(context, explicarErro(context, erro));
    } finally {
      if (mounted) setState(() => _conferindo = false);
    }
  }

  Future<void> _copiar() async {
    await Clipboard.setData(ClipboardData(text: widget.pix.copiaECola));
    if (!mounted) return;
    avisar(
      context,
      context.t(
        'Código copiado. Agora cole no app do seu banco.',
        'Code copied. Now paste it in your bank app.',
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.cores;
    final f = context.formatos;
    final pix = widget.pix;
    if (_vencido) {
      return Scaffold(
        appBar: const Cabecalho(titulo: 'Pix'),
        body: Recado(
          icone: Icons.timer_off_outlined,
          texto: context.t(
            'Este código venceu e nada foi cobrado. Volte e gere outro.',
            'This code expired and nothing was charged. Go back and create another.',
          ),
          botao: context.t('Voltar', 'Back'),
          aoTocar: () => Navigator.pop(context),
        ),
      );
    }
    final passos = [
      context.t('Toque em "Copiar código Pix".', 'Tap "Copy Pix code".'),
      context.t(
        'No app do seu banco, abra o Pix e escolha "Copia e cola".',
        'In your bank app, open Pix and choose "Copia e cola".',
      ),
      context.t(
        'Pague e volte aqui: o PRO é liberado sozinho.',
        'Pay and come back: PRO is unlocked by itself.',
      ),
    ];
    return Scaffold(
      appBar: const Cabecalho(titulo: 'Pix'),
      body: Coluna(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(margem, 8, margem, 24),
          children: [
            if (pix.deTeste)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Center(
                  child: Selo(context.t('Teste: não cobra', 'Test: no charge'), discreto: true),
                ),
              ),
            Text(
              nomeDoPlano(context, widget.plano.id),
              textAlign: TextAlign.center,
              style: TextStyle(color: c.textoSuave),
            ),
            Text(
              f.reais(pix.centavos),
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 16),
            if (pix.qr case final qr?)
              Center(
                child: Container(
                  padding: const EdgeInsets.all(12),
                  // O leitor do banco precisa do fundo branco, até no tema escuro.
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: c.linha),
                  ),
                  child: Image.memory(
                    base64Decode(qr),
                    width: 210,
                    height: 210,
                    gaplessPlayback: true,
                    filterQuality: FilterQuality.none,
                    semanticLabel: context.t('QR Code do Pix', 'Pix QR code'),
                    errorBuilder: (_, _, _) => const SizedBox.shrink(),
                  ),
                ),
              ),
            const SizedBox(height: 18),
            for (final (i, passo) in passos.indexed)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    CircleAvatar(
                      radius: 13,
                      backgroundColor: c.destaqueSuave,
                      foregroundColor: c.textoDestaque,
                      child: Text(
                        '${i + 1}',
                        textScaler: TextScaler.noScaling,
                        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(child: Text(passo, style: const TextStyle(height: 1.4))),
                  ],
                ),
              ),
            const SizedBox(height: 14),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.hourglass_top_rounded, size: 18, color: c.textoSuave),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    context.t('Aguardando o pagamento…', 'Waiting for the payment…'),
                    style: TextStyle(color: c.textoSuave),
                  ),
                ),
              ],
            ),
            TextButton(
              onPressed: _conferindo ? null : () => _conferir(pedido: true),
              child: Text(context.t('Já paguei', 'I have paid')),
            ),
            Text(
              context.t(
                'O código vale até ${f.dataCompleta(pix.venceEm)}, ${f.hora(pix.venceEm)}. '
                    'Pode fechar o app: se você pagar, o PRO aparece quando abrir de novo.',
                'The code is valid until ${f.dataCompleta(pix.venceEm)}, ${f.hora(pix.venceEm)}. '
                    'You can close the app: once paid, PRO shows up when you open it again.',
              ),
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, height: 1.4, color: c.textoSuave),
            ),
          ],
        ),
      ),
      bottomNavigationBar: BarraDeAcao(
        texto: context.t('Copiar código Pix', 'Copy Pix code'),
        icone: Icons.copy_rounded,
        aoTocar: _copiar,
      ),
    );
  }
}
