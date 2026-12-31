import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:gestao_financeira_inteligente/dados/modelos.dart';
import 'package:gestao_financeira_inteligente/importacao/detector.dart';
import 'package:gestao_financeira_inteligente/importacao/planilha.dart';
import 'package:gestao_financeira_inteligente/importacao/sugestao.dart';
import 'package:gestao_financeira_inteligente/importacao/textos.dart';

Leitura _ler(
  Uint8List bytes, {
  String nome = 'extrato.csv',
  Map<Campo, int>? colunas,
  DateTime? mes,
  bool inverter = false,
}) => detectar(
  lerTabelas(bytes),
  arquivo: nome,
  hoje: DateTime(2025, 11, 23),
  colunas: colunas,
  mes: mes,
  inverter: inverter,
);

Leitura _texto(String texto, {String nome = 'extrato.csv'}) => _ler(utf8.encode(texto), nome: nome);

const _despesasDoRoom = 1248009;

/// "2025-03-05 +4200.00 Salário [Categoria]", do mais antigo para o mais novo.
List<String> _resumo(Leitura l) => [
  for (final i in l.lancamentos.reversed)
    '${dataIso(i.quando)} ${i.tipo == Tipo.receita ? '+' : '-'}${decimalDe(i.centavos)}'
        '${i.descricao.isEmpty ? '' : ' ${i.descricao}'}'
        '${i.categoria == null ? '' : ' [${i.categoria}]'}',
];

