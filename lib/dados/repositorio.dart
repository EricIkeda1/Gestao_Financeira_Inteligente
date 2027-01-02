import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../config.dart';
import '../exportacao/dados.dart';
import 'erros.dart';
import 'modelos.dart';
import 'pro.dart';
import 'recursos_pro.dart';
import 'sem_internet.dart';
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

  /// Um total por ano, terminando em [ate]; o mês de cada um é janeiro.
  Future<List<ResumoMes>> evolucaoAnual(int ate, int anos);

  /// Soma [meses] a partir de [mes]: 12, começando em janeiro, dá o ano.
  Future<List<TotalCategoria>> porCategoria(DateTime mes, Tipo tipo, {int meses = 1});
  Future<List<Movimento>> movimentos(FiltroMovimentos filtro, {int limite = 50, int pular = 0});
  Future<void> salvarMovimento(Movimento m);
  Future<void> excluirMovimento(String id);

  /// Posições dos itens que já estão na carteira.
  Future<Set<int>> repetidos(List<ItemImportado> itens);

  /// Grava só os [marcados] que ainda não estão na carteira e diz quantos foram.
  Future<int> importar(String arquivo, List<ItemImportado> itens, Set<int> marcados);
  Future<List<Importacao>> importacoes();

  /// Apaga a importação e tudo o que veio nela.
  Future<void> desfazerImportacao(String id);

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

  // Carteiras e assinatura. Os dados acima são sempre da carteira aberta.
  List<Carteira> get carteiras;

  /// A carteira aberta; nula até o primeiro carregamento.
  Carteira? get carteira;
  bool get podeEditar => carteira?.papel.podeEditar ?? true;

  /// Vale o plano do dono; um convidado só entra se o dono tiver o PRO Família.
  bool get temPro => assinatura != null || !(carteira?.dono ?? true);

  /// Tudo da carteira aberta, para virar um arquivo.
  Future<DadosExportados> exportar();

  // Só em carteira com plano PRO; o banco recusa nas outras.

  /// Compara cada categoria com o período anterior de mesmo tamanho.
  Future<AnaliseDeCategorias> analisarCategorias(
    DateTime mes,
    Tipo tipo, {
    int meses = 1,
    required DateTime hoje,
  });
  Future<DetalheDaCategoria> analisarCategoria(
    String? id,
    Tipo tipo,
    DateTime mes, {
    int meses = 1,
  });

  Future<List<Automatica>> automaticas();
  Future<void> salvarAutomatica(Automatica a);
  Future<void> pausarAutomatica(String id, {required bool pausada});
  Future<void> excluirAutomatica(String id);

  /// Quantos lançamentos automáticos acabaram de entrar e ainda não foram
  /// contados para a pessoa.
  int lancadasAgora = 0;

  Future<List<Meta>> metas();
  Future<void> salvarMeta(Meta m);
  Future<void> excluirMeta(String id);

  /// Do mais novo para o mais antigo.
  Future<List<ValorDaMeta>> valoresDaMeta(String id);

  /// Um valor negativo retira.
  Future<void> guardarNaMeta(String id, int centavos, DateTime data);
  Future<void> excluirValorDaMeta(String id);

  List<Plano> get planos;
  Plano? plano(String id) {
    for (final p in planos) {
      if (p.id == id) return p;
    }
    return null;
  }

  /// Nula no plano Gratuito.
  Assinatura? get assinatura;

  /// A conta é nova, mas o plano voltou da que foi apagada com o mesmo e-mail.
  bool planoDevolvido = false;

  /// Espera o primeiro carregamento.
  Future<void> preparar();

  /// Relê carteiras, categorias e assinatura, e atualiza as telas.
  Future<void> recarregar();

  /// Relê só se já passou um tempo desde a última vez.
  Future<void> conferir() => recarregar();
  Future<void> usarCarteira(String id);
  Future<void> criarCarteira(String nome, String icone);
  Future<void> editarCarteira(String id, String nome, String icone);
  Future<void> excluirCarteira(String id);

  Future<List<Pessoa>> pessoas(String carteiraId);

  /// Devolve o código, que só aparece desta vez.
  Future<String> criarConvite(String carteiraId, Papel papel);

  /// Entra na carteira do convite e a abre.
  Future<void> aceitarConvite(String codigo);
  Future<void> mudarPapel(String carteiraId, String pessoaId, Papel papel);
  Future<void> removerPessoa(String carteiraId, String pessoaId);

  Future<void> cancelarAssinatura();
  Future<List<Cobranca>> cobrancas();

  /// Cria a cobrança; o valor sai da tabela de planos, no banco.
  Future<CobrancaPix> criarPix(String planoId, Periodo periodo);

  /// Confere no Mercado Pago. Quando está pago, o plano já foi liberado.
  Future<SituacaoPix> verPix(String id);

  /// Apaga o usuário e todos os dados dele. Não tem volta: só o plano em dia fica
  /// guardado, para quem criar outra conta com o mesmo e-mail.
  Future<void> excluirUsuario();

  void atualizar() => notifyListeners();

  // Sem internet, as telas mostram a cópia do aparelho, e o que for lançado espera
  // numa fila.
  bool get semInternet => false;

  /// O que ainda não chegou ao banco.
  int get pendentes => 0;
  bool estaPendente(String? id) => false;

  /// Quantos acabaram de ser enviados e ainda não foram contados para a pessoa.
  int enviadosAgora = 0;

  /// O que o banco não aceitou. Fica guardado até a pessoa decidir.
  List<Envio> get recusados => const [];
  Future<void> reenviar(Envio envio) async {}
  Future<void> descartar(Envio envio) async {}

  /// Envia a fila e volta a usar o banco. Falha se ainda não houver internet.
  Future<void> sincronizar() async {}
}

