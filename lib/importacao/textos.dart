import '../dados/modelos.dart';
import 'planilha.dart';

/// Minúsculas, sem acento e sem pontuação: "Crédito (R$)" → "credito r".
String normalizar(String texto) {
  const de = 'áàâãäéèêëíìîïóòôõöúùûüçñ';
  const para = 'aaaaaeeeeiiiiooooouuuucn';
  final saida = StringBuffer();
  for (final letra in texto.toLowerCase().split('')) {
    final i = de.indexOf(letra);
    saida.write(i < 0 ? letra : para[i]);
  }
  return saida.toString().replaceAll(RegExp('[^a-z0-9]+'), ' ').trim();
}

/// Lê dinheiro em qualquer formato: "R$ 1.234,56", "1,234.56", "(50,00)",
/// "50,00 D", "- R$ 10". Devolve centavos, negativos quando há sinal.
int? centavosDoTexto(Object? valor) {
  if (valor is num) return valor.abs() < 1e10 ? (valor * 100).round() : null;
  if (valor is! String) return null;
  var texto = valor
      .toUpperCase()
      .replaceAll(RegExp(r'R\$|US\$|BRL|USD|EUR|[€$\s\u00A0\u202F]'), '')
      .replaceAll(RegExp('[\u2212\u2013\u2014]'), '-');
  var negativo = false;
  if (texto.startsWith('(') && texto.endsWith(')')) {
    negativo = true;
    texto = texto.substring(1, texto.length - 1);
  }
  // Extratos marcam débito e crédito no fim: "50,00D".
  if (texto.length > 1 && RegExp(r'\d[DC]$').hasMatch(texto)) {
    negativo = texto.endsWith('D');
    texto = texto.substring(0, texto.length - 1);
  }
  if (texto.startsWith('-') || texto.endsWith('-')) negativo = true;
  texto = texto.replaceAll(RegExp(r'^[+-]+|[+-]+$'), '');
  if (!RegExp(r"^\d[\d.,']*$").hasMatch(texto) || texto.length > 18) return null;

  texto = texto.replaceAll("'", '');
  final ponto = texto.lastIndexOf('.');
  final virgula = texto.lastIndexOf(',');
  var decimal = ponto > virgula ? ponto : virgula;
  if (decimal >= 0) {
    final separador = texto[decimal];
    final casas = texto.length - decimal - 1;
    final repete = texto.indexOf(separador) != decimal;
    final sozinho = ponto < 0 || virgula < 0;
    // "1.234" é mil duzentos e trinta e quatro; "1.234.567" também não tem centavos.
    if (casas == 0 || repete || sozinho && casas == 3 && !texto.startsWith('0')) decimal = -1;
  }
  String digitos(String t) => t.replaceAll(RegExp('[.,]'), '');
  final inteiro = digitos(decimal < 0 ? texto : texto.substring(0, decimal));
  if (inteiro.length > 11) return null;
  final quebrado = decimal < 0 ? '' : digitos(texto.substring(decimal + 1));
  final centavos =
      (int.tryParse(inteiro) ?? 0) * 100 +
      (quebrado.isEmpty ? 0 : (double.parse('0.$quebrado') * 100).round());
  return negativo ? -centavos : centavos;
}

const _receita = {
  'receita', 'receitas', 'entrada', 'entradas', 'credito', 'credit', 'c', 'income', 'recebido',
  'recebida', 'recebimento', 'deposito', 'deposit', 'ganho', 'cr', 'rendimento', 'estorno', //
};
const _despesa = {
  'despesa', 'despesas', 'saida', 'saidas', 'debito', 'debit', 'd', 'expense', 'gasto', 'gastos',
  'pago', 'paga', 'pagamento', 'compra', 'enviado', 'enviada', 'saque', 'withdrawal', 'payment',
  'db', 'tarifa', //
};

