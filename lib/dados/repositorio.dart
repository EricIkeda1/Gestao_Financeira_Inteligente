import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../config.dart';
import 'erros.dart';
import 'modelos.dart';
import 'sessao.dart';

/// Tudo o que as telas precisam ler e gravar. Avisa quem escuta sempre que os
/// dados mudam, para as telas se atualizarem.
abstract class Repositorio extends ChangeNotifier {
  List<Categoria> get categorias;

  Categoria? categoria(String? id) {
    for (final c in categorias) {
      if (c.id == id) return c;
    }
    return null;
  }

  Future<List<ResumoMes>> evolucao(DateTime ate, int meses);
  Future<List<TotalCategoria>> porCategoria(DateTime mes, Tipo tipo);
  Future<List<Movimento>> movimentos(FiltroMovimentos filtro, {int limite = 50, int pular = 0});
  Future<void> salvarMovimento(Movimento m);
  Future<void> excluirMovimento(String id);

  Future<List<Categoria>> carregarCategorias();
  Future<void> salvarCategoria({
    String? id,
    required String nome,
    required Tipo tipo,
    required String icone,
  });
  Future<void> excluirCategoria(String id);

  Future<List<Conta>> contas();
  Future<void> salvarConta({String? id, required String nome});
  Future<void> excluirConta(String id);
  Future<List<Transferencia>> transferencias();
  Future<void> transferir({
    required String origemId,
    required String destinoId,
    required int centavos,
    required DateTime quando,
  });
  Future<void> excluirTransferencia(String id);

  /// Apaga o usuário e todos os dados dele. Não tem volta.
  Future<void> excluirUsuario();

  void atualizar() => notifyListeners();
}

/// Fala com o Postgres pela Neon Data API (REST no padrão PostgREST).
class RepositorioNeon extends Repositorio {
  RepositorioNeon(this._sessao, {http.Client? cliente, this.url = neonDataApiUrl})
    : _http = cliente ?? http.Client() {
    _sessao.addListener(_aoMudarSessao);
  }

  final Sessao _sessao;
  final http.Client _http;
  final String url;

  List<Categoria> _categorias = const [];
  String? _contaPrincipal;
  Future<void>? _preparo;
  String _usuario = '';

  @override
  List<Categoria> get categorias => _categorias;

  void _aoMudarSessao() {
    if (_sessao.email == _usuario) return;
    _usuario = _sessao.email;
    _categorias = const [];
    _contaPrincipal = null;
    _preparo = null;
  }

  @override
  void dispose() {
    _sessao.removeListener(_aoMudarSessao);
    super.dispose();
  }

  /// Garante conta e categorias iniciais antes da primeira consulta.
  Future<void> _pronto() {
    final preparo = _preparo ??= _preparar();
    return preparo.onError((Object erro, StackTrace pilha) {
      if (identical(_preparo, preparo)) _preparo = null;
      Error.throwWithStackTrace(erro, pilha);
    });
  }

  Future<void> _preparar() async {
    // Só o primeiro acesso precisa criar a conta e as categorias iniciais.
    var contas = await _contasPrincipais();
    if (contas.isEmpty) {
      await _chamar('POST', '/rpc/preparar_usuario', corpo: const {});
      contas = await _contasPrincipais();
    }
    _contaPrincipal = contas.single['id'] as String;
    await _lerCategorias();
  }

  Future<List<Map<String, dynamic>>> _contasPrincipais() =>
      _lista('/contas', {'select': 'id', 'principal': 'is.true'});

  Future<void> _lerCategorias() async {
    final linhas = await _lista('/categorias', {
      'select': 'id,nome,tipo,icone',
      'order': 'nome.asc',
    });
    _categorias = [for (final l in linhas) Categoria.deJson(l)];
  }

  @override
  Future<List<Categoria>> carregarCategorias() async {
    await _pronto();
    return _categorias;
  }

  @override
  Future<List<ResumoMes>> evolucao(DateTime ate, int meses) async {
    await _pronto();
    final linhas = await _rpc('resumo_mensal', {'p_ate': dataIso(ate), 'p_meses': meses});
    return [for (final l in linhas) ResumoMes.deJson(l)];
  }

