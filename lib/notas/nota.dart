import 'dart:convert';

import '../dados/modelos.dart';

/// O que dá para saber só pelo QR Code, antes de abrir a página.
class CodigoDaNota {
  const CodigoDaNota({required this.chave, this.endereco, this.centavos, this.quando});

  /// Nulo quando não é de nota fiscal. Aceita o QR Code da NFC-e (um endereço), o
  /// do SAT de São Paulo (campos separados por "|") e a chave digitada.
  static CodigoDaNota? ler(String texto) {
    // Quem compartilha o link às vezes copia um texto junto.
    final link = RegExp(r'https?://\S+', caseSensitive: false).firstMatch(texto);
    final limpo = link?.group(0) ?? texto.trim();
    final endereco = Uri.tryParse(limpo);
    if (endereco != null && endereco.hasScheme) return _doEndereco(endereco);

    final partes = limpo.split('|');
    // O SAT começa com "CFe" em alguns equipamentos.
    final chave = partes.first.replaceAll(RegExp(r'\s'), '').replaceFirst(RegExp('^CFe'), '');
    if (!chaveValida(chave)) return null;
    final sat = partes.length >= 3;
    return CodigoDaNota(
      chave: chave,
      quando: sat ? _diaDoSat(partes[1]) : null,
      centavos: sat ? _centavos(partes[2]) : null,
    );
  }

  static CodigoDaNota? _doEndereco(Uri endereco) {
    // Só abre páginas do governo: um QR Code qualquer pode levar a um golpe.
    if (!enderecoConfiavel(endereco)) return null;
    final Map<String, String> parametros;
    try {
      parametros = {
        for (final MapEntry(:key, :value) in endereco.queryParameters.entries)
          key.toLowerCase(): value,
      };
    } on FormatException {
      return null;
    }
    final partes = (parametros['p'] ?? parametros['chnfe'] ?? '').split('|');
    final chave = partes.first.toUpperCase();
    if (!chaveValida(chave)) return null;
    // Emitida sem internet, a nota traz no QR Code o dia e o valor.
    final semInternet = partes.length >= 7;
    return CodigoDaNota(
      chave: chave,
      endereco: endereco,
      centavos: _centavos(semInternet ? partes[4] : parametros['vnf'] ?? ''),
      quando: semInternet ? _dia(chave, int.tryParse(partes[3])) : null,
    );
  }

  /// Os 44 caracteres que identificam a nota.
  final String chave;

  /// A página da Secretaria da Fazenda com os itens.
  final Uri? endereco;
  final int? centavos;
  final DateTime? quando;

  static int? _centavos(String texto) {
    final valor = double.tryParse(texto);
    return valor == null || valor <= 0 ? null : (valor * 100).round();
  }

  static DateTime? _dia(String chave, int? dia) {
    final mes = int.parse(chave.substring(4, 6));
    if (dia == null || dia < 1 || dia > 31 || mes < 1 || mes > 12) return null;
    return DateTime(2000 + int.parse(chave.substring(2, 4)), mes, dia);
  }

  /// "20260131142530"
  static DateTime? _diaDoSat(String t) => RegExp(r'^\d{14}$').hasMatch(t)
      ? DateTime.tryParse('${t.substring(0, 8)}T${t.substring(8)}')
      : null;
}

bool enderecoConfiavel(Uri endereco) =>
    (endereco.scheme == 'https' || endereco.scheme == 'http') &&
    endereco.host.toLowerCase().endsWith('.gov.br');

/// Confere o último dígito, calculado a partir dos outros 43. O CNPJ pode ter
/// letras, que valem o código delas menos 48.
bool chaveValida(String chave) {
  if (!RegExp(r'^\d{6}[0-9A-Z]{12}\d{26}$').hasMatch(chave)) return false;
  // 65 é a nota de loja, 55 a nota eletrônica comum e 59 o SAT.
  if (!const {'65', '55', '59'}.contains(chave.substring(20, 22))) return false;
  var soma = 0;
  for (var i = 0; i < 43; i++) {
    soma += (chave.codeUnitAt(42 - i) - 48) * (2 + i % 8);
  }
  final resto = soma % 11;
  return int.parse(chave[43]) == (resto < 2 ? 0 : 11 - resto);
}

class ItemDaNota {
  const ItemDaNota({
    required this.nome,
    required this.quantidade,
    required this.unidade,
    required this.unitario,
    required this.centavos,
  });

