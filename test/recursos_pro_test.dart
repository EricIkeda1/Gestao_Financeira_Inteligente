import 'package:flutter_test/flutter_test.dart';
import 'package:gestao_financeira_inteligente/dados/modelos.dart';
import 'package:gestao_financeira_inteligente/dados/recursos_pro.dart';
import 'package:gestao_financeira_inteligente/telas/analise.dart';
import 'package:gestao_financeira_inteligente/telas/automaticas.dart';
import 'package:gestao_financeira_inteligente/telas/metas.dart';
import 'package:gestao_financeira_inteligente/telas/planos.dart';
import 'package:material_ui/material_ui.dart';

import 'apoio.dart';

String rs(String valor) => 'R\$\u00A0$valor';

void main() {
  setUpAll(carregarFontes);

  Future<void> tocar(WidgetTester tester, Finder alvo) async {
    await tester.ensureVisible(alvo);
    await tester.pumpAndSettle();
    await tester.tap(alvo);
    await tester.pumpAndSettle();
  }

  Future<RepositorioFalso> abrir(WidgetTester tester, String opcao, {bool pro = true}) async {
    final repo = RepositorioFalso();
    if (pro) repo.assinarFamilia();
    await abrirApp(tester, repositorio: repo);
    if (pro) await tocar(tester, find.text('Começar a usar'));
    await tester.tap(find.text('Mais'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text(opcao), 200);
    await tocar(tester, find.text(opcao));
    return repo;
  }

  testWidgets('no Gratuito, nenhum recurso do PRO abre', (tester) async {
    await abrir(tester, 'Relatórios avançados', pro: false);
    for (final opcao in [
      null,
      'Operações automáticas',
      'Metas e objetivos',
      'Exportar dados',
    ]) {
      if (opcao != null) await tocar(tester, find.text(opcao));
      expect(find.textContaining('Faz parte do PRO Individual'), findsOneWidget);
      expect(find.text('Ver planos'), findsOneWidget);
      expect(find.textContaining('Nova '), findsNothing);
      if (opcao != 'Exportar dados') {
        await tester.tap(find.byTooltip('Voltar').last);
        await tester.pumpAndSettle();
      }
    }
    await tester.tap(find.text('Ver planos'));
    await tester.pumpAndSettle();
    expect(find.byType(TelaPlanos), findsOneWidget);
    expect(find.text('Em breve'), findsNothing);
  });

  testWidgets('relatório avançado compara as categorias e abre uma', (tester) async {
    await abrir(tester, 'Relatórios avançados');
    expect(find.byType(TelaAnalise), findsOneWidget);
    // Novembro: 640 no mercado e 440 no transporte. Outubro: 1.980 no mercado.
    expect(find.text(rs('1.080,00')), findsOneWidget);
    expect(find.text('Transporte: ${rs('440,00')} a mais'), findsOneWidget);
    expect(find.text('Mercado: ${rs('1.340,00')} a menos'), findsOneWidget);
    expect(find.text('-67,7%'), findsOneWidget);
    expect(find.text('novo'), findsOneWidget);
    await tocar(tester, find.text('Mercado'));
    expect(find.byType(TelaAnaliseCategoria), findsOneWidget);
    expect(find.text('Média por mês'), findsOneWidget);
    // Julho a outubro; novembro está em andamento.
    expect(find.text(rs('2.495,00')), findsOneWidget);
    await tester.ensureVisible(find.text('Maiores lançamentos'));
    expect(find.text('Compras do mês'), findsNWidgets(2));
  });

  testWidgets('cria, pausa e exclui uma operação automática', (tester) async {
    final repo = await abrir(tester, 'Operações automáticas');
    expect(find.textContaining('Nada automático ainda'), findsOneWidget);
    await tester.tap(find.text('Nova operação'));
    await tester.pumpAndSettle();
    await tocar(tester, find.text('Salvar'));
    expect(find.text('Informe um valor.'), findsOneWidget);
    expect(repo.listaDeAutomaticas, isEmpty);

    await tester.enterText(find.byType(TextField).at(0), '90000');
    await tocar(tester, find.text('Escolha uma categoria'));
    await tocar(tester, find.text('Mercado').last);
    await tester.enterText(find.byType(TextField).at(1), 'Aluguel');
    await tester.enterText(find.byType(TextField).at(2), '12');
    await tocar(tester, find.text('Salvar'));
    final criada = repo.listaDeAutomaticas.single;
    expect((criada.tipo, criada.centavos, criada.vezes), (Tipo.despesa, 90000, 12));
    expect((criada.frequencia, criada.inicio), (Frequencia.mensal, DateTime(2025, 11, 23)));
    expect(find.byType(TelaAutomatica), findsNothing);
    expect(find.text('Todo mês • faltam 12'), findsOneWidget);
    expect(find.text(rs('900,00')), findsOneWidget);

    await tocar(tester, find.text('Aluguel'));
    await tocar(tester, find.text('Pausar'));
    expect(find.text('Pausada'), findsOneWidget);
    expect(find.text(rs('900,00')), findsNothing);
    await tocar(tester, find.text('Aluguel'));
    await tester.tap(find.byTooltip('Excluir'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Excluir'));
    await tester.pumpAndSettle();
    expect(repo.listaDeAutomaticas, isEmpty);
  });

  testWidgets('avisa quando as automáticas do dia entram', (tester) async {
    final repo = await abrirApp(tester);
    repo
      ..lancadasAgora = 2
      ..atualizar();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('2 operações automáticas foram lançadas.'), findsOneWidget);
    expect(repo.lancadasAgora, 0);
    await tester.pumpAndSettle();
  });

  testWidgets('cria uma meta, guarda, retira e conquista', (tester) async {
    await abrir(tester, 'Metas e objetivos');
    await tester.tap(find.text('Nova meta'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(0), 'Viagem');
    await tester.enterText(find.byType(TextField).at(1), '100000');
    await tocar(tester, find.text('Salvar'));
    expect(find.text('${rs('0,00')} de ${rs('1.000,00')}'), findsOneWidget);
    expect(find.text('Faltam ${rs('1.000,00')}'), findsOneWidget);

    await tocar(tester, find.text('Viagem'));
    expect(find.byType(TelaMeta), findsOneWidget);
    Future<void> mover(String botao, String valor) async {
      await tocar(tester, find.text(botao));
      await tester.enterText(find.byType(TextField), valor);
      await tocar(tester, find.text('Confirmar'));
    }

    await mover('Guardar', '40000');
    expect(find.text(rs('400,00')), findsOneWidget);
    await mover('Retirar', '50000');
    expect(find.text('Você guardou ${rs('400,00')}.'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '10000');
    await tocar(tester, find.text('Confirmar'));
    expect(find.text(rs('300,00')), findsOneWidget);
    await mover('Guardar', '70000');
    expect(find.text('Meta conquistada! 🎉'), findsOneWidget);
  });

  testWidgets('os recursos do PRO cabem em tela pequena com letra grande', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final repo = RepositorioFalso()..assinarFamilia();
    await repo.salvarMeta(
      Meta(nome: 'Uma viagem bem longa', icone: 'viagem', alvo: 123456789, prazo: DateTime(2026, 5)),
    );
    await repo.salvarAutomatica(
      Automatica(
        tipo: Tipo.despesa,
        centavos: 123456789,
        descricao: 'Uma descrição bem comprida',
        categoriaId: 'mercado',
        frequencia: Frequencia.quinzenal,
        inicio: DateTime(2025, 12),
        vezes: 5,
      ),
    );
    await abrirApp(tester, repositorio: repo, tela: const Size(320, 640));
    await tocar(tester, find.text('Começar a usar'));
    final navegador = tester.state<NavigatorState>(find.byType(Navigator).first);
    for (final tela in [
      const TelaAnalise(),
      TelaAnaliseCategoria(
        id: 'mercado',
        nome: 'Mercado',
        icone: 'carrinho',
        tipo: Tipo.despesa,
        mes: DateTime(2025, 11),
        anual: false,
      ),
      const TelaAutomaticas(),
      TelaAutomatica(automatica: repo.listaDeAutomaticas.single),
      const TelaMetas(),
      const TelaMeta(id: 'm0'),
    ]) {
      navegador.push(MaterialPageRoute<void>(builder: (_) => tela)).ignore();
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: '$tela');
      navegador.pop();
      await tester.pumpAndSettle();
    }
  });
}