/// Fala com o Postgres pela Neon Data API (REST no padrão PostgREST).
class RepositorioNeon extends Repositorio {
  RepositorioNeon(
    this._sessao, {
    http.Client? cliente,
    this.url = neonDataApiUrl,
    this.urlPagamentos = pagamentosUrl,
    this.carteiraSalva,
    this.aoTrocarCarteira,
    this.guarda,
    this.aoGuardar,
    this.paciencia = const Duration(seconds: 10),
    this.intervalo = const Duration(seconds: 20),
    this.validade = const Duration(minutes: 15),
  }) : _http = cliente ?? http.Client() {
    _sessao.addListener(_aoMudarSessao);
  }

  final Sessao _sessao;
  final http.Client _http;
  final String url;
  final String urlPagamentos;

  /// A carteira que estava aberta da última vez.
  final String? Function()? carteiraSalva;
  final void Function(String id)? aoTrocarCarteira;

  /// Nula onde o app não funciona sem internet, como no navegador.
  final Guarda? guarda;

  /// Entrou alguma coisa na fila.
  final void Function()? aoGuardar;

  /// Quanto esperar pelo banco quando há uma cópia para mostrar no lugar.
  final Duration paciencia;

  /// De quanto em quanto tempo conferir se a internet voltou.
  final Duration intervalo;

  /// Por quanto tempo a cópia do aparelho basta, sem consultar o banco. Cada consulta
  /// deixa o banco ligado por alguns minutos, e as horas dele são contadas.
  final Duration validade;

  List<Categoria> _categorias = const [];
  List<Carteira> _carteiras = const [];
  List<Plano> _planos = const [];
  Assinatura? _assinatura;
  String? _carteiraId;
  Future<void>? _preparo;
  String _usuario = '';

  @override
  List<Categoria> get categorias => _categorias;
  @override
  List<Carteira> get carteiras => _carteiras;
  @override
  List<Plano> get planos => _planos;
  @override
  Assinatura? get assinatura => _assinatura;
  @override
  Carteira? get carteira {
    for (final c in _carteiras) {
      if (c.id == _carteiraId) return c;
    }
    return null;
  }

  String get _filtroDaCarteira => 'eq.$_carteiraId';

  void _aoMudarSessao() {
    // Sem ninguém logado, só fica no aparelho o que ainda não foi enviado.
    if (_sessao.estado == EstadoSessao.fora) guarda?.limpar('copia_').ignore();
    if (_sessao.email == _usuario) return;
    _usuario = _sessao.email;
    _relogio?.cancel();
    _copia = null;
    _vista = null;
    _fila = const [];
    _recusados = const [];
    _semInternet = false;
    enviadosAgora = 0;
    _sincronia = null;
    _envio = null;
    _categorias = const [];
    _carteiras = const [];
    _assinatura = null;
    planoDevolvido = false;
    _carteiraId = null;
    _preparo = null;
  }

  @override
  void dispose() {
    _sessao.removeListener(_aoMudarSessao);
    _relogio?.cancel();
    super.dispose();
  }

  /// Garante que a carteira esteja aberta antes de qualquer consulta.
  Future<void> _pronto() {
    final preparo = _preparo ??= _comecar();
    return preparo.onError((Object erro, StackTrace pilha) {
      if (identical(_preparo, preparo)) _preparo = null;
      Error.throwWithStackTrace(erro, pilha);
    });
  }

  int _ultimoPedido = 0;
  int _pedidoAplicado = 0;

  /// Uma única chamada traz tudo o que o app precisa para abrir. No primeiro
  /// acesso, o banco cria a carteira e as categorias iniciais.
  Future<void> _abrirNoServidor(String? id) async {
    final usuario = _usuario;
    final pedido = ++_ultimoPedido;
    final resposta = await _chamar('POST', '/rpc/abrir_app', corpo: {'p_carteira': id});
    if (usuario != _usuario) throw const ErroApp(Falha.sessaoExpirada);
    // Uma resposta atrasada não desfaz a troca de carteira feita depois dela.
    if (pedido < _pedidoAplicado) return;
    _pedidoAplicado = pedido;
    final corpo = jsonDecode(utf8.decode(resposta.bodyBytes)) as Map<String, dynamic>;
    _mostrar(corpo);
    // O banco avisa uma vez só, na primeira abertura.
    if (corpo['plano_devolvido'] == true) planoDevolvido = true;
    await _guardarAbertura(corpo);
    final proxima = corpo['proxima_automatica'] as String?;
    if (proxima != null && proxima.compareTo(dataIso(DateTime.now())) <= 0) {
      await _lancarAutomaticas();
    }
    // Com a cópia pronta, é ela que as telas mostram: espera ficar em dia.
    final copia = _copiar();
    if (_pronta == null) {
      copia.ignore();
    } else {
      await copia;
    }
  }

