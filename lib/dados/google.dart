import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../config.dart';
import 'erros.dart';

/// A parte do aparelho no login com o Google: escolher a conta.
abstract interface class EntradaGoogle {
  /// Falso onde o botão não deve aparecer.
  bool get disponivel;

  /// Um comprovante assinado pelo Google, que o servidor confere. Nulo se a
  /// pessoa desistiu.
  Future<String?> token();

  /// Da próxima vez, pergunta de novo qual conta usar.
  Future<void> sair();
}

class GoogleDoAparelho implements EntradaGoogle {
  const GoogleDoAparelho();

  static Future<void>? _inicio;

  @override
  bool get disponivel =>
      googleClientId.isNotEmpty && !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  @override
  Future<String?> token() async {
    try {
      await _iniciar();
      final conta = await GoogleSignIn.instance.authenticate();
      final token = conta.authentication.idToken;
      if (token == null) throw const ErroApp(Falha.googleIndisponivel, 'sem token');
      return token;
    } on GoogleSignInException catch (erro) {
      if (erro.code == GoogleSignInExceptionCode.canceled) return null;
      throw ErroApp(Falha.googleIndisponivel, '$erro');
    }
  }

  @override
  Future<void> sair() async {
    await _iniciar();
    await GoogleSignIn.instance.signOut();
  }

  static Future<void> _iniciar() =>
      _inicio ??= GoogleSignIn.instance.initialize(serverClientId: googleClientId);
}