  /// Como fica guardado: nome, quantidade, unidade, valor de um e total.
  factory ItemDaNota.daLista(List<dynamic> l) => ItemDaNota(
    nome: l[0] as String,
    quantidade: l[1] as num,
    unidade: l[2] as String,
    unitario: l[3] as num,
    centavos: centavosDe(l[4]),
  );

  final String nome;
  final num quantidade;
  final String unidade;

  /// Em reais: combustível e frios têm mais de duas casas.
  final num unitario;
  final int centavos;

  List<Object> paraLista() => [nome, quantidade, unidade, unitario, centavos / 100];
}

/// Uma compra pronta para guardar.
class NotaFiscal {
  const NotaFiscal({
    required this.chave,
    required this.loja,
    required this.quando,
    required this.centavos,
    this.desconto = 0,
    this.itens = const [],
  });

  /// Lê o que `assets/notas/ler_nota.js` encontrou na página.
  factory NotaFiscal.daPagina(String chave, String texto) {
    final j = jsonDecode(texto) as Map<String, dynamic>;
    String campo(String nome) => j[nome] as String? ?? '';
    final itens = [
      for (final i in (j['itens'] as List).cast<Map<String, dynamic>>())
        ItemDaNota(
          nome: i['nome'] as String,
          quantidade: numeroDaNota(i['quantidade'] as String) ?? 1,
          unidade: i['unidade'] as String,
          unitario: numeroDaNota(i['unitario'] as String) ?? numeroDaNota(i['total'] as String) ?? 0,
          centavos: _emCentavos(i['total'] as String),
        ),
    ];
    final desconto = _emCentavos(campo('desconto'));
    final total = _emCentavos(campo('total'));
    return NotaFiscal(
      chave: chave,
      loja: campo('loja'),
      quando: _dataDaPagina(campo('dia'), campo('hora')),
      centavos: total > 0 ? total : itens.fold(0, (s, i) => s + i.centavos) - desconto,
      desconto: desconto,
      itens: itens,
    );
  }

  final String chave;
  final String loja;
  final DateTime? quando;
  final int centavos;
  final int desconto;
  final List<ItemDaNota> itens;
}

/// "IRMAOS MUFFATO E CIA LTDA" → "Irmaos Muffato"
String nomeCurtoDaLoja(String loja) {
  final semFim = loja
      .replaceAll(RegExp(r'["“”]'), '')
      .replaceAll(RegExp(r'\s+-\s+.*$'), '')
      .replaceAll(
        RegExp(r'(\s+(e|&)\s+(cia|filhos))?[\s.]+(ltda|s[./]?a|me|epp|eireli)\b.*$', caseSensitive: false),
        '',
      )
      .trim();
  return (semFim.isEmpty ? loja : semFim)
      .toLowerCase()
      .split(RegExp(r'\s+'))
      .map(
        (p) => p.isEmpty || const {'de', 'da', 'do', 'das', 'dos', 'e'}.contains(p)
            ? p
            : p[0].toUpperCase() + p.substring(1),
      )
      .join(' ');
}

/// "1.234,56" ou "1234.56"
num? numeroDaNota(String texto) {
  final limpo = texto.replaceAll(RegExp(r'[^\d.,-]'), '');
  return num.tryParse(
    limpo.contains(',') ? limpo.replaceAll('.', '').replaceAll(',', '.') : limpo,
  );
}

int _emCentavos(String texto) => ((numeroDaNota(texto) ?? 0) * 100).round();

DateTime? _dataDaPagina(String dia, String hora) {
  final d = RegExp(r'^(\d{2})/(\d{2})/(\d{4})$').firstMatch(dia);
  if (d == null) return null;
  return DateTime.tryParse('${d[3]}-${d[2]}-${d[1]}T${hora.isEmpty ? '00:00' : hora}:00');
}

/// Uma nota na lista das guardadas.
class NotaGuardada {
  const NotaGuardada({
    required this.movimentoId,
    required this.loja,
    required this.quantos,
    required this.centavos,
    required this.quando,
  });

  factory NotaGuardada.deJson(Map<String, dynamic> j) => NotaGuardada(
    movimentoId: j['movimento_id'] as String,
    loja: j['loja'] as String,
    quantos: j['quantos'] as int,
    centavos: centavosDe(j['valor']),
    quando: DateTime.parse(j['data_hora'] as String),
  );

  final String movimentoId;
  final String loja;
  final int quantos;
  final int centavos;
  final DateTime quando;
}

/// Os itens de uma compra guardada.
typedef DetalheDaNota = ({String loja, int desconto, List<ItemDaNota> itens});

/// Um produto encontrado em alguma nota.
typedef ItemEncontrado = ({DateTime quando, String loja, ItemDaNota item});
