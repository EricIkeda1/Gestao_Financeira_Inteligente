import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gestao_financeira_inteligente/avisos.dart';
import 'package:gestao_financeira_inteligente/dados/erros.dart';
import 'package:gestao_financeira_inteligente/dados/modelos.dart';
import 'package:gestao_financeira_inteligente/dados/pro.dart';
import 'package:gestao_financeira_inteligente/telas/pagamento.dart';
import 'package:gestao_financeira_inteligente/telas/pix.dart';
import 'package:material_ui/material_ui.dart';

import 'apoio.dart';

void main() {
  setUpAll(carregarFontes);

  Future<void> abrirPagamento(WidgetTester tester, RepositorioFalso repo) async {
    await abrirApp(tester, repositorio: repo);
    tester
        .state<NavigatorState>(find.byType(Navigator).first)
        .push(
          MaterialPageRoute<void>(
            builder: (_) => TelaPagamento(plano: repo.planos.first, periodo: Periodo.mensal),
          ),
        )
        .ignore();
    await tester.pumpAndSettle();
  }

  testWidgets('gera o Pix, copia o código e libera o plano quando é pago', (tester) async {
    final copiados = <Object?>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (
      chamada,
    ) async {
      if (chamada.method == 'Clipboard.setData') copiados.add((chamada.arguments as Map)['text']);
      return null;
    });
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    final repo = RepositorioFalso();
    await abrirPagamento(tester, repo);
    await tester.tap(find.text('Pagar com Pix'));
    await tester.pumpAndSettle();
    expect(find.byType(TelaPix), findsOneWidget);
    expect(find.text('R\$\u00A09,90'), findsOneWidget);

    await tester.tap(find.text('Copiar código Pix'));
    await tester.pumpAndSettle();
    expect(copiados, ['00020126CODIGO']);

    await tester.ensureVisible(find.text('Já paguei'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Já paguei'));
    await tester.pumpAndSettle();
    expect(find.textContaining('ainda não chegou'), findsOneWidget);

    // O pagamento cai enquanto a tela espera.
    repo.situacaoDoPix = SituacaoPix.pago;
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(find.byType(TelaPix), findsNothing);
    expect(find.textContaining('Plano ativado com sucesso!'), findsOneWidget);
    expect(find.text('Você agora é PRO Individual.'), findsOneWidget);
  });

  testWidgets('código vencido pede para gerar outro', (tester) async {
    final repo = RepositorioFalso();
    await abrirPagamento(tester, repo);
    await tester.tap(find.text('Pagar com Pix'));
    await tester.pumpAndSettle();
    repo.situacaoDoPix = SituacaoPix.vencido;
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(find.textContaining('Este código venceu'), findsOneWidget);
  });

  testWidgets('sem o Pix liberado, explica e não cobra', (tester) async {
    final repo = RepositorioFalso();
    await abrirPagamento(tester, repo);
    repo.falharCom = const ErroApp(Falha.pixIndisponivel);
    await tester.tap(find.text('Pagar com Pix'));
    await tester.pumpAndSettle();
    expect(find.textContaining('ainda não está disponível. Nada foi cobrado'), findsOneWidget);
    expect(find.byType(TelaPix), findsNothing);
  });

  testWidgets('quem pagou e fechou o app recebe o plano ao abrir', (tester) async {
    final repo = RepositorioFalso()..situacaoDoPix = SituacaoPix.pago;
    await abrirApp(
      tester,
      repositorio: repo,
      preferencias: const {'tema': 'light', 'pix_pendente': 'p1'},
    );
    expect(find.textContaining('Plano ativado com sucesso!'), findsOneWidget);
  });

  test('avisa quando o plano pago por Pix está acabando', () {
    Assinatura ate(DateTime dia, {bool porPix = true}) => Assinatura(
      planoId: 'individual',
      periodo: Periodo.mensal,
      cancelada: false,
      deTeste: !porPix,
      porPix: porPix,
      inicio: agoraFixo,
      validaAte: dia,
    );
    expect(ate(DateTime(2025, 11, 26)).acabando(agoraFixo), isTrue);
    expect(ate(DateTime(2025, 12, 20)).acabando(agoraFixo), isFalse);
    expect(ate(DateTime(2025, 11, 26), porPix: false).acabando(agoraFixo), isFalse);
    expect(
      calcularAvisos(
        mesAtual: ResumoMes(mes: agoraFixo, receitas: 0, despesas: 0),
        ultimoLancamento: agoraFixo,
        agora: agoraFixo,
        avisarGastos: true,
        avisarSemLancamentos: true,
        planoAcabando: true,
      ),
      [Aviso.planoAcabando],
    );
  });
}
