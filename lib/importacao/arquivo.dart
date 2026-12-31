import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Uma planilha escolhida, colada ou recebida de outro app.
class ArquivoRecebido {
  const ArquivoRecebido(this.nome, this.bytes);
  final String nome;
  final Uint8List bytes;
}

/// Sem filtro de tipo: alguns celulares não reconhecem CSV e OFX, e o arquivo
/// apareceria bloqueado. O conteúdo é conferido na leitura.
Future<ArquivoRecebido?> escolherArquivo() async {
  final arquivo = await openFile();
  return arquivo == null ? null : ArquivoRecebido(arquivo.name, await arquivo.readAsBytes());
}

/// O que outro app mandou pelo "Compartilhar" do Android. Só vem uma vez.
Future<ArquivoRecebido?> pegarCompartilhado() async {
  if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return null;
  try {
    const canal = MethodChannel('gestao/arquivo');
    final dados = await canal.invokeMapMethod<String, Object?>('pegar');
    return dados == null
        ? null
        : ArquivoRecebido(dados['nome']! as String, dados['bytes']! as Uint8List);
  } catch (_) {
    return null;
  }
}