  @override
  Future<List<TotalCategoria>> porCategoria(DateTime mes, Tipo tipo) async {
    await _pronto();
    final linhas = await _rpc('resumo_categorias', {'p_mes': dataIso(mes), 'p_tipo': tipo.name});
    return [for (final l in linhas) TotalCategoria.deJson(l)];
  }

  @override
  Future<List<Movimento>> movimentos(
    FiltroMovimentos filtro, {
    int limite = 50,
    int pular = 0,
  }) async {
    await _pronto();
    final linhas = await _lista(
      '/movimentos',
      consultaDeMovimentos(filtro, _categorias, limite: limite, pular: pular),
    );
    return [for (final l in linhas) Movimento.deJson(l)];
  }

  @override
  Future<void> salvarMovimento(Movimento m) async {
    await _pronto();
    if (m.id == null) {
      await _chamar('POST', '/movimentos', corpo: {...m.paraJson(), 'conta_id': _contaPrincipal});
    } else {
      await _chamar('PATCH', '/movimentos', consulta: {'id': 'eq.${m.id}'}, corpo: m.paraJson());
    }
    notifyListeners();
  }

  @override
  Future<void> excluirMovimento(String id) => _excluir('/movimentos', id);

  @override
  Future<void> salvarCategoria({
    String? id,
    required String nome,
    required Tipo tipo,
    required String icone,
  }) async {
    await _pronto();
    if (id == null) {
      await _chamar(
        'POST',
        '/categorias',
        corpo: {'nome': nome, 'tipo': tipo.name, 'icone': icone},
      );
    } else {
      await _chamar(
        'PATCH',
        '/categorias',
        consulta: {'id': 'eq.$id'},
        corpo: {'nome': nome, 'icone': icone},
      );
    }
    await _lerCategorias();
    notifyListeners();
  }

  @override
  Future<void> excluirCategoria(String id) async {
    await _chamar('DELETE', '/categorias', consulta: {'id': 'eq.$id'});
    await _lerCategorias();
    notifyListeners();
  }

  @override
  Future<List<Conta>> contas() async {
    await _pronto();
    final linhas = await _lista('/saldos_contas', {
      'select': 'id,nome,principal,saldo',
      'order': 'principal.desc,criada_em.asc',
    });
    return [for (final l in linhas) Conta.deJson(l)];
  }

  @override
  Future<void> salvarConta({String? id, required String nome}) async {
    if (id == null) {
      await _chamar('POST', '/contas', corpo: {'nome': nome});
    } else {
      await _chamar('PATCH', '/contas', consulta: {'id': 'eq.$id'}, corpo: {'nome': nome});
    }
    notifyListeners();
  }

  @override
  Future<void> excluirConta(String id) => _excluir('/contas', id);

  @override
  Future<List<Transferencia>> transferencias() async {
    await _pronto();
    final linhas = await _lista('/transferencias', {
      'select': 'id,origem_id,destino_id,valor,data_hora',
      'order': 'data_hora.desc,id.desc',
      'limit': '100',
    });
    return [for (final l in linhas) Transferencia.deJson(l)];
  }

  @override
  Future<void> transferir({
    required String origemId,
    required String destinoId,
    required int centavos,
    required DateTime quando,
  }) async {
    await _chamar(
      'POST',
      '/transferencias',
      corpo: {
        'origem_id': origemId,
        'destino_id': destinoId,
        'valor': decimalDe(centavos),
        'data_hora': dataHoraIso(quando),
      },
    );
    notifyListeners();
  }

  @override
  Future<void> excluirTransferencia(String id) => _excluir('/transferencias', id);

  @override
  Future<void> excluirUsuario() async {
    await _chamar('POST', '/rpc/excluir_minha_conta', corpo: const {});
  }

  Future<void> _excluir(String caminho, String id) async {
    await _chamar('DELETE', caminho, consulta: {'id': 'eq.$id'});
    notifyListeners();
  }

