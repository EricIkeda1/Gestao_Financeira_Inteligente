import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'erros.dart';
import 'modelos.dart';

const _canal = MethodChannel('gestao/envio');

/// Pede ao Android para enviar a fila assim que houver internet, mesmo com o app
/// fechado (`EnvioPendente.kt`).
Future<void> agendarEnvio() async {
  try {
    await _canal.invokeMethod<void>('agendar');
  } catch (erro) {
    // Sem isso, o envio acontece quando o app for aberto.
    debugPrint('Envio não agendado: $erro');
  }
}

/// O Android chama quando a internet volta e o app ainda está aberto. [enviar]
/// responde se ainda falta alguma coisa.
void aoVoltarInternet(Future<bool> Function() enviar) =>
    _canal.setMethodCallHandler((chamada) => enviar());

/// Fim do envio com o app fechado. Se ainda [falta] algo, o Android tenta mais tarde.
Future<void> terminarEnvio({required bool falta}) => _canal.invokeMethod('terminou', falta);

/// Textos guardados no aparelho.
abstract interface class Guarda {
  Future<String?> ler(String nome);

  /// Nulo apaga.
  Future<void> gravar(String nome, String? texto);

  /// Apaga tudo o que começa assim.
  Future<void> limpar(String comeco);
}

/// Na pasta particular do app, que os outros apps não leem e não vai para backup.
class GuardaNoAparelho implements Guarda {
  late final Future<Directory> _pasta = _abrir();
  Future<void> _ultima = Future.value();

  Future<Directory> _abrir() async =>
      Directory((await _canal.invokeMethod<String>('pasta'))!).create(recursive: true);

  /// Uma gravação por vez, na ordem em que foram pedidas.
  Future<T> _naFila<T>(Future<T> Function(Directory) acao) {
    final resultado = _ultima.then((_) async => acao(await _pasta));
    _ultima = resultado.then<void>((_) {}, onError: (_) {});
    return resultado;
  }

  @override
  Future<String?> ler(String nome) => _naFila((pasta) async {
    final arquivo = File('${pasta.path}/$nome');
    return await arquivo.exists() ? arquivo.readAsString() : null;
  });

  @override
  Future<void> gravar(String nome, String? texto) => _naFila((pasta) async {
    final arquivo = File('${pasta.path}/$nome');
    if (texto == null) {
      if (await arquivo.exists()) await arquivo.delete();
      return;
    }
    // Se o celular desligar no meio, o arquivo antigo continua inteiro.
    final novo = File('${arquivo.path}.novo');
    await novo.writeAsString(texto, flush: true);
    await novo.rename(arquivo.path);
  });

  @override
  Future<void> limpar(String comeco) => _naFila((pasta) async {
    await for (final arquivo in pasta.list()) {
      if (arquivo.uri.pathSegments.last.startsWith(comeco)) await arquivo.delete();
    }
  });
}

enum Acao { criar, mudar, apagar }

/// Uma mudança que precisa chegar ao banco.
class Envio {
  const Envio({
    required this.acao,
    required this.carteiraId,
    required this.movimento,
    this.erro = '',
  });

  factory Envio.deJson(Map<String, dynamic> j) => Envio(
    acao: Acao.values.byName(j['acao'] as String),
    carteiraId: j['carteira_id'] as String,
    movimento: Movimento.deJson(j),
    erro: j['erro'] as String? ?? '',
  );

  final Acao acao;
  final String carteiraId;

  /// Sempre com id: ele nasce aqui, para o mesmo envio repetido não duplicar.
  final Movimento movimento;

  /// Por que o banco recusou.
  final String erro;

  String get id => movimento.id!;

  /// Foi apagado em outro aparelho enquanto este estava sem internet.
  bool get sumiu => erro == 'GF011';
  bool get semPermissao => erro == 'GF005' || erro == '42501';

  Envio com({Acao? acao, String erro = ''}) => Envio(
    acao: acao ?? this.acao,
    carteiraId: carteiraId,
    movimento: movimento,
    erro: erro,
  );

