import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';

import '../dados/modelos.dart';
import 'dados.dart';

// Posições em cellXfs, no fim deste arquivo.
const _titulo = 1;
const _dataHora = 2;
const _valor = 3;
const _receita = 4;
const _despesa = 5;

/// Uma planilha .xlsx com uma aba para cada assunto. Os títulos são os que a
/// importação reconhece, então o arquivo também volta para o app.
Uint8List gerarExcel(DadosExportados d, {bool ingles = false}) {
  String t(String portugues, String emIngles) => ingles ? emIngles : portugues;
  String tipo(Tipo tipo) =>
      tipo == Tipo.receita ? t('Receita', 'Income') : t('Despesa', 'Expense');

  final abas = [
    _Aba(
      t('Lançamentos', 'Entries'),
      [
        (t('Data', 'Date'), 18),
        (t('Tipo', 'Type'), 11),
        (t('Categoria', 'Category'), 22),
        (t('Descrição', 'Description'), 44),
        (t('Conta', 'Account'), 18),
        (t('Valor', 'Amount'), 15),
      ],
      [
        for (final l in d.lancamentos)
          [
            _data(l.quando),
            _texto(tipo(l.tipo)),
            _texto(l.categoria ?? ''),
            _texto(l.descricao),
            _texto(l.conta),
            _dinheiro(l.centavos, l.tipo == Tipo.receita ? _receita : _despesa),
          ],
      ],
    ),
    _Aba(
      t('Transferências', 'Transfers'),
      [
        (t('Data', 'Date'), 18),
        (t('De', 'From'), 22),
        (t('Para', 'To'), 22),
        (t('Valor', 'Amount'), 15),
      ],
      [
        for (final x in d.transferencias)
          [_data(x.quando), _texto(x.de), _texto(x.para), _dinheiro(x.centavos, _valor)],
      ],
    ),
    _Aba(
      t('Contas', 'Accounts'),
      [(t('Conta', 'Account'), 24), (t('Saldo', 'Balance'), 15)],
      [
        for (final c in d.contas) [_texto(c.nome), _dinheiro(c.saldo, _valor)],
      ],
    ),
    _Aba(
      t('Categorias', 'Categories'),
      [(t('Categoria', 'Category'), 24), (t('Tipo', 'Type'), 11)],
      [
        for (final c in d.categorias) [_texto(c.nome), _texto(tipo(c.tipo))],
      ],
    ),
  ];

  final zip = Archive();
  void gravar(String caminho, String xml) {
    final bytes = utf8.encode('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n$xml');
    zip.addFile(ArchiveFile.bytes(caminho, bytes));
  }

  const tipos = 'application/vnd.openxmlformats-officedocument.spreadsheetml';
  const relacoes = 'http://schemas.openxmlformats.org/officeDocument/2006/relationships';
  const pacote = 'http://schemas.openxmlformats.org/package/2006';
  gravar(
    '[Content_Types].xml',
    '<Types xmlns="$pacote/content-types">'
        '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
        '<Default Extension="xml" ContentType="application/xml"/>'
        '<Override PartName="/xl/workbook.xml" ContentType="$tipos.sheet.main+xml"/>'
        '<Override PartName="/xl/styles.xml" ContentType="$tipos.styles+xml"/>'
        '${[
          for (var i = 1; i <= abas.length; i++)
            '<Override PartName="/xl/worksheets/sheet$i.xml" ContentType="$tipos.worksheet+xml"/>',
        ].join()}'
        '</Types>',
  );
  gravar(
    '_rels/.rels',
    '<Relationships xmlns="$pacote/relationships">'
        '<Relationship Id="rId1" Type="$relacoes/officeDocument" Target="xl/workbook.xml"/>'
        '</Relationships>',
  );
  gravar(
    'xl/workbook.xml',
    '<workbook xmlns="$_folha" xmlns:r="$relacoes"><sheets>'
        '${[
          for (final (i, aba) in abas.indexed)
            '<sheet name="${aba.nome}" sheetId="${i + 1}" r:id="rId${i + 1}"/>',
        ].join()}'
        '</sheets></workbook>',
  );
  gravar(
    'xl/_rels/workbook.xml.rels',
    '<Relationships xmlns="$pacote/relationships">'
        '${[
          for (var i = 1; i <= abas.length; i++)
            '<Relationship Id="rId$i" Type="$relacoes/worksheet" Target="worksheets/sheet$i.xml"/>',
        ].join()}'
        '<Relationship Id="rId${abas.length + 1}" Type="$relacoes/styles" Target="styles.xml"/>'
        '</Relationships>',
  );
  gravar('xl/styles.xml', _estilos(ingles ? 'yyyy-mm-dd hh:mm' : 'dd/mm/yyyy hh:mm'));
  for (final (i, aba) in abas.indexed) {
    gravar('xl/worksheets/sheet${i + 1}.xml', aba.xml());
  }
  return Uint8List.fromList(ZipEncoder().encode(zip));
}

