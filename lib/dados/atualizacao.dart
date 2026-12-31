import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

import '../config.dart';
import 'erros.dart';

/// Versão publicada no GitHub, descrita pelo `versao.json` de cada lançamento.
class VersaoPublicada {
  const VersaoPublicada({
    required this.numero,
    required this.nome,
    required this.bytes,
    required this.novidades,
  });

  factory VersaoPublicada.deJson(Map<String, dynamic> j) => VersaoPublicada(
    numero: j['numero'] as int,
    nome: j['nome'] as String,
    bytes: j['bytes'] as int,
    novidades: [
      for (final n in j['novidades'] as List)
        if ((n as String).trim().isNotEmpty) n.trim(),
    ],
  );

  final int numero;
  final String nome;
  final int bytes;
  final List<String> novidades;

  Uri get endereco => Uri.parse('$paginaDeVersoes/download/v$numero/gestao-financeira.apk');
}

/// Procura, baixa e pede ao Android para instalar a versão nova. O Android só
/// aceita se ela tiver a mesma assinatura do app instalado.
class Atualizacao extends ChangeNotifier {
  Atualizacao({http.Client? cliente, this.instalada = versaoInstalada, bool? suportada})
    : _cliente = cliente ?? http.Client(),
      suportada = suportada ?? (!kIsWeb && defaultTargetPlatform == TargetPlatform.android);

  static const canal = MethodChannel('gestao/atualizacao');

  final http.Client _cliente;

  /// Zero quando o app foi aberto com `flutter run` ou é uma versão de teste.
  final int instalada;
  final bool suportada;

  VersaoPublicada? publicada;
  bool verificando = false;

  /// De 0 a 1 enquanto baixa; nulo no resto do tempo.
  double? progresso;
  DateTime? _verificadaEm;

  bool get deTeste => instalada == 0;
  bool get temNova => suportada && !deTeste && (publicada?.numero ?? 0) > instalada;

  /// Sem [agora], espera dois minutos entre uma busca e outra, e não procura em
  /// versão de teste.
  Future<void> verificar({bool agora = false}) async {
    if (!suportada || verificando) return;
    if (!agora) {
      final ultima = _verificadaEm;
      if (deTeste || ultima != null && DateTime.now().difference(ultima).inMinutes < 2) return;
    }
    verificando = true;
    notifyListeners();
    try {
      final resposta = await _cliente
          .get(Uri.parse('$paginaDeVersoes/latest/download/versao.json'))
          .timeout(const Duration(seconds: 15));
      if (resposta.statusCode == 200) {
        publicada = VersaoPublicada.deJson(
          jsonDecode(utf8.decode(resposta.bodyBytes)) as Map<String, dynamic>,
        );
      } else if (resposta.statusCode != 404) {
        // 404: nenhuma versão foi publicada ainda.
        throw const ErroApp(Falha.semConexao);
      }
      _verificadaEm = DateTime.now();
    } on ErroApp {
      rethrow;
    } catch (_) {
      throw const ErroApp(Falha.semConexao);
    } finally {
      verificando = false;
      notifyListeners();
    }
  }

  /// Ativa a notificação do Android que avisa da versão nova com o app fechado.
  /// Na primeira vez, o Android pede a permissão.
  Future<void> avisarPeloAndroid({
    required String titulo,
    required String texto,
    required String nomeDoCanal,
    required String desligar,
    required String desligado,
  }) async {
    if (!suportada || deTeste) return;
    try {
      await canal.invokeMethod<void>('agendar', {
        'endereco': '$paginaDeVersoes/latest/download/versao.json',
        'titulo': titulo,
        'texto': texto,
        'canal': nomeDoCanal,
        'desligar': desligar,
        'desligado': desligado,
      });
    } catch (erro) {
      // Sem a notificação, o sino continua avisando.
      debugPrint('Aviso de versão não agendado: $erro');
    }
  }

  /// Falso também quando o Android bloqueou as notificações do app.
  Future<bool> avisosLigados() async {
    try {
      return await canal.invokeMethod<bool>('avisosLigados') ?? true;
    } catch (_) {
      return true;
    }
  }

  /// Depois de ligar, falta chamar [avisarPeloAndroid].
  Future<void> ligarAvisos({required bool ligados}) =>
      canal.invokeMethod<void>('ligarAvisos', ligados);

  /// A pessoa abriu o app tocando na notificação? Só responde sim uma vez.
  Future<bool> pedidaPelaNotificacao() async {
    if (!suportada || deTeste) return false;
    try {
      return await canal.invokeMethod<bool>('pedida') ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Baixa a versão nova, se ainda não estiver no aparelho, e abre a instalação.
  Future<void> atualizar() async {
    final versao = publicada;
    if (versao == null || progresso != null) return;
    progresso = 0;
    notifyListeners();
    try {
      final pasta = Directory((await canal.invokeMethod<String>('pasta'))!);
      final apk = File('${pasta.path}/gestao-${versao.numero}.apk');
      await for (final antigo in pasta.list()) {
        if (antigo.path != apk.path) await antigo.delete();
      }
      if (!apk.existsSync() || apk.lengthSync() != versao.bytes) await _baixar(versao, apk);
      await canal.invokeMethod<void>('instalar', apk.path);
    } on ErroApp {
      rethrow;
    } catch (_) {
      throw const ErroApp(Falha.desconhecida);
    } finally {
      progresso = null;
      notifyListeners();
    }
  }

  Future<void> _baixar(VersaoPublicada versao, File destino) async {
    final arquivo = destino.openWrite();
    var recebidos = 0;
    try {
      final resposta = await _cliente
          .send(http.Request('GET', versao.endereco))
          .timeout(const Duration(seconds: 30));
      if (resposta.statusCode != 200) throw const ErroApp(Falha.semConexao);
      await for (final parte in resposta.stream.timeout(const Duration(seconds: 30))) {
        arquivo.add(parte);
        recebidos += parte.length;
        final novo = (recebidos / versao.bytes).clamp(0.0, 1.0);
        // Avisa a tela só quando muda a porcentagem inteira.
        if ((novo * 100).floor() != (progresso! * 100).floor()) {
          progresso = novo;
          notifyListeners();
        }
      }
    } catch (_) {
      throw const ErroApp(Falha.semConexao);
    } finally {
      await arquivo.close();
    }
    if (recebidos != versao.bytes) throw const ErroApp(Falha.semConexao);
  }
}