void main() {
  test('dinheiro em qualquer formato', () {
    for (final (texto, centavos) in <(Object?, int?)>[
      ('R\$ 1.234,56', 123456),
      ('1,234.56', 123456),
      ('-50,00', -5000),
      ('(50,00)', -5000),
      ('50,00 D', -5000),
      ('50,00 C', 5000),
      ('- R\$\u00A010', -1000),
      ('\u221212,5', -1250),
      ('1.234', 123400),
      ('1.234.567', 123456700),
      ('12.50', 1250),
      ('0,500', 50),
      (89.9, 8990),
      (356.78, 35678),
      ('23/11/2025', null),
      ('Mercado 24h', null),
      ('123.456.789-00', null),
      ('', null),
    ]) {
      expect(centavosDoTexto(texto), centavos, reason: '$texto');
    }
  });

  test('datas em qualquer formato', () {
    for (final (texto, esperada) in <(Object?, DateTime?)>[
      ('23/11/2025', DateTime(2025, 11, 23)),
      ('3/2/25', DateTime(2025, 2, 3)),
      ('23-11-2025', DateTime(2025, 11, 23)),
      ('31.12.2024', DateTime(2024, 12, 31)),
      ('05/03', DateTime(2023, 3, 5)),
      ('2025-11-23', DateTime(2025, 11, 23)),
      ('2025-11-23T10:30:00.000Z', DateTime(2025, 11, 23, 10, 30)),
      ('23/11/2025 às 14:05', DateTime(2025, 11, 23, 14, 5)),
      ('23/11/2025 02:05:10 PM', DateTime(2025, 11, 23, 14, 5)),
      ('23 nov 2025', DateTime(2025, 11, 23)),
      ('23/Nov/2025', DateTime(2025, 11, 23)),
      ('5 de março de 2025', DateTime(2025, 3, 5)),
      ('Nov 23, 2025', DateTime(2025, 11, 23)),
      ('seg, 05/01/2026', DateTime(2026, 1, 5)),
      (45721, DateTime(2025, 3, 5)),
      ('31/02/2025', null),
      ('12.50', null),
      ('Mercado', null),
    ]) {
      expect(dataDoTexto(texto, mesPrimeiro: false, ano: 2023), esperada, reason: '$texto');
    }
  });

  group('planilha do Excel', () {
    for (final arquivo in ['casa.xlsx', 'casa_openpyxl.xlsx']) {
      test('$arquivo: título em cima, data só na primeira linha do dia, total e aba oculta', () {
        final l = _ler(File('test/arquivos/$arquivo').readAsBytesSync(), nome: arquivo);
        expect(_resumo(l), [
          '2025-03-05 +4200.00 Salário março [Salário]',
          '2025-03-06 -150.00 Gasolina [Transporte]',
          '2025-03-06 -356.78 Supermercado Pão & Cia [Mercado]',
          '2025-03-20 -89.90 Presente da mãe [Presentes]',
          '2025-04-01 -1250.00 Aluguel [Moradia]',
        ]);
        expect(l.lancamentos[1].quando, DateTime(2025, 3, 20, 14, 30));
        expect(l.semSinal, isFalse);
        expect(l.semData, isFalse);
      });
    }

    test('orçamento com um mês por coluna', () {
      final l = _ler(File('test/arquivos/orcamento.xlsx').readAsBytesSync(), nome: 'orcamento.xlsx');
      final linhas = _resumo(l);
      expect(linhas, hasLength(13));
      expect(linhas, contains('2025-02-01 +350.50 Freela'));
      expect(linhas, contains('2025-04-01 -1250.00 Aluguel'));
      expect(linhas.where((i) => i.contains('Total') || i.contains('Saldo')), isEmpty);
    });
  });

  test('extrato do Nubank: conta e fatura', () {
    expect(
      _resumo(
        _texto(
          'Data,Valor,Identificador,Descrição\n'
          '01/11/2025,-45.90,6543-ab,Compra no débito - PADARIA\n'
          '03/11/2025,1500.00,6544-ab,Transferência Recebida - MARIA\n',
        ),
      ),
      ['2025-11-01 -45.90 Compra no débito - PADARIA', '2025-11-03 +1500.00 Transferência Recebida - MARIA'],
    );
    expect(
      _resumo(
        _texto(
          'date,title,amount\n2025-10-02,Netflix,44.90\n2025-10-05,Pagamento recebido,-300.00\n',
          nome: 'Nubank_2025-10.csv',
        ),
      ),
      ['2025-10-02 -44.90 Netflix', '2025-10-05 +300.00 Pagamento recebido'],
    );
  });

  test('outro app de finanças: tipo, categoria e acentos do Windows', () {
    final l = _ler(
      latin1.encode(
        '"Data";"Descrição";"Valor";"Conta";"Categoria";"Tipo"\r\n'
        '"10/01/2024";"Almoço; com amigos";"1.045,50";"Carteira";"Alimentação";"Despesa"\r\n'
        '"12/01/2024";"Venda do notebook";"2.300,00";"Banco";"Vendas";"Receita"\r\n',
      ),
    );
    expect(_resumo(l), [
      '2024-01-10 -1045.50 Almoço; com amigos [Alimentação]',
      '2024-01-12 +2300.00 Venda do notebook [Vendas]',
    ]);
  });

  test('sem cabeçalho, com saldo ao lado e linhas de saldo', () {
    final l = _texto(
      '01/02/2025;SALDO ANTERIOR;;100,00\n'
      '02/02/2025;PIX TRANSF JOAO;-50,00;50,00\n'
      '03/02/2025;TED RECEBIDA;200,00;250,00\n'
      '04/02/2025;UBER VIAGEM;-30,00;220,00\n',
    );
    expect(_resumo(l), [
      '2025-02-02 -50.00 PIX TRANSF JOAO',
      '2025-02-03 +200.00 TED RECEBIDA',
      '2025-02-04 -30.00 UBER VIAGEM',
    ]);
  });

  test('data no padrão americano e colunas em inglês', () {
    expect(
      _resumo(_texto('Date,Description,Debit,Credit\n01/25/2025,Coffee,"1,004.50",\n02/03/2025,Pay,,"2,000.00"\n')),
      ['2025-01-25 -1004.50 Coffee', '2025-02-03 +2000.00 Pay'],
    );
  });

  test('tabela copiada sem datas usa o mês escolhido e avisa', () {
    final bytes = utf8.encode('Item\tValor\nAluguel\t1.200,00\nSalário\t4.000,00\nTotal\t5.200,00\n');
    final l = _ler(bytes, mes: DateTime(2025, 8));
    expect(_resumo(l), ['2025-08-01 +4000.00 Salário', '2025-08-01 -1200.00 Aluguel']);
    expect((l.semData, l.semSinal, l.ignoradas), (true, true, 1));
    expect(_resumo(_ler(bytes, mes: DateTime(2025, 8), inverter: true)).last, endsWith('+1200.00 Aluguel'));
  });

  test('extrato OFX e página salva como .xls', () {
    expect(
      _resumo(
        _texto(
          'OFXHEADER:100\n<OFX><BANKTRANLIST>\n'
          '<STMTTRN>\n<TRNTYPE>DEBIT\n<DTPOSTED>20251105120000[-3:BRT]\n<TRNAMT>-32.10\n<MEMO>Farm&amp;cia\n</STMTTRN>\n'
          '<STMTTRN>\n<TRNTYPE>CREDIT\n<DTPOSTED>20251106\n<TRNAMT>10.00\n<NAME>Pix\n</STMTTRN>\n'
          '</BANKTRANLIST></OFX>',
          nome: 'extrato.ofx',
        ),
      ),
      ['2025-11-05 -32.10 Farm&cia', '2025-11-06 +10.00 Pix'],
    );
    expect(
      _resumo(
        _texto(
          '<html><table><tr><th>Data</th><th>Histórico</th><th>Valor (R\$)</th></tr>'
          '<tr><td>07/11/2025</td><td>Conta&nbsp;de luz</td><td>-120,00</td></tr>'
          '<tr><td>08/11/2025</td><td>Pix</td><td>20,00</td></tr></table></html>',
          nome: 'extrato.xls',
        ),
      ),
      ['2025-11-07 -120.00 Conta de luz', '2025-11-08 +20.00 Pix'],
    );
  });

  test('parcela, status e código não confundem o valor', () {
    final l = _texto(
      'Código;Data;Estabelecimento;Parcela;Status;Valor\n'
      '1001;05/01/2025;Loja A;1/12;Pago;100,00\n'
      '1002;06/01/2025;Loja B;2/3;Pago;59,90\n',
    );
    expect(_resumo(l), ['2025-01-05 -100.00 Loja A', '2025-01-06 -59.90 Loja B']);
    expect(l.semSinal, isTrue);
  });

  test('resumo com um mês por linha', () {
    expect(
      _resumo(_texto('Mês;Receitas;Despesas\nJaneiro;5.000,00;3.200,50\nfev/24;5.100,00;0\n')),
      ['2024-02-01 +5100.00', '2025-01-01 -3200.50', '2025-01-01 +5000.00'],
    );
  });

  test('uma aba por mês, sem coluna de data', () {
    final l = detectar(
      const [
        Tabela('Janeiro', [
          ['Conta', 'Valor'],
          ['Luz', 120.5],
          ['Água', 60],
        ]),
        Tabela('Fevereiro 2024', [
          ['Conta', 'Valor'],
          ['Luz', 99],
          ['Internet', 100],
        ]),
      ],
      arquivo: 'contas 2025.xlsx',
      hoje: DateTime(2025, 11, 23),
    );
    expect(_resumo(l).toSet(), {
      '2024-02-01 -99.00 Luz',
      '2024-02-01 -100.00 Internet',
      '2025-01-01 -120.50 Luz',
      '2025-01-01 -60.00 Água',
    });
    expect(l.semData, isFalse);
  });

  group('banco SQLite de outro app', () {
    Leitura abrir(String nome, {String? tabela, bool? emCentavos}) => detectar(
      lerTabelas(File('test/arquivos/$nome').readAsBytesSync()),
      arquivo: nome,
      hoje: DateTime(2025, 11, 23),
      tabela: tabela,
      emCentavos: emCentavos,
    );
    int soma(Leitura l, Tipo tipo) =>
        l.lancamentos.where((i) => i.tipo == tipo).fold(0, (s, i) => s + i.centavos);

    test('acha a tabela certa, liga as categorias e lê centavos e datas em número', () {
      final l = abrir('app_room.sqlite');
      expect(l.tabelas.single.tabela.nome, 'transactions');
      expect(l.lancamentos, hasLength(891), reason: 'os 9 marcados como apagados ficam de fora');
      expect(soma(l, Tipo.despesa), _despesasDoRoom);
      expect(soma(l, Tipo.receita), 30 * 500000);
      final primeiro = l.lancamentos.last;
      expect(primeiro.quando.toUtc(), DateTime.utc(2025, 1, 1, 12));
      expect((primeiro.descricao, primeiro.categoria), ('Salário', 'Salário'));
      expect(l.lancamentos[l.lancamentos.length - 2].categoria, 'Mercado');
      // Texto maior que uma página do arquivo.
      expect(l.lancamentos.where((i) => i.descricao.startsWith('Lista comprida xxx')), hasLength(1));
      expect((l.emCentavos, l.semSinal), (true, true));
      expect(soma(abrir('app_room.sqlite', emCentavos: false), Tipo.receita), 30 * 50000000);
      expect(l.tabelasDoBanco['budgets'], 1499);
      expect(abrir('app_room.sqlite', tabela: 'budgets').lancamentos, hasLength(1499));
    });

    test('receitas e despesas em tabelas separadas, com texto em UTF-16', () {
      expect(_resumo(abrir('app_simples.db')), [
        '2025-05-05 +3000.00 Salário',
        '2025-05-10 +1500.50 Freela – maio',
        '2025-05-11 -12.90 Pão [Padaria]',
        '2025-05-12 -200.00 Luz [Casa]',
      ]);
    });

    test('backup em zip, com UUID e o tipo guardado na categoria', () {
      expect(_resumo(abrir('backup.zip')), [
        '2025-05-01 -45.90 Feira [Mercado]',
        '2025-05-02 +300.00 [Vendas]',
      ]);
    });

    test('arquivo cortado não trava', () {
      final bytes = File('test/arquivos/app_room.sqlite').readAsBytesSync();
      final metade = Uint8List.sublistView(bytes, 0, bytes.length ~/ 2);
      try {
        expect(lerTabelas(metade), isNotEmpty);
      } on ArquivoIlegivel catch (e) {
        expect(e, ArquivoIlegivel.desconhecido);
      }
    });
  });

  test('a pessoa pode dizer qual coluna é cada coisa', () {
    final bytes = utf8.encode('aa;bb;cc\nx1;y;5,00\nx2;z;7,00\n');
    expect(_ler(bytes, colunas: {Campo.descricao: 1, Campo.valor: 2}).lancamentos, hasLength(2));
  });

  test('arquivos que não dá para ler são explicados', () {
    void falha(List<int> bytes, ArquivoIlegivel motivo) =>
        expect(() => lerTabelas(Uint8List.fromList(bytes)), throwsA(motivo));
    falha([], ArquivoIlegivel.vazio);
    falha([0xD0, 0xCF, 0x11, 0xE0, 1], ArquivoIlegivel.excelAntigo);
    falha(utf8.encode('%PDF-1.7'), ArquivoIlegivel.pdf);
    falha([0x50, 0x4B, 3, 4, 9, 9, 9], ArquivoIlegivel.desconhecido);
  });

  test('categoria: a da planilha, a já usada e a das palavras', () {
    const categorias = [
      Categoria(id: 'm', nome: 'Mercado', tipo: Tipo.despesa, icone: 'carrinho'),
      Categoria(id: 't', nome: 'Transporte', tipo: Tipo.despesa, icone: 'carro'),
    ];
    final sugestao = SugestaoDeCategoria(categorias, [
      Movimento(
        tipo: Tipo.despesa,
        centavos: 1,
        descricao: 'Loja do Zé',
        quando: DateTime(2025),
        categoriaId: 'm',
      ),
    ]);
    (String?, String?) para(String descricao, [String? daPlanilha]) {
      final i = sugestao.aplicar(
        Lancamento(
          tipo: Tipo.despesa,
          centavos: 1,
          descricao: descricao,
          quando: DateTime(2025),
          categoria: daPlanilha,
        ),
      );
      return (i.categoria, i.icone);
    }

    expect(para('qualquer', 'MERCADO'), ('Mercado', 'carrinho'));
    expect(para('qualquer', 'Farmácia'), ('Farmácia', 'saude'));
    expect(para('LOJA DO ZE'), ('Mercado', 'carrinho'));
    expect(para('Uber *Trip'), ('Transporte', 'carro'));
    expect(para('Netflix'), (null, null), reason: 'Lazer não existe nesta carteira');
  });
}