  void _mostrar(Map<String, dynamic> corpo) {
    List<T> ler<T>(String campo, T Function(Map<String, dynamic>) deJson) => [
      for (final item in corpo[campo] as List) deJson(item as Map<String, dynamic>),
    ];
    _carteiras = ler('carteiras', Carteira.deJson);
    _categorias = ler('categorias', Categoria.deJson);
    _planos = ler('planos', Plano.deJson);
    final assinatura = corpo['assinatura'] as Map<String, dynamic>?;
    _assinatura = assinatura == null ? null : Assinatura.deJson(assinatura);
    _carteiraId = corpo['atual'] as String;
    aoTrocarCarteira?.call(_carteiraId!);
  }

  /// O que venceu vira lançamento. Se falhar, fica para a próxima abertura.
  Future<void> _lancarAutomaticas() async {
    try {
      final resposta = await _chamar(
        'POST',
        '/rpc/lancar_automaticas',
        corpo: {'p_carteira': _carteiraId, 'p_hoje': dataIso(DateTime.now())},
      );
      lancadasAgora += jsonDecode(resposta.body) as int;
    } catch (erro) {
      debugPrint('Automáticas não lançadas: $erro');
    }
  }

  @override
  Future<void> preparar() => _pronto();

  @override
  Future<void> recarregar() async {
    if (_carteiraId == null) {
      await _pronto();
      notifyListeners();
    } else if (guarda == null) {
      await _abrirNoServidor(_carteiraId);
      _preparo = Future.value();
      notifyListeners();
    } else {
      // A que está em curso pode ter começado antes do que a pessoa quer ver.
      await _sincronia?.onError((_, _) {});
      await sincronizar();
    }
  }

  @override
  Future<void> conferir() =>
      _pronta == null || _velha || _semInternet || _fila.isNotEmpty ? recarregar() : Future.value();

  @override
  Future<void> usarCarteira(String id) async {
    if (id == _carteiraId) return;
    if (await _abrirCopia(id)) {
      if (_velha) sincronizar().ignore();
    } else {
      // Sem cópia desta carteira, só dá para abrir se a internet tiver voltado.
      if (_semInternet) await sincronizar();
      await _abrirNoServidor(id);
    }
    _preparo = Future.value();
    notifyListeners();
  }

  @override
  Future<void> criarCarteira(String nome, String icone) async {
    final resposta = await _chamar(
      'POST',
      '/rpc/criar_carteira',
      corpo: {'p_nome': nome, 'p_icone': icone},
    );
    await usarCarteira(jsonDecode(resposta.body) as String);
  }

  @override
  Future<void> editarCarteira(String id, String nome, String icone) async {
    await _chamar(
      'PATCH',
      '/carteiras',
      consulta: {'id': 'eq.$id'},
      corpo: {'nome': nome, 'icone': icone},
    );
    await recarregar();
  }

  @override
  Future<void> excluirCarteira(String id) async {
    await _chamar('POST', '/rpc/excluir_carteira', corpo: {'p_carteira': id});
    await recarregar();
  }

  @override
  Future<List<Pessoa>> pessoas(String carteiraId) async {
    final linhas = await _rpc('pessoas_da_carteira', {'p_carteira': carteiraId});
    return [for (final l in linhas) Pessoa.deJson(l)];
  }

  @override
  Future<String> criarConvite(String carteiraId, Papel papel) async {
    final resposta = await _chamar(
      'POST',
      '/rpc/criar_convite',
      corpo: {'p_carteira': carteiraId, 'p_papel': papel.name},
    );
    return jsonDecode(resposta.body) as String;
  }

  @override
  Future<void> aceitarConvite(String codigo) async {
    final resposta = await _chamar('POST', '/rpc/aceitar_convite', corpo: {'p_codigo': codigo});
    await usarCarteira(jsonDecode(resposta.body) as String);
  }

  @override
  Future<void> mudarPapel(String carteiraId, String pessoaId, Papel papel) async {
    await _chamar(
      'POST',
      '/rpc/mudar_papel',
      corpo: {'p_carteira': carteiraId, 'p_usuario': pessoaId, 'p_papel': papel.name},
    );
    notifyListeners();
  }

  @override
  Future<void> removerPessoa(String carteiraId, String pessoaId) async {
    await _chamar(
      'POST',
      '/rpc/remover_pessoa',
      corpo: {'p_carteira': carteiraId, 'p_usuario': pessoaId},
    );
    await recarregar();
  }

  @override
  Future<void> cancelarAssinatura() async {
    await _chamar('POST', '/rpc/cancelar_assinatura', corpo: const {});
    await recarregar();
  }

  @override
  Future<CobrancaPix> criarPix(String planoId, Periodo periodo) async {
    final resposta = await _chamar(
      'POST',
      '/criar',
      servidor: urlPagamentos,
      corpo: {'plano': planoId, 'periodo': periodo.name},
    );
    return CobrancaPix.deJson(jsonDecode(utf8.decode(resposta.bodyBytes)) as Map<String, dynamic>);
  }

  @override
  Future<SituacaoPix> verPix(String id) async {
    final resposta = await _chamar(
      'GET',
      '/situacao',
      servidor: urlPagamentos,
      consulta: {'id': id},
    );
    final corpo = jsonDecode(resposta.body) as Map<String, dynamic>;
    return SituacaoPix.values.byName(corpo['situacao'] as String);
  }

