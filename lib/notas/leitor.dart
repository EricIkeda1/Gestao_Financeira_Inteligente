import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Por que a câmera não leu.
enum FalhaDaCamera implements Exception {
  /// Na primeira vez, o Google baixa o leitor em segundo plano.
  baixando,
  outra,
}

/// A parte do aparelho: ler o QR Code e abrir a página da nota (`LeitorDeNota.kt`).
class LeitorDeNota {
  const LeitorDeNota();

  static const _canal = MethodChannel('gestao/nota');

  bool get suportado => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// O texto do QR Code, ou nulo se a pessoa desistiu.
  Future<String?> camera() async {
    try {
      return await _canal.invokeMethod<String>('camera');
    } on PlatformException catch (erro) {
      throw erro.code == 'baixando' ? FalhaDaCamera.baixando : FalhaDaCamera.outra;
    }
  }

  /// Abre a página oficial e devolve o que o script encontrou, ou nulo se a pessoa
  /// fechou antes. [html] é só para os testes, no lugar da internet.
  Future<String?> pagina(
    Uri endereco, {
    required String buscando,
    required String demorando,
    String? html,
  }) async => _canal.invokeMethod<String>('pagina', {
    'endereco': '$endereco',
    'script': await rootBundle.loadString('assets/notas/ler_nota.js', cache: false),
    'buscando': buscando,
    'demorando': demorando,
    'html': html,
  });
}
