import 'package:flutter_test/flutter_test.dart';
import 'package:gestao_financeira_inteligente/dados/erros.dart';
import 'package:gestao_financeira_inteligente/dados/modelos.dart';
import 'package:gestao_financeira_inteligente/telas/formulario.dart';
import 'package:gestao_financeira_inteligente/telas/inicio.dart';
import 'package:gestao_financeira_inteligente/telas/movimentos.dart';
import 'package:material_ui/material_ui.dart';

import 'apoio.dart';

String rs(String valor) => 'R\$\u00A0$valor';

void main() {
  setUpAll(carregarFontes);

  testWidgets('Início mostra os totais do mês', (tester) async {
    await abrirApp(tester);
    expect(find.text('Olá, Eric! 👋'), findsOneWidget);
    expect(find.text(rs('7.495,00')), findsOneWidget);
    expect(find.text(rs('1.080,00')), findsOneWidget);
    expect(find.text(rs('6.415,00')), findsOneWidget);
    await tester.tap(find.byTooltip('Mês anterior'));
    await tester.pumpAndSettle();
    expect(find.text('Outubro 2025'), findsOneWidget);
    expect(find.text(rs('6.100,00')), findsOneWidget);
  });

  testWidgets('adiciona uma despesa e atualiza o Início', (tester) async {
    final repo = await abrirApp(tester);
    await tester.tap(find.byTooltip('Adicionar'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ListTile, 'Despesa'));
    await tester.pumpAndSettle();
    expect(find.text('Adicionar despesa'), findsOneWidget);
    expect(find.text('23/Nov/2025'), findsOneWidget);
    expect(find.text('19:06'), findsOneWidget);

    final salvar = find.widgetWithText(FilledButton, 'Salvar');
    await tester.ensureVisible(salvar);
    await tester.tap(salvar);
    await tester.pumpAndSettle();
    expect(find.text('Informe um valor.'), findsOneWidget);
    expect(find.text('Escolha uma categoria.'), findsOneWidget);

    await tester.enterText(find.byType(TextField).first, '12345');
    await tester.tap(find.text('Escolha uma categoria'));
    await tester.pumpAndSettle();
    expect(find.text('Vendas'), findsNothing);
    await tester.tap(find.text('Mercado').last);
    await tester.pumpAndSettle();
    await tester.ensureVisible(salvar);
    await tester.tap(salvar);
    await tester.pumpAndSettle();

    expect(repo.itens.last.centavos, 12345);
    expect(repo.itens.last.tipo, Tipo.despesa);
    expect(find.text(rs('1.203,45')), findsOneWidget);
  });

  testWidgets('erro ao salvar mantém o que foi digitado', (tester) async {
    final repo = await abrirApp(tester);
    await tester.ensureVisible(find.text('Notebook Lenovo i5 usado'));
    await tester.tap(find.text('Notebook Lenovo i5 usado'));
    await tester.pumpAndSettle();
    expect(find.text('Editar receita'), findsOneWidget);
    repo.falharCom = const ErroApp(Falha.semConexao);
    await tester.tap(find.widgetWithText(FilledButton, 'Salvar'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Sem conexão'), findsOneWidget);
    expect(find.byType(TelaFormulario), findsOneWidget);
    expect(find.text('1.863,00'), findsOneWidget);
  });

  testWidgets('Movimentos agrupa por dia, filtra, busca e exclui', (tester) async {
    final repo = await abrirApp(tester);
    await tester.tap(find.text('Ver todos'));
    await tester.pumpAndSettle();
    final tela = find.byType(TelaMovimentos);
    Finder na(String texto) => find.descendant(of: tela, matching: find.text(texto));
    expect(na('Hoje • 23 de novembro'), findsOneWidget);
    expect(na('Ontem • 22 de novembro'), findsOneWidget);

    await tester.tap(na('Despesas'));
    await tester.pumpAndSettle();
    expect(na('Hoje • 23 de novembro'), findsNothing);
    expect(na('Compras do mês'), findsOneWidget);

    await tester.tap(na('Todos'));
    await tester.tap(find.byTooltip('Buscar'));
    await tester.pumpAndSettle();
    await tester.enterText(find.descendant(of: tela, matching: find.byType(TextField)), 'ssd');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(na('Transferir SSD do Pc antigo'), findsOneWidget);
    expect(na('Compras do mês'), findsNothing);

    await tester.tap(na('Transferir SSD do Pc antigo'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Excluir'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Excluir'));
    await tester.pumpAndSettle();
    expect(repo.itens.any((m) => m.descricao.contains('SSD')), isFalse);
    expect(na('Nenhum lançamento encontrado.'), findsOneWidget);
  });

  testWidgets('lista longa carrega por partes', (tester) async {
    final repo = RepositorioFalso(comDados: false);
    for (var i = 0; i < 120; i++) {
      repo.itens.add(
        Movimento(
          id: '$i',
          tipo: Tipo.receita,
          centavos: 100,
          descricao: 'item $i',
          quando: agoraFixo.subtract(Duration(hours: i * 7)),
          categoriaId: 'vendas',
        ),
      );
    }
    await abrirApp(tester, repositorio: repo);
    await tester.tap(find.text('Ver todos'));
    await tester.pumpAndSettle();
    await tester.dragUntilVisible(
      find.text('item 119'),
      find.byType(ListView).last,
      const Offset(0, -500),
      maxIteration: 100,
    );
    expect(find.text('item 119'), findsOneWidget);
  });

  testWidgets('Relatórios: as três visões abrem', (tester) async {
    await abrirApp(tester);
    await tester.tap(find.text('Relatórios').last);
    await tester.pumpAndSettle();
    expect(find.text('(87,4%)'), findsOneWidget);
    expect(find.text('8K'), findsOneWidget);
    await tester.tap(find.text('Categorias'));
    await tester.pumpAndSettle();
    expect(find.text('59,3%'), findsOneWidget);
    await tester.tap(find.text('Evolução'));
    await tester.pumpAndSettle();
    expect(find.text('- ${rs('450,00')}'), findsOneWidget);
  });

  testWidgets('Opções: idioma, moeda e sair', (tester) async {
    await abrirApp(tester);
    await tester.tap(find.text('Mais'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Formato de moeda'));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Dólar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Idioma'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('English'));
    await tester.pumpAndSettle();
    expect(find.text('Edit categories'), findsOneWidget);
    await tester.voltar();
    expect(find.text('US\$\u00A07,495.00'), findsOneWidget);
    await tester.tap(find.text('More'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Sign out'), 200);
    await tester.ensureVisible(find.text('Sign out'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sign out'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Sign out'));
    await tester.pumpAndSettle();
    expect(find.text('Sign in to your account'), findsOneWidget);
  });

  testWidgets('faz só as consultas necessárias', (tester) async {
    final repo = await abrirApp(tester);
    expect(repo.buscas, 2, reason: 'Início no mês atual');

    await tester.tap(find.text('Ver todos'));
    await tester.pumpAndSettle();
    expect(repo.buscas, 3, reason: 'abrir Movimentos não recarrega o Início');

    repo.atualizar();
    await tester.pumpAndSettle();
    expect(repo.buscas, 4, reason: 'só a aba visível recarrega');

    await tester.tap(find.text('Início'));
    await tester.pumpAndSettle();
    expect(repo.buscas, 6, reason: 'o Início se atualiza ao voltar');
    await tester.tap(find.text('Ver todos'));
    await tester.pumpAndSettle();
    expect(repo.buscas, 6, reason: 'sem mudança, não busca de novo');
  });

  testWidgets('troca de aba e abertura de tela são animadas', (tester) async {
    await abrirApp(tester);
    double opacidade(Type tela) => tester
        .widget<FadeTransition>(
          find.ancestor(of: find.byType(tela), matching: find.byType(FadeTransition)).first,
        )
        .opacity
        .value;

    await tester.tap(find.text('Ver todos'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    // No meio do caminho, a aba que sai e a que entra aparecem juntas.
    expect(find.byType(TelaInicio), findsOneWidget);
    expect(opacidade(TelaMovimentos), inExclusiveRange(0, 1));
    await tester.pumpAndSettle();
    expect(find.byType(TelaInicio), findsNothing);
    expect(opacidade(TelaMovimentos), 1);

    await tester.tap(find.text('Notebook Lenovo i5 usado'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));
    expect(opacidade(TelaFormulario), inExclusiveRange(0, 1));
    await tester.pumpAndSettle();
    expect(opacidade(TelaFormulario), 1);
  });

  testWidgets('com animações desativadas, a aba troca na hora', (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(
      disableAnimations: true,
    );
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await abrirApp(tester);
    await tester.tap(find.text('Ver todos'));
    await tester.pump();
    expect(find.byType(TelaInicio), findsNothing);
    expect(find.byType(TelaMovimentos), findsOneWidget);
  });

  testWidgets('Planos informa sem cobrar e Minha conta muda o nome', (tester) async {
    await abrirApp(tester);
    await tester.tap(find.text('Mais'));
    await tester.pumpAndSettle();
    expect(find.text('Assinatura'), findsOneWidget);

    await tester.ensureVisible(find.text('Planos e assinatura'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Planos e assinatura'));
    await tester.pumpAndSettle();
    expect(find.text('Seu plano hoje: Gratuito'), findsOneWidget);
    expect(find.text('Em breve: recursos planejados'), findsOneWidget);

    await tester.tap(find.text('Escolher plano PRO'));
    await tester.pumpAndSettle();
    expect(find.textContaining(rs('9,90')), findsOneWidget);
    expect(find.textContaining(rs('14,90')), findsOneWidget);

    // A cápsula desliza e o preço corre até o novo valor.
    final capsula = find.byKey(const ValueKey('capsula-periodo'));
    final inicio = tester.getTopLeft(capsula).dx;
    await tester.tap(find.text('Anual'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 160));
    final meio = tester.getTopLeft(capsula).dx;
    expect(find.textContaining(rs('9,90')), findsNothing);
    expect(find.textContaining(rs('7,92')), findsNothing);
    await tester.pumpAndSettle();
    expect(meio, inExclusiveRange(inicio, tester.getTopLeft(capsula).dx));
    expect(find.textContaining(rs('7,92')), findsOneWidget);
    expect(find.text('${rs('95,04')} por ano'), findsOneWidget);
    expect(find.text('${rs('143,04')} por ano'), findsOneWidget);
    await tester.tap(find.text('PRO Individual'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Assinar agora'));
    await tester.pumpAndSettle();
    expect(find.textContaining('O PRO Individual ainda não está à venda'), findsOneWidget);
    await tester.tap(find.text('Entendi'));
    await tester.pumpAndSettle();
    await tester.voltar();

    await tester.ensureVisible(find.text('Carteira compartilhada'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Carteira compartilhada'));
    await tester.pumpAndSettle();
    expect(find.text('Participantes (1/5)'), findsOneWidget);
    await tester.tap(find.byTooltip('Convidar pessoa'));
    await tester.pumpAndSettle();
    expect(find.text('Convites em breve'), findsOneWidget);
    await tester.tap(find.text('Entendi'));
    await tester.pumpAndSettle();
    await tester.voltar();
    await tester.voltar();

    await tester.scrollUntilVisible(find.text('Minha conta'), 200);
    await tester.ensureVisible(find.text('Minha conta'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Minha conta'));
    await tester.pumpAndSettle();
    expect(find.text('EI'), findsOneWidget);
    expect(find.text('eric@exemplo.com'), findsOneWidget);
    await tester.tap(find.text('Nome'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Yuji Ikeda');
    await tester.tap(find.widgetWithText(FilledButton, 'Salvar'));
    await tester.pumpAndSettle();
    expect(find.text('YI'), findsOneWidget);

    await tester.tap(find.text('Trocar senha'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Trocar senha'));
    await tester.pumpAndSettle();
    expect(find.text('Digite a senha atual.'), findsOneWidget);
    expect(find.text('Use pelo menos 8 caracteres.'), findsOneWidget);
  });

  testWidgets('Deletar conta exige confirmação e senha, e volta ao login', (tester) async {
    final repo = await abrirApp(tester);
    await tester.tap(find.text('Mais'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Minha conta'), 200);
    await tester.ensureVisible(find.text('Minha conta'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Minha conta'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Deletar conta'));
    await tester.pumpAndSettle();

    final deletar = find.widgetWithText(FilledButton, 'Deletar para sempre');
    expect(tester.widget<FilledButton>(deletar).onPressed, isNull);
    await tester.tap(find.byType(CheckboxListTile));
    await tester.pumpAndSettle();
    await tester.tap(deletar);
    await tester.pumpAndSettle();
    expect(find.text('Digite sua senha.'), findsOneWidget);
    expect(repo.usuarioExcluido, isFalse);

    await tester.enterText(find.byType(TextField), 'segredo123');
    repo.falharCom = const ErroApp(Falha.semConexao);
    await tester.tap(deletar);
    await tester.pumpAndSettle();
    expect(find.textContaining('Sem conexão'), findsOneWidget);
    expect(repo.usuarioExcluido, isFalse);

    repo.falharCom = null;
    await tester.tap(deletar);
    await tester.pumpAndSettle();
    expect(repo.usuarioExcluido, isTrue);
    expect(find.text('Entre na sua conta'), findsOneWidget);
    expect(find.text('Conta deletada.'), findsOneWidget);
  });

  testWidgets('erro ao carregar oferece nova tentativa', (tester) async {
    final repo = RepositorioFalso()..falharCom = const ErroApp(Falha.semConexao);
    await abrirApp(tester, repositorio: repo);
    expect(find.textContaining('Sem conexão'), findsOneWidget);
    repo.falharCom = null;
    await tester.tap(find.text('Tentar de novo'));
    await tester.pumpAndSettle();
    expect(find.text('Olá, Eric! 👋'), findsOneWidget);
  });

  testWidgets('login valida os campos', (tester) async {
    await abrirApp(tester, logado: false);
    await tester.tap(find.text('Não tem conta? Criar agora'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Criar conta'));
    await tester.pumpAndSettle();
    expect(find.text('Diga seu nome.'), findsOneWidget);
    expect(find.text('Digite um e-mail válido.'), findsOneWidget);
    expect(find.text('A senha tem pelo menos 8 caracteres.'), findsOneWidget);
  });

  testWidgets('tela pequena com letra grande não estoura', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await abrirApp(tester, tela: const Size(320, 640));
    for (final aba in ['Movimentos', 'Relatórios']) {
      await tester.tap(find.text(aba).last);
      await tester.pumpAndSettle();
    }
    await tester.tap(find.text('Categorias'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mais'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Transferências'));
    await tester.pumpAndSettle();
    await tester.voltar();

    await tester.scrollUntilVisible(find.text('Planos e assinatura'), 200);
    await tester.ensureVisible(find.text('Planos e assinatura'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Planos e assinatura'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Escolher plano PRO'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Anual'));
    await tester.pumpAndSettle();
    await tester.voltar();
    await tester.ensureVisible(find.text('Carteira compartilhada'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Carteira compartilhada'));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView).last, const Offset(0, -900));
    await tester.pumpAndSettle();
  });
}

extension on WidgetTester {
  Future<void> voltar() async {
    await tap(find.byIcon(Icons.arrow_back_rounded).last);
    await pumpAndSettle();
  }
}
