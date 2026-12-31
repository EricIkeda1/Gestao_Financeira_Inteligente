import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:xml/xml.dart';

import 'sqlite.dart';

/// Uma aba do Excel, um CSV, um extrato ou uma tabela de banco, já como linhas e colunas. Cada
/// célula é texto, número, data ou nulo.
class Tabela {
  const Tabela(
    this.nome,
    this.linhas, {
    this.banco = false,
    this.inteiras = const {},
    this.tipoDeduzido = false,
  });

  final String nome;
  final List<List<Object?>> linhas;

  /// Veio de um banco de dados, em que só uma das tabelas tem os lançamentos.
  final bool banco;

  /// No banco, as colunas que só aceitam número inteiro.
  final Set<int> inteiras;

  /// Receita e despesa foram deduzidas de um código, sem certeza.
  final bool tipoDeduzido;
}

/// Por que um arquivo não pôde ser lido.
enum ArquivoIlegivel implements Exception { excelAntigo, pdf, grande, vazio, desconhecido }

const _limiteDeBytes = 50 * 1024 * 1024;

/// Descobre o formato pelo conteúdo, e não pela extensão: bancos costumam
/// chamar de ".xls" o que é CSV ou página da internet.
List<Tabela> lerTabelas(Uint8List bytes, {bool dentroDeZip = false}) {
  if (bytes.isEmpty) throw ArquivoIlegivel.vazio;
  if (bytes.length > _limiteDeBytes) throw ArquivoIlegivel.grande;
  bool comeca(List<int> marca) {
    if (bytes.length < marca.length) return false;
    for (var i = 0; i < marca.length; i++) {
      if (bytes[i] != marca[i]) return false;
    }
    return true;
  }

  // .xls de antes de 2007, ou .xlsx protegido por senha.
  if (comeca(const [0xD0, 0xCF, 0x11, 0xE0])) throw ArquivoIlegivel.excelAntigo;
  if (comeca(const [0x25, 0x50, 0x44, 0x46])) throw ArquivoIlegivel.pdf;

  final List<Tabela> tabelas;
  try {
    if (comeca(ascii.encode('SQLite format 3'))) {
      tabelas = lerSqlite(bytes);
    } else if (comeca(const [0x50, 0x4B])) {
      tabelas = _lerZip(bytes, dentroDeZip: dentroDeZip);
    } else {
      final texto = _decodificar(bytes);
      final inicio = texto.substring(0, texto.length.clamp(0, 4000)).toLowerCase();
      tabelas = [
        if (inicio.contains('<ofx') || inicio.contains('ofxheader'))
          _lerOfx(texto)
        else if (inicio.contains('<table') || inicio.contains('<html'))
          _lerHtml(texto)
        else
          Tabela('', _lerCsv(texto)),
      ];
    }
  } on ArquivoIlegivel {
    rethrow;
  } catch (_) {
    throw ArquivoIlegivel.desconhecido;
  }
  final comDados = [
    for (final t in tabelas)
      if (t.linhas.isNotEmpty) t,
  ];
  if (comDados.isEmpty) throw ArquivoIlegivel.vazio;
  return comDados;
}

String _decodificar(Uint8List b) {
  if (b.length >= 2 && (b[0] == 0xFF && b[1] == 0xFE || b[0] == 0xFE && b[1] == 0xFF)) {
    final grande = b[0] == 0xFE;
    return String.fromCharCodes([
      for (var i = 2; i + 1 < b.length; i += 2) grande ? b[i] << 8 | b[i + 1] : b[i + 1] << 8 | b[i],
    ]);
  }
  final inicio = b.length >= 3 && b[0] == 0xEF && b[1] == 0xBB && b[2] == 0xBF ? 3 : 0;
  try {
    return utf8.decode(Uint8List.sublistView(b, inicio));
  } on FormatException {
    // Padrão dos programas antigos no Windows.
    return latin1.decode(b);
  }
}

// CSV ------------------------------------------------------------------------

