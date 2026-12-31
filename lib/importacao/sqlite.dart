import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'planilha.dart';
import 'textos.dart';

/// Lê bancos SQLite (.sqlite, .db, .mmbak…), usados pela maioria dos apps para
/// guardar dados e backups. Só lê: percorre as páginas do arquivo, sem executar
/// nada do que está nele. O formato está em https://sqlite.org/fileformat2.html
List<Tabela> lerSqlite(Uint8List bytes) {
  final banco = _Banco(bytes);
  final tabelas = <_Bruta>[];
  for (final linha in banco.linhas(1)) {
    final [tipo, nome, _, raiz, sql, ...] = linha.valores;
    if (tipo != 'table' || nome is! String || raiz is! int || sql is! String) continue;
    if (nome.startsWith('sqlite_') || nome == 'android_metadata') continue;
    // Tabelas virtuais não têm páginas; as sem rowid usam outro formato.
    if (raiz == 0 || RegExp(r'without\s+rowid\s*;?\s*$', caseSensitive: false).hasMatch(sql)) continue;
    final (colunas, chave) = _colunasDe(sql);
    if (colunas.isEmpty) continue;
    final tabela = _Bruta(nome, colunas, chave);
    for (final registro in banco.linhas(raiz)) {
      if (tabela.linhas.length >= _maximoDeLinhas) break;
      tabela.linhas.add([
        for (var i = 0; i < colunas.length; i++)
          // A chave inteira não é gravada na linha: ela é o próprio rowid.
          if (i == chave && colunas[i].inteira)
            registro.rowid
          else if (i < registro.valores.length)
            registro.valores[i]
          else
            null,
      ]);
    }
    if (tabela.linhas.isNotEmpty) tabelas.add(tabela);
  }

  for (final t in tabelas) {
    _tirarApagados(t);
    _converterDatas(t);
    _traduzirTipo(t);
  }
  // Primeiro todas são traduzidas; só depois uma busca nomes nas outras.
  final prontas = [for (final t in tabelas) _ligar(t, tabelas)];
  return [
    for (final t in prontas)
      if (t.linhas.length > 1) t,
  ];
}

const _maximoDeLinhas = 50000;

// O arquivo ------------------------------------------------------------------------

class _Registro {
  const _Registro(this.rowid, this.valores);
  final int rowid;
  final List<Object?> valores;
}

class _Banco {
  _Banco(this._bytes) : _dados = ByteData.sublistView(_bytes) {
    if (_bytes.length < 100) throw ArquivoIlegivel.desconhecido;
    final tamanho = _dados.getUint16(16);
    _pagina = tamanho == 1 ? 65536 : tamanho;
    if (_pagina < 512) throw ArquivoIlegivel.desconhecido;
    _util = _pagina - _bytes[20];
    _codificacao = _dados.getUint32(56);
  }

  final Uint8List _bytes;
  final ByteData _dados;
  late final int _pagina;

  /// Bytes aproveitados de cada página.
  late final int _util;
  late final int _codificacao;

  /// Percorre a árvore de uma tabela, na ordem das linhas.
  Iterable<_Registro> linhas(int raiz) sync* {
    final vistas = <int>{};
    final pilha = [raiz];
    while (pilha.isNotEmpty) {
      final pagina = pilha.removeLast();
      final inicio = (pagina - 1) * _pagina;
      // Arquivo cortado ou com voltas: segue com o que der para ler.
      if (pagina < 1 || inicio + _pagina > _bytes.length || !vistas.add(pagina)) continue;
      final cabecalho = inicio + (pagina == 1 ? 100 : 0);
      final tipo = _bytes[cabecalho];
      final celulas = _dados.getUint16(cabecalho + 3);
      if (tipo == 0x05) {
        // Página de passagem: aponta para as filhas.
        final filhas = [
          for (var i = 0; i < celulas; i++)
            _dados.getUint32(inicio + _dados.getUint16(cabecalho + 12 + 2 * i)),
          _dados.getUint32(cabecalho + 8),
        ];
        pilha.addAll(filhas.reversed);
      } else if (tipo == 0x0D) {
        for (var i = 0; i < celulas; i++) {
          yield _celula(inicio + _dados.getUint16(cabecalho + 8 + 2 * i));
        }
      }
    }
  }

