import 'dart:convert';
import 'dart:typed_data';

typedef TabelaParaGravar = ({String nome, String colunas, List<List<Object?>> linhas});

const _pagina = 4096;

/// Monta um banco SQLite novo, sem precisar da biblioteca dele no aparelho.
/// Aceita nulo, texto, inteiro de até 32 bits e número quebrado. Toda tabela
/// ganha uma coluna "id" na frente, contada a partir de 1.
/// O formato está em https://sqlite.org/fileformat2.html
Uint8List gravarSqlite(List<TabelaParaGravar> tabelas) {
  // A primeira página é a lista de tabelas, preenchida no fim.
  final paginas = [Uint8List(_pagina)];
  final lista = <Uint8List>[];
  for (final (i, t) in tabelas.indexed) {
    final raiz = _gravarTabela(paginas, t.linhas);
    final sql = 'CREATE TABLE ${t.nome} (id INTEGER PRIMARY KEY, ${t.colunas})';
    lista.add(_celula(i + 1, ['table', t.nome, t.nome, raiz, sql]));
  }
  final primeira = _montar(lista, inicio: 100)..setAll(0, ascii.encode('SQLite format 3\u0000'));
  paginas[0] = primeira;
  ByteData.sublistView(primeira)
    ..setUint16(16, _pagina)
    ..setUint8(18, 1)
    ..setUint8(19, 1)
    ..setUint8(21, 64)
    ..setUint8(22, 32)
    ..setUint8(23, 32)
    ..setUint32(24, 1) // Contador de mudanças; precisa ser igual ao da posição 92.
    ..setUint32(28, paginas.length)
    ..setUint32(40, 1)
    ..setUint32(44, 4)
    ..setUint32(56, 1) // UTF-8
    ..setUint32(92, 1)
    ..setUint32(96, 3045000);

  final arquivo = BytesBuilder(copy: false);
  paginas.forEach(arquivo.add);
  return arquivo.toBytes();
}

/// Grava as linhas em páginas e, por cima, as páginas que apontam para elas.
/// Devolve o número da página do topo.
int _gravarTabela(List<Uint8List> paginas, List<List<Object?>> linhas) {
  var nivel = <({int ultima, int pagina})>[];
  void fechar(int ultima, Uint8List pagina) {
    paginas.add(pagina);
    nivel.add((ultima: ultima, pagina: paginas.length));
  }

  var celulas = <Uint8List>[];
  var ocupado = 8;
  for (final (i, linha) in linhas.indexed) {
    final celula = _celula(i + 1, [null, ...linha]);
    if (ocupado + celula.length + 2 > _pagina) {
      fechar(i, _montar(celulas));
      celulas = [];
      ocupado = 8;
    }
    celulas.add(celula);
    ocupado += celula.length + 2;
  }
  fechar(linhas.length, _montar(celulas));

  // Cada página de passagem comporta mais de 300 filhas.
  while (nivel.length > 1) {
    final filhas = nivel;
    nivel = [];
    final grupos = (filhas.length / 300).ceil();
    for (var g = 0; g < grupos; g++) {
      final grupo = filhas.sublist(
        g * filhas.length ~/ grupos,
        (g + 1) * filhas.length ~/ grupos,
      );
      fechar(
        grupo.last.ultima,
        _montar([
          for (final f in grupo.take(grupo.length - 1))
            Uint8List.fromList([..._quatroBytes(f.pagina), ..._varint(f.ultima)]),
        ], ultimaFilha: grupo.last.pagina),
      );
    }
  }
  return nivel.single.pagina;
}

/// Cabeçalho, posições das células e, do fim para o começo, as células.
Uint8List _montar(List<Uint8List> celulas, {int inicio = 0, int? ultimaFilha}) {
  final pagina = Uint8List(_pagina);
  final dados = ByteData.sublistView(pagina);
  final posicoes = inicio + (ultimaFilha == null ? 8 : 12);
  var fim = _pagina;
  for (final (i, celula) in celulas.indexed) {
    fim -= celula.length;
    if (fim < posicoes + 2 * celulas.length) throw ArgumentError('Não cabe na página');
    pagina.setAll(fim, celula);
    dados.setUint16(posicoes + 2 * i, fim);
  }
  dados
    ..setUint8(inicio, ultimaFilha == null ? 0x0D : 0x05)
    ..setUint16(inicio + 3, celulas.length)
    ..setUint16(inicio + 5, fim);
  if (ultimaFilha != null) dados.setUint32(inicio + 8, ultimaFilha);
  return pagina;
}

/// Uma linha: tamanho, chave, os tipos e os valores.
Uint8List _celula(int chave, List<Object?> valores) {
  final tipos = <int>[];
  final corpo = BytesBuilder();
  for (final valor in valores) {
    switch (valor) {
      case null:
        tipos.add(0);
      case final int n:
        tipos.add(4);
        corpo.add(_quatroBytes(n));
      case final double n:
        tipos.add(7);
        corpo.add((ByteData(8)..setFloat64(0, n)).buffer.asUint8List());
      case final String s:
        final bytes = utf8.encode(s);
        tipos.addAll(_varint(13 + 2 * bytes.length));
        corpo.add(bytes);
      default:
        throw ArgumentError.value(valor);
    }
  }
  // O tamanho do cabeçalho conta com ele mesmo; com menos de 127 bytes, ocupa um.
  if (tipos.length > 126) throw ArgumentError('Colunas demais');
  final registro = [tipos.length + 1, ...tipos, ...corpo.toBytes()];
  // Acima disso, a linha teria que continuar em outra página.
  if (registro.length > _pagina - 35) throw ArgumentError('Linha comprida demais');
  return Uint8List.fromList([..._varint(registro.length), ..._varint(chave), ...registro]);
}

List<int> _quatroBytes(int n) => (ByteData(4)..setInt32(0, n)).buffer.asUint8List();

/// Sete bits por byte; o bit de cima diz que ainda há mais.
List<int> _varint(int numero) {
  final bytes = [numero & 0x7F];
  for (var resto = numero >> 7; resto > 0; resto >>= 7) {
    bytes.insert(0, resto & 0x7F | 0x80);
  }
  return bytes;
}