const _folha = 'http://schemas.openxmlformats.org/spreadsheetml/2006/main';

class _Aba {
  const _Aba(this.nome, this.colunas, this.linhas);
  final String nome;

  /// Título e largura.
  final List<(String, int)> colunas;

  /// Células já em XML.
  final List<List<String>> linhas;

  String xml() {
    final ultima = String.fromCharCode(64 + colunas.length);
    final s = StringBuffer(
      // A linha de títulos fica parada enquanto o resto rola.
      '<worksheet xmlns="$_folha"><sheetViews><sheetView workbookViewId="0">'
      '<pane ySplit="1" topLeftCell="A2" activePane="bottomLeft" state="frozen"/>'
      '</sheetView></sheetViews><cols>',
    );
    for (final (i, (_, largura)) in colunas.indexed) {
      s.write('<col min="${i + 1}" max="${i + 1}" width="$largura" customWidth="1"/>');
    }
    s.write('</cols><sheetData><row r="1">');
    s
      ..writeAll(_naLinha(1, [for (final (nome, _) in colunas) _texto(nome, estilo: _titulo)]))
      ..write('</row>');
    for (final (i, linha) in linhas.indexed) {
      s
        ..write('<row r="${i + 2}">')
        ..writeAll(_naLinha(i + 2, linha))
        ..write('</row>');
    }
    s.write('</sheetData><autoFilter ref="A1:$ultima${linhas.length + 1}"/></worksheet>');
    return s.toString();
  }

  /// Escreve em cada célula a posição dela, como "B7".
  Iterable<String> _naLinha(int linha, List<String> celulas) sync* {
    for (final (i, celula) in celulas.indexed) {
      yield '<c r="${String.fromCharCode(65 + i)}$linha"${celula.substring(2)}';
    }
  }
}

/// Texto gravado como texto: "=1+1" não vira fórmula.
String _texto(String texto, {int estilo = 0}) {
  if (texto.isEmpty) return '<c/>';
  // O XML não aceita caracteres de controle nem metade de um emoji.
  final limpo = const HtmlEscape(HtmlEscapeMode.element).convert(
    String.fromCharCodes(
      texto.runes.where(
        (r) => (r >= 0x20 || r == 0x09 || r == 0x0A) && (r < 0xD800 || r > 0xDFFF) && r < 0xFFFE ||
            r > 0xFFFF,
      ),
    ),
  );
  return '<c s="$estilo" t="inlineStr"><is><t xml:space="preserve">$limpo</t></is></c>';
}

String _dinheiro(int centavos, int estilo) => '<c s="$estilo"><v>${decimalDe(centavos)}</v></c>';

/// O Excel guarda datas como dias desde 30/12/1899. Em UTC, para o horário de
/// verão não deslocar nada.
String _data(DateTime q) {
  final minutos = DateTime.utc(
    q.year,
    q.month,
    q.day,
    q.hour,
    q.minute,
  ).difference(DateTime.utc(1899, 12, 30)).inMinutes;
  return '<c s="$_dataHora"><v>${minutos / 1440}</v></c>';
}

String _estilos(String formatoDaData) =>
    '<styleSheet xmlns="$_folha">'
    '<numFmts count="1"><numFmt numFmtId="164" formatCode="$formatoDaData"/></numFmts>'
    '<fonts count="4">'
    '<font><sz val="11"/><name val="Calibri"/></font>'
    '<font><b/><sz val="11"/><color rgb="FFFFFFFF"/><name val="Calibri"/></font>'
    '<font><sz val="11"/><color rgb="FF1B7F3B"/><name val="Calibri"/></font>'
    '<font><sz val="11"/><color rgb="FFC00707"/><name val="Calibri"/></font>'
    '</fonts>'
    '<fills count="3"><fill><patternFill patternType="none"/></fill>'
    '<fill><patternFill patternType="gray125"/></fill>'
    '<fill><patternFill patternType="solid"><fgColor rgb="FF5B3FA8"/></patternFill></fill></fills>'
    '<borders count="1"><border/></borders>'
    '<cellStyleXfs count="1"><xf/></cellStyleXfs>'
    '<cellXfs count="6">'
    '<xf xfId="0"/>'
    '<xf fontId="1" fillId="2" applyFont="1" applyFill="1" xfId="0"/>'
    '<xf numFmtId="164" applyNumberFormat="1" xfId="0"/>'
    '<xf numFmtId="4" applyNumberFormat="1" xfId="0"/>'
    '<xf numFmtId="4" fontId="2" applyNumberFormat="1" applyFont="1" xfId="0"/>'
    '<xf numFmtId="4" fontId="3" applyNumberFormat="1" applyFont="1" xfId="0"/>'
    '</cellXfs></styleSheet>';
