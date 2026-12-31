import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:gestao_financeira_inteligente/dados/erros.dart';
import 'package:gestao_financeira_inteligente/dados/modelos.dart';
import 'package:gestao_financeira_inteligente/exportacao/dados.dart';
import 'package:gestao_financeira_inteligente/exportacao/entrega.dart';
import 'package:gestao_financeira_inteligente/exportacao/sqlite.dart';
import 'package:gestao_financeira_inteligente/importacao/detector.dart';
import 'package:gestao_financeira_inteligente/importacao/planilha.dart';
import 'package:gestao_financeira_inteligente/telas/exportar.dart';
import 'package:gestao_financeira_inteligente/telas/planos.dart';
import 'package:material_ui/material_ui.dart';

import 'apoio.dart';

/// Como o banco responde.
final _resposta = jsonDecode('''
{
  "carteira": "Casa / praia",
  "movimentos": [
    ["2026-01-03T11:05:00", "receita", 1234.50, "Venda", "Vendas", "Banco"],
    ["2026-01-02T10:00:00", "despesa", 12.34, "Pão & café <\\"1\\"> 🍞", "Mercado", "Carteira"],
    ["2025-12-31T23:59:00", "despesa", 7, "=1+1", null, "Carteira"]
  ],
  "transferencias": [["2026-01-04T09:00:00", 40.00, "Banco", "Carteira"]],
  "categorias": [["Vendas", "receita"], ["Mercado", "despesa"]],
  "contas": [["Carteira", -19.34], ["Banco", 1194.50]]
}
''') as Map<String, dynamic>;

class EntregaFalsa extends Entrega {
  EntregaFalsa();
  final enviados = <(ArquivoPronto, Destino)>[];
  bool aceitar = true;

  @override
  Future<List<Destino>> destinos() async => Destino.values;

  @override
  Future<bool> entregar(ArquivoPronto arquivo, Destino destino) async {
    enviados.add((arquivo, destino));
    return aceitar;
  }
}

