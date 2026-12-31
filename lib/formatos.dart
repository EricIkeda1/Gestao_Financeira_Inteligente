import 'package:intl/intl.dart';

import 'preferencias.dart';

/// Dinheiro e datas do jeito escolhido em Opções.
class Formatos {
  const Formatos({
    required this.idioma,
    required this.moeda,
    required this.data,
    required this.relogio24h,
  });

  Formatos.de(Preferencias p)
    : this(idioma: p.idioma, moeda: p.moeda, data: p.formatoData, relogio24h: p.relogio24h);

  final Idioma idioma;
  final Moeda moeda;
  final FormatoData data;
  final bool relogio24h;

  /// Preços dos planos são sempre em reais, seja qual for a moeda escolhida.
  String reais(int centavos) => Formatos(
    idioma: idioma,
    moeda: Moeda.real,
    data: data,
    relogio24h: relogio24h,
  ).dinheiro(centavos);

  String get _local => idioma.locale.toString();
  bool get _portugues => idioma == Idioma.portugues;

  /// "1.863,00"
  String numero(int centavos) {
    final valor = centavos.abs();
    final inteiro = (valor ~/ 100).toString().replaceAllMapped(
      RegExp(r'(\d)(?=(\d{3})+$)'),
      (m) => '${m[1]}${moeda.milhar}',
    );
    return '$inteiro${moeda.decimal}${(valor % 100).toString().padLeft(2, '0')}';
  }

  /// "R$ 1.863,00" (com espaço que não quebra a linha)
  String dinheiro(int centavos) =>
      '${centavos < 0 ? '- ' : ''}${moeda.simbolo}\u00A0${numero(centavos)}';

  /// "+ R$ 1.863,00"
  String comSinal(int centavos) =>
      '${centavos < 0 ? '-' : '+'}\u00A0${moeda.simbolo}\u00A0${numero(centavos)}';

  String dataCompleta(DateTime d) => switch (data) {
    FormatoData.mesPorExtenso =>
      '${DateFormat('dd').format(d)}/${_maiuscula(mesCurto(d))}/${d.year}',
    FormatoData.diaMesAno => DateFormat('dd/MM/yyyy').format(d),
    FormatoData.mesDiaAno => DateFormat('MM/dd/yyyy').format(d),
    FormatoData.anoMesDia => DateFormat('yyyy-MM-dd').format(d),
  };

  /// "nov"
  String mesCurto(DateTime d) => DateFormat('MMM', _local).format(d).replaceAll('.', '');

  /// "Nov"
  String mesCurtoMaiusculo(DateTime d) => _maiuscula(mesCurto(d));

  /// "Novembro 2025"
  String mesAno(DateTime d) => '${_maiuscula(DateFormat('MMMM', _local).format(d))} ${d.year}';

  String hora(DateTime d) => DateFormat(relogio24h ? 'HH:mm' : 'h:mm a', 'en_US').format(d);

  /// "23 nov, 12:29"
  String diaEHora(DateTime d) => _portugues
      ? '${d.day} ${mesCurto(d)}, ${hora(d)}'
      : '${_maiuscula(mesCurto(d))} ${d.day}, ${hora(d)}';

  /// "Hoje • 23 de novembro"
  String tituloDoDia(DateTime d, DateTime hoje) {
    final dias = DateTime.utc(
      hoje.year,
      hoje.month,
      hoje.day,
    ).difference(DateTime.utc(d.year, d.month, d.day)).inDays;
    var texto = DateFormat(_portugues ? "d 'de' MMMM" : 'MMMM d', _local).format(d);
    if (d.year != hoje.year) texto += _portugues ? ' de ${d.year}' : ', ${d.year}';
    return switch (dias) {
      0 => '${_portugues ? 'Hoje' : 'Today'} • $texto',
      1 => '${_portugues ? 'Ontem' : 'Yesterday'} • $texto',
      _ => texto,
    };
  }

  String porcentagem(int parte, int total) {
    final valor = total == 0 ? 0.0 : parte * 100 / total;
    final texto = valor.toStringAsFixed(1);
    return '${_portugues ? texto.replaceAll('.', ',') : texto}%';
  }

  /// Quanto mudou de um mês para o outro: "+12,4%". Sem base, não há conta.
  String? variacao(int antes, int depois) {
    if (antes == 0) return null;
    final valor = (depois - antes) * 100 / antes.abs();
    final texto = valor.abs().toStringAsFixed(valor.abs() < 100 ? 1 : 0);
    return '${valor < 0 ? '-' : '+'}${_portugues ? texto.replaceAll('.', ',') : texto}%';
  }

  static String _maiuscula(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);
}