  @override
  Future<List<Cobranca>> cobrancas() async {
    final linhas = await _lista('/cobrancas', {
      'select': 'plano_id,centavos,situacao,cobrada_em',
      'order': 'cobrada_em.desc',
      'limit': '100',
    });
    return [for (final l in linhas) Cobranca.deJson(l)];
  }

  Future<void> _lerCategorias() async {
    final linhas = await _lista('/categorias', {
      'select': 'id,nome,tipo,icone',
      'carteira_id': _filtroDaCarteira,
      'order': 'nome.asc',
    });
    _categorias = [for (final l in linhas) Categoria.deJson(l)];
    _copia?.abertura['categorias'] = linhas;
    await _acompanhar();
  }

  @override
  Future<List<Categoria>> carregarCategorias() async {
    await _pronto();
    return _categorias;
  }

  @override
  Future<List<ResumoMes>> evolucao(DateTime ate, int meses) => _ler(() async {
    final linhas = await _rpc('resumo_mensal', {
      'p_ate': dataIso(ate),
      'p_meses': meses,
      'p_carteira': _carteiraId!,
    });
    return [for (final l in linhas) ResumoMes.deJson(l)];
  }, (lista) => resumoPorMes(lista, ate, meses));

  @override
  Future<List<ResumoMes>> evolucaoAnual(int ate, int anos) => _ler(() async {
    final linhas = await _rpc('resumo_anual', {
      'p_ate': ate,
      'p_anos': anos,
      'p_carteira': _carteiraId!,
    });
    return [for (final l in linhas) ResumoMes.deJson(l)];
  }, (lista) => resumoPorAno(lista, ate, anos));

  @override
  Future<List<TotalCategoria>> porCategoria(DateTime mes, Tipo tipo, {int meses = 1}) =>
      _ler(() async {
    final linhas = await _rpc('resumo_categorias', {
      'p_mes': dataIso(mes),
      'p_tipo': tipo.name,
      'p_carteira': _carteiraId!,
      'p_meses': meses,
    });
    return [for (final l in linhas) TotalCategoria.deJson(l)];
  }, (lista) => totaisPorCategoria(lista, _categorias, mes, tipo, meses));

  @override
  Future<List<Movimento>> movimentos(
    FiltroMovimentos filtro, {
    int limite = 50,
    int pular = 0,
  }) => _ler(() async {
    final linhas = await _lista(
      '/movimentos',
      {
        ...consultaDeMovimentos(filtro, _categorias, limite: limite, pular: pular),
        'carteira_id': _filtroDaCarteira,
      },
    );
    return [for (final l in linhas) Movimento.deJson(l)];
  }, (lista) => filtrarMovimentos(lista, _categorias, filtro).skip(pular).take(limite).toList());

  @override
  Future<void> salvarMovimento(Movimento m) async {
    await _pronto();
    final novo = m.id == null;
    await _registrar(
      Envio(
        acao: novo ? Acao.criar : Acao.mudar,
        carteiraId: _carteiraId!,
        movimento: novo ? m.comId(novoUuidEmOrdem(DateTime.now())) : m,
      ),
    );
  }

  @override
  Future<void> excluirMovimento(String id) async {
    await _pronto();
    final achado = _vista?.where((m) => m.id == id).firstOrNull ?? _copia?.movimento(id);
    await _registrar(
      Envio(
        acao: Acao.apagar,
        carteiraId: _carteiraId!,
        movimento: achado ?? Movimento.soId(id),
      ),
    );
  }

  /// O máximo que o banco aceita por vez.
  static const _itensPorVez = 5000;

  /// Começo e fim de cada envio. Corta na virada de um dia, porque os repetidos
  /// são contados por dia.
  static Iterable<(int, int)> _partes(List<ItemImportado> itens) sync* {
    var inicio = 0;
    while (inicio < itens.length) {
      var fim = math.min(inicio + _itensPorVez, itens.length);
      if (fim < itens.length) {
        var corte = fim;
        while (corte > inicio &&
            dataIso(itens[corte - 1].quando) == dataIso(itens[corte].quando)) {
          corte--;
        }
        if (corte > inicio) fim = corte;
      }
      yield (inicio, fim);
      inicio = fim;
    }
  }

  @override
  Future<Set<int>> repetidos(List<ItemImportado> itens) async {
    await _pronto();
    final achados = <int>{};
    for (final (inicio, fim) in _partes(itens)) {
      final resposta = await _chamar('POST', '/rpc/conferir_importacao', corpo: {
        'p_carteira': _carteiraId,
        'p_itens': [for (final item in itens.getRange(inicio, fim)) item.paraJson()],
      });
      achados.addAll([for (final n in jsonDecode(resposta.body) as List) inicio + (n as int)]);
    }
    return achados;
  }

