import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gestao_financeira_inteligente/dados/atualizacao.dart';
import 'package:gestao_financeira_inteligente/dados/erros.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

import 'apoio.dart';

void main() {
  final mensageiro = TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
  late Directory pasta;
  late List<String> instalados;

  setUp(() async {
    pasta = await Directory.systemTemp.createTemp('atualizacao');
    instalados = [];
    mensageiro.setMockMethodCallHandler(Atualizacao.canal, (MethodCall chamada) async {
      if (chamada.method == 'pasta') return pasta.path;
      instalados.add(chamada.arguments as String);
      return null;
    });
  });
  tearDown(() async {
    mensageiro.setMockMethodCallHandler(Atualizacao.canal, null);
    await pasta.delete(recursive: true);
  });

  test('baixa, apaga a versão antiga e abre a instalação', () async {
    File('${pasta.path}/gestao-18.apk').writeAsStringSync('velha');
    final a = atualizacaoDeTeste();
    await a.verificar();
    expect(a.temNova, isTrue);
    expect(a.publicada!.novidades, ['Nova tela Início']);
    final passos = <double?>[];
    a.addListener(() => passos.add(a.progresso));
    await a.atualizar();
    expect(passos, [0, 1, null]);
    expect(instalados, ['${pasta.path}/gestao-20.apk']);
    expect(File(instalados.single).readAsBytesSync(), [1, 2, 3, 4]);
    expect(File('${pasta.path}/gestao-18.apk').existsSync(), isFalse);
  });

  test('download incompleto não é instalado', () async {
    final a = atualizacaoDeTeste(apk: [1, 2]);
    await a.verificar();
    await expectLater(
      a.atualizar(),
      throwsA(isA<ErroApp>().having((e) => e.falha, 'falha', Falha.semConexao)),
    );
    expect(instalados, isEmpty);
    expect(a.progresso, isNull);
  });

  test('notificação do Android: ativa e lembra quem tocou nela', () async {
    final pedidos = <MethodCall>[];
    var tocada = true;
    mensageiro.setMockMethodCallHandler(Atualizacao.canal, (chamada) async {
      pedidos.add(chamada);
      if (chamada.method != 'pedida') return null;
      final resposta = tocada;
      tocada = false;
      return resposta;
    });
    Future<void> avisar(Atualizacao a) => a.avisarPeloAndroid(
      titulo: 'Nova versão do app:',
      texto: 'Toque',
      nomeDoCanal: 'Atualizações',
      desligar: 'Desativar',
      desligado: 'Desativados',
    );
    final a = atualizacaoDeTeste();
    await avisar(a);
    expect(pedidos.single.method, 'agendar');
    expect((pedidos.single.arguments as Map)['endereco'], endsWith('/latest/download/versao.json'));
    expect(await a.pedidaPelaNotificacao(), isTrue);
    expect(await a.pedidaPelaNotificacao(), isFalse);

    pedidos.clear();
    await avisar(atualizacaoDeTeste(instalada: 0));
    expect(pedidos, isEmpty, reason: 'versão de teste não se atualiza');
  });

  test('versão de teste não procura sozinha, e sem lançamento não há novidade', () async {
    var pedidos = 0;
    Atualizacao criar(int instalada) => Atualizacao(
      instalada: instalada,
      suportada: true,
      cliente: MockClient((_) async {
        pedidos++;
        return http.Response('Not Found', 404);
      }),
    );
    await criar(0).verificar();
    expect(pedidos, 0);
    final a = criar(17);
    await a.verificar();
    await a.verificar();
    expect(pedidos, 1, reason: 'não repete logo em seguida');
    expect(a.temNova, isFalse);
  });

  testWidgets('dá para desativar o aviso do Android em Notificações', (tester) async {
    var ligado = true;
    final agendados = <Object?>[];
    mensageiro.setMockMethodCallHandler(Atualizacao.canal, (chamada) async {
      switch (chamada.method) {
        case 'avisosLigados':
          return ligado;
        case 'ligarAvisos':
          ligado = chamada.arguments as bool;
        case 'agendar':
          agendados.add(chamada.arguments);
      }
      return null;
    });
    await abrirApp(tester, atualizacao: atualizacaoDeTeste(instalada: 20));
    await tester.tap(find.text('Mais'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Notificações'), 200);
    await tester.ensureVisible(find.text('Notificações'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Notificações'));
    await tester.pumpAndSettle();

    final botao = find.widgetWithText(SwitchListTile, 'Atualizações do app');
    bool marcado() => tester.widget<SwitchListTile>(botao).value;
    expect(marcado(), isTrue);
    agendados.clear();
    await tester.tap(botao);
    await tester.pumpAndSettle();
    expect((ligado, marcado(), agendados.length), (false, false, 0));
    await tester.tap(botao);
    await tester.pumpAndSettle();
    expect((ligado, marcado(), agendados.length), (true, true, 1));
    expect((agendados.single! as Map)['desligar'], 'Desativar avisos');
  });
}
