import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gestao_financeira_inteligente/dados/erros.dart';
import 'package:gestao_financeira_inteligente/dados/modelos.dart';
import 'package:gestao_financeira_inteligente/dados/repositorio.dart';
import 'package:gestao_financeira_inteligente/dados/sem_internet.dart';
import 'package:gestao_financeira_inteligente/dados/sessao.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart' show Icons;

import 'apoio.dart';

class GuardaFalsa implements Guarda {
  final textos = <String, String>{};

  /// O celular está sem espaço.
  bool cheia = false;

  @override
  Future<String?> ler(String nome) async => textos[nome];

  @override
  Future<void> gravar(String nome, String? texto) async {
    if (cheia) throw Exception('sem espaço');
    if (texto == null) {
      textos.remove(nome);
    } else {
      textos[nome] = texto;
    }
  }

  @override
  Future<void> limpar(String comeco) async =>
      textos.removeWhere((nome, _) => nome.startsWith(comeco));
}

/// Um banco de mentira com as mesmas regras de `014_sem_internet.sql`.
class Banco {
  bool rede = true;

  /// Grava, mas a resposta se perde.
  bool perderResposta = false;

  /// Nem cai nem responde.
  bool travado = false;
  final linhas = <String, Map<String, dynamic>>{};
  final recusar = <String, String>{};
  final pedidos = <String>[];

  void por(String id, int reais, String data, {String tipo = 'despesa', String carteira = 'w1'}) =>
      linhas[id] = {
        'id': id,
        'carteira_id': carteira,
        'tipo': tipo,
        'valor': reais,
        'descricao': 'item $id',
        'categoria_id': tipo == 'despesa' ? 'k2' : 'k1',
        'data_hora': '${data}T10:00:00',
      };

  Map<String, Object?> _abrir(String? id) => {
    'atual': id ?? 'w1',
    'conta_principal': 'c1',
    'carteiras': [
      for (final (id, nome) in [('w1', 'Pessoal'), ('w2', 'Casa')])
        {
          'id': id,
          'nome': nome,
          'icone': 'carteira',
          'principal': id == 'w1',
          'dono': true,
          'papel': 'admin',
          'pessoas': 1,
        },
    ],
    'categorias': [
      {'id': 'k1', 'nome': 'Salário', 'tipo': 'receita', 'icone': 'servico'},
      {'id': 'k2', 'nome': 'Mercado', 'tipo': 'despesa', 'icone': 'carrinho'},
    ],
    'planos': <Object>[],
    'assinatura': null,
  };

  Map<String, Object?> _copia(Map<String, dynamic> corpo) {
    final meses = <String, List<Map<String, dynamic>>>{};
    for (final l in linhas.values.where((l) => l['carteira_id'] == corpo['p_carteira'])) {
      meses.putIfAbsent((l['data_hora'] as String).substring(0, 7), () => []).add(l);
    }
    final sinais = corpo['p_sinais'] as Map;
    final mudaram = meses.entries.where((m) => sinais[m.key] != '${m.value}').toList();
    return {
      'meses': meses.keys.toList(),
      // Um mês por vez, como numa carteira grande.
      'mudaram': {
        for (final m in mudaram.take(1))
          m.key: {
            'sinal': '${m.value}',
            'linhas': [
              for (final l in m.value)
                [l['id'], l['tipo'], l['valor'], l['descricao'], l['categoria_id'], l['data_hora']],
            ],
          },
      },
      'falta': mudaram.length > 1,
    };
  }

  String _gravar(Map<String, dynamic> e) {
    final id = e['id'] as String;
    if (recusar[id] case final erro?) return erro;
    if (e['acao'] == 'apagar') {
      linhas.remove(id);
      return '';
    }
    if (e['acao'] == 'mudar' && !linhas.containsKey(id)) return 'GF011';
    linhas[id] = {...e}..remove('acao');
    return '';
  }

  Future<http.Response> atender(http.Request r) async {
    if (!rede) throw http.ClientException('sem rede');
    if (travado) await Future<void>.delayed(const Duration(milliseconds: 300));
    final nome = r.url.pathSegments.last;
    pedidos.add(nome);
    final corpo = r.body.isEmpty ? <String, dynamic>{} : jsonDecode(r.body) as Map<String, dynamic>;
    final resposta = switch (nome) {
      'abrir_app' => _abrir(corpo['p_carteira'] as String?),
      'copia_da_carteira' => _copia(corpo),
      'enviar_lancamentos' => [
        for (final e in corpo['p_itens'] as List) _gravar(e as Map<String, dynamic>),
      ],
      'resumo_mensal' => [
        {'mes': '2025-11-01', 'receitas': 0, 'despesas': 99999},
      ],
      _ => <Object>[],
    };
    if (perderResposta) throw http.ClientException('caiu no meio');
    return http.Response.bytes(utf8.encode(jsonEncode(resposta)), 200);
  }
}

