import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gestao_financeira_inteligente/dados/atualizacao.dart';
import 'package:gestao_financeira_inteligente/dados/erros.dart';
import 'package:gestao_financeira_inteligente/dados/modelos.dart';
import 'package:gestao_financeira_inteligente/dados/pro.dart';
import 'package:gestao_financeira_inteligente/importacao/arquivo.dart';
import 'package:gestao_financeira_inteligente/telas/entrar.dart';
import 'package:gestao_financeira_inteligente/telas/formulario.dart';
import 'package:gestao_financeira_inteligente/telas/importar.dart';
import 'package:gestao_financeira_inteligente/telas/inicio.dart';
import 'package:gestao_financeira_inteligente/telas/movimentos.dart';
import 'package:gestao_financeira_inteligente/widgets/regras_da_senha.dart';
import 'package:http/http.dart' as http;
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
    expect(find.text('+55,7%'), findsOneWidget);
    await tester.tap(find.text('+55,7%'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Saldo comparado com outubro 2025'), findsOneWidget);
    await tester.pumpAndSettle(const Duration(seconds: 2));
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
    await tester.ensureVisible(find.text('Venda da bicicleta'));
    await tester.tap(find.text('Venda da bicicleta'));
    await tester.pumpAndSettle();
    expect(find.text('Editar receita'), findsOneWidget);
    repo.falharCom = const ErroApp(Falha.semConexao);
    await tester.tap(find.widgetWithText(FilledButton, 'Salvar'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Sem conexão'), findsOneWidget);
    expect(find.byType(TelaFormulario), findsOneWidget);
    expect(find.text('650,00'), findsOneWidget);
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
    await tester.enterText(find.descendant(of: tela, matching: find.byType(TextField)), 'aula');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(na('Aula particular'), findsOneWidget);
    expect(na('Compras do mês'), findsNothing);

    await tester.tap(na('Aula particular'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Excluir'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Excluir'));
    await tester.pumpAndSettle();
    expect(repo.itens.any((m) => m.descricao.contains('Aula')), isFalse);
    expect(na('Nenhum lançamento encontrado.'), findsOneWidget);
  });

  testWidgets('puxar Movimentos busca o que outra pessoa lançou', (tester) async {
    final repo = await abrirApp(tester);
    await tester.tap(find.text('Ver todos'));
    await tester.pumpAndSettle();
    repo.aindaNoBanco.add(
      Movimento(
        id: 'outra',
        tipo: Tipo.despesa,
        centavos: 1000,
        descricao: 'Feira da semana',
        quando: agoraFixo,
        categoriaId: 'mercado',
      ),
    );
    final lista = find.descendant(
      of: find.byType(TelaMovimentos),
      matching: find.byType(ListView),
    );
    await tester.fling(lista.last, const Offset(0, 400), 1000);
    await tester.pumpAndSettle();
    expect(
      find.descendant(of: find.byType(TelaMovimentos), matching: find.text('Feira da semana')),
      findsOneWidget,
    );

    repo.falharCom = const ErroApp(Falha.semConexao);
    await tester.fling(lista.last, const Offset(0, 400), 1000);
    await tester.pumpAndSettle();
    expect(find.textContaining('Sem conexão'), findsOneWidget);
    expect(find.text('Feira da semana'), findsWidgets, reason: 'a lista continua na tela');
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

  testWidgets('Relatórios por ano: totais, categorias e comparação', (tester) async {
    await abrirApp(tester);
    await tester.tap(find.text('Relatórios').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Novembro 2025'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Por ano'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('2025'));
    await tester.pumpAndSettle();
    expect(find.text('Por ano'), findsNothing);
    expect(find.text('2025'), findsWidgets);
    // Receitas e despesas de julho a novembro.
    expect(find.text(rs('26.495,00')), findsWidgets);
    expect(find.text(rs('11.060,00')), findsOneWidget);
    expect(find.text(rs('15.435,00')), findsOneWidget);
    expect(find.text(rs('1.005,45')), findsOneWidget, reason: 'despesas divididas por 11 meses');
    // Com o ano escolhido, o gráfico mostra anos, e não meses.
    expect(find.text('Evolução anual'), findsOneWidget);
    expect(find.text('2021'), findsOneWidget);
    expect(find.text('Nov'), findsNothing);

    await tester.tap(find.text('Categorias'));
    await tester.pumpAndSettle();
    expect(find.text(rs('10.620,00')), findsOneWidget, reason: 'Mercado no ano');

    await tester.tap(find.text('Evolução'));
    await tester.pumpAndSettle();
    expect(find.text('Saldo de cada ano'), findsOneWidget);
    expect(find.text('2021'), findsWidgets);
    expect(find.text(rs('15.435,00')), findsOneWidget);

    await tester.tap(find.byTooltip('Ano anterior'));
    await tester.pumpAndSettle();
    expect(find.text('2020'), findsWidgets);
    await tester.tap(find.text('2024').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Por mês'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mar'));
    await tester.pumpAndSettle();
    expect(find.text('Março 2024'), findsWidgets);
    await tester.tap(find.byTooltip('Mês anterior'));
    await tester.pumpAndSettle();
    expect(find.text('Fevereiro 2024'), findsWidgets);
  });

  testWidgets('trocar de período anima o gráfico até os novos valores', (tester) async {
    await abrirApp(tester);
    await tester.tap(find.text('Relatórios').last);
    await tester.pumpAndSettle();
    expect(find.text(rs('7.495,00')), findsWidgets);
    await tester.tap(find.byTooltip('Mês anterior'));
    // Um quadro para buscar os dados, um para começar e outro no meio do caminho.
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));
    // Nem o valor antigo, nem o novo.
    expect(find.text(rs('7.495,00')), findsNothing);
    expect(find.text(rs('6.100,00')), findsNothing);
    await tester.pumpAndSettle();
    expect(find.text(rs('6.100,00')), findsWidgets);
    expect(find.text('Saldo do mês'), findsOneWidget);
  });

  testWidgets('arrastar para o lado troca de tela, na ordem do menu', (tester) async {
    await abrirApp(tester);
    final titulo = find.descendant(of: find.byType(AppBar), matching: find.byType(Text));
    Future<void> arrastar(double x, {double y = 0}) async {
      await tester.dragFrom(const Offset(195, 420), Offset(x, y));
      await tester.pumpAndSettle();
    }

    await arrastar(-60);
    expect(find.text('Olá, Eric! 👋'), findsOneWidget, reason: 'arraste curto volta');
    await arrastar(180);
    expect(find.text('Olá, Eric! 👋'), findsOneWidget, reason: 'não há nada à esquerda');
    await arrastar(30, y: -200);
    expect(find.byType(TelaInicio), findsOneWidget, reason: 'rolar a tela não troca');

    await arrastar(-180);
    expect(find.byType(TelaInicio), findsNothing);
    expect(titulo, findsWidgets);
    expect(tester.widget<Text>(titulo.first).data, 'Movimentos');
    await arrastar(-180);
    expect(tester.widget<Text>(titulo.first).data, 'Relatórios');

    // Depois da última vem o Mais, e dele dá para voltar arrastando.
    await arrastar(-180);
    expect(find.text('Importar dados'), findsOneWidget);
    await arrastar(180);
    expect(find.text('Importar dados'), findsNothing);
    expect(tester.widget<Text>(titulo.first).data, 'Relatórios');

    // Um movimento rápido e curto também troca.
    await tester.flingFrom(const Offset(150, 420), const Offset(70, 0), 1200);
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(titulo.first).data, 'Movimentos');
    await arrastar(180);
    expect(find.byType(TelaInicio), findsOneWidget);
  });

  testWidgets('com o dedo na tela, a vizinha aparece ao lado', (tester) async {
    await abrirApp(tester);
    final dedo = await tester.startGesture(const Offset(300, 420));
    await dedo.moveBy(const Offset(-30, 0));
    await dedo.moveBy(const Offset(-100, 0));
    await tester.pump();
    expect(find.byType(TelaInicio), findsOneWidget);
    expect(find.byType(TelaMovimentos), findsOneWidget);
    final distancia =
        tester.getTopLeft(find.byType(TelaMovimentos)).dx -
        tester.getTopLeft(find.byType(TelaInicio)).dx;
    expect(distancia, moreOrLessEquals(390, epsilon: 1));
    await dedo.moveBy(const Offset(120, 0));
    await dedo.up();
    await tester.pumpAndSettle();
    expect(find.byType(TelaMovimentos), findsNothing);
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
    expect(find.text('Forgot password?'), findsOneWidget);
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

    await tester.tap(find.text('Venda da bicicleta'));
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
    await tester.scrollUntilVisible(find.text('Planos e assinatura'), 200);
    expect(find.text('Assinatura'), findsOneWidget);

    await tester.ensureVisible(find.text('Planos e assinatura'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Planos e assinatura'));
    await tester.pumpAndSettle();
    expect(find.text('Seu plano hoje: Gratuito'), findsOneWidget);
    expect(find.text('Assinaturas em breve'), findsOneWidget);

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
    await tester.tap(find.text('Continuar'));
    await tester.pumpAndSettle();
    expect(find.text('Forma de pagamento'), findsOneWidget);
    expect(find.text('${rs('95,04')} por ano'), findsOneWidget);
    await tester.tap(find.text('Google Play'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Assinar agora'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Nada foi cobrado'), findsOneWidget);
    await tester.tap(find.text('Entendi'));
    await tester.pumpAndSettle();
    await tester.voltar();
    await tester.voltar();

    await tester.ensureVisible(find.text('Carteira compartilhada'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Carteira compartilhada'));
    await tester.pumpAndSettle();
    expect(find.text('Participantes (1/5)'), findsOneWidget);
    await tester.tap(find.byTooltip('Convidar pessoa'));
    await tester.pumpAndSettle();
    expect(find.text('Faz parte do PRO Família'), findsOneWidget);
    await tester.tap(find.text('Voltar'));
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
    expect(find.text('Gratuito'), findsOneWidget);
    await tester.tap(find.text('Nome'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Bia Lima');
    await tester.tap(find.widgetWithText(FilledButton, 'Salvar'));
    await tester.pumpAndSettle();
    expect(find.text('BL'), findsOneWidget);

    await tester.ensureVisible(find.text('Trocar senha'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Trocar senha'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Trocar senha'));
    await tester.pumpAndSettle();
    expect(find.text('Digite a senha atual.'), findsOneWidget);
    expect(find.text('A senha precisa ter todos os itens da lista.'), findsOneWidget);
  });

  testWidgets('PRO Família: comemora uma vez, convida, muda permissão e cancela', (tester) async {
    final repo = RepositorioFalso()..assinarFamilia();
    repo.participantes = [
      ...repo.participantes,
      const Pessoa(id: 'u2', nome: 'Mãe', papel: Papel.editor, dono: false, voce: false),
    ];
    await abrirApp(tester, repositorio: repo);
    expect(find.textContaining('Plano ativado com sucesso!'), findsOneWidget);
    expect(find.text('Você agora é PRO Família.'), findsOneWidget);
    await tester.tap(find.text('Começar a usar'));
    await tester.pumpAndSettle();
    repo.atualizar();
    await tester.pumpAndSettle();
    expect(find.textContaining('Plano ativado com sucesso!'), findsNothing);

    await tester.tap(find.text('Mais'));
    await tester.pumpAndSettle();
    Future<void> abrirOpcao(String nome) async {
      await tester.scrollUntilVisible(find.text(nome), 200);
      await tester.ensureVisible(find.text(nome));
      await tester.pumpAndSettle();
      await tester.tap(find.text(nome));
      await tester.pumpAndSettle();
    }

    await abrirOpcao('Carteira compartilhada');
    expect(find.text('Participantes (2/5)'), findsOneWidget);

    await tester.tap(find.text('Mãe'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mudar permissão'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Leitura'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Salvar'));
    await tester.pumpAndSettle();
    expect(repo.participantes.last.papel, Papel.leitura);
    expect(find.text('Leitura'), findsOneWidget);

    await tester.tap(find.byTooltip('Convidar pessoa'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Continuar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Administrador'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Gerar convite'));
    await tester.pumpAndSettle();
    expect(repo.papelDoConvite, Papel.admin);
    expect(find.text('ABCD-1234-EF56'), findsOneWidget);
    String? copiado;
    final mensageiro = tester.binding.defaultBinaryMessenger;
    mensageiro.setMockMethodCallHandler(SystemChannels.platform, (chamada) async {
      if (chamada.method == 'Clipboard.setData') {
        copiado = (chamada.arguments as Map)['text'] as String;
      }
      return null;
    });
    addTearDown(() => mensageiro.setMockMethodCallHandler(SystemChannels.platform, null));
    await tester.tap(find.text('Copiar convite'));
    await tester.pumpAndSettle();
    expect(find.text('Copiado!'), findsOneWidget);
    expect(copiado, contains('ABCD-1234-EF56'));
    await tester.tap(find.text('Concluir'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Mãe'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remover da carteira'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Remover'));
    await tester.pumpAndSettle();
    expect(find.text('Participantes (1/5)'), findsOneWidget);
    await tester.voltar();

    await abrirOpcao('Gerenciar assinatura');
    expect(find.text('Vale até 23/Dez/2025'), findsOneWidget);
    await tester.tap(find.text('Histórico de cobranças'));
    await tester.pumpAndSettle();
    expect(find.text('Nenhuma cobrança até agora.'), findsOneWidget);
    await tester.voltar();
    await tester.tap(find.text('Cancelar assinatura'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Cancelar assinatura'));
    await tester.pumpAndSettle();
    expect(find.text('Cancelada'), findsOneWidget);
  });

  testWidgets('plano mudado no banco aparece ao abrir as opções', (tester) async {
    final repo = await abrirApp(tester);
    repo.assinarFamilia();
    await tester.tap(find.text('Mais'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Plano ativado com sucesso!'), findsOneWidget);
    await tester.tap(find.text('Começar a usar'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Minha conta'), 200);
    await tester.ensureVisible(find.text('Minha conta'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Minha conta'));
    await tester.pumpAndSettle();
    expect(find.text('PRO Família (ativo)\nVale até 23/Dez/2025'), findsOneWidget);
  });

  testWidgets('versão nova aparece no sino, nas opções e na tela de atualização', (tester) async {
    await abrirApp(tester, atualizacao: atualizacaoDeTeste());
    await tester.tap(find.byTooltip('Avisos'));
    await tester.pumpAndSettle();
    // O instalador do Android não existe aqui: basta ver que foi chamado.
    var pediuPasta = false;
    final mensageiro = tester.binding.defaultBinaryMessenger;
    mensageiro.setMockMethodCallHandler(Atualizacao.canal, (chamada) async {
      pediuPasta = pediuPasta || chamada.method == 'pasta';
      throw PlatformException(code: 'teste');
    });
    addTearDown(() => mensageiro.setMockMethodCallHandler(Atualizacao.canal, null));
    await tester.tap(find.text('Nova versão do app: 1.0.20'));
    await tester.pumpAndSettle();
    expect(pediuPasta, isTrue, reason: 'o toque no aviso já começa a atualizar');
    expect(find.text('Nova versão disponível'), findsOneWidget);
    expect(find.text('Nova tela Início'), findsOneWidget);
    expect(find.text('Instalar'), findsOneWidget);
    expect(find.text('Baixar o arquivo'), findsOneWidget, reason: 'saída para quando falha');
    await tester.voltar();

    await tester.tap(find.text('Mais'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Nova versão disponível'), 200);
    expect(find.text('Toque para ver o que mudou na 1.0.20.'), findsOneWidget);
  });

  testWidgets('sem versão nova, o sino não avisa', (tester) async {
    await abrirApp(tester, atualizacao: atualizacaoDeTeste(instalada: 20));
    await tester.tap(find.byTooltip('Avisos'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Nova versão'), findsNothing);
    await tester.tapAt(const Offset(200, 40));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mais'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Atualização do app'), 200);
    await tester.ensureVisible(find.text('Atualização do app'));
    await tester.pumpAndSettle();
    expect(find.text('Versão 1.0.20'), findsOneWidget);
    await tester.tap(find.text('Atualização do app'));
    await tester.pumpAndSettle();
    expect(find.text('Seu app está atualizado'), findsOneWidget);
  });

  testWidgets('plano permanente não mostra data nem cancelamento', (tester) async {
    final repo = RepositorioFalso()..assinarFamilia(validaAte: DateTime(2099, 12, 31));
    await abrirApp(tester, repositorio: repo);
    await tester.tap(find.text('Gerenciar assinatura'));
    await tester.pumpAndSettle();
    expect(find.text('Permanente'), findsOneWidget);
    expect(find.text('Alterar plano'), findsOneWidget);
    expect(find.text('Cancelar assinatura'), findsNothing);
  });

  testWidgets('importar dados fica na seção Dados das opções, e não no botão +', (tester) async {
    await abrirApp(tester);
    await tester.tap(find.byTooltip('Adicionar'));
    await tester.pumpAndSettle();
    expect(find.text('Receita'), findsOneWidget);
    expect(find.text('Importar dados'), findsNothing);
    await tester.tapAt(const Offset(200, 60));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mais'));
    await tester.pumpAndSettle();
    expect(find.text('Dados'), findsOneWidget);
    await tester.tap(find.text('Importar dados'));
    await tester.pumpAndSettle();
    expect(find.text('Escolher arquivo'), findsOneWidget);
  });

  testWidgets('importa uma planilha, evita repetidos e desfaz', (tester) async {
    final repo = await abrirApp(tester);
    final antes = repo.itens.length;
    final arquivo = ArquivoRecebido(
      'gastos.csv',
      utf8.encode(
        'Data;Descrição;Valor;Categoria\n'
        '15/11/2025;Compras do mês;-640,00;Mercado\n'
        '16/11/2025;Feira;-55,00;Mercado\n'
        '17/11/2025;Pix recebido;80,00;\n',
      ),
    );
    final navegador = tester.state<NavigatorState>(find.byType(Navigator).first);
    unawaited(
      navegador.push(
        MaterialPageRoute<void>(builder: (_) => TelaImportar(escolher: () async => arquivo)),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Escolher arquivo'));
    await tester.pumpAndSettle();
    expect(find.text('3 lançamentos na planilha'), findsOneWidget);
    expect(find.textContaining('1 já estão na carteira'), findsOneWidget);
    // Nem tocando nele, nem em "Marcar todos", o repetido entra.
    await tester.ensureVisible(find.text('Compras do mês').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Compras do mês').last);
    await tester.pumpAndSettle();
    expect(find.text('Importar 2 lançamentos'), findsOneWidget);
    Future<void> marcarTodos() async {
      await tester.ensureVisible(find.text('Marcar todos'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Marcar todos'));
      await tester.pumpAndSettle();
    }

    await marcarTodos();
    expect(find.text('Importar 2 lançamentos'), findsNothing);
    await marcarTodos();
    await tester.tap(find.text('Importar 2 lançamentos'));
    await tester.pumpAndSettle();
    expect(repo.itens, hasLength(antes + 2));
    expect(find.text('gastos.csv'), findsOneWidget);

    // O mesmo arquivo de novo: nada a importar.
    await tester.tap(find.text('Escolher arquivo'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Tudo isto já está na carteira'), findsOneWidget);
    expect(find.text('Marcar todos'), findsNothing);
    expect(find.textContaining('Importar 3'), findsNothing);
    await tester.voltar();

    await tester.ensureVisible(find.byTooltip('Desfazer gastos.csv'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Desfazer gastos.csv'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Desfazer'));
    await tester.pumpAndSettle();
    expect(repo.itens, hasLength(antes));
    expect(find.text('gastos.csv'), findsNothing);
  });

  testWidgets('Minhas carteiras: limite do Gratuito e convite só de leitura', (tester) async {
    final repo = await abrirApp(tester);
    await tester.tap(find.text('Mais'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Minhas carteiras'), 200);
    await tester.ensureVisible(find.text('Minhas carteiras'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Minhas carteiras'));
    await tester.pumpAndSettle();
    expect(find.text('Carteira principal'), findsOneWidget);

    await tester.tap(find.byTooltip('Nova carteira'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Viagem');
    await tester.tap(find.widgetWithText(FilledButton, 'Salvar'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Seu plano não permite mais carteiras'), findsOneWidget);
    await tester.tapAt(const Offset(200, 60));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Entrar com código'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'errado');
    await tester.tap(find.text('Entrar na carteira'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Código inválido'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'ABCD');
    await tester.tap(find.text('Entrar na carteira'));
    await tester.pumpAndSettle();
    expect(find.text('Compartilhada com você • Leitura'), findsOneWidget);
    await tester.voltar();
    await tester.voltar();

    expect(find.text('Casa da Mãe'), findsOneWidget);
    await tester.tap(find.byTooltip('Adicionar'));
    await tester.pumpAndSettle();
    expect(find.text('O que você quer lançar?'), findsNothing);
    expect(repo.podeEditar, isFalse);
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
    await tester.ensureVisible(find.text('Deletar conta'));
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
    expect(find.byType(TelaEntrar), findsOneWidget);
    expect(find.text('Conta deletada.'), findsOneWidget);
  });

  Future<void> abrirMinhaConta(WidgetTester tester) async {
    await tester.tap(find.text('Mais'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Minha conta'), 200);
    await tester.ensureVisible(find.text('Minha conta'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Minha conta'));
    await tester.pumpAndSettle();
  }

  testWidgets('com plano permanente, Minha conta não mostra Deletar conta', (tester) async {
    final repo = RepositorioFalso()..assinarFamilia(validaAte: DateTime(2099, 12, 31));
    await abrirApp(tester, repositorio: repo);
    await tester.tap(find.text('Começar a usar'));
    await tester.pumpAndSettle();
    await abrirMinhaConta(tester);
    await tester.drag(find.byType(ListView).last, const Offset(0, -900));
    await tester.pumpAndSettle();
    expect(find.text('Trocar senha'), findsOneWidget);
    expect(find.text('Deletar conta'), findsNothing);
  });

  testWidgets('com plano em dia, avisa que só ele fica guardado', (tester) async {
    final repo = RepositorioFalso()..assinarFamilia();
    await abrirApp(tester, repositorio: repo);
    await tester.tap(find.text('Começar a usar'));
    await tester.pumpAndSettle();
    await abrirMinhaConta(tester);
    await tester.ensureVisible(find.text('Deletar conta'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Deletar conta'));
    await tester.pumpAndSettle();
    expect(find.textContaining('(PRO Família, até 23/Dez/2025)'), findsOneWidget);
    expect(find.textContaining('mesmo e-mail'), findsOneWidget);
  });

  testWidgets('quem volta com o mesmo e-mail vê que o plano voltou e os dados não', (tester) async {
    final repo = RepositorioFalso(comDados: false)
      ..assinarFamilia()
      ..planoDevolvido = true;
    await abrirApp(tester, repositorio: repo);
    expect(find.textContaining('Seu plano voltou!'), findsOneWidget);
    expect(find.textContaining('Vale até 23/Dez/2025'), findsOneWidget);
    expect(find.textContaining('foram apagados'), findsOneWidget);
    expect(find.textContaining('Plano ativado'), findsNothing);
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
    final entrar = find.widgetWithText(FilledButton, 'Entrar');
    await tester.ensureVisible(entrar);
    await tester.tap(entrar);
    await tester.pumpAndSettle();
    expect(find.text('Digite um e-mail válido.'), findsOneWidget);
    expect(find.text('Digite sua senha.'), findsOneWidget);
  });

  testWidgets('criar conta marca as regras da senha e confere a confirmação', (tester) async {
    await abrirApp(tester, logado: false);
    await tester.ensureVisible(find.text('Criar agora'));
    await tester.tap(find.text('Criar agora'));
    await tester.pumpAndSettle();
    final criar = find.widgetWithText(FilledButton, 'Criar conta');
    await tester.ensureVisible(criar);
    await tester.tap(criar);
    await tester.pumpAndSettle();
    expect(find.text('Diga seu nome.'), findsOneWidget);
    expect(find.text('Digite um e-mail válido.'), findsOneWidget);
    expect(find.text('A senha precisa ter todos os itens da lista.'), findsOneWidget);

    Finder marcadas() => find.descendant(
      of: find.byType(RegrasDaSenha),
      matching: find.byIcon(Icons.check_rounded),
    );
    expect(marcadas(), findsNothing);
    await tester.enterText(find.byType(TextFormField).at(2), 'segredo1');
    await tester.pump();
    expect(marcadas(), findsNWidgets(2));
    await tester.enterText(find.byType(TextFormField).at(2), 'Segredo1!');
    await tester.enterText(find.byType(TextFormField).at(3), 'Segredo1?');
    await tester.pump();
    expect(marcadas(), findsNWidgets(4));
    await tester.ensureVisible(criar);
    await tester.tap(criar);
    await tester.pumpAndSettle();
    expect(find.text('A senha precisa ter todos os itens da lista.'), findsNothing);
    expect(find.text('As senhas não são iguais.'), findsOneWidget);

    // O voltar do Android vai para o login, em vez de fechar o app.
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Esqueceu a senha?'), findsOneWidget);
  });

  testWidgets('recupera a senha em dois passos', (tester) async {
    await abrirApp(tester, logado: false);
    await tester.enterText(find.byType(TextFormField).first, 'eric@exemplo.com');
    await tester.tap(find.text('Esqueceu a senha?'));
    await tester.pumpAndSettle();
    expect(find.text('Recuperar sua senha'), findsOneWidget);
    expect(find.text('Não recebeu o e-mail?'), findsOneWidget);
    // O e-mail digitado no login já vem preenchido.
    await tester.tap(find.text('Enviar código'));
    await tester.pumpAndSettle();
    expect(find.text('Enviamos um código para eric@exemplo.com.'), findsOneWidget);
    final trocar = find.widgetWithText(FilledButton, 'Trocar senha');
    await tester.ensureVisible(trocar);
    await tester.tap(trocar);
    await tester.pumpAndSettle();
    expect(find.text('Digite o código.'), findsOneWidget);
    await tester.ensureVisible(find.text('Enviar outro código'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Enviar outro código'));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Enviamos outro código.'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Recuperar sua senha'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Esqueceu a senha?'), findsOneWidget);
  });

  testWidgets('entra com o Google só pela janela do Android', (tester) async {
    final google = GoogleFalso();
    await abrirApp(
      tester,
      logado: false,
      google: google,
      servidor: (r) => r.url.path.endsWith('/google')
          ? http.Response(
              jsonEncode({
                'email': 'eric@exemplo.com',
                'codigo': 'c',
                'perde_senha': true,
                'nome': 'Eric Ikeda',
                'foto': null,
              }),
              200,
            )
          : http.Response(
              jsonEncode({
                'user': {'name': 'Eric Ikeda', 'email': 'eric@exemplo.com', 'emailVerified': true},
              }),
              200,
              headers: {'set-cookie': 'x.session_token=a; Path=/'},
            ),
    );
    await tester.ensureVisible(find.text('Continuar com o Google'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Continuar com o Google'));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(google.abertos, isEmpty);
    expect(find.byType(TelaEntrar), findsNothing);
    expect(find.textContaining('A senha antiga deixou de valer'), findsOneWidget);
    await tester.pumpAndSettle();
  });

  testWidgets('se a janela não servir, entra com o Google por uma aba', (tester) async {
    final google = GoogleFalso();
    await abrirApp(
      tester,
      logado: false,
      google: google,
      servidor: (r) => r.url.path.endsWith('/google')
          ? http.Response('{}', 500)
          : r.url.path.endsWith('/sign-in/social')
          ? http.Response(
              jsonEncode({'url': 'https://accounts.google.com/x'}),
              200,
              headers: {'set-cookie': 'x.session_challange=d; Path=/'},
            )
          : http.Response(
              jsonEncode({
                'user': {'name': 'Eric Ikeda', 'email': 'eric@exemplo.com', 'emailVerified': true},
              }),
              200,
              headers: {'set-cookie': 'x.session_token=a; Path=/'},
            ),
    );
    await tester.ensureVisible(find.text('Criar agora'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Criar agora'));
    await tester.pumpAndSettle();
    expect(find.text('Cadastrar com o Google'), findsOneWidget);
    await tester.tap(find.byTooltip('Voltar'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Continuar com o Google'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Continuar com o Google'));
    await tester.pumpAndSettle();
    expect(google.abertos, hasLength(1));
    expect(find.byType(TelaEntrar), findsOneWidget);

    Future<void> voltar(String consulta) async {
      for (final estado in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(estado);
      }
      google.volta = Uri.parse('gestaofinanceira://entrar?$consulta');
      for (final estado in [
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(estado);
      }
      await tester.pumpAndSettle();
    }

    await voltar('error=account_not_linked');
    expect(find.textContaining('já tem uma conta com senha'), findsOneWidget);
    await voltar('error=invalid_code');
    expect(find.textContaining('(invalid_code)'), findsOneWidget);
    await voltar('neon_auth_session_verifier=abc');
    expect(find.byType(TelaEntrar), findsNothing);
    expect(find.text('Olá, Eric! 👋'), findsOneWidget);
  });

  testWidgets('quem entrou pelo Google deleta a conta com um código', (tester) async {
    final repo = await abrirApp(tester, comGoogle: true);
    await abrirMinhaConta(tester);
    expect(find.text('Trocar senha'), findsNothing);
    expect(find.text('Confirmar e-mail'), findsNothing);
    await tester.ensureVisible(find.text('Deletar conta'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Deletar conta'));
    await tester.pumpAndSettle();
    expect(find.text('Sua senha'), findsNothing);
    await tester.tap(find.byType(CheckboxListTile));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Enviar código'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Deletar para sempre'));
    await tester.pumpAndSettle();
    expect(find.text('Digite o código.'), findsOneWidget);
    expect(repo.usuarioExcluido, isFalse);
    await tester.enterText(find.byType(TextField), '123456');
    await tester.tap(find.text('Deletar para sempre'));
    await tester.pumpAndSettle();
    expect(repo.usuarioExcluido, isTrue);
  });

  testWidgets('confirma o e-mail em Minha conta', (tester) async {
    await abrirApp(tester);
    await abrirMinhaConta(tester);
    await tester.ensureVisible(find.text('Confirmar e-mail'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Confirmar e-mail'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Enviar código'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Confirmar'));
    await tester.pumpAndSettle();
    expect(find.text('Digite o código.'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '123456');
    await tester.tap(find.text('Confirmar'));
    await tester.pumpAndSettle();
    expect(find.textContaining('E-mail confirmado.'), findsOneWidget);
    expect(find.text('Confirmar e-mail'), findsNothing);
  });

  testWidgets('abre os Termos de Uso e a Política de Privacidade', (tester) async {
    await abrirApp(tester, logado: false);
    for (final (link, trecho) in [
      ('Termos de Uso', 'O que é o app'),
      ('Política de Privacidade', 'O que guardamos'),
    ]) {
      await tester.ensureVisible(find.textContaining('Ao continuar', findRichText: true));
      await tester.pumpAndSettle();
      await tester.tapOnText(find.textRange.ofSubstring(link));
      await tester.pumpAndSettle();
      expect(find.text(trecho), findsOneWidget);
      await tester.voltar();
    }
  });

  testWidgets('as telas de login cabem em tela pequena com letra grande', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await abrirApp(tester, logado: false, tela: const Size(320, 640));
    await tester.enterText(find.byType(TextFormField).first, 'eric@exemplo.com');
    Future<void> tocar(String texto) async {
      await tester.ensureVisible(find.text(texto));
      await tester.pumpAndSettle();
      await tester.tap(find.text(texto));
      await tester.pumpAndSettle();
    }

    await tocar('Criar agora');
    await tester.tap(find.byTooltip('Voltar'));
    await tester.pumpAndSettle();
    await tocar('Esqueceu a senha?');
    await tocar('Enviar código');
    await tocar('Voltar para o login');
    expect(tester.takeException(), isNull);
  });

  testWidgets('tela pequena com letra grande não estoura', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await abrirApp(tester, tela: const Size(320, 640));
    for (final aba in ['Movimentos', 'Relatórios']) {
      await tester.tap(find.text(aba).last);
      await tester.pumpAndSettle();
    }
    for (final toque in ['Novembro 2025', 'Por ano', '2025']) {
      await tester.tap(find.text(toque));
      await tester.pumpAndSettle();
    }
    await tester.tap(find.text('Categorias'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mais'));
    await tester.pumpAndSettle();
    for (final opcao in ['Importar dados', 'Transferências']) {
      await tester.scrollUntilVisible(find.text(opcao), 200);
      await tester.ensureVisible(find.text(opcao));
      await tester.pumpAndSettle();
      await tester.tap(find.text(opcao));
      await tester.pumpAndSettle();
      await tester.voltar();
    }

    await tester.scrollUntilVisible(find.text('Planos e assinatura'), 200);
    await tester.ensureVisible(find.text('Planos e assinatura'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Planos e assinatura'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Escolher plano PRO'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Anual'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Continuar'));
    await tester.pumpAndSettle();
    await tester.voltar();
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