/// "Entrada", "D", "Pix recebido", "Pagamento efetuado"…
Tipo? tipoDoTexto(Object? valor) {
  if (valor is! String || valor.length > 40) return null;
  final limpo = valor.trim();
  if (limpo == '+') return Tipo.receita;
  if (limpo == '-') return Tipo.despesa;
  final palavras = normalizar(limpo).split(' ');
  // Forma de pagamento, e não entrada ou saída.
  if (palavras.contains('cartao') && palavras.length < 4) return null;
  // "Compra no crédito" é gasto: a despesa tem prioridade, menos em uma palavra só.
  if (palavras.any(_despesa.contains)) {
    return palavras.any(const {'recebido', 'recebida', 'recebimento'}.contains)
        ? Tipo.receita
        : Tipo.despesa;
  }
  return palavras.any(_receita.contains) ? Tipo.receita : null;
}

/// Usado só quando a planilha não diz se é receita ou despesa.
bool pareceReceita(String texto) => RegExp(
  r'\b(receitas?|salarios?|pro labore|rendimentos?|renda|freela\w*|vendas?|recebid[oa]s?|'
  r'recebimentos?|deposito|dividendos?|reembolso|estorno|aluguel recebido|comissao|bonus|decimo)\b',
).hasMatch(normalizar(texto));

// Datas --------------------------------------------------------------------------------

const _meses = [
  ['jan', 'janeiro', 'january'],
  ['fev', 'fevereiro', 'feb', 'february'],
  ['mar', 'marco', 'march'],
  ['abr', 'abril', 'apr', 'april'],
  ['mai', 'maio', 'may'],
  ['jun', 'junho', 'june'],
  ['jul', 'julho', 'july'],
  ['ago', 'agosto', 'aug', 'august'],
  ['set', 'setembro', 'sep', 'sept', 'september'],
  ['out', 'outubro', 'oct', 'october'],
  ['nov', 'novembro', 'november'],
  ['dez', 'dezembro', 'dec', 'december'],
];

int? _numeroDoMes(String nome) {
  for (final (i, nomes) in _meses.indexed) {
    if (nomes.contains(nome)) return i + 1;
  }
  return null;
}

/// O dia existe? 31/02 não vira 03/03.
DateTime? _data(int ano, int mes, int dia, [int hora = 0, int minuto = 0]) {
  final completo = ano < 100 ? 2000 + ano : ano;
  if (completo < 1970 || completo > 2100 || mes < 1 || mes > 12 || dia < 1) return null;
  if (hora > 23 || minuto > 59) return null;
  final data = DateTime(completo, mes, dia, hora, minuto);
  return data.month == mes && data.day == dia ? data : null;
}

final _iso = RegExp(r'^(\d{4})[-/.](\d{1,2})[-/.](\d{1,2})(?:[T ]+(\d{1,2}):(\d{2}).*)?$');
final _numerica = RegExp(
  r'^(\d{1,2})(?:/(\d{1,2})|[-.](\d{1,2})(?=[-.]\d))(?:[-/.](\d{4}|\d{2}))?'
  r'(?:[ ,T-]+(?:às |as )?(\d{1,2})[:h](\d{2})(?::\d{2})?(?:\.\d+)?\s*([ap]m)?.*)?$',
  caseSensitive: false,
);
final _porExtenso = RegExp(r'^(\d{1,2}) (?:de )?([a-z]{3,9})(?: (?:de )?(\d{4}|\d{2}))?(?: (\d{1,2}) (\d{2})(?: \d{2})?)?$');
final _inglesa = RegExp(r'^([a-z]{3,9}) (\d{1,2}) (\d{4})(?: (\d{1,2}) (\d{2})(?: \d{2})?)?$');