  _Registro _celula(int posicao) {
    final (tamanho, a) = _varint(_bytes, posicao);
    final (rowid, inicio) = _varint(_bytes, a);
    final maximo = _util - 35;
    if (tamanho <= maximo) {
      return _Registro(rowid, _valores(Uint8List.sublistView(_bytes, inicio, inicio + tamanho)));
    }
    // Linha comprida: o começo fica aqui e o resto em páginas encadeadas.
    final minimo = (_util - 12) * 32 ~/ 255 - 23;
    final sobra = minimo + (tamanho - minimo) % (_util - 4);
    final locais = sobra <= maximo ? sobra : minimo;
    final tudo = BytesBuilder(copy: false)
      ..add(Uint8List.sublistView(_bytes, inicio, inicio + locais));
    var proxima = _dados.getUint32(inicio + locais);
    while (proxima != 0 && tudo.length < tamanho) {
      final p = (proxima - 1) * _pagina;
      final parte = math.min(_util - 4, tamanho - tudo.length);
      tudo.add(Uint8List.sublistView(_bytes, p + 4, p + 4 + parte));
      proxima = _dados.getUint32(p);
    }
    return _Registro(rowid, _valores(tudo.toBytes()));
  }

  List<Object?> _valores(Uint8List r) {
    final dados = ByteData.sublistView(r);
    final (fimDosTipos, primeiro) = _varint(r, 0);
    final valores = <Object?>[];
    var tipo = primeiro;
    var corpo = fimDosTipos;
    while (tipo < fimDosTipos) {
      final (codigo, depois) = _varint(r, tipo);
      tipo = depois;
      final tamanho = switch (codigo) {
        < 5 => codigo,
        5 => 6,
        6 || 7 => 8,
        < 12 => 0,
        _ => (codigo - 12) ~/ 2,
      };
      valores.add(switch (codigo) {
        1 => dados.getInt8(corpo),
        2 => dados.getInt16(corpo),
        3 => dados.getInt8(corpo) * 65536 + dados.getUint16(corpo + 1),
        4 => dados.getInt32(corpo),
        5 => dados.getInt16(corpo) * 4294967296 + dados.getUint32(corpo + 2),
        // Sem getInt64, que não existe no navegador.
        6 => dados.getInt32(corpo) * 4294967296 + dados.getUint32(corpo + 4),
        7 => dados.getFloat64(corpo),
        8 => 0,
        9 => 1,
        > 12 when codigo.isOdd => _texto(Uint8List.sublistView(r, corpo, corpo + tamanho)),
        _ => null,
      });
      corpo += tamanho;
    }
    return valores;
  }

  String? _texto(Uint8List b) {
    final String texto;
    if (_codificacao == 2 || _codificacao == 3) {
      final maior = _codificacao == 3;
      texto = String.fromCharCodes([
        for (var i = 0; i + 1 < b.length; i += 2)
          maior ? b[i] << 8 | b[i + 1] : b[i + 1] << 8 | b[i],
      ]);
    } else {
      texto = utf8.decode(b, allowMalformed: true);
    }
    final limpo = texto.trim();
    return limpo.isEmpty ? null : limpo;
  }
}

/// Inteiro de 1 a 9 bytes; devolve o valor e a posição seguinte.
(int, int) _varint(Uint8List b, int posicao) {
  var valor = 0;
  for (var i = 0; i < 8; i++) {
    final byte = b[posicao + i];
    valor = valor * 128 + (byte & 0x7F);
    if (byte < 0x80) return (valor, posicao + i + 1);
  }
  return (valor * 256 + b[posicao + 8], posicao + 9);
}

// O CREATE TABLE -------------------------------------------------------------------------

class _Coluna {
  const _Coluna(this.nome, {required this.inteira, this.referencia});
  final String nome;

  /// Declarada como INTEGER, BIGINT…
  final bool inteira;

  /// Tabela para onde aponta, se o banco disser.
  final String? referencia;
}

const _aspas = r'''"[^"]+"|`[^`]+`|\[[^\]]+\]|'[^']+'|[^\s(,)]+''';