  Future<List<Map<String, dynamic>>> _lista(String caminho, Map<String, Object> consulta) async =>
      _linhas(await _chamar('GET', caminho, consulta: consulta));

  Future<List<Map<String, dynamic>>> _rpc(String funcao, Map<String, Object> argumentos) async =>
      _linhas(await _chamar('POST', '/rpc/$funcao', corpo: argumentos));

  static List<Map<String, dynamic>> _linhas(http.Response r) =>
      (jsonDecode(utf8.decode(r.bodyBytes)) as List).cast<Map<String, dynamic>>();

  Future<http.Response> _chamar(
    String metodo,
    String caminho, {
    Map<String, Object> consulta = const {},
    Map<String, Object?>? corpo,
  }) async {
    var uri = Uri.parse('$url$caminho');
    if (consulta.isNotEmpty) {
      uri = uri.replace(queryParameters: consulta);
      uri = Uri.parse(uri.toString().replaceAll('+', '%20'));
    }

    Future<http.Response> enviar({required bool renovar}) async {
      final token = await _sessao.token(forcar: renovar);
      return tentarChamada(() async {
        final pedido = http.Request(metodo, uri)
          ..headers['Authorization'] = 'Bearer $token'
          ..headers['Accept'] = 'application/json';
        if (corpo != null) {
          pedido.headers['Content-Type'] = 'application/json';
          pedido.body = jsonEncode(corpo);
        }
        return http.Response.fromStream(await _http.send(pedido));
      });
    }

    var resposta = await enviar(renovar: false);
    if (resposta.statusCode == 401) resposta = await enviar(renovar: true);
    if (resposta.statusCode >= 200 && resposta.statusCode < 300) return resposta;
    throw _erroDe(resposta);
  }

  static ErroApp _erroDe(http.Response r) {
    var codigo = '';
    var mensagem = '';
    try {
      final corpo = jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
      codigo = '${corpo['code'] ?? ''}';
      mensagem = '${corpo['message'] ?? ''}';
    } catch (_) {
      // Corpo fora do padrão: vale o status.
    }
    final falha = switch (codigo) {
      '23503' => Falha.emUso,
      '23505' => Falha.nomeRepetido,
      _ when r.statusCode == 401 => Falha.sessaoExpirada,
      _ => Falha.desconhecida,
    };
    return ErroApp(falha, '${r.statusCode} $codigo $mensagem');
  }
}

/// Monta os filtros da Data API para a lista de movimentos.
@visibleForTesting
Map<String, Object> consultaDeMovimentos(
  FiltroMovimentos filtro,
  List<Categoria> categorias, {
  required int limite,
  required int pular,
}) {
  final consulta = <String, Object>{
    'select': 'id,tipo,valor,descricao,categoria_id,data_hora',
    'order': 'data_hora.desc,id.desc',
    'limit': '$limite',
    'offset': '$pular',
  };
  final tipo = filtro.tipo;
  if (tipo != null) consulta['tipo'] = 'eq.${tipo.name}';
  final categoriaId = filtro.categoriaId;
  if (categoriaId != null) consulta['categoria_id'] = 'eq.$categoriaId';
  final mes = filtro.mes;
  if (mes != null) {
    consulta['data_hora'] = [
      'gte.${dataHoraIso(inicioDoMes(mes))}',
      'lt.${dataHoraIso(somarMeses(mes, 1))}',
    ];
  }
  final busca = filtro.busca.trim();
  if (busca.isNotEmpty) {
    // Caracteres com significado especial viram "_" (qualquer caractere).
    final termo = busca.replaceAll(RegExp(r'[%*"\\]'), '_');
    final ids = [
      for (final c in categorias)
        if (c.nome.toLowerCase().contains(busca.toLowerCase())) c.id,
    ];
    consulta['or'] = [
      '(descricao.ilike."*$termo*"',
      if (ids.isNotEmpty) ',categoria_id.in.(${ids.join(',')})',
      ')',
    ].join();
  }
  return consulta;
}