  Map<String, dynamic> paraJson() => {
    'acao': acao.name,
    'id': id,
    'carteira_id': carteiraId,
    ...movimento.paraJson(),
    if (erro.isNotEmpty) 'erro': erro,
  };
}

/// Junta a mudança à fila. Cada lançamento aparece uma vez, com a última versão.
List<Envio> juntarNaFila(List<Envio> fila, Envio novo) {
  final i = fila.indexWhere((e) => e.id == novo.id);
  if (i < 0) return [...fila, novo];
  final aindaNaoExiste = fila[i].acao == Acao.criar && novo.acao == Acao.mudar;
  return [...fila]..[i] = aindaNaoExiste ? novo.com(acao: Acao.criar) : novo;
}

/// O que fica no aparelho de uma carteira, e que as telas mostram: a última resposta do banco ao abrir
/// (categorias, carteiras, plano) e todos os lançamentos.
class Copia {
  Copia({required this.carteiraId, required this.abertura});

  factory Copia.deJson(Map<String, dynamic> j) {
    final copia = Copia(
      carteiraId: j['carteira'] as String,
      abertura: j['abertura'] as Map<String, dynamic>,
    )..completa = j['completa'] as bool;
    copia.conferidaEm = DateTime.tryParse(j['conferida'] as String? ?? '');
    copia._sinais.addAll((j['sinais'] as Map).cast());
    (j['linhas'] as List).forEach(copia._incluir);
    return copia;
  }

  final String carteiraId;
  Map<String, dynamic> abertura;

  /// Falso até a primeira cópia chegar inteira.
  bool completa = false;

  /// Quando ela foi comparada com o banco pela última vez.
  DateTime? conferidaEm;

  /// Muda quando um lançamento é mexido aqui.
  int versao = 0;

  /// O sinal de cada mês ("2025-11"), dado pelo banco. Sem sinal, o mês é buscado
  /// de novo na próxima cópia.
  final _sinais = <String, String>{};
  Map<String, String> get sinais => _sinais;
  final _linhas = <String, Movimento>{};
  Iterable<Movimento> get movimentos => _linhas.values;
  Movimento? movimento(String id) => _linhas[id];

  static String _mes(Movimento m) => dataIso(m.quando).substring(0, 7);

  void _incluir(Object? linha) {
    final [id, tipo, valor, descricao, categoria, quando] = linha as List;
    _linhas[id as String] = Movimento(
      id: id,
      tipo: Tipo.de(tipo as String),
      centavos: centavosDe(valor),
      descricao: descricao as String,
      categoriaId: categoria as String?,
      quando: DateTime.parse(quando as String),
    );
  }

  /// Aplica uma mudança que o banco já aceitou.
  void aplicar(Envio envio) {
    versao++;
    final antes = _linhas.remove(envio.id);
    if (antes != null) _sinais.remove(_mes(antes));
    if (envio.acao == Acao.apagar) return;
    _linhas[envio.id] = envio.movimento;
    _sinais.remove(_mes(envio.movimento));
  }

  /// Junta a resposta do banco e diz se ainda falta uma parte.
  bool juntar(Map<String, dynamic> resposta) {
    final existem = {...(resposta['meses'] as List).cast<String>()};
    final mudaram = resposta['mudaram'] as Map<String, dynamic>;
    _linhas.removeWhere((_, m) {
      final mes = _mes(m);
      return !existem.contains(mes) || mudaram.containsKey(mes);
    });
    _sinais.removeWhere((mes, _) => !existem.contains(mes));
    for (final MapEntry(key: mes, :value) in mudaram.entries) {
      final dados = value as Map<String, dynamic>;
      _sinais[mes] = dados['sinal'] as String;
      (dados['linhas'] as List).forEach(_incluir);
    }
    return resposta['falta'] as bool;
  }

  Map<String, dynamic> paraJson() => {
    'carteira': carteiraId,
    'abertura': abertura,
    'completa': completa,
    'conferida': conferidaEm?.toIso8601String(),
    'sinais': _sinais,
    'linhas': [
      for (final m in _linhas.values)
        [
          m.id,
          m.tipo.name,
          decimalDe(m.centavos),
          m.descricao,
          m.categoriaId,
          dataHoraIso(m.quando),
        ],
    ],
  };