String _semAspas(String nome) => nome.replaceAll(RegExp(r'''^["`'\[]|["`'\]]$'''), '');

/// Colunas da tabela e a posição da chave primária, quando é uma coluna só.
(List<_Coluna>, int?) _colunasDe(String sql) {
  final texto = sql
      .replaceAll(RegExp(r'--[^\n]*'), ' ')
      .replaceAll(RegExp(r'/\*.*?\*/', dotAll: true), ' ');
  final abre = texto.indexOf('(');
  final fecha = texto.lastIndexOf(')');
  if (abre < 0 || fecha <= abre) return (const [], null);

  // Separa pelas vírgulas de fora dos parênteses e das aspas.
  final partes = <String>[];
  var nivel = 0;
  var inicio = abre + 1;
  String? aspa;
  for (var i = inicio; i < fecha; i++) {
    final letra = texto[i];
    if (aspa != null) {
      if (letra == aspa) aspa = null;
    } else if (letra == '"' || letra == "'" || letra == '`') {
      aspa = letra;
    } else if (letra == '(') {
      nivel++;
    } else if (letra == ')') {
      nivel--;
    } else if (letra == ',' && nivel == 0) {
      partes.add(texto.substring(inicio, i));
      inicio = i + 1;
    }
  }
  partes.add(texto.substring(inicio, fecha));

  final colunas = <_Coluna>[];
  final referencias = <String, String>{};
  String? chave;
  final definicao = RegExp('^($_aspas)\\s*(.*)\$', dotAll: true);
  final referencia = RegExp('references\\s+($_aspas)', caseSensitive: false);
  for (final parte in partes) {
    final limpa = parte.trim();
    if (RegExp(r'^(constraint|primary\s+key|foreign\s+key|unique|check)\b', caseSensitive: false).hasMatch(limpa)) {
      final primaria = RegExp('primary\\s+key\\s*\\(\\s*($_aspas)[^,)]*\\)', caseSensitive: false).firstMatch(limpa);
      if (primaria != null) chave = _semAspas(primaria[1]!);
      final estrangeira = RegExp('foreign\\s+key\\s*\\(\\s*($_aspas)\\s*\\)', caseSensitive: false).firstMatch(limpa);
      final alvo = referencia.firstMatch(limpa);
      if (estrangeira != null && alvo != null) {
        referencias[_semAspas(estrangeira[1]!)] = _semAspas(alvo[1]!);
      }
      continue;
    }
    final achado = definicao.firstMatch(limpa);
    if (achado == null) continue;
    final nome = _semAspas(achado[1]!);
    final resto = achado[2]!;
    if (RegExp(r'\bprimary\s+key\b', caseSensitive: false).hasMatch(resto)) chave = nome;
    final alvo = referencia.firstMatch(resto);
    if (alvo != null) referencias[nome] = _semAspas(alvo[1]!);
    colunas.add(
      _Coluna(nome, inteira: RegExp(r'^\w*int', caseSensitive: false).hasMatch(resto)),
    );
  }
  final posicao = colunas.indexWhere((c) => c.nome == chave);
  return (
    [
      for (final c in colunas)
        _Coluna(c.nome, inteira: c.inteira, referencia: referencias[c.nome]),
    ],
    posicao < 0 ? null : posicao,
  );
}

// Entender o que o app guardou ------------------------------------------------------------------

class _Bruta {
  _Bruta(this.nome, this.colunas, this.chave)
    : titulos = [for (final c in colunas) normalizar(_separar(c.nome))];

  final String nome;
  final List<_Coluna> colunas;
  final int? chave;

  /// "categoryId" → "category id"
  final List<String> titulos;
  final linhas = <List<Object?>>[];

  /// Receita e despesa foram deduzidas de um código, sem certeza.
  bool tipoDeduzido = false;

  Iterable<Object> valores(int coluna) => linhas.map((l) => l[coluna]).nonNulls;
}

String _separar(String nome) =>
    nome.replaceAllMapped(RegExp('([a-z0-9])([A-Z])'), (m) => '${m[1]} ${m[2]}');

