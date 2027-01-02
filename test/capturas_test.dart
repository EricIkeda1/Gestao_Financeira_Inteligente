@Tags(['capturas'])
library;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gestao_financeira_inteligente/dados/modelos.dart';
import 'package:gestao_financeira_inteligente/dados/recursos_pro.dart';
import 'package:gestao_financeira_inteligente/main.dart';
import 'package:gestao_financeira_inteligente/telas/formulario.dart';

import 'package:material_ui/material_ui.dart';

import 'apoio.dart';

/// Fotografa as telas nos dois modos, com os mesmos dados do desenho original.
void main() {
  setUpAll(carregarFontes);

  for (final modo in ['dark', 'light']) {
    Future<void> foto(String nome) => expectLater(
      find.byType(AppFinanceiro),
      matchesGoldenFile('../docs/telas/${nome}_$modo.png'),
    );

    testWidgets('capturas $modo', (tester) async {
      await abrirApp(tester, preferencias: {'tema': modo});
      await foto('1_inicio');

      await tester.tap(find.byTooltip('Adicionar'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ListTile, 'Despesa'));
      await tester.pumpAndSettle();
      await foto('2_despesa');
      await tester.tap(find.byTooltip('Voltar').last);
      await tester.pumpAndSettle();
      expect(find.byType(TelaFormulario), findsNothing);

      await tester.tap(find.text('Movimentos').last);
      await tester.pumpAndSettle();
      await foto('3_movimentos');

      await tester.tap(find.text('Relatórios').last);
      await tester.pumpAndSettle();
      await foto('4_relatorios');
      await tester.tap(find.text('Categorias'));
      await tester.pumpAndSettle();
      await foto('6_categorias');
      await tester.tap(find.text('Evolução'));
      await tester.pumpAndSettle();
      await foto('7_evolucao');

      await tester.tap(find.text('Mais'));
      await tester.pumpAndSettle();
      await foto('5_opcoes');
      await tester.drag(find.byType(ListView).last, const Offset(0, -900));
      await tester.pumpAndSettle();
      await foto('5b_opcoes_fim');
      await tester.ensureVisible(find.text('Planos e assinatura'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Planos e assinatura'));
      await tester.pumpAndSettle();
      await foto('9_planos');
      await tester.tap(find.text('Escolher plano PRO'));
      await tester.pumpAndSettle();
      await foto('9b_escolher_plano');
      await tester.tap(find.byTooltip('Voltar').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Carteira compartilhada'));
      await tester.pumpAndSettle();
      await foto('9c_carteira_compartilhada');
      await tester.tap(find.byTooltip('Voltar').last);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Voltar').last);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Minha conta'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Minha conta'));
      await tester.pumpAndSettle();
      await foto('10_minha_conta');
      await tester.tap(find.byTooltip('Voltar').last);
      await tester.pumpAndSettle();
      await tester.drag(find.byType(ListView).last, const Offset(0, 3000));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Transferências'));
      await tester.pumpAndSettle();
      await foto('8_transferencias');
    });

    testWidgets('capturas do PRO $modo', (tester) async {
      final repo = RepositorioFalso()..assinarFamilia();
      await abrirApp(tester, preferencias: {'tema': modo}, repositorio: repo);
      await foto('11_plano_ativado');
      await tester.tap(find.text('Gerenciar assinatura'));
      await tester.pumpAndSettle();
      await foto('12_minha_assinatura');
      await tester.tap(find.byTooltip('Voltar').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Mais'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.text('Minhas carteiras'), 200);
      await tester.pumpAndSettle();
      await foto('13_opcoes_pro');
      await tester.tap(find.text('Minhas carteiras'));
      await tester.pumpAndSettle();
      await foto('14_minhas_carteiras');
      await tester.tap(find.byTooltip('Voltar').last);
      await tester.pumpAndSettle();
      const canal = MethodChannel('gestao/exportar');
      final mensagens = tester.binding.defaultBinaryMessenger
        ..setMockMethodCallHandler(canal, (_) async => ['whatsapp', 'drive', 'email']);
      addTearDown(() => mensagens.setMockMethodCallHandler(canal, null));
      await tester.ensureVisible(find.text('Exportar dados'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Exportar dados'));
      await tester.pumpAndSettle();
      await foto('15_exportar');
      await tester.tap(find.byTooltip('Voltar').last);
      await tester.pumpAndSettle();

      await repo.salvarMeta(
        Meta(nome: 'Viagem para a praia', icone: 'viagem', alvo: 300000, prazo: DateTime(2026, 5, 10)),
      );
      await repo.guardarNaMeta('m0', 85000, agoraFixo);
      await repo.salvarMeta(const Meta(nome: 'Celular novo', icone: 'celular', alvo: 180000));
      await repo.guardarNaMeta('m1', 180000, agoraFixo);
      for (final (tipo, nome, categoria, centavos) in [
        (Tipo.receita, 'Salário', 'salario', 350000),
        (Tipo.despesa, 'Aluguel', 'mercado', 90000),
      ]) {
        await repo.salvarAutomatica(
          Automatica(
            tipo: tipo,
            centavos: centavos,
            descricao: nome,
            categoriaId: categoria,
            frequencia: Frequencia.mensal,
            inicio: DateTime(2025, 12, 5),
          ),
        );
      }
      for (final (opcao, nome) in [
        ('Relatórios avançados', '16_relatorios_avancados'),
        ('Operações automáticas', '17_automaticas'),
        ('Metas e objetivos', '18_metas'),
      ]) {
        await tester.ensureVisible(find.text(opcao));
        await tester.pumpAndSettle();
        await tester.tap(find.text(opcao));
        await tester.pumpAndSettle();
        await foto(nome);
        if (opcao == 'Relatórios avançados') {
          await tester.tap(find.text('Mercado').last);
          await tester.pumpAndSettle();
          await foto('16b_categoria');
          await tester.tap(find.byTooltip('Voltar').last);
          await tester.pumpAndSettle();
        }
        await tester.tap(find.byTooltip('Voltar').last);
        await tester.pumpAndSettle();
      }
    });

    testWidgets('captura sem internet $modo', (tester) async {
      final repo = await abrirApp(tester, preferencias: {'tema': modo});
      repo.semInternet = true;
      await repo.salvarMovimento(
        Movimento(
          tipo: Tipo.despesa,
          centavos: 1250,
          descricao: 'Padaria',
          quando: agoraFixo,
          categoriaId: 'mercado',
        ),
      );
      await tester.pumpAndSettle();
      await foto('20_sem_internet');
    });

    testWidgets('captura do login $modo', (tester) async {
      await abrirApp(tester, preferencias: {'tema': modo}, logado: false);
      await foto('0_entrar');
      await tester.enterText(find.byType(TextFormField).first, 'eric@exemplo.com');
      await tester.tap(find.text('Criar agora'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField).at(2), 'Segredo1');
      await tester.pumpAndSettle();
      await foto('0b_criar_conta');
      await tester.tap(find.byTooltip('Voltar'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Esqueceu a senha?'));
      await tester.pumpAndSettle();
      await foto('0c_recuperar_senha');
    });
  }
}
