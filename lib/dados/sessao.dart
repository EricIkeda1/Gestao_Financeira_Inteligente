import 'dart:async';
import 'dart:convert';
import 'dart:io' show IOException;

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
    this.urlDeEntrada = entradaUrl,
    this.noNavegador = kIsWeb,
    DateTime Function()? agora,
  }) : _http = cliente ?? criarClienteDoLogin(),
      _cofre = cofre ?? CofreSeguro(),
      _agora = agora ?? DateTime.now;

  final http.Client _http;
  final Cofre _cofre;
  final EntradaGoogle google;
  final String url;
  final String urlDeEntrada;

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

  /// A conta tinha senha, mas o e-mail nunca foi confirmado: o servidor apagou a
  /// senha, que podia ser de outra pessoa.
  bool _senhaRemovida = false;
  bool get senhaRemovida => _senhaRemovida;

  /// Por que a janela do Android não serviu. Aparece em Minha conta, para o suporte.
  String _motivoDaAba = '';
  String get motivoDaAba => _motivoDaAba;

  /// Liga a volta da aba ao pedido feito neste aparelho.
  String? _desafio;
  bool get esperandoGoogle => _desafio != null;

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
        if (dados['desafio'] case final String desafio) {
          _desafio = desafio;
          _manter = dados['manter'] == true;
          _motivoDaAba = dados['motivo'] as String? ?? '';
          _estado = EstadoSessao.fora;
          notifyListeners();
          return;
        }
        _cookie = dados['cookie'] as String;
        _nome = dados['nome'] as String;
        _email = dados['email'] as String;
        _comGoogle = dados['google'] == true;
        _motivoDaAba = dados['motivo'] as String? ?? '';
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

  /// A pessoa escolhe a conta na janela do Android e já entra: o serviço confere a
  /// escolha com o Google e manda um código de uso único para o login.
  ///
  /// Se ele estiver fora do ar, abre uma aba, e o login termina em [terminarGoogle].
  Future<void> comecarGoogle({bool manter = true}) async {
    // Uma volta antiga que ninguém leu não pode valer para este pedido.
    await google.retorno();
    _motivoDaAba = '';
    _senhaRemovida = false;
    String? email;
    try {
      final comprovante = await google.escolherConta();
      if (comprovante == null) return;
      email = emailDoComprovante(comprovante);
      await _entrarComComprovante(comprovante, manter: manter);
      return;
    } on ErroApp catch (erro) {
      _motivoDaAba = erro.detalhe;
    }
    await _abrirAba(await _pedirGoogle({'loginHint': ?email}), manter: manter);
  }

  Future<void> _entrarComComprovante(String comprovante, {required bool manter}) async {
    final resposta = await _tentar(
      () => _http.post(
        Uri.parse('$urlDeEntrada/google'),
        headers: const {'Content-Type': 'application/json'},
        body: jsonEncode({'comprovante': comprovante}),
      ),
    );
    final entrada = _json(resposta);
    if (resposta.statusCode != 200 || entrada is! Map<String, dynamic>) {
      final codigo = entrada is Map<String, dynamic> ? '${entrada['code'] ?? ''}' : '';
      throw ErroApp(Falha.googleIndisponivel, 'entrar ${resposta.statusCode} $codigo'.trim());
    }
    await _autenticar(
      '/sign-in/email-otp',
      {
        'email': entrada['email'] as String,
        'otp': entrada['codigo'] as String,
        'name': entrada['nome'] as String,
        'image': ?entrada['foto'] as String?,
      },
      manter: manter,
      comGoogle: true,
      senhaRemovida: entrada['perde_senha'] == true,
    );
  }

  Future<http.Response> _pedirGoogle(Map<String, Object> dados) => _enviar('/sign-in/social', {
    'provider': 'google',
    'callbackURL': retornoDoGoogle,
    'errorCallbackURL': retornoDoGoogle,
    'disableRedirect': true,
    ...dados,
  });

  Future<void> _abrirAba(http.Response resposta, {required bool manter}) async {
    final corpo = _json(resposta);
    final endereco = corpo is Map<String, dynamic> ? corpo['url'] : null;
    final desafio = lerDesafio(resposta.headers['set-cookie']);
    if (endereco is! String || desafio == null) {
      throw const ErroApp(Falha.googleIndisponivel, 'sem endereço');
    }
    _desafio = desafio;
    _manter = manter;
    // O Android pode fechar o app enquanto a pessoa está na aba.
    await _cofre.gravar(
      jsonEncode({'desafio': desafio, 'manter': manter, 'motivo': _motivoDaAba}),
    );
    if (!await google.abrirAba(Uri.parse(endereco))) {
      throw const ErroApp(Falha.googleIndisponivel, 'navegador');
    }
  }

  /// Falso se a aba ainda não voltou, ou se a pessoa desistiu.
  Future<bool> terminarGoogle() async {
    final desafio = _desafio;
    if (desafio == null) return false;
    final retorno = (await google.retorno())?.queryParameters;
    if (retorno == null) return false;
    final erro = retorno['error'];
    if (erro != null) {
      if (erro == 'access_denied') return false;
      throw ErroApp(
        const {'account_not_linked', 'unable_to_link_account', 'email_not_verified'}.contains(erro)
            ? Falha.googleNaoLigado
            : Falha.googleIndisponivel,
        erro,
      );
    }
    final comprovante = retorno['neon_auth_session_verifier'];
    if (comprovante == null) return false;
    // O comprovante só vale junto com o desafio guardado neste aparelho.
    final resposta = await _tentar(
      () => _http.get(
        Uri.parse('$url/get-session').replace(
          queryParameters: {'neon_auth_session_verifier': comprovante},
        ),
        headers: _cabecalhos(desafio),
      ),
    );
    if (resposta.statusCode != 200 || _json(resposta) == null) {
      throw ErroApp(Falha.googleIndisponivel, 'troca ${resposta.statusCode}');
    }
    await _abrirSessao(resposta, manter: _manter, comGoogle: true);
    return true;
  }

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

  /// Quem entrou pelo Google confirma com um código mandado para o e-mail.
  Future<void> pedirCodigoParaConferir() => _pedirCodigo(_email, 'sign-in');

  Future<void> conferirCodigo(String codigo) => _enviar('/email-otp/check-verification-otp', {
    'email': _email,
    'otp': codigo.trim(),
    'type': 'sign-in',
  });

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
    bool senhaRemovida = false,
  }) async => _abrirSessao(
    await _enviar(caminho, dados),
    manter: manter,
    comGoogle: comGoogle,
    senhaRemovida: senhaRemovida,
  );

  Future<void> _abrirSessao(
    http.Response resposta, {
    required bool manter,
    bool comGoogle = false,
    bool senhaRemovida = false,
  }) async {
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
    _senhaRemovida = senhaRemovida;
    _desafio = null;
    _emailConfirmado = usuario['emailVerified'] == true;
    _nome = usuario['name'] as String? ?? '';
    _email = usuario['email'] as String? ?? '';
    await _gravar();
    _estado = EstadoSessao.dentro;
    notifyListeners();
  }

  Future<void> _encerrar() async {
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
            if (_comGoogle && _motivoDaAba.isNotEmpty) 'motivo': _motivoDaAba,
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
    throw ErroApp(
      _falhaDe(resposta.statusCode, codigo),
      '$caminho ${resposta.statusCode} $codigo'.trim(),
    );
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
      'PROVIDER_NOT_FOUND' || 'INVALID_CALLBACK_URL' => Falha.googleIndisponivel,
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

/// Os cookies que o servidor manda ao começar o login com o Google.
@visibleForTesting
String? lerDesafio(String? cabecalho) {
  final achados = RegExp(
    r'([\w.-]*session_chall[ae]nge)=([^;,\s]+)',
  ).allMatches(cabecalho ?? '').map((a) => '${a[1]}=${a[2]}');
  return achados.isEmpty ? null : achados.join('; ');
}

/// A conta escolhida, para a aba não perguntar de novo.
@visibleForTesting
String? emailDoComprovante(String comprovante) {
  try {
    return _cargaDoJwt(comprovante)['email'] as String?;
  } catch (_) {
    return null;
  }
}

Map<String, dynamic> _cargaDoJwt(String jwt) =>
    jsonDecode(utf8.decode(base64Url.decode(base64Url.normalize(jwt.split('.')[1]))))
        as Map<String, dynamic>;

@visibleForTesting
DateTime validadeDoJwt(String jwt) {
  final exp = _cargaDoJwt(jwt)['exp'] as int;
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
  } on IOException catch (e) {
    // Um Wi-Fi que pede login no navegador quebra a conexão segura.
    throw ErroApp(Falha.semConexao, '$e');
  }
}

/// Mesma proteção, para a Data API.
Future<http.Response> tentarChamada(Future<http.Response> Function() chamada) => _tentar(chamada);