/// Entende "23/11/2025", "23/11", "2025-11-23T10:00", "23 nov 2025",
/// "5 de março de 2025", "Nov 23, 2025", datas do Excel e só o mês ("Março").
DateTime? dataDoTexto(Object? valor, {required bool mesPrimeiro, required int ano}) {
  if (valor is DateTime) return valor;
  if (valor is num) return valor > 20000 && valor < 80000 ? dataDoExcel(valor) : null;
  if (valor is! String || valor.length > 40) return null;
  // Tira o dia da semana: "seg, 05/01/2025".
  final texto = valor.trim().replaceFirst(RegExp(r'^[A-Za-zçáéíóú-]{3,13}[.,]\s*(?=\d)'), '');
  int numero(String? t) => t == null ? 0 : int.parse(t);

  if (_iso.firstMatch(texto) case final m?) {
    return _data(numero(m[1]), numero(m[2]), numero(m[3]), numero(m[4]), numero(m[5]));
  }
  if (_numerica.firstMatch(texto) case final m?) {
    final (primeiro, segundo) = (numero(m[1]), numero(m[2] ?? m[3]));
    var hora = numero(m[5]);
    if (m[7]?.toLowerCase() == 'pm' && hora < 12) hora += 12;
    if (m[7]?.toLowerCase() == 'am' && hora == 12) hora = 0;
    return _data(
      m[4] == null ? ano : numero(m[4]),
      mesPrimeiro ? primeiro : segundo,
      mesPrimeiro ? segundo : primeiro,
      hora,
      numero(m[6]),
    );
  }
  final palavras = normalizar(texto);
  if (_porExtenso.firstMatch(palavras) case final m?) {
    final mes = _numeroDoMes(m[2]!);
    if (mes == null) return null;
    return _data(m[3] == null ? ano : numero(m[3]), mes, numero(m[1]), numero(m[4]), numero(m[5]));
  }
  if (_inglesa.firstMatch(palavras) case final m?) {
    final mes = _numeroDoMes(m[1]!);
    if (mes == null) return null;
    return _data(numero(m[3]), mes, numero(m[2]), numero(m[4]), numero(m[5]));
  }
  return mesSozinho(texto, ano);
}

/// 11/23/2025 só faz sentido no padrão americano. Na dúvida, vale o brasileiro.
bool mesVemPrimeiro(List<Object?> valores) {
  var brasileiro = 0;
  var americano = 0;
  for (final valor in valores) {
    final achado = valor is String ? RegExp(r'^(\d{1,2})[-/.](\d{1,2})\b').firstMatch(valor.trim()) : null;
    if (achado == null) continue;
    if (int.parse(achado[1]!) > 12) brasileiro++;
    if (int.parse(achado[2]!) > 12) americano++;
  }
  return americano > brasileiro;
}

int? anoEm(String texto) {
  final achado = RegExp(r'(?<!\d)(20\d{2})(?!\d)').firstMatch(texto);
  return achado == null ? null : int.parse(achado[1]!);
}

/// Mês citado em um nome de aba: "Março", "mar 2025", "03-2025".
DateTime? mesEm(String texto, int ano) {
  for (final palavra in normalizar(texto).split(' ')) {
    final mes = _numeroDoMes(palavra);
    if (mes != null) return DateTime(anoEm(texto) ?? ano, mes);
  }
  return mesSozinho(texto, ano);
}

/// Célula que é só um mês: "Janeiro", "jan/25", "01/2025".
DateTime? mesSozinho(String texto, int ano) {
  final partes = normalizar(texto).split(' ');
  if (partes.length > 3) return null;
  final sem = [for (final p in partes) if (p != 'de') p];
  int? anoDe(String t) {
    final n = int.tryParse(t);
    if (n == null) return null;
    return t.length == 4 && n >= 1970 && n <= 2100 ? n : t.length == 2 ? 2000 + n : null;
  }

  if (sem.isEmpty || sem.length > 2) return null;
  final mes = _numeroDoMes(sem.first);
  if (mes != null) {
    if (sem.length == 1) return DateTime(ano, mes);
    final proprio = anoDe(sem[1]);
    return proprio == null ? null : DateTime(proprio, mes);
  }
  final numero = int.tryParse(sem.first);
  if (sem.length == 2 && sem[1].length == 4 && numero != null && numero >= 1 && numero <= 12) {
    final proprio = anoDe(sem[1]);
    return proprio == null ? null : DateTime(proprio, numero);
  }
  return null;
}