/// Muitos apps não apagam de verdade: marcam a linha.
void _tirarApagados(_Bruta t) {
  final coluna = t.titulos.indexWhere(
    RegExp(r'^(is )?(deleted|removed|excluido|excluida|apagado|deletado)$').hasMatch,
  );
  if (coluna < 0) return;
  t.linhas.removeWhere((l) => const [1, '1', 'true', 'TRUE'].contains(l[coluna]));
}

/// Datas guardadas como número: milissegundos ou segundos desde 1970.
void _converterDatas(_Bruta t) {
  for (final (i, titulo) in t.titulos.indexed) {
    final numeros = [
      for (final v in t.valores(i))
        v is num ? v : (v is String && v.length >= 10 ? num.tryParse(v) : null),
    ];
    if (numeros.isEmpty || numeros.contains(null)) continue;
    bool entre(num menor, num maior) => numeros.every((n) => n! >= menor && n <= maior);
    final nomeDeData = RegExp(
      r'\b(date|data|time|timestamp|dia|created|quando|when|at|dt)\b',
    ).hasMatch(titulo);
    if (nomeDeData && entre(19900101, 21001231)) {
      // 20251123
      for (final linha in t.linhas) {
        final n = int.tryParse('${linha[i] ?? ''}');
        if (n != null) linha[i] = DateTime(n ~/ 10000, n ~/ 100 % 100, n % 100);
      }
      continue;
    }
    // De 2000 a 2100. Em milissegundos, nada mais tem esse tamanho.
    final int divisor;
    if (entre(946684800000, 4102444800000)) {
      divisor = 1;
    } else if (entre(946684800000000, 4102444800000000)) {
      divisor = 1000;
    } else if (nomeDeData && entre(946684800, 4102444800)) {
      divisor = 0;
    } else {
      continue;
    }
    for (final linha in t.linhas) {
      final v = linha[i];
      final n = v is num ? v : num.tryParse('${v ?? ''}');
      if (n == null) continue;
      linha[i] = DateTime.fromMillisecondsSinceEpoch(
        divisor == 0 ? (n * 1000).round() : (n / divisor).round(),
      );
    }
  }
}

/// Coluna com um código para receita ou despesa vira texto.
void _traduzirTipo(_Bruta t) {
  // Se há valores negativos, o sinal já diz o que é.
  final dinheiro = RegExp(r'\b(amount|valor|value|money|price|preco|quantia)\b');
  for (final (i, titulo) in t.titulos.indexed) {
    if (dinheiro.hasMatch(titulo) && t.valores(i).any((v) => (centavosDoTexto(v) ?? 0) < 0)) return;
  }
  for (final (i, titulo) in t.titulos.indexed) {
    void trocar(Map<Object, String> nomes) {
      for (final linha in t.linhas) {
        linha[i] = nomes['${linha[i]}'];
      }
      t.titulos[i] = 'tipo';
    }

    if (RegExp(r'^(is )?(income|receita|entrada|credit)$').hasMatch(titulo) && _binaria(t, i)) {
      return trocar(const {'1': 'receita', '0': 'despesa'});
    }
    if (RegExp(r'^(is )?(expense|despesa|saida|debit)$').hasMatch(titulo) && _binaria(t, i)) {
      return trocar(const {'1': 'despesa', '0': 'receita'});
    }
    if (!RegExp(r'\b(type|tipo|kind|natureza)\b').hasMatch(titulo)) continue;
    final vezes = <String, int>{};
    for (final v in t.valores(i)) {
      if (tipoDoTexto(v) != null) return;
      vezes['$v'] = (vezes['$v'] ?? 0) + 1;
    }
    if (vezes.isEmpty || vezes.length > 4 || vezes.keys.any((v) => (int.tryParse(v) ?? 99) > 9)) {
      continue;
    }
    // O número não diz nada sozinho, mas há mais despesas do que receitas.
    final ordem = vezes.keys.toList()..sort((a, b) => vezes[b]!.compareTo(vezes[a]!));
    t.tipoDeduzido = true;
    return trocar({ordem.first: 'despesa', if (ordem.length > 1) ordem[1]: 'receita'});
  }
}

bool _binaria(_Bruta t, int i) =>
    t.valores(i).every((v) => v == 0 || v == 1 || v == '0' || v == '1');

