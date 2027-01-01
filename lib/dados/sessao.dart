import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

import '../config.dart';
import 'cliente_http.dart';
import 'erros.dart';
import 'google.dart';

/// Onde a sessão fica guardada entre uma abertura e outra do app.
abstract interface class Cofre {
  Future<String?> ler();
  Future<void> gravar(String? valor);
}

/// Keychain no iOS, Keystore no Android.
class CofreSeguro implements Cofre {
  static const _chave = 'sessao_neon';
  final _armazenamento = const FlutterSecureStorage();

  @override
  Future<String?> ler() => _armazenamento.read(key: _chave);

  @override
  Future<void> gravar(String? valor) => valor == null
      ? _armazenamento.delete(key: _chave)
      : _armazenamento.write(key: _chave, value: valor);
}

enum EstadoSessao { carregando, fora, dentro }

/// Login pelo Neon Auth (REST).
///
/// O servidor devolve um cookie de sessão de longa duração. Com ele, o app pede
/// um JWT de cerca de 15 minutos, que a Data API aceita e o RLS usa para saber
/// quem é o usuário.
class Sessao extends ChangeNotifier {
  Sessao({
    http.Client? cliente,
    Cofre? cofre,
    this.google = const GoogleDoAparelho(),
    this.url = neonAuthUrl,
    this.noNavegador = kIsWeb,
    DateTime Function()? agora,
  }) : _http = cliente ?? criarClienteDoLogin(),
      _cofre = cofre ?? CofreSeguro(),
      _agora = agora ?? DateTime.now;

  final http.Client _http;
  final Cofre _cofre;
  final EntradaGoogle google;
  final String url;

  /// No navegador, o cookie fica com ele e o app não consegue ler nem enviar.
  final bool noNavegador;
  static const _cookieDoNavegador = 'navegador';

  final DateTime Function() _agora;

  EstadoSessao _estado = EstadoSessao.carregando;
  EstadoSessao get estado => _estado;

  String _nome = '';
  String get nome => _nome;
  String get primeiroNome => _nome.trim().split(RegExp(r'\s+')).first;

  String _email = '';
  String get email => _email;

  /// Entrou pelo Google: a pessoa pode nem ter uma senha no app.
  bool _comGoogle = false;
  bool get comGoogle => _comGoogle;

  /// Só com o e-mail confirmado o servidor aceita ligar o Google a uma conta que
  /// já tem senha.
  bool _emailConfirmado = false;
  bool get emailConfirmado => _emailConfirmado;

  String? _cookie;
  String? _jwt;
  DateTime? _jwtExpira;
  Future<String>? _renovacao;

  /// Muda a cada entrada ou saída; descarta respostas de uma sessão anterior.
  int _geracao = 0;

  /// Falso quando a pessoa não quis continuar conectada: a sessão fica só na
  /// memória e some quando o app é fechado.
  bool _manter = true;

  Future<void> iniciar() async {
    try {
      final salvo = await _cofre.ler();
      if (salvo != null) {
        final dados = jsonDecode(salvo) as Map<String, dynamic>;
        _cookie = dados['cookie'] as String;
        _nome = dados['nome'] as String;
        _email = dados['email'] as String;
        _comGoogle = dados['google'] == true;
        _emailConfirmado = dados['confirmado'] == true;
      }
    } catch (_) {
      // Dados ilegíveis (ex.: backup restaurado em outro aparelho).
      _cookie = null;
      await _cofre.gravar(null).catchError((_) {});
    }
    _estado = _cookie == null ? EstadoSessao.fora : EstadoSessao.dentro;
    notifyListeners();
  }

  Future<void> entrar(String email, String senha, {bool manter = true}) => _autenticar(
    '/sign-in/email',
    {'email': email.trim(), 'password': senha, 'rememberMe': manter},
    manter: manter,
  );

  Future<void> cadastrar(String nome, String email, String senha) => _autenticar('/sign-up/email', {
    'name': nome.trim(),
    'email': email.trim(),
    'password': senha,
  });