  @override
  Future<int> importar(String arquivo, List<ItemImportado> itens, Set<int> marcados) async {
    await _pronto();
    final carteira = _carteiraId;
    // Vai o arquivo inteiro, para o banco conferir os repetidos mais uma vez.
    final partes = [
      for (final (inicio, fim) in _partes(itens))
        if ([for (var i = inicio; i < fim; i++) i].any(marcados.contains)) (inicio, fim),
    ];
    var gravados = 0;
    try {
      for (final (n, (inicio, fim)) in partes.indexed) {
        final resposta = await _chamar('POST', '/rpc/importar_movimentos', corpo: {
          'p_id': novoUuid(),
          'p_carteira': carteira,
          'p_arquivo': partes.length > 1 ? '$arquivo (${n + 1})' : arquivo,
          'p_itens': [
            for (var i = inicio; i < fim; i++)
              {...itens[i].paraJson(), 'importar': marcados.contains(i)},
          ],
        });
        gravados += jsonDecode(resposta.body) as int;
      }
      return gravados;
    } finally {
      await _lerCategorias();
      notifyListeners();
    }
  }

  @override
  Future<List<Importacao>> importacoes() async {
    await _pronto();
    final linhas = await _lista('/importacoes', {
      'select': 'id,arquivo,quantidade,criada_em',
      'carteira_id': _filtroDaCarteira,
      'order': 'criada_em.desc',
      'limit': '100',
    });
    return [for (final l in linhas) Importacao.deJson(l)];
  }

  @override
  Future<void> desfazerImportacao(String id) async {
    await _chamar('DELETE', '/importacoes', consulta: {'id': 'eq.$id'});
    await _acompanhar();
    notifyListeners();
  }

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
        corpo: {
          'nome': nome,
          'tipo': tipo.name,
          'icone': icone,
          'carteira_id': _carteiraId,
        },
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
  Future<DadosExportados> exportar() async {
    await _pronto();
    final resposta = await _chamar(
      'POST',
      '/rpc/exportar_carteira',
      corpo: {'p_carteira': _carteiraId},
    );
    return DadosExportados.deJson(
      jsonDecode(utf8.decode(resposta.bodyBytes)) as Map<String, dynamic>,
    );
  }

  @override
  Future<AnaliseDeCategorias> analisarCategorias(
    DateTime mes,
    Tipo tipo, {
    int meses = 1,
    required DateTime hoje,
  }) async {
    await _pronto();
    return AnaliseDeCategorias.deJson(
      await _objeto('analise_categorias', {
        'p_carteira': _carteiraId,
        'p_tipo': tipo.name,
        'p_mes': dataIso(mes),
        'p_meses': meses,
        'p_hoje': dataIso(hoje),
      }),
    );
  }

  @override
  Future<DetalheDaCategoria> analisarCategoria(
    String? id,
    Tipo tipo,
    DateTime mes, {
    int meses = 1,
  }) async {
    await _pronto();
    return DetalheDaCategoria.deJson(
      await _objeto('analise_categoria', {
        'p_carteira': _carteiraId,
        'p_categoria': id,
        'p_tipo': tipo.name,
        'p_mes': dataIso(mes),
        'p_meses': meses,
      }),
    );
  }

  @override
  Future<List<Automatica>> automaticas() async {
    await _pronto();
    final linhas = await _lista('/automaticas_com_data', {
      'select': 'id,tipo,valor,descricao,categoria_id,frequencia,inicio,vezes,feitas,pausada,proxima',
      'carteira_id': _filtroDaCarteira,
      'order': 'pausada.asc,proxima.asc,id.asc',
    });
    return [for (final l in linhas) Automatica.deJson(l)];
  }

  @override
  Future<void> salvarAutomatica(Automatica a) async {
    await _pronto();
    if (a.id == null) {
      await _chamar('POST', '/automaticas', corpo: {
        ...a.paraJson(),
        'tipo': a.tipo.name,
        'carteira_id': _carteiraId,
      });
    } else {
      await _chamar('PATCH', '/automaticas', consulta: {'id': 'eq.${a.id}'}, corpo: a.paraJson());
    }
    // Se for para hoje, já entra na carteira.
    await recarregar();
  }

  @override
  Future<void> pausarAutomatica(String id, {required bool pausada}) async {
    await _chamar(
      'PATCH',
      '/automaticas',
      consulta: {'id': 'eq.$id'},
      corpo: {'pausada': pausada},
    );
    await recarregar();
  }

  @override
  Future<void> excluirAutomatica(String id) => _excluir('/automaticas', id);

  @override
  Future<List<Meta>> metas() async {
    await _pronto();
    final linhas = await _lista('/metas_com_total', {
      'select': 'id,nome,icone,alvo,prazo,guardado',
      'carteira_id': _filtroDaCarteira,
      'order': 'prazo.asc,id.asc',
    });
    return [for (final l in linhas) Meta.deJson(l)];
  }

  @override
  Future<void> salvarMeta(Meta m) async {
    await _pronto();
    if (m.id == null) {
      await _chamar('POST', '/metas', corpo: {...m.paraJson(), 'carteira_id': _carteiraId});
    } else {
      await _chamar('PATCH', '/metas', consulta: {'id': 'eq.${m.id}'}, corpo: m.paraJson());
    }
    notifyListeners();
  }

  @override
  Future<void> excluirMeta(String id) => _excluir('/metas', id);

  @override
  Future<List<ValorDaMeta>> valoresDaMeta(String id) async {
    await _pronto();
    final linhas = await _lista('/metas_valores', {
      'select': 'id,valor,data',
      'meta_id': 'eq.$id',
      'order': 'data.desc,id.desc',
      'limit': '200',
    });
    return [for (final l in linhas) ValorDaMeta.deJson(l)];
  }