List<List<Object?>> _lerCsv(String texto) {
  var conteudo = texto;
  String? separador;
  final aviso = RegExp(r'^sep=(.)\r?\n', caseSensitive: false).firstMatch(conteudo);
  if (aviso != null) {
    separador = aviso[1];
    conteudo = conteudo.substring(aviso.end);
  }
  separador ??= _separadorDe(conteudo);
  return _celulas(conteudo, separador);
}

/// O separador certo é o que divide mais linhas no mesmo número de colunas.
String _separadorDe(String texto) {
  var melhor = ';';
  var maior = 0;
  for (final candidato in const ['\t', ';', ',', '|']) {
    final vezes = <int, int>{};
    for (final linha in _celulas(texto, candidato, limite: 60)) {
      if (linha.length > 1) vezes[linha.length] = (vezes[linha.length] ?? 0) + 1;
    }
    for (final MapEntry(key: colunas, value: linhas) in vezes.entries) {
      final pontos = linhas * (colunas - 1);
      if (pontos > maior) {
        maior = pontos;
        melhor = candidato;
      }
    }
  }
  return melhor;
}

List<List<String?>> _celulas(String texto, String separador, {int? limite}) {
  final linhas = <List<String?>>[];
  var linha = <String?>[];
  final campo = StringBuffer();
  var entreAspas = false;

  void fecharCampo() {
    final valor = campo.toString().trim();
    linha.add(valor.isEmpty ? null : valor);
    campo.clear();
  }

  void fecharLinha() {
    fecharCampo();
    if (linha.any((c) => c != null)) linhas.add(linha);
    linha = [];
  }

  for (var i = 0; i < texto.length; i++) {
    final letra = texto[i];
    if (entreAspas) {
      if (letra != '"') {
        campo.write(letra);
      } else if (i + 1 < texto.length && texto[i + 1] == '"') {
        campo.write('"');
        i++;
      } else {
        entreAspas = false;
      }
    } else if (letra == '"' && campo.toString().trim().isEmpty) {
      campo.clear();
      entreAspas = true;
    } else if (letra == separador) {
      fecharCampo();
    } else if (letra == '\n' || letra == '\r') {
      fecharLinha();
      if (limite != null && linhas.length >= limite) return linhas;
    } else {
      campo.write(letra);
    }
  }
  fecharLinha();
  return linhas;
}

// Extrato bancário (OFX) ---------------------------------------------------------

Tabela _lerOfx(String texto) {
  final linhas = <List<Object?>>[
    ['Data', 'Valor', 'Descrição'],
  ];
  final blocos = RegExp(
    r'<STMTTRN>(.*?)(?=<STMTTRN>|</STMTTRN>|</BANKTRANLIST>|$)',
    caseSensitive: false,
    dotAll: true,
  );
  for (final bloco in blocos.allMatches(texto)) {
    // No OFX 1, a marca não tem fechamento: o valor vai até o fim da linha.
    String? ler(String marca) {
      final achado = RegExp('<$marca>([^<\r\n]*)', caseSensitive: false).firstMatch(bloco[1]!);
      final valor = achado == null ? '' : _semMarcas(achado[1]!);
      return valor.isEmpty ? null : valor;
    }

    final data = ler('DTPOSTED');
    linhas.add([
      if (data != null && data.length >= 8)
        '${data.substring(0, 4)}-${data.substring(4, 6)}-${data.substring(6, 8)}'
      else
        null,
      ler('TRNAMT'),
      ler('MEMO') ?? ler('NAME'),
    ]);
  }
  return Tabela('', linhas.length > 1 ? linhas : const []);
}

// Página salva como planilha ---------------------------------------------------------

Tabela _lerHtml(String texto) {
  final linhas = <List<Object?>>[];
  final marcaLinha = RegExp(r'<tr\b[^>]*>(.*?)(?=<tr\b|</tr>|</table>|$)', caseSensitive: false, dotAll: true);
  final marcaCelula = RegExp(
    r'<t[dh]\b[^>]*>(.*?)(?=<t[dh]\b|</t[dh]>|$)',
    caseSensitive: false,
    dotAll: true,
  );
  for (final linha in marcaLinha.allMatches(texto)) {
    final celulas = [
      for (final celula in marcaCelula.allMatches(linha[1]!))
        if (_semMarcas(celula[1]!) case final valor when valor.isNotEmpty) valor else null,
    ];
    if (celulas.any((c) => c != null)) linhas.add(celulas);
  }
  return Tabela('', linhas);
}

