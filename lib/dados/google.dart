import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

/// A parte do aparelho no login com o Google: a pessoa escolhe a conta no
/// navegador, que depois abre o app de novo.
abstract interface class EntradaGoogle {
  /// Falso onde o botão não deve aparecer.
  bool get disponivel;

  Future<bool> abrir(Uri endereco);

  /// O endereço com que o navegador abriu o app. Só vem uma vez.
  Future<Uri?> retorno();
}

class GoogleDoAparelho implements EntradaGoogle {
  const GoogleDoAparelho();

  @override
  bool get disponivel => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  @override
  Future<bool> abrir(Uri endereco) => launchUrl(endereco, mode: LaunchMode.externalApplication);

  @override
  Future<Uri?> retorno() async {
    const canal = MethodChannel('gestao/entrar');
    final endereco = await canal.invokeMethod<String>('retorno');
    return endereco == null ? null : Uri.tryParse(endereco);
  }
}