  /// Entra ou cria a conta. Falso se a pessoa fechou a escolha da conta.
  Future<bool> entrarComGoogle({bool manter = true}) async {
    final token = await google.token();
    if (token == null) return false;
    await _autenticar('/sign-in/social', _dadosDoGoogle(token), manter: manter, comGoogle: true);
    return true;
  }

  static Map<String, Object> _dadosDoGoogle(String token) => {
    'provider': 'google',
    'idToken': {'token': token},
  };

  Future<void> pedirCodigo(String email) => _pedirCodigo(email, 'forget-password');

  Future<void> _pedirCodigo(String email, String tipo) async {
    await _enviar('/email-otp/send-verification-otp', {'email': email.trim(), 'type': tipo});
  }

  Future<void> pedirCodigoDeConfirmacao() => _pedirCodigo(_email, 'email-verification');

  Future<void> confirmarEmail(String codigo) async {
    final resposta = await _enviar('/email-otp/verify-email', {
      'email': _email,
      'otp': codigo.trim(),
    }, cookie: _cookie);
    // O servidor pode abrir uma sessão nova ao confirmar.
    _cookie = lerCookieDeSessao(resposta.headers['set-cookie']) ?? _cookie;
    _emailConfirmado = true;
    await _gravar();
    notifyListeners();
  }

  Future<void> trocarSenha(String email, String codigo, String novaSenha) async {
    await _enviar('/email-otp/reset-password', {
      'email': email.trim(),
      'otp': codigo.trim(),
      'password': novaSenha,
    });
  }

  Future<void> mudarNome(String nome) async {
    await _enviar('/update-user', {'name': nome.trim()}, cookie: _cookie);
    _nome = nome.trim();
    await _gravar();
    notifyListeners();
  }

  /// Também desconecta os outros aparelhos. O servidor troca a sessão deste,
  /// então o cookie novo precisa ser guardado.
  Future<void> mudarSenha({required String atual, required String nova}) async {
    final resposta = await _enviar('/change-password', {
      'currentPassword': atual,
      'newPassword': nova,
      'revokeOtherSessions': true,
    }, cookie: _cookie);
    final novoCookie = lerCookieDeSessao(resposta.headers['set-cookie']);
    if (novoCookie != null) {
      _cookie = novoCookie;
      await _gravar();
    }
  }

  /// Confirma que quem está com o aparelho sabe a senha.
  Future<void> conferirSenha(String senha) async {
    try {
      await _enviar('/sign-in/email', {'email': _email, 'password': senha});
    } on ErroApp catch (erro) {
      if (erro.falha == Falha.credenciais) throw const ErroApp(Falha.senhaAtual);
      rethrow;
    }
  }

  /// O mesmo, para quem entrou pelo Google. Falso se a pessoa desistiu.
  Future<bool> conferirGoogle() async {
    final token = await google.token();
    if (token == null) return false;
    final corpo = _json(await _enviar('/sign-in/social', _dadosDoGoogle(token)));
    final usuario = corpo is Map<String, dynamic> ? corpo['user'] : null;
    final email = usuario is Map<String, dynamic> ? '${usuario['email']}' : '';
    if (email.toLowerCase() != _email.toLowerCase()) {
      throw const ErroApp(Falha.googleOutraConta);
    }
    return true;
  }

  /// Volta ao login sem avisar o servidor: a conta já não existe lá.
  Future<void> esquecer() => _encerrar();

  Future<void> sair() async {
    final cookie = _cookie;
    await _encerrar();
    if (cookie == null) return;
    try {
      await _enviar('/sign-out', const {}, cookie: cookie);
    } on ErroApp {
      // A sessão local já foi apagada; a do servidor expira sozinha.
    }
  }

  /// JWT válido por pelo menos mais um minuto.
  Future<String> token({bool forcar = false}) {
    final expira = _jwtExpira;
    if (!forcar &&
        _jwt != null &&
        expira != null &&
        _agora().isBefore(expira.subtract(const Duration(minutes: 1)))) {
      return Future.value(_jwt);
    }
    return _renovacao ??= _renovar().whenComplete(() => _renovacao = null);
  }

