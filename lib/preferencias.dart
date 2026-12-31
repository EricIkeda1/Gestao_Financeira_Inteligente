import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'tema.dart';

enum Idioma {
  portugues('Português (Brasil)', Locale('pt', 'BR')),
  ingles('English', Locale('en', 'US'));

  const Idioma(this.nome, this.locale);
  final String nome;
  final Locale locale;
}

enum Moeda {
  real('R\$', '.', ','),
  dolar('US\$', ',', '.'),
  euro('€', '.', ',');

  const Moeda(this.simbolo, this.milhar, this.decimal);
  final String simbolo;
  final String milhar;
  final String decimal;
}

enum FormatoData { mesPorExtenso, diaMesAno, mesDiaAno, anoMesDia }

/// Escolhas da tela Opções, guardadas no aparelho.
class Preferencias extends ChangeNotifier {
  Preferencias(this._loja);

  static Future<Preferencias> abrir() async => Preferencias(await SharedPreferences.getInstance());

  final SharedPreferences _loja;

  ThemeMode get tema => _ler('tema', ThemeMode.values, ThemeMode.system);
  set tema(ThemeMode v) => _gravar('tema', v);

  Destaque get destaque => _ler('destaque', Destaque.values, Destaque.roxo);
  set destaque(Destaque v) => _gravar('destaque', v);

  Idioma get idioma => _ler('idioma', Idioma.values, Idioma.portugues);
  set idioma(Idioma v) => _gravar('idioma', v);

  Moeda get moeda => _ler('moeda', Moeda.values, Moeda.real);
  set moeda(Moeda v) => _gravar('moeda', v);

  FormatoData get formatoData =>
      _ler('formato_data', FormatoData.values, FormatoData.mesPorExtenso);
  set formatoData(FormatoData v) => _gravar('formato_data', v);

  bool get relogio24h => _loja.getBool('relogio_24h') ?? true;
  set relogio24h(bool v) => _gravarBool('relogio_24h', v);

  bool get avisarGastos => _loja.getBool('avisar_gastos') ?? true;
  set avisarGastos(bool v) => _gravarBool('avisar_gastos', v);

  bool get avisarSemLancamentos => _loja.getBool('avisar_sem_lancamentos') ?? true;
  set avisarSemLancamentos(bool v) => _gravarBool('avisar_sem_lancamentos', v);

  /// Última carteira aberta neste aparelho.
  String? get carteira => _loja.getString('carteira');
  set carteira(String? id) =>
      id == null ? _loja.remove('carteira') : _loja.setString('carteira', id);

  /// Assinatura que já teve a tela de "plano ativado".
  String? get planoComemorado => _loja.getString('plano_comemorado');
  set planoComemorado(String? chave) =>
      chave == null ? _loja.remove('plano_comemorado') : _loja.setString('plano_comemorado', chave);

  /// Pix gerado que ainda não se sabe se foi pago.
  String? get pixPendente => _loja.getString('pix_pendente');
  set pixPendente(String? id) =>
      id == null ? _loja.remove('pix_pendente') : _loja.setString('pix_pendente', id);

  T _ler<T extends Enum>(String chave, List<T> valores, T padrao) =>
      valores.asNameMap()[_loja.getString(chave)] ?? padrao;

  void _gravar(String chave, Enum valor) {
    _loja.setString(chave, valor.name);
    notifyListeners();
  }

  void _gravarBool(String chave, bool valor) {
    _loja.setBool(chave, valor);
    notifyListeners();
  }
}