void main() {
  late Banco banco;
  late GuardaFalsa guarda;
  late List<int> agendados;
  late Sessao sessao;
  final abertos = <RepositorioNeon>{};

  /// Com [validade] zero, toda abertura confere com o banco.
  Future<RepositorioNeon> abrir({
    String email = 'eric@exemplo.com',
    Duration validade = Duration.zero,
  }) async {
    sessao = Sessao(
      cofre: CofreFalso(jsonEncode({'cookie': 'a=b', 'nome': 'Eric', 'email': email})),
      cliente: MockClient((r) async {
        if (!banco.rede) throw http.ClientException('sem rede');
        return http.Response(
          '{}',
          200,
          headers: {'set-auth-jwt': jwtFalso(DateTime.now().add(const Duration(minutes: 15)))},
        );
      }),
    );
    final repo = RepositorioNeon(
      sessao,
      url: 'https://api/rest/v1',
      cliente: MockClient((r) => banco.atender(r)),
      carteiraSalva: () => 'w1',
      guarda: guarda,
      aoGuardar: () => agendados.add(1),
      paciencia: const Duration(milliseconds: 100),
      intervalo: const Duration(milliseconds: 200),
      validade: validade,
    );
    abertos.add(repo);
    await sessao.iniciar();
    return repo;
  }

  void fechar(RepositorioNeon repo) {
    if (abertos.remove(repo)) repo.dispose();
  }

  /// Espera o que o app faz sem ninguém esperar, como a cópia.
  Future<void> assentar() => Future<void>.delayed(const Duration(milliseconds: 30));

  Movimento gasto(int centavos, {String? id, String descricao = 'pão', int dia = 20}) => Movimento(
    id: id,
    tipo: Tipo.despesa,
    centavos: centavos,
    descricao: descricao,
    quando: DateTime(2025, 11, dia, 9, 30),
    categoriaId: 'k2',
  );

  Future<int> despesas(Repositorio repo) async =>
      (await repo.evolucao(DateTime(2025, 11), 1)).single.despesas;

  setUp(() {
    banco = Banco()
      ..por('a', 10, '2025-11-05')
      ..por('b', 20, '2025-11-06')
      ..por('c', 300, '2025-10-06')
      ..por('d', 1000, '2025-11-01', tipo: 'receita')
      ..por('z', 7, '2025-11-06', carteira: 'w2');
    guarda = GuardaFalsa();
    agendados = [];
  });
  tearDown(() => {...abertos}.forEach(fechar));

  test('sem internet, abre com a cópia e faz as mesmas contas do banco', () async {
    final primeiro = await abrir();
    await primeiro.preparar();
    await assentar();
    expect(primeiro.semInternet, isFalse);
    fechar(primeiro);

    banco.rede = false;
    final repo = await abrir();
    await repo.preparar();
    await assentar();
    expect(repo.semInternet, isTrue);
    expect(repo.carteira?.nome, 'Pessoal');
    expect(repo.categorias, hasLength(2));

    final meses = await repo.evolucao(DateTime(2025, 11), 3);
    expect([for (final m in meses) m.mes], [DateTime(2025, 9), DateTime(2025, 10), DateTime(2025, 11)]);
    expect([for (final m in meses) (m.receitas, m.despesas)], [(0, 0), (0, 30000), (100000, 3000)]);
    final anos = await repo.evolucaoAnual(2025, 2);
    expect([for (final a in anos) (a.mes.year, a.receitas, a.despesas)], [
      (2024, 0, 0),
      (2025, 100000, 33000),
    ]);
    final totais = await repo.porCategoria(DateTime(2025, 10), Tipo.despesa, meses: 2);
    expect((totais.single.nome, totais.single.centavos), ('Mercado', 33000));

    Future<List<String?>> ids(FiltroMovimentos f, {int limite = 50, int pular = 0}) async => [
      for (final m in await repo.movimentos(f, limite: limite, pular: pular)) m.id,
    ];
    expect(await ids(const FiltroMovimentos()), ['b', 'a', 'd', 'c']);
    expect(await ids(const FiltroMovimentos(), limite: 2, pular: 1), ['a', 'd']);
    expect(await ids(FiltroMovimentos(mes: DateTime(2025, 11), tipo: Tipo.despesa)), ['b', 'a']);
    expect(await ids(const FiltroMovimentos(busca: 'SALÁ')), ['d']);
    expect(await ids(const FiltroMovimentos(busca: 'item c')), ['c']);
    expect(await ids(const FiltroMovimentos(categoriaId: 'k1')), ['d']);

    // O que precisa do banco avisa que não há internet.
    await expectLater(
      repo.contas(),
      throwsA(isA<ErroApp>().having((e) => e.falha, 'falha', Falha.semConexao)),
    );
  });

  test('o que foi lançado sem internet sobrevive ao fechar e chega uma vez só', () async {
    final primeiro = await abrir();
    await primeiro.preparar();
    await assentar();
    banco.rede = false;

    await primeiro.salvarMovimento(gasto(500));
    expect(primeiro.semInternet, isTrue);
    expect(primeiro.pendentes, 1);
    expect(agendados, hasLength(1));
    expect(await despesas(primeiro), 3500);
    final novo = (await primeiro.movimentos(const FiltroMovimentos(), limite: 1)).single;
    expect(primeiro.estaPendente(novo.id), isTrue);

    // Mudar e apagar também valem.
    await primeiro.salvarMovimento(gasto(800, id: novo.id));
    await primeiro.salvarMovimento(gasto(100, id: 'a'));
    await primeiro.excluirMovimento('b');
    await primeiro.salvarMovimento(gasto(50, descricao: 'engano'));
    final engano = (await primeiro.movimentos(const FiltroMovimentos(busca: 'engano'))).single;
    await primeiro.excluirMovimento(engano.id!);
    expect(await despesas(primeiro), 900);
    fechar(primeiro);

    // Fechou o app e abriu de novo, ainda sem internet.
    final repo = await abrir();
    expect(await despesas(repo), 900);
    expect(repo.pendentes, 4);
    await assentar();

    banco
      ..rede = true
      ..pedidos.clear();
    await repo.sincronizar();
    expect(repo.semInternet, isFalse);
    expect(repo.pendentes, 0);
    expect(repo.enviadosAgora, 4);
    expect(banco.pedidos.where((p) => p == 'enviar_lancamentos'), hasLength(1));
    expect(banco.linhas.keys, unorderedEquals(['a', 'c', 'd', 'z', novo.id]));
    expect(banco.linhas[novo.id]!['valor'], '8.00');
    expect(banco.linhas['a']!['valor'], '1.00');
    expect(guarda.textos.keys.where((n) => n.startsWith('fila_')), isEmpty);
    expect(await despesas(repo), 900);
  });

  test('envia sozinho quando a internet volta', () async {
    final repo = await abrir();
    await repo.preparar();
    await assentar();
    banco.rede = false;
    await repo.salvarMovimento(gasto(500));
    await Future<void>.delayed(const Duration(milliseconds: 300));
    expect(repo.pendentes, 1);
    banco.rede = true;
    await Future<void>.delayed(const Duration(milliseconds: 400));
    expect(repo.pendentes, 0);
    expect(repo.semInternet, isFalse);
    expect(banco.linhas, hasLength(6));
  });

  test('resposta perdida ou demorada não duplica', () async {
    final repo = await abrir();
    await repo.preparar();
    await assentar();
    banco.perderResposta = true;
    await repo.salvarMovimento(gasto(500));
    expect(banco.linhas, hasLength(6), reason: 'chegou, mas o app não soube');
    expect(repo.pendentes, 1);
    banco.perderResposta = false;
    await repo.sincronizar();
    expect(banco.linhas, hasLength(6));

    banco.travado = true;
    await repo.salvarMovimento(gasto(700));
    expect(repo.pendentes, 1, reason: 'não faz a pessoa esperar');
    banco.travado = false;
    await Future<void>.delayed(const Duration(milliseconds: 700));
    expect(repo.pendentes, 0);
    expect(banco.linhas, hasLength(7));
  });

  test('o que o banco recusa não se perde', () async {
    final repo = await abrir();
    await repo.preparar();
    await assentar();
    banco.rede = false;
    await repo.salvarMovimento(gasto(100, id: 'a'));
    await repo.salvarMovimento(gasto(200, id: 'b'));
    await repo.salvarMovimento(gasto(300));
    banco
      ..rede = true
      ..linhas.remove('a')
      ..recusar['b'] = 'GF005';
    await repo.sincronizar();
    expect(repo.pendentes, 0);
    expect([for (final e in repo.recusados) (e.id, e.sumiu, e.semPermissao)], [
      ('a', true, false),
      ('b', false, true),
    ]);

    // Continua lá depois de fechar.
    final outro = await abrir();
    await outro.preparar();
    await outro.reenviar(outro.recusados.first);
    expect(banco.linhas['a']!['valor'], '1.00');
    await outro.descartar(outro.recusados.single);
    expect(outro.recusados, isEmpty);
    expect(guarda.textos.keys.where((n) => n.startsWith('fila_')), isEmpty);
  });

  test('a cópia busca só o que mudou e acompanha o que é lançado', () async {
    final repo = await abrir();
    await repo.preparar();
    await assentar();
    expect(banco.pedidos.where((p) => p == 'copia_da_carteira'), hasLength(2));
    banco.pedidos.clear();
    await repo.recarregar();
    await assentar();
    expect(banco.pedidos.where((p) => p == 'copia_da_carteira'), hasLength(1));

    await repo.salvarMovimento(gasto(500));
    // Outra pessoa apagou o único lançamento de outubro.
    banco.linhas.remove('c');
    await repo.recarregar();
    await assentar();
    banco.rede = false;
    expect(await despesas(repo), 3500);
    expect(await repo.movimentos(FiltroMovimentos(mes: DateTime(2025, 10))), isEmpty);
  });

  test('olhar os dados não consulta o banco', () async {
    final primeiro = await abrir();
    await primeiro.preparar();
    await assentar();
    fechar(primeiro);

    const validade = Duration(minutes: 15);
    banco.pedidos.clear();
    final repo = await abrir(validade: validade);
    var avisos = 0;
    repo.addListener(() => avisos++);
    expect(await despesas(repo), 3000);
    await repo.movimentos(const FiltroMovimentos(busca: 'item'));
    await repo.porCategoria(DateTime(2025, 11), Tipo.despesa);
    await repo.conferir();
    await assentar();
    expect(banco.pedidos, isEmpty);

    // Lançar custa um pedido só.
    await repo.salvarMovimento(gasto(500));
    expect(banco.pedidos, ['enviar_lancamentos']);
    expect(await despesas(repo), 3500);

    // Outra pessoa lançou: aparece ao puxar a tela.
    banco.por('e', 40, '2025-11-08');
    await repo.conferir();
    expect(await despesas(repo), 3500);
    await repo.recarregar();
    expect(await despesas(repo), 7500);
    fechar(repo);

    // Passou o prazo: mostra a cópia na hora e traz a novidade logo depois.
    banco.por('f', 1, '2025-11-09');
    for (final nome in guarda.textos.keys.toList()) {
      final copia = jsonDecode(guarda.textos[nome]!) as Map<String, dynamic>;
      final antes = DateTime.now().subtract(const Duration(minutes: 16));
      guarda.textos[nome] = jsonEncode({...copia, 'conferida': antes.toIso8601String()});
    }
    final depois = await abrir(validade: validade);
    expect(await despesas(depois), 7500);
    avisos = 0;
    depois.addListener(() => avisos++);
    await assentar();
    expect(avisos, greaterThan(0));
    expect(await despesas(depois), 7600);
  });

  test('o que o banco muda por conta própria aparece na hora', () async {
    final repo = await abrir(validade: const Duration(minutes: 15));
    await repo.preparar();
    await assentar();
    // Desfazer uma importação apaga vários lançamentos de uma vez.
    banco.linhas
      ..remove('a')
      ..remove('c');
    await repo.desfazerImportacao('i1');
    expect(await despesas(repo), 2000);
    expect(await repo.movimentos(const FiltroMovimentos()), hasLength(2));
  });

  test('troca de carteira sem internet só para uma que já foi aberta', () async {
    final repo = await abrir();
    await repo.preparar();
    await repo.usarCarteira('w2');
    await assentar();
    await repo.usarCarteira('w1');
    await assentar();
    banco.rede = false;
    await repo.salvarMovimento(gasto(500));
    await repo.usarCarteira('w2');
    expect(await despesas(repo), 700);
    await repo.salvarMovimento(gasto(300));
    await expectLater(repo.usarCarteira('w3'), throwsA(isA<ErroApp>()));
    expect(repo.carteira?.id, 'w2');

    banco.rede = true;
    await repo.sincronizar();
    expect(repo.carteira?.id, 'w2');
    expect([for (final l in banco.linhas.values) l['carteira_id']].where((c) => c == 'w2'), hasLength(2));
  });

  test('sair apaga a cópia, mas guarda o que falta enviar para a mesma conta', () async {
    final repo = await abrir();
    await repo.preparar();
    await assentar();
    banco.rede = false;
    await repo.salvarMovimento(gasto(500));
    await sessao.sair();
    await assentar();
    expect(repo.pendentes, 0);
    expect(guarda.textos.keys.single, startsWith('fila_'));

    banco.rede = true;
    final outraPessoa = await abrir(email: 'outra@exemplo.com');
    await outraPessoa.preparar();
    expect(outraPessoa.pendentes, 0);
    expect(banco.linhas, hasLength(5));

    final deVolta = await abrir();
    await deVolta.preparar();
    expect(banco.linhas, hasLength(6));
  });

  test('com o app fechado, envia e deixa a cópia certa', () async {
    final repo = await abrir();
    await repo.preparar();
    await assentar();
    banco.rede = false;
    await repo.salvarMovimento(gasto(500));
    fechar(repo);

    final semTela = await abrir();
    await expectLater(semTela.enviarGuardados(), throwsA(isA<ErroApp>()));
    banco.rede = true;
    expect(await (await abrir()).enviarGuardados(), isFalse);
    expect(banco.linhas, hasLength(6));

    banco.rede = false;
    final depois = await abrir();
    expect(await despesas(depois), 3500);
    expect(depois.pendentes, 0);
  });

  test('sem cópia ou sem espaço, avisa em vez de dizer que salvou', () async {
    banco.rede = false;
    final vazio = await abrir();
    await expectLater(vazio.salvarMovimento(gasto(500)), throwsA(isA<ErroApp>()));

    banco.rede = true;
    final repo = await abrir();
    await repo.preparar();
    await assentar();
    banco.rede = false;
    guarda.cheia = true;
    await expectLater(repo.salvarMovimento(gasto(500)), throwsException);
    expect(repo.pendentes, 0);
  });

  test('os ids novos ficam em ordem', () {
    final ids = [for (var i = 0; i < 50; i++) novoUuidEmOrdem(DateTime(2027, 1, 1, 0, 0, i))];
    expect(ids, [...ids]..sort());
    expect(ids.toSet(), hasLength(50));
  });

  test('a guarda do aparelho grava, lê e limpa', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final pasta = '${DateTime.now().microsecondsSinceEpoch}';
    const canal = MethodChannel('gestao/envio');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      canal,
      (c) async => c.method == 'pasta' ? 'build/teste_$pasta' : null,
    );
    final guarda = GuardaNoAparelho();
    expect(await guarda.ler('fila_x'), isNull);
    await Future.wait([guarda.gravar('fila_x', '1'), guarda.gravar('fila_x', 'pão')]);
    await guarda.gravar('copia_x', '2');
    await guarda.limpar('copia_');
    expect(await guarda.ler('fila_x'), 'pão');
    expect(await guarda.ler('copia_x'), isNull);
    await guarda.gravar('fila_x', null);
    expect(await guarda.ler('fila_x'), isNull);
  });

  group('telas', () {
    testWidgets('a faixa avisa, o lançamento fica marcado e some ao enviar', (tester) async {
      final repo = await abrirApp(tester);
      expect(find.textContaining('Sem internet'), findsNothing);
      repo
        ..semInternet = true
        ..atualizar();
      await tester.pumpAndSettle();
      expect(find.text('Sem internet. Pode lançar normalmente.'), findsOneWidget);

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
      expect(find.text('Sem internet. 1 lançamento para enviar.'), findsOneWidget);
      expect(find.byIcon(Icons.cloud_upload_outlined), findsOneWidget);

      await tester.tap(find.text('Sem internet. 1 lançamento para enviar.'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Sem internet'), findsNothing);
      expect(find.text('1 lançamento guardado foi enviado.'), findsOneWidget);
      expect(find.byIcon(Icons.cloud_upload_outlined), findsNothing);
    });

    testWidgets('mostra o que não foi aceito e deixa decidir', (tester) async {
      final repo = await abrirApp(tester);
      repo
        ..recusados = [
          Envio(
            acao: Acao.mudar,
            carteiraId: 'w1',
            movimento: Movimento(
              id: 'x',
              tipo: Tipo.despesa,
              centavos: 1250,
              descricao: 'Padaria',
              quando: agoraFixo,
            ),
            erro: 'GF011',
          ),
        ]
        ..atualizar();
      await tester.pumpAndSettle();
      await tester.tap(find.text('1 lançamento não foi aceito. Toque para ver.'));
      await tester.pumpAndSettle();
      expect(find.text('Este lançamento foi apagado em outro aparelho.'), findsOneWidget);
      await tester.tap(find.text('Lançar de novo'));
      await tester.pumpAndSettle();
      expect(find.text('Tudo resolvido.'), findsOneWidget);
    });
  });
}
