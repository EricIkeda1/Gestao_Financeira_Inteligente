import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'dados.dart';

enum Destino { whatsapp, drive, email, outros, salvar }

/// Leva o arquivo para fora do app. No Android, quem faz é `Exportacao.kt`; nos
/// outros sistemas, só dá para salvar.
class Entrega {
  const Entrega();

  static const _canal = MethodChannel('gestao/exportar');

  bool get _android => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// Os que funcionam neste aparelho: sem o WhatsApp instalado, ele não aparece.
  Future<List<Destino>> destinos() async {
    if (!_android) return const [Destino.salvar];
    var instalados = const <String>[];
    try {
      instalados = await _canal.invokeListMethod<String>('destinos') ?? const [];
    } catch (_) {
      // Sem a lista, "Outros apps" ainda mostra todos.
    }
    return [
      for (final d in Destino.values)
        if (d == Destino.outros || d == Destino.salvar || instalados.contains(d.name)) d,
    ];
  }

  /// Devolve falso se a pessoa desistiu de salvar. Ao mandar para outro app, o
  /// Android não conta se ela concluiu o envio.
  Future<bool> entregar(ArquivoPronto arquivo, Destino destino) async {
    if (_android) {
      return await _canal.invokeMethod<bool>('entregar', {
            'nome': arquivo.nome,
            'bytes': arquivo.bytes,
            'mime': arquivo.formato.mime,
            'destino': destino.name,
          }) ??
          false;
    }
    final copia = XFile.fromData(
      arquivo.bytes,
      name: arquivo.nome,
      mimeType: arquivo.formato.mime,
    );
    if (kIsWeb) {
      await copia.saveTo(arquivo.nome);
      return true;
    }
    final local = await getSaveLocation(suggestedName: arquivo.nome);
    if (local == null) return false;
    await copia.saveTo(local.path);
    return true;
  }
}
