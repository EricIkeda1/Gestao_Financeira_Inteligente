import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gestao_financeira_inteligente/notas/nota.dart';
import 'package:gestao_financeira_inteligente/telas/formulario.dart';
import 'package:gestao_financeira_inteligente/telas/ler_nota.dart';
import 'package:gestao_financeira_inteligente/telas/notas.dart';
import 'package:material_ui/material_ui.dart';

import 'apoio.dart';

String rs(String valor) => 'R\$\u00A0$valor';

// Chaves inventadas, com o dígito final certo.
const _chave = '41261211222333000181650010000123451234567891';
const _chaveComLetras = '41261212ABC34501DE35650010000123451234567892';
const _chaveSat = '35260111222333000181590010000123451234567890';
const _link = 'http://www.fazenda.pr.gov.br/nfce/qrcode?p=$_chave|2|1|1|ABCDEF';

final _lida = jsonEncode({
  'loja': 'MERCADO DO BAIRRO LTDA',
  'dia': '20/11/2025',
  'hora': '18:42',
  'total': '39,00',
  'desconto': '1,15',
  'itens': [
    {'nome': 'CAFÉ 500G', 'quantidade': '2', 'unidade': 'UN', 'unitario': '18,9', 'total': '37,80'},
    {'nome': 'CEBOLA KG', 'quantidade': '0,79', 'unidade': 'KG', 'unitario': '2,98', 'total': '2,35'},
  ],
});