String _semMarcas(String html) => html
    .replaceAll(RegExp('<[^>]*>'), ' ')
    .replaceAllMapped(RegExp(r'&#(\d+);'), (m) => String.fromCharCode(int.parse(m[1]!)))
    .replaceAll('&nbsp;', ' ')
    .replaceAll('&lt;', '<')
    .replaceAll('&gt;', '>')
    .replaceAll('&quot;', '"')
    .replaceAll('&amp;', '&')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

// Excel (.xlsx) ------------------------------------------------------------------------

/// Um .xlsx é um zip. Se for um zip comum, como os backups de alguns apps,
/// procura dentro dele o primeiro arquivo que dê para ler.
List<Tabela> _lerZip(Uint8List bytes, {required bool dentroDeZip}) {
  final zip = ZipDecoder().decodeBytes(bytes);
  if (zip.findFile('xl/workbook.xml') != null) return _lerExcel(zip);
  if (dentroDeZip) throw ArquivoIlegivel.desconhecido;
  final extensao = RegExp(r'\.(sqlite3?|db3?|xlsx|csv|ofx)$', caseSensitive: false);
  for (final arquivo in zip.files) {
    if (!arquivo.isFile || arquivo.size > _limiteDeBytes || !extensao.hasMatch(arquivo.name)) {
      continue;
    }
    try {
      return lerTabelas(arquivo.content, dentroDeZip: true);
    } on ArquivoIlegivel {
      continue;
    }
  }
  throw ArquivoIlegivel.desconhecido;
}

/// O .xlsx guarda arquivos XML: a lista de abas, os textos (que ficam
/// fora das células), os formatos (que dizem o que é data) e cada aba.
List<Tabela> _lerExcel(Archive zip) {
  XmlDocument? abrir(String caminho) {
    final arquivo = zip.findFile(caminho);
    return arquivo == null ? null : XmlDocument.parse(utf8.decode(arquivo.content));
  }

  final livro = abrir('xl/workbook.xml');
  if (livro == null) throw ArquivoIlegivel.desconhecido;

  final textos = <String>[
    for (final item in _todos(abrir('xl/sharedStrings.xml'), 'si')) _textoDe(item),
  ];
  final formatosDeData = _formatosDeData(abrir('xl/styles.xml'));
  final base1904 = _todos(livro, 'workbookPr').any(
    (e) => const ['1', 'true'].contains(_atributo(e, 'date1904')),
  );
  final caminhos = {
    for (final r in _todos(abrir('xl/_rels/workbook.xml.rels'), 'Relationship'))
      _atributo(r, 'Id'): _atributo(r, 'Target') ?? '',
  };

  final tabelas = <Tabela>[];
  for (final aba in _todos(livro, 'sheet')) {
    if ((_atributo(aba, 'state') ?? 'visible') != 'visible') continue;
    final id = aba.attributes.where((a) => a.name.local == 'id').firstOrNull?.value;
    final destino = caminhos[id];
    if (destino == null) continue;
    final folha = abrir(destino.startsWith('/') ? destino.substring(1) : 'xl/$destino');
    final linhas = <List<Object?>>[];
    for (final linha in _todos(folha, 'row')) {
      final celulas = <Object?>[];
      for (final c in linha.childElements.where((e) => e.name.local == 'c')) {
        final coluna = _coluna(_atributo(c, 'r')) ?? celulas.length;
        // Uma coluna absurda indica arquivo estragado, não uma planilha larga.
        if (coluna > 500) continue;
        while (celulas.length < coluna) {
          celulas.add(null);
        }
        celulas.add(_valorDe(c, textos, formatosDeData, base1904: base1904));
      }
      while (celulas.isNotEmpty && celulas.last == null) {
        celulas.removeLast();
      }
      if (celulas.isNotEmpty) linhas.add(celulas);
    }
    tabelas.add(Tabela(_atributo(aba, 'name') ?? '', linhas));
  }
  return tabelas;
}