  Future<String> _renovar() async {
    final geracao = _geracao;
    final cookie = _cookie;
    if (cookie == null) throw const ErroApp(Falha.sessaoExpirada);

    final resposta = await _tentar(
      () => _http.get(Uri.parse('$url/get-session'), headers: _cabecalhos(cookie)),
    );
    if (geracao != _geracao) throw const ErroApp(Falha.sessaoExpirada);

    final corpo = _json(resposta);
    final semSessao = resposta.statusCode == 401 || (resposta.statusCode == 200 && corpo == null);
    if (semSessao) {
      await _encerrar();
      throw const ErroApp(Falha.sessaoExpirada);
    }
    if (resposta.statusCode != 200) {
      throw ErroApp(Falha.desconhecida, 'get-session ${resposta.statusCode}');
    }
    // O navegador pode esconder esse cabeçalho; aí o token vem de /token.
    final jwt = resposta.headers['set-auth-jwt'] ?? await _pedirToken(cookie);
    if (geracao != _geracao) throw const ErroApp(Falha.sessaoExpirada);

    final novoCookie = lerCookieDeSessao(resposta.headers['set-cookie']) ?? _cookie;
    final usuario = corpo is Map<String, dynamic> ? corpo['user'] : null;
    final confirmado = usuario is Map<String, dynamic> && usuario['emailVerified'] == true;
    if (novoCookie != _cookie || confirmado != _emailConfirmado) {
      _cookie = novoCookie;
      _emailConfirmado = confirmado;
      await _gravar();
    }
    _jwt = jwt;
    _jwtExpira = validadeDoJwt(jwt);
    return jwt;
  }

  Future<String> _pedirToken(String cookie) async {
    final resposta = await _tentar(
      () => _http.get(Uri.parse('$url/token'), headers: _cabecalhos(cookie)),
    );
    final corpo = _json(resposta);
    final token = corpo is Map<String, dynamic> ? corpo['token'] : null;
    if (token is! String) {
      throw ErroApp(Falha.desconhecida, 'token ${resposta.statusCode}');
    }
    return token;
  }

  /// O navegador preenche Origin e Cookie sozinho e não aceita que o app os mude.
  Map<String, String> _cabecalhos([String? cookie]) =>
      noNavegador ? const {} : {'Origin': origemConfiavel, 'Cookie': ?cookie};

  Future<void> _autenticar(
    String caminho,
    Map<String, Object> dados, {
    bool manter = true,
    bool comGoogle = false,
  }) async {
    final resposta = await _enviar(caminho, dados);
    final cookie = noNavegador
        ? _cookieDoNavegador
        : lerCookieDeSessao(resposta.headers['set-cookie']);
    final corpo = _json(resposta);
    final usuario = corpo is Map<String, dynamic> ? corpo['user'] : null;
    if (cookie == null || usuario is! Map<String, dynamic>) {
      throw const ErroApp(Falha.desconhecida, 'resposta sem sessão');
    }
    _geracao++;
    _renovacao = null;
    _jwt = null;
    _jwtExpira = null;
    _cookie = cookie;
    _manter = manter;
    _comGoogle = comGoogle;
    _emailConfirmado = usuario['emailVerified'] == true;
    _nome = usuario['name'] as String? ?? '';
    _email = usuario['email'] as String? ?? '';
    await _gravar();
    _estado = EstadoSessao.dentro;
    notifyListeners();
  }

  Future<void> _encerrar() async {
    if (_comGoogle) unawaited(google.sair().catchError((_) {}));
    _geracao++;
    _renovacao = null;
    _cookie = null;
    _jwt = null;
    _jwtExpira = null;
    _nome = '';
    _email = '';
    _comGoogle = false;
    _emailConfirmado = false;
    _estado = EstadoSessao.fora;
    try {
      await _cofre.gravar(null);
    } finally {
      notifyListeners();
    }
  }