void main() {
  setUpAll(carregarFontes);

  group('QR Code', () {
    test('lê o endereço da nota, com ou sem texto em volta', () {
      for (final texto in [_link, 'Minha nota: $_link\n', ' ${_link.replaceAll('|', '%7C')} ']) {
        final codigo = CodigoDaNota.ler(texto)!;
        expect(codigo.chave, _chave);
        expect(codigo.endereco!.host, 'www.fazenda.pr.gov.br');
        expect((codigo.centavos, codigo.quando), (null, null));
      }
      expect(
        CodigoDaNota.ler('https://x.gov.br/?chNFe=$_chaveComLetras&vNF=12.34')!.centavos,
        1234,
      );
    });

    test('nota emitida sem internet traz o dia e o valor', () {
      final codigo = CodigoDaNota.ler(
        'https://x.gov.br/qr?p=$_chave|2|1|15|1234.50|ABCD|1|FFFF',
      )!;
      expect((codigo.centavos, codigo.quando), (123450, DateTime(2026, 12, 15)));
    });

    test('SAT e chave digitada não têm página', () {
      final sat = CodigoDaNota.ler('CFe$_chaveSat|20260131142530|87.90||assinatura==')!;
      expect((sat.chave, sat.endereco), (_chaveSat, null));
      expect((sat.centavos, sat.quando), (8790, DateTime(2026, 1, 31, 14, 25, 30)));
      expect(CodigoDaNota.ler('4126 1211 2223 3300 0181 6500 1000 0123 4512 3456 7891')!.chave, _chave);
    });

    test('recusa o que não é nota ou não é do governo', () {
      for (final texto in [
        '',
        'oi',
        'WIFI:T:WPA;S:casa;P:1;;',
        'https://golpe.com/nfce?p=$_chave|2|1|1|A',
        'https://fazenda.pr.gov.br.golpe.com/?p=$_chave|2|1|1|A',
        'ftp://x.gov.br/?p=$_chave',
        'https://x.gov.br/?a=%FF',
        'https://x.gov.br/?p=${_chave.replaceRange(43, 44, '2')}|2|1|1|A',
        '00020126580014br.gov.bcb.pix0136',
      ]) {
        expect(CodigoDaNota.ler(texto), isNull, reason: texto);
      }
    });
  });

  test('entende os números e a data da página', () {
    final nota = NotaFiscal.daPagina(_chave, _lida);
    expect((nota.centavos, nota.desconto), (3900, 115));
    expect(nota.quando, DateTime(2025, 11, 20, 18, 42));
    expect(nota.itens.last.paraLista(), ['CEBOLA KG', 0.79, 'KG', 2.98, 2.35]);
    expect(numeroDaNota('1.234,56'), 1234.56);
    expect(numeroDaNota('1234.56'), 1234.56);
    expect(numeroDaNota(r'R$ 7,00'), 7);
    expect(numeroDaNota('x'), isNull);
    final semData = (jsonDecode(_lida) as Map)..['dia'] = '';
    expect(NotaFiscal.daPagina(_chave, jsonEncode(semData)).quando, isNull);
  });

  test('encurta o nome da loja', () {
    for (final (longo, curto) in [
      ('MERCADO DO BAIRRO LTDA', 'Mercado do Bairro'),
      ('IRMAOS SILVA E CIA LTDA', 'Irmaos Silva'),
      ('REDE BOA S.A.', 'Rede Boa'),
      ('SUPER SOL S/A - FILIAL 12', 'Super Sol'),
      ('PADARIA CENTRAL', 'Padaria Central'),
      ('', ''),
    ]) {
      expect(nomeCurtoDaLoja(longo), curto);
    }
  });

  group('telas', () {
    /// A câmera e a página respondem o que o teste mandar.
    List<MethodCall> responder(WidgetTester tester, {Object? camera, String? pagina}) {
      const canal = MethodChannel('gestao/nota');
      final chamadas = <MethodCall>[];
      final mensagens = tester.binding.defaultBinaryMessenger
        ..setMockMethodCallHandler(canal, (chamada) async {
          chamadas.add(chamada);
          if (chamada.method == 'pagina') return pagina;
          if (camera is PlatformException) throw camera;
          return camera;
        });
      addTearDown(() => mensagens.setMockMethodCallHandler(canal, null));
      return chamadas;
    }

    Future<RepositorioFalso> abrirDespesa(WidgetTester tester, {bool pro = true}) async {
      final repo = RepositorioFalso();
      if (pro) repo.assinarFamilia();
      await abrirApp(tester, repositorio: repo);
      if (pro) {
        await tester.ensureVisible(find.text('Começar a usar'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Começar a usar'));
        await tester.pumpAndSettle();
      }
      await tester.tap(find.byTooltip('Adicionar'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ListTile, 'Despesa'));
      await tester.pumpAndSettle();
      return repo;
    }

    Future<void> tocar(WidgetTester tester, Finder alvo) async {
      await tester.ensureVisible(alvo);
      await tester.pumpAndSettle();
      await tester.tap(alvo);
      await tester.pumpAndSettle();
    }

    testWidgets('aponta a câmera, confere e guarda a despesa com os itens', (tester) async {
      final chamadas = responder(tester, camera: _link, pagina: _lida);
      final repo = await abrirDespesa(tester);
      await tocar(tester, find.text('Ler nota fiscal'));

      expect(chamadas.map((c) => c.method), ['camera', 'pagina']);
      final pedido = chamadas.last.arguments as Map;
      expect(pedido['endereco'], startsWith('http://www.fazenda.pr.gov.br/nfce/qrcode?p='));
      expect(pedido['script'], contains('tabResult'));

      expect(find.byType(TelaConferirNota), findsOneWidget);
      expect(find.text(rs('39,00')), findsOneWidget);
      expect(find.text('Mercado do Bairro'), findsOneWidget);
      expect(find.text('Mercado'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('CEBOLA KG'), 200, scrollable: find.byType(Scrollable).last);
      expect(find.text('0,79 KG x ${rs('2,98')}'), findsOneWidget);
      await tocar(tester, find.text('Guardar despesa'));

      final salvo = repo.itens.last;
      expect((salvo.centavos, salvo.descricao, salvo.categoriaId), (3900, 'Mercado do Bairro', 'mercado'));
      expect(repo.notasNoBanco.values.single.itens, hasLength(2));
      // Volta direto para o Início, sem passar pelo formulário vazio.
      expect(find.byType(TelaConferirNota), findsNothing);
      expect(find.byType(TelaFormulario), findsNothing);
    });

    testWidgets('sem os itens, guarda com o total digitado', (tester) async {
      responder(tester, camera: _link);
      final repo = await abrirDespesa(tester);
      await tocar(tester, find.text('Ler nota fiscal'));
      expect(find.textContaining('Não consegui ler os itens'), findsOneWidget);
      await tocar(tester, find.text('Guardar despesa'));
      expect(find.text('Informe um valor.'), findsOneWidget);
      await tester.enterText(
        find.descendant(of: find.byType(TelaConferirNota), matching: find.byType(TextField)).first,
        '5000',
      );
      await tocar(tester, find.text('Guardar despesa'));
      expect(repo.itens.last.centavos, 5000);
      expect(repo.notasNoBanco.values.single.itens, isEmpty);
    });

    testWidgets('explica QR Code errado, leitor baixando e nota repetida', (tester) async {
      responder(tester, camera: 'https://site.com');
      final repo = await abrirDespesa(tester);
      await tocar(tester, find.text('Ler nota fiscal'));
      expect(find.text('Não é uma nota fiscal'), findsOneWidget);
      await tocar(tester, find.text('Entendi'));

      responder(tester, camera: PlatformException(code: 'baixando'));
      await tocar(tester, find.text('Ler nota fiscal'));
      expect(find.textContaining('está baixando o leitor'), findsOneWidget);

      responder(tester, camera: _link, pagina: _lida);
      await repo.guardarNota(
        NotaFiscal.daPagina(_chave, _lida),
        descricao: 'Mercado',
        categoriaId: 'mercado',
      );
      await tester.pumpAndSettle();
      await tocar(tester, find.text('Ler nota fiscal'));
      await tocar(tester, find.text('Guardar despesa'));
      expect(find.textContaining('já está guardada'), findsOneWidget);
      expect(repo.notasNoBanco, hasLength(1));
    });

    testWidgets('no Gratuito, mostra o que é e leva aos planos', (tester) async {
      final chamadas = responder(tester, camera: _link);
      await abrirDespesa(tester, pro: false);
      await tocar(tester, find.text('Ler nota fiscal'));
      expect(find.byType(TelaNotas), findsOneWidget);
      expect(find.textContaining('Faz parte do PRO Individual'), findsOneWidget);
      expect(chamadas, isEmpty);
    });

    testWidgets('lista as notas, procura um produto e cabe em tela pequena', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 1.6;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final repo = RepositorioFalso()..assinarFamilia();
      await repo.guardarNota(notaDeExemplo, descricao: 'Mercado', categoriaId: 'mercado');
      await abrirApp(tester, repositorio: repo, tela: const Size(320, 640));
      await tocar(tester, find.text('Começar a usar'));
      final navegador = tester.state<NavigatorState>(find.byType(Navigator).first);
      navegador.push(MaterialPageRoute<void>(builder: (_) => const TelaNotas())).ignore();
      await tester.pumpAndSettle();
      expect(find.text('20/Nov/2025 • 3 itens'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'café');
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();
      expect(find.text('CAFÉ 500G'), findsOneWidget);
      expect(find.textContaining('2 UN x ${rs('18,90')}'), findsOneWidget);
      await tester.enterText(find.byType(TextField), '');
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();
      await tocar(tester, find.text('Mercado do Bairro'));
      expect(find.byType(TelaDaNota), findsOneWidget);
      await tester.scrollUntilVisible(find.text('Descontos'), 200, scrollable: find.byType(Scrollable).last);
      navegador
        ..pop()
        ..push(
          MaterialPageRoute<void>(builder: (_) => TelaConferirNota(nota: notaDeExemplo)),
        ).ignore();
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });
}