/// Ignora o prefixo das marcas, que muda conforme o programa que salvou.
Iterable<XmlElement> _todos(XmlNode? raiz, String nome) =>
    raiz == null ? const [] : raiz.descendantElements.where((e) => e.name.local == nome);

String? _atributo(XmlElement e, String nome) =>
    e.attributes.where((a) => a.name.local == nome).firstOrNull?.value;

/// Junta os pedaços de um texto com formatação, sem a leitura fonética.
String _textoDe(XmlElement item) => [
  for (final t in _todos(item, 't'))
    if (t.parentElement?.name.local != 'rPh') t.innerText,
].join();

/// "BC12" → 54
int? _coluna(String? referencia) {
  if (referencia == null) return null;
  var coluna = 0;
  for (final letra in referencia.codeUnits) {
    if (letra < 65 || letra > 90) break;
    coluna = coluna * 26 + letra - 64;
  }
  return coluna == 0 ? null : coluna - 1;
}

/// Posições dos estilos que mostram data ou hora.
Set<int> _formatosDeData(XmlDocument? estilos) {
  final proprios = {
    for (final f in _todos(estilos, 'numFmt'))
      int.tryParse(_atributo(f, 'numFmtId') ?? ''): (_atributo(f, 'formatCode') ?? '')
          .replaceAll(RegExp(r'"[^"]*"|\[[^\]]*\]|\\.'), '')
          .toLowerCase(),
  };
  bool data(int? id) {
    if (id == null) return false;
    final codigo = proprios[id];
    if (codigo != null) return !codigo.contains('general') && RegExp('[dyh]|mm').hasMatch(codigo);
    return id >= 14 && id <= 22 || id >= 27 && id <= 36 || id >= 45 && id <= 47 || id >= 50 && id <= 58;
  }

  final lista = _todos(estilos, 'cellXfs').firstOrNull;
  if (lista == null) return const {};
  return {
    for (final (i, xf) in lista.childElements.indexed)
      if (data(int.tryParse(_atributo(xf, 'numFmtId') ?? ''))) i,
  };
}

Object? _valorDe(
  XmlElement celula,
  List<String> textos,
  Set<int> formatosDeData, {
  required bool base1904,
}) {
  final tipo = _atributo(celula, 't') ?? 'n';
  if (tipo == 'inlineStr') return _limpo(_textoDe(celula));
  final v = celula.childElements.where((e) => e.name.local == 'v').firstOrNull?.innerText;
  if (v == null || v.isEmpty) return null;
  switch (tipo) {
    case 's':
      final i = int.tryParse(v);
      return i == null || i >= textos.length ? null : _limpo(textos[i]);
    case 'str' || 'd':
      return _limpo(v);
    case 'b' || 'e':
      return null;
  }
  final numero = num.tryParse(v);
  if (numero == null) return _limpo(v);
  if (!formatosDeData.contains(int.tryParse(_atributo(celula, 's') ?? ''))) return numero;
  if (numero < 1) {
    final minutos = (numero * 24 * 60).round();
    String dois(int n) => n.toString().padLeft(2, '0');
    return '${dois(minutos ~/ 60)}:${dois(minutos % 60)}';
  }
  return dataDoExcel(base1904 ? numero + 1462 : numero);
}

String? _limpo(String texto) {
  final limpo = texto.replaceAll('\u00A0', ' ').trim();
  return limpo.isEmpty ? null : limpo;
}

/// O Excel guarda datas como dias desde 30/12/1899; a parte quebrada é a hora.
DateTime dataDoExcel(num serial) {
  final dias = serial.floor();
  final minutos = ((serial - dias) * 24 * 60).round();
  return DateTime(1899, 12, 30 + dias, 0, minutos);
}