/// Troca "category_id = 7" pelo nome que está na outra tabela e esconde códigos.
Tabela _ligar(_Bruta t, List<_Bruta> todas) {
  final titulos = [...t.titulos];
  final linhas = [for (final l in t.linhas) [...l]];
  final temTipo = titulos.any((n) => RegExp(r'\b(type|tipo|kind|natureza)\b').hasMatch(n));
  List<Object?>? tipos;

  for (final (i, coluna) in t.colunas.indexed) {
    if (i == t.chave) {
      _limpar(linhas, i);
      continue;
    }
    final base = titulos[i].replaceAll(RegExp(r'\b(id|uid|uuid|fk|key|ref)\b'), '').trim();
    final apontaPara = coluna.referencia?.toLowerCase();
    final ehCodigo = base != titulos[i] || apontaPara != null;
    final alvo = todas.where((o) {
      if (identical(o, t)) return false;
      if (apontaPara != null) return o.nome.toLowerCase() == apontaPara;
      final nome = normalizar(_separar(o.nome)).replaceAll(RegExp(r'^(tb|tbl|t|app) '), '');
      return base.length >= 4 && nome.length >= 4 && nome.startsWith(base.substring(0, 4));
    }).firstOrNull;

    if (alvo != null) {
      final nomes = _nomesDe(alvo);
      final valores = [for (final l in linhas) if (l[i] != null) '${l[i]}'];
      final achados = valores.where(nomes.containsKey).length;
      if (valores.isNotEmpty && achados * 2 >= valores.length) {
        // Às vezes é a categoria que diz se é receita ou despesa.
        final colunaTipo = alvo.titulos.indexWhere(const {'tipo', 'type', 'kind'}.contains);
        if (!temTipo && colunaTipo >= 0 && base.startsWith('categ')) {
          final porCodigo = {
            for (final l in alvo.linhas) '${l[_codigoDe(alvo)]}': l[colunaTipo],
          };
          tipos = [for (final l in linhas) porCodigo['${l[i]}']];
        }
        for (final linha in linhas) {
          linha[i] = nomes['${linha[i]}'];
        }
        if (base.startsWith('categ')) titulos[i] = 'categoria';
        continue;
      }
    }
    if (ehCodigo || _pareceCodigo(t.valores(i))) _limpar(linhas, i);
  }

  var deduzido = t.tipoDeduzido;
  if (tipos != null) {
    titulos.add('tipo');
    for (final (i, linha) in linhas.indexed) {
      linha.add(tipos[i]);
    }
    deduzido = todas.any((o) => o.tipoDeduzido && normalizar(o.nome).contains('categ'));
  }
  return Tabela(
    t.nome,
    [titulos, ...linhas],
    banco: true,
    inteiras: {for (final (i, c) in t.colunas.indexed) if (c.inteira) i},
    tipoDeduzido: deduzido,
  );
}

int _codigoDe(_Bruta t) {
  final porNome = t.titulos.indexWhere(const {'uuid', 'uid', 'id'}.contains);
  return t.chave ?? (porNome < 0 ? 0 : porNome);
}

/// Código → nome. Aceita a chave e também um "uuid" separado.
Map<String, String> _nomesDe(_Bruta t) {
  final nome = [
    'name', 'nome', 'title', 'titulo', 'descricao', 'description', 'label', //
  ].map(t.titulos.indexOf).where((i) => i >= 0).firstOrNull;
  if (nome == null) return const {};
  final codigos = {
    _codigoDe(t),
    for (final (i, titulo) in t.titulos.indexed)
      if (const {'uuid', 'uid', 'id'}.contains(titulo)) i,
  };
  return {
    for (final l in t.linhas)
      if (l[nome] is String)
        for (final c in codigos)
          if (l[c] != null) '${l[c]}': l[nome]! as String,
  };
}

void _limpar(List<List<Object?>> linhas, int coluna) {
  for (final linha in linhas) {
    linha[coluna] = null;
  }
}

/// UUIDs e afins seriam confundidos com a descrição.
bool _pareceCodigo(Iterable<Object> valores) {
  final textos = valores.take(50).toList();
  return textos.isNotEmpty &&
      textos.every(
        (v) => v is String && RegExp(r'^(?=.*\d)[A-Za-z0-9_-]{16,}$').hasMatch(v),
      );
}