  /// Como a carteira fica depois da [fila], do mais novo para o mais antigo.
  List<Movimento> comFila(Iterable<Envio> fila) {
    final todos = {..._linhas};
    for (final e in fila) {
      if (e.carteiraId != carteiraId) continue;
      if (e.acao == Acao.apagar) {
        todos.remove(e.id);
      } else {
        todos[e.id] = e.movimento;
      }
    }
    return todos.values.toList()..sort((a, b) {
      final porData = b.quando.compareTo(a.quando);
      return porData != 0 ? porData : b.id!.compareTo(a.id!);
    });
  }
}

// As mesmas contas que o banco faz, sobre a cópia do aparelho.

ResumoMes _somar(DateTime mes, Iterable<Movimento> lista) {
  var receitas = 0;
  var despesas = 0;
  for (final m in lista) {
    if (m.tipo == Tipo.receita) {
      receitas += m.centavos;
    } else {
      despesas += m.centavos;
    }
  }
  return ResumoMes(mes: mes, receitas: receitas, despesas: despesas);
}

Iterable<Movimento> _entre(List<Movimento> lista, DateTime de, DateTime ate) =>
    lista.where((m) => !m.quando.isBefore(de) && m.quando.isBefore(ate));

List<ResumoMes> resumoPorMes(List<Movimento> lista, DateTime ate, int meses) => [
  for (var i = meses - 1; i >= 0; i--)
    _somar(somarMeses(ate, -i), _entre(lista, somarMeses(ate, -i), somarMeses(ate, 1 - i))),
];

List<ResumoMes> resumoPorAno(List<Movimento> lista, int ate, int anos) => [
  for (var ano = ate - anos + 1; ano <= ate; ano++)
    _somar(DateTime(ano), _entre(lista, DateTime(ano), DateTime(ano + 1))),
];

List<TotalCategoria> totaisPorCategoria(
  List<Movimento> lista,
  List<Categoria> categorias,
  DateTime mes,
  Tipo tipo,
  int meses,
) {
  final porId = {for (final c in categorias) c.id: c};
  final somas = <Categoria?, int>{};
  for (final m in _entre(lista, inicioDoMes(mes), somarMeses(mes, meses))) {
    if (m.tipo != tipo) continue;
    somas.update(porId[m.categoriaId], (s) => s + m.centavos, ifAbsent: () => m.centavos);
  }
  return [
    for (final MapEntry(key: c, value: centavos) in somas.entries)
      TotalCategoria(
        id: c?.id,
        nome: c?.nome ?? 'Sem categoria',
        icone: c?.icone ?? 'etiqueta',
        centavos: centavos,
      ),
  ]..sort((a, b) => b.centavos.compareTo(a.centavos));
}

Iterable<Movimento> filtrarMovimentos(
  List<Movimento> lista,
  List<Categoria> categorias,
  FiltroMovimentos filtro,
) {
  final mes = filtro.mes;
  final busca = filtro.busca.trim().toLowerCase();
  final pelaBusca = {
    for (final c in categorias)
      if (c.nome.toLowerCase().contains(busca)) c.id,
  };
  return (mes == null ? lista : _entre(lista, inicioDoMes(mes), somarMeses(mes, 1))).where(
    (m) =>
        (filtro.tipo == null || m.tipo == filtro.tipo) &&
        (filtro.categoriaId == null || m.categoriaId == filtro.categoriaId) &&
        (busca.isEmpty ||
            m.descricao.toLowerCase().contains(busca) ||
            pelaBusca.contains(m.categoriaId)),
  );
}

/// Por que o banco recusou uma mudança.
ErroApp erroDoEnvio(String codigo) => ErroApp(switch (codigo) {
  'GF005' || '42501' => Falha.semPermissao,
  'GF011' => Falha.lancamentoApagado,
  _ => Falha.desconhecida,
}, codigo);