void main() {
  final hoje = DateTime(2026, 1, 31);
  final dados = DadosExportados.deJson(_resposta);

  test('o nome do arquivo não leva o que os sistemas recusam', () {
    expect(
      nomeDoArquivo(dados.carteira, Formato.excel, hoje),
      'Gestao Financeira - Casa praia - 2026-01-31.xlsx',
    );
    expect(nomeDoArquivo('../..', Formato.sqlite, hoje), isNot(contains('/')));
    expect(nomeDoArquivo('???', Formato.sqlite, hoje), 'Gestao Financeira - 2026-01-31.sqlite');
  });

  for (final formato in Formato.values) {
    for (final ingles in [false, true]) {
      test('${formato.name} (inglês: $ingles) volta igual pela importação', () {
        final arquivo = prepararArquivo(dados, formato, hoje: hoje, ingles: ingles);
        final leitura = detectar(lerTabelas(arquivo.bytes), arquivo: arquivo.nome, hoje: hoje);
        expect(
          [
            for (final l in leitura.lancamentos)
              (dataHoraIso(l.quando), l.tipo, l.centavos, l.descricao, l.categoria ?? ''),
          ],
          [
            for (final l in dados.lancamentos)
              (dataHoraIso(l.quando), l.tipo, l.centavos, l.descricao, l.categoria ?? ''),
          ],
        );
      });
    }
  }

  test('uma carteira vazia também gera os dois arquivos', () {
    const vazia = DadosExportados(
      carteira: '',
      lancamentos: [],
      transferencias: [],
      categorias: [],
      contas: [],
    );
    for (final formato in Formato.values) {
      expect(prepararArquivo(vazia, formato, hoje: hoje).bytes, isNotEmpty);
    }
  });

  test('o SQLite de verdade aprova bancos de todos os tamanhos', () {
    final pasta = Directory.systemTemp.createTempSync('exportacao');
    addTearDown(() => pasta.deleteSync(recursive: true));
    for (final quantos in [0, 1, 60, 5000, 60000]) {
      final arquivo = File('${pasta.path}/$quantos.sqlite')
        ..writeAsBytesSync(
          gravarSqlite([
            (
              nome: 'a',
              colunas: 'texto TEXT, valor REAL, numero INTEGER',
              linhas: [
                for (var i = 0; i < quantos; i++) ['ação $i' * (i % 9), i / 100, -i],
              ],
            ),
            (nome: 'b', colunas: 'texto TEXT', linhas: [
              [null],
              ['é' * 1400],
            ]),
          ]),
        );
      final conferencia = Process.runSync('python3', [
        '-c',
        'import sqlite3, sys\n'
            'b = sqlite3.connect(sys.argv[1])\n'
            'print(b.execute("pragma integrity_check").fetchall(),\n'
            '  b.execute("select count(*), coalesce(max(id), 0), coalesce(sum(numero), 0) from a").fetchall(),\n'
            '  b.execute("select id, length(texto) from b").fetchall())',
        arquivo.path,
      ]);
      expect(
        '${conferencia.stdout}${conferencia.stderr}'.trim(),
        "[('ok',)] [($quantos, $quantos, ${-(quantos * (quantos - 1) ~/ 2)})] [(1, None), (2, 1400)]",
      );
    }
  }, skip: Platform.isLinux ? false : 'usa o python3 do Linux');

  test('recusa uma linha que não cabe na página', () {
    expect(
      () => gravarSqlite([
        (nome: 'a', colunas: 'texto TEXT', linhas: [
          ['x' * 5000],
        ]),
      ]),
      throwsArgumentError,
    );
  });

  Future<EntregaFalsa> abrirTela(WidgetTester tester, RepositorioFalso repo) async {
    final entrega = EntregaFalsa();
    await abrirApp(tester, repositorio: repo);
    if (repo.assinatura != null) {
      await tester.tap(find.text('Começar a usar'));
      await tester.pumpAndSettle();
    }
    tester
        .state<NavigatorState>(find.byType(Navigator).first)
        .push(MaterialPageRoute<void>(builder: (_) => TelaExportar(entrega: entrega)))
        .ignore();
    await tester.pumpAndSettle();
    return entrega;
  }

  Future<void> tocar(WidgetTester tester, String texto) async {
    await tester.ensureVisible(find.text(texto));
    await tester.pumpAndSettle();
    await tester.tap(find.text(texto));
    await tester.pumpAndSettle();
  }

  testWidgets('no Gratuito, explica que é do PRO e leva aos planos', (tester) async {
    await abrirTela(tester, RepositorioFalso());
    expect(find.textContaining('Faz parte do PRO Individual'), findsOneWidget);
    expect(find.text('Excel (.xlsx)'), findsNothing);
    expect(find.text('WhatsApp'), findsNothing);
    await tester.tap(find.text('Ver planos'));
    await tester.pumpAndSettle();
    expect(find.byType(TelaPlanos), findsOneWidget);
  });

  testWidgets('com PRO, gera o formato escolhido e manda para o destino', (tester) async {
    final repo = RepositorioFalso()..assinarFamilia();
    final entrega = await abrirTela(tester, repo);
    expect(find.text('Ver planos'), findsNothing);

    await tocar(tester, 'WhatsApp');
    await tocar(tester, 'SQLite (.sqlite)');
    await tocar(tester, 'Google Drive');
    expect([for (final (a, d) in entrega.enviados) (a.nome, d)], [
      ('Gestao Financeira - Pessoal - 2025-11-23.xlsx', Destino.whatsapp),
      ('Gestao Financeira - Pessoal - 2025-11-23.sqlite', Destino.drive),
    ]);
    final Uint8List bytes = entrega.enviados.last.$1.bytes;
    final leitura = detectar(lerTabelas(bytes), arquivo: 'a', hoje: agoraFixo);
    expect(leitura.lancamentos, hasLength(repo.itens.length));

    entrega.aceitar = false;
    await tocar(tester, 'Salvar no aparelho');
    expect(find.text('Arquivo salvo.'), findsNothing);
    entrega.aceitar = true;
    await tocar(tester, 'Salvar no aparelho');
    expect(find.text('Arquivo salvo.'), findsOneWidget);

    repo.falharCom = const ErroApp(Falha.precisaPro);
    await tocar(tester, 'E-mail');
    expect(find.text('Isto faz parte dos planos PRO.'), findsOneWidget);
    expect(entrega.enviados, hasLength(4));
  });
}