  @override
  Future<void> guardarNaMeta(String id, int centavos, DateTime data) async {
    await _pronto();
    await _chamar('POST', '/metas_valores', corpo: {
      'meta_id': id,
      'carteira_id': _carteiraId,
      'valor': decimalDe(centavos),
      'data': dataIso(data),
    });
    notifyListeners();
  }

  @override
  Future<void> excluirValorDaMeta(String id) => _excluir('/metas_valores', id);

  Future<Map<String, dynamic>> _objeto(String funcao, Map<String, Object?> argumentos) async {
    final resposta = await _chamar('POST', '/rpc/$funcao', corpo: argumentos);
    return jsonDecode(utf8.decode(resposta.bodyBytes)) as Map<String, dynamic>;
  }

  @override
  Future<List<Conta>> contas() async {
    await _pronto();
    final linhas = await _lista('/saldos_contas', {
      'select': 'id,nome,principal,saldo',
      'carteira_id': _filtroDaCarteira,
      'order': 'principal.desc,criada_em.asc',
    });
    return [for (final l in linhas) Conta.deJson(l)];
  }

  @override
  Future<void> salvarConta({String? id, required String nome}) async {
    if (id == null) {
      await _chamar('POST', '/contas', corpo: {'nome': nome, 'carteira_id': _carteiraId});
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
      'carteira_id': _filtroDaCarteira,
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
        'carteira_id': _carteiraId,
      },
    );
    notifyListeners();
  }

  @override
  Future<void> excluirTransferencia(String id) => _excluir('/transferencias', id);

  @override
  Future<void> excluirUsuario() async {
    await _chamar('POST', '/rpc/excluir_minha_conta', corpo: const {});
    guarda?.gravar(_nomeDaFila, null).ignore();
  }

  // Sem internet -------------------------------------------------------------

  Copia? _copia;
  List<Envio> _fila = const [];
  List<Envio> _recusados = const [];
  bool _semInternet = false;
  Timer? _relogio;
  Future<void>? _sincronia;
  Future<void>? _envio;

  /// A cópia com a fila por cima, calculada quando alguém precisa.
  List<Movimento>? _vista;

  @override
  bool get semInternet => _semInternet;
  @override
  int get pendentes => _fila.length;
  @override
  bool estaPendente(String? id) => _fila.any((e) => e.id == id);
  @override
  List<Envio> get recusados => _recusados;

  String get _pessoa => base64Url.encode(utf8.encode(_usuario)).replaceAll('=', '');
  String get _nomeDaFila => 'fila_$_pessoa';
  String _nomeDaCopia(String carteira) => 'copia_${_pessoa}_$carteira';

  /// A cópia da carteira aberta, se já chegou inteira.
  Copia? get _pronta {
    final copia = _copia;
    return copia != null && copia.completa && copia.carteiraId == _carteiraId ? copia : null;
  }

  /// Hora de consultar o banco. A virada do dia conta, porque as operações
  /// automáticas entram nela.
  bool get _velha {
    final conferida = _pronta?.conferidaEm;
    final agora = DateTime.now();
    return conferida == null ||
        agora.difference(conferida).abs() >= validade ||
        dataIso(agora) != dataIso(conferida);
  }

  /// Com uma cópia no aparelho, as telas aparecem na hora, e o banco só é consultado
  /// se ela estiver velha ou se houver algo para enviar.
  Future<void> _comecar() async {
    final salva = carteiraSalva?.call();
    if (guarda != null) {
      await _lerFila();
      if (await _abrirCopia(salva)) {
        if (_velha || _fila.isNotEmpty) sincronizar().ignore();
        return;
      }
      try {
        await _enviarFila();
      } on ErroApp catch (erro) {
        if (erro.falha == Falha.sessaoExpirada) rethrow;
        _agendar();
      }
    }
    await _abrirNoServidor(salva);
  }

  /// Falso se esta carteira ainda não tem cópia.
  Future<bool> _abrirCopia(String? id) async {
    if (guarda == null || id == null) return false;
    final atual = _copia;
    final copia = atual?.carteiraId == id ? atual : await _lerCopia(id);
    if (copia == null || !copia.completa) return false;
    if (atual != null) {
      // São da pessoa, e não da carteira: vale o que foi lido por último.
      for (final campo in ['carteiras', 'planos', 'assinatura']) {
        copia.abertura[campo] = atual.abertura[campo];
      }
      _gravarCopia(copia).ignore();
    }
    _copia = copia;
    _vista = null;
    _pedidoAplicado = ++_ultimoPedido;
    _mostrar(copia.abertura);
    // O plano pode ter acabado depois que a cópia foi feita.
    if (_assinatura?.validaAte.isBefore(DateTime.now()) ?? false) _assinatura = null;
    return true;
  }

  /// Passa a guardar na fila. Falso se não há uma cópia para mostrar.
  bool _ficarSemInternet() {
    if (_pronta == null) return false;
    final mudou = !_semInternet;
    _semInternet = true;
    _agendar();
    if (mudou) notifyListeners();
    return true;
  }

  Future<T> _ler<T>(
    Future<T> Function() noBanco,
    T Function(List<Movimento> lista) noAparelho,
  ) async {
    await _pronto();
    final copia = _pronta;
    return copia == null ? noBanco() : noAparelho(_vista ??= copia.comFila(_fila));
  }

  /// Manda a mudança para o banco ou, sem internet, para a fila.
  Future<void> _registrar(Envio envio) async {
    if (!_semInternet) {
      try {
        final pedido = _enviar([envio]);
        // Com a cópia pronta, não vale esperar muito por uma conexão ruim.
        final erro = (await (_pronta == null
                ? pedido
                : pedido.timeout(
                    paciencia,
                    onTimeout: () => throw const ErroApp(Falha.semConexao, 'demorou'),
                  )))
            .single;
        if (erro.isNotEmpty) throw erroDoEnvio(erro);
        await _aplicarNaCopia([envio]);
        notifyListeners();
        return;
      } on ErroApp catch (erro) {
        // Talvez tenha chegado e só a resposta se perdeu. O id é o mesmo, então
        // enviar de novo não duplica.
        if (erro.falha != Falha.semConexao || !_ficarSemInternet()) rethrow;
      }
    }
    final antes = _fila;
    _fila = juntarNaFila(_fila, envio);
    try {
      await _gravarFila();
    } catch (_) {
      // Não coube no aparelho: melhor avisar do que dizer que salvou.
      _fila = antes;
      rethrow;
    }
    _vista = null;
    aoGuardar?.call();
    _agendar();
    notifyListeners();
  }

  /// Um texto por item: vazio se deu certo, ou o código do erro.
  Future<List<String>> _enviar(List<Envio> envios) async {
    final resposta = await _chamar(
      'POST',
      '/rpc/enviar_lancamentos',
      corpo: {
        'p_itens': [for (final e in envios) e.paraJson()],
      },
    );
    return (jsonDecode(resposta.body) as List).cast();
  }

  /// Um envio por vez: o que demorou demais pode ainda estar a caminho.
  Future<void> _enviarFila() => _envio ??= _enviarTudo().whenComplete(() => _envio = null);

  Future<void> _enviarTudo() async {
    while (_fila.isNotEmpty) {
      final usuario = _usuario;
      final parte = _fila.take(200).toList();
      final erros = await _enviar(parte);
      if (usuario != _usuario) throw const ErroApp(Falha.sessaoExpirada);
      final aceitos = [
        for (final (i, e) in parte.indexed)
          if (erros[i].isEmpty) e,
      ];
      await _aplicarNaCopia(aceitos);
      if (usuario != _usuario) throw const ErroApp(Falha.sessaoExpirada);
      // Quem foi mudado durante o envio continua na fila, com a versão nova.
      _fila = [
        for (final e in _fila)
          if (!parte.contains(e)) e,
      ];
      _recusados = [
        ..._recusados,
        for (final (i, e) in parte.indexed)
          if (erros[i].isNotEmpty) e.com(erro: erros[i]),
      ];
      _vista = null;
      enviadosAgora += aceitos.length;
      await _gravarFila();
    }
  }

  @override
  Future<void> sincronizar() =>
      _sincronia ??= _sincronizar().whenComplete(() => _sincronia = null);

  Future<void> _sincronizar() async {
    if (guarda == null) return recarregar();
    _relogio?.cancel();
    final usuario = _usuario;
    try {
      String? pedida;
      do {
        await _enviarFila();
        pedida = _carteiraId;
        await _abrirNoServidor(pedida);
        // A pessoa pode ter lançado algo ou trocado de carteira enquanto esta abria.
      } while (_fila.isNotEmpty || pedida != _carteiraId);
      _semInternet = false;
      _preparo = Future.value();
      notifyListeners();
    } catch (erro) {
      if (usuario == _usuario) {
        if (erro is ErroApp && erro.falha == Falha.semConexao) _ficarSemInternet();
        _agendar();
      }
      rethrow;
    }
  }

  /// Com o app fechado (`enviarPendentes` em `main.dart`). Diz se ainda falta algo.
  Future<bool> enviarGuardados() async {
    await _lerFila();
    await _enviarFila();
    return _fila.isNotEmpty;
  }

  void _agendar() {
    _relogio?.cancel();
    if (!_semInternet && _fila.isEmpty) return;
    _relogio = Timer(intervalo, () => sincronizar().ignore());
  }

  @override
  Future<void> reenviar(Envio envio) async {
    _recusados = [
      for (final e in _recusados)
        if (e != envio) e,
    ];
    // Apagado em outro aparelho: lança de novo.
    _fila = juntarNaFila(_fila, envio.com(acao: envio.sumiu ? Acao.criar : null));
    _vista = null;
    await _gravarFila();
    _agendar();
    notifyListeners();
    await sincronizar();
  }

  @override
  Future<void> descartar(Envio envio) async {
    _recusados = [
      for (final e in _recusados)
        if (e != envio) e,
    ];
    await _gravarFila();
    notifyListeners();
  }

  Future<void> _lerFila() async {
    final texto = await guarda!.ler(_nomeDaFila).onError((_, _) => null);
    if (texto == null) return;
    final corpo = jsonDecode(texto) as Map<String, dynamic>;
    List<Envio> lista(String campo) => [
      for (final e in corpo[campo] as List) Envio.deJson(e as Map<String, dynamic>),
    ];
    _fila = lista('fila');
    _recusados = lista('recusados');
  }

  Future<void> _gravarFila() async {
    await guarda?.gravar(
      _nomeDaFila,
      _fila.isEmpty && _recusados.isEmpty
          ? null
          : jsonEncode({
              'fila': [for (final e in _fila) e.paraJson()],
              'recusados': [for (final e in _recusados) e.paraJson()],
            }),
    );
  }

  Future<Copia?> _lerCopia(String carteira) async {
    try {
      final texto = await guarda!.ler(_nomeDaCopia(carteira));
      return texto == null ? null : Copia.deJson(jsonDecode(texto) as Map<String, dynamic>);
    } catch (erro) {
      // Ilegível: a próxima abertura com internet faz outra.
      debugPrint('Cópia descartada: $erro');
      return null;
    }
  }

  Future<void> _gravarCopia(Copia copia) async {
    try {
      await guarda?.gravar(_nomeDaCopia(copia.carteiraId), jsonEncode(copia.paraJson()));
    } catch (erro) {
      debugPrint('Cópia não gravada: $erro');
    }
  }

  Future<void> _guardarAbertura(Map<String, dynamic> corpo) async {
    if (guarda == null) return;
    final carteira = _carteiraId!;
    if (_copia?.carteiraId != carteira) {
      final usuario = _usuario;
      final copia = await _lerCopia(carteira) ?? Copia(carteiraId: carteira, abertura: corpo);
      if (usuario != _usuario || carteira != _carteiraId) return;
      _copia = copia;
      _vista = null;
    }
    _copia!.abertura = {...corpo}..remove('plano_devolvido');
  }

  /// O banco já aceitou: a cópia acompanha, para continuar certa sem internet.
  Future<void> _aplicarNaCopia(List<Envio> envios) async {
    if (guarda == null) return;
    for (final carteira in {for (final e in envios) e.carteiraId}) {
      final copia = _copia?.carteiraId == carteira ? _copia : await _lerCopia(carteira);
      if (copia == null) continue;
      envios.where((e) => e.carteiraId == carteira).forEach(copia.aplicar);
      _vista = null;
      await _gravarCopia(copia);
    }
  }

  /// Depois de uma mudança grande feita pelo banco, como uma importação.
  Future<void> _acompanhar() async {
    _copia?.conferidaEm = null;
    try {
      await _copiar();
    } catch (erro) {
      // A cópia ficou marcada como velha: a próxima conferência traz.
      debugPrint('Cópia não atualizada: $erro');
    }
  }

  /// Traz para o aparelho só os meses que mudaram no banco.
  Future<void> _copiar() async {
    final copia = _copia;
    if (copia == null) return;
    var falta = true;
    while (falta) {
      final versao = copia.versao;
      final corpo = await _objeto('copia_da_carteira', {
        'p_carteira': copia.carteiraId,
        'p_sinais': copia.sinais,
      });
      if (!identical(copia, _copia)) return;
      // Mexeram na carteira enquanto a resposta vinha: ela já está velha.
      if (copia.versao == versao) falta = copia.juntar(corpo);
    }
    copia.completa = true;
    copia.conferidaEm = DateTime.now();
    _vista = null;
    await _gravarCopia(copia);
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
    String? servidor,
  }) async {
    var uri = Uri.parse('${servidor ?? url}$caminho');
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
    if (resposta.statusCode >= 200 && resposta.statusCode < 300) {
      // A internet voltou antes da próxima conferência.
      if (_semInternet && _sincronia == null) sincronizar().ignore();
      return resposta;
    }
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
      'GF001' => Falha.limiteCarteiras,
      'GF002' => Falha.precisaFamilia,
      'GF003' => Falha.carteiraCheia,
      'GF004' => Falha.conviteInvalido,
      'GF005' || '42501' => Falha.semPermissao,
      'GF006' => Falha.jaParticipa,
      'GF007' => Falha.precisaPro,
      'GF008' => Falha.pixIndisponivel,
      'GF009' => Falha.planoPermanente,
      'GF010' => Falha.muitasTentativas,
      _ when r.statusCode == 401 => Falha.sessaoExpirada,
      _ => Falha.desconhecida,
    };
    return ErroApp(falha, '${r.statusCode} $codigo $mensagem');
  }
}

/// Identificador aleatório (UUID v4).
@visibleForTesting
String novoUuid([math.Random? sorteio]) {
  final r = sorteio ?? math.Random.secure();
  final b = [for (var i = 0; i < 16; i++) r.nextInt(256)];
  b[6] = b[6] & 0x0F | 0x40;
  b[8] = b[8] & 0x3F | 0x80;
  final h = [for (final n in b) n.toRadixString(16).padLeft(2, '0')].join();
  return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-'
      '${h.substring(16, 20)}-${h.substring(20)}';
}

/// Aleatório, mas os mais novos ficam depois dos antigos (UUID v7), como os que o
/// banco cria. É o desempate de lançamentos feitos no mesmo minuto.
@visibleForTesting
String novoUuidEmOrdem(DateTime agora) {
  final tempo = agora.millisecondsSinceEpoch.toRadixString(16).padLeft(12, '0');
  return '${tempo.substring(0, 8)}-${tempo.substring(8)}-7${novoUuid().substring(15)}';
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