  Future<void> _gravar() => _cofre.gravar(
    _manter
        ? jsonEncode({
            'cookie': _cookie,
            'nome': _nome,
            'email': _email,
            if (_comGoogle) 'google': true,
            if (_emailConfirmado) 'confirmado': true,
          })
        : null,
  );

  Future<http.Response> _enviar(String caminho, Map<String, Object> dados, {String? cookie}) async {
    final resposta = await _tentar(
      () => _http.post(
        Uri.parse('$url$caminho'),
        headers: {'Content-Type': 'application/json', ..._cabecalhos(cookie)},
        body: jsonEncode(dados),
      ),
    );
    if (resposta.statusCode >= 200 && resposta.statusCode < 300) return resposta;

    final corpo = _json(resposta);
    final codigo = corpo is Map<String, dynamic> ? '${corpo['code'] ?? ''}' : '';
    throw ErroApp(_falhaDe(resposta.statusCode, codigo), '$caminho $codigo');
  }

  static Falha _falhaDe(int status, String codigo) {
    if (status == 429) return Falha.muitasTentativas;
    if (codigo.startsWith('USER_ALREADY_EXISTS')) return Falha.emailEmUso;
    return switch (codigo) {
      'INVALID_EMAIL_OR_PASSWORD' => Falha.credenciais,
      'INVALID_PASSWORD' => Falha.senhaAtual,
      'INVALID_EMAIL' => Falha.emailInvalido,
      'PASSWORD_TOO_SHORT' => Falha.senhaCurta,
      'INVALID_OTP' || 'OTP_EXPIRED' => Falha.codigoInvalido,
      'OAUTH_LINK_ERROR' || 'EMAIL_NOT_VERIFIED' => Falha.googleNaoLigado,
      'INVALID_TOKEN' ||
      'FAILED_TO_GET_USER_INFO' ||
      'USER_EMAIL_NOT_FOUND' ||
      'PROVIDER_NOT_FOUND' ||
      'ID_TOKEN_NOT_SUPPORTED' => Falha.googleIndisponivel,
      'TOO_MANY_ATTEMPTS' => Falha.muitasTentativas,
      _ when status == 401 => Falha.sessaoExpirada,
      _ => Falha.desconhecida,
    };
  }

  static Object? _json(http.Response r) {
    try {
      return jsonDecode(utf8.decode(r.bodyBytes));
    } on FormatException {
      return const <String, dynamic>{};
    }
  }
}

/// Extrai "nome=valor" do cookie de sessão, ignorando os demais cookies.
@visibleForTesting
String? lerCookieDeSessao(String? cabecalho) {
  if (cabecalho == null) return null;
  final achado = RegExp(r'([\w.-]*session_token)=([^;,\s]+)').firstMatch(cabecalho);
  return achado == null ? null : '${achado[1]}=${achado[2]}';
}

@visibleForTesting
DateTime validadeDoJwt(String jwt) {
  final carga = utf8.decode(base64Url.decode(base64Url.normalize(jwt.split('.')[1])));
  final exp = (jsonDecode(carga) as Map<String, dynamic>)['exp'] as int;
  return DateTime.fromMillisecondsSinceEpoch(exp * 1000);
}

/// Executa a chamada e transforma queda de rede em [Falha.semConexao].
/// O prazo é folgado porque o Neon suspende o banco ocioso e leva um instante
/// para acordar.
Future<http.Response> _tentar(Future<http.Response> Function() chamada) async {
  try {
    return await chamada().timeout(const Duration(seconds: 25));
  } on TimeoutException {
    throw const ErroApp(Falha.semConexao, 'tempo esgotado');
  } on http.ClientException catch (e) {
    throw ErroApp(Falha.semConexao, e.message);
  }
}

/// Mesma proteção, para a Data API.
Future<http.Response> tentarChamada(Future<http.Response> Function() chamada) => _tentar(chamada);
