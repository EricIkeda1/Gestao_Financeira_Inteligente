import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config.dart';
import 'erros.dart';

/// A parte do aparelho no login com o Google. Primeiro tenta a janela do próprio
/// Android; se ela não servir, uma aba por cima do app, que depois volta para ele.
abstract interface class EntradaGoogle {
  /// Falso onde o botão não deve aparecer.
  bool get disponivel;

  /// Um comprovante assinado pelo Google, da conta escolhida na janela do Android.
  /// Nulo se a pessoa fechou a janela.
  Future<String?> escolherConta();

  Future<bool> abrirAba(Uri endereco);

  /// O endereço com que a aba chamou o app de volta. Só vem uma vez.
  Future<Uri?> retorno();
}

class GoogleDoAparelho implements EntradaGoogle {
  const GoogleDoAparelho();

  static Future<void>? _inicio;

  @override
  bool get disponivel => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  @override
  Future<String?> escolherConta() async {
    try {
      await (_inicio ??= GoogleSignIn.instance.initialize(serverClientId: googleClientId));
      final conta = await GoogleSignIn.instance.authenticate();
      return conta.authentication.idToken ??
          (throw const ErroApp(Falha.googleIndisponivel, 'janela sem comprovante'));
    } on GoogleSignInException catch (erro) {
      if (erro.code == GoogleSignInExceptionCode.canceled) return null;
      throw ErroApp(Falha.googleIndisponivel, 'janela ${erro.code.name}');
    }
  }

  @override
  Future<bool> abrirAba(Uri endereco) async => launchUrl(
    endereco,
    // Sem aba, abre o navegador: o Google não aceita páginas dentro do app.
    mode: await supportsLaunchMode(LaunchMode.inAppBrowserView)
        ? LaunchMode.inAppBrowserView
        : LaunchMode.externalApplication,
  );

  @override
  Future<Uri?> retorno() async {
    const canal = MethodChannel('gestao/entrar');
    final endereco = await canal.invokeMethod<String>('retorno');
    return endereco == null ? null : Uri.tryParse(endereco);
  }
}
