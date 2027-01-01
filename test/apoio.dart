import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gestao_financeira_inteligente/dados/atualizacao.dart';
import 'package:gestao_financeira_inteligente/dados/erros.dart';
import 'package:gestao_financeira_inteligente/dados/modelos.dart';
import 'package:gestao_financeira_inteligente/dados/pro.dart';
import 'package:gestao_financeira_inteligente/dados/recursos_pro.dart';
import 'package:gestao_financeira_inteligente/dados/repositorio.dart';
import 'package:gestao_financeira_inteligente/dados/sessao.dart';
import 'package:gestao_financeira_inteligente/exportacao/dados.dart';
import 'package:gestao_financeira_inteligente/main.dart';
import 'package:gestao_financeira_inteligente/notas/nota.dart';
import 'package:gestao_financeira_inteligente/preferencias.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

final agoraFixo = DateTime(2025, 11, 23, 19, 6);

class CofreFalso implements Cofre {
  CofreFalso([this.valor]);
  String? valor;

  @override
  Future<String?> ler() async => valor;

  @override
  Future<void> gravar(String? novo) async => valor = novo;
}

String jwtFalso(DateTime expira) {
  String parte(Map<String, Object> dados) =>
      base64Url.encode(utf8.encode(jsonEncode(dados))).replaceAll('=', '');
  return '${parte({'alg': 'none'})}.${parte({'sub': 'u1', 'exp': expira.millisecondsSinceEpoch ~/ 1000})}.x';
}

/// Atualização que encontra a versão 1.0.20 publicada.
Atualizacao atualizacaoDeTeste({int instalada = 17, List<int> apk = const [1, 2, 3, 4]}) =>
    Atualizacao(
      instalada: instalada,
      suportada: true,
      cliente: MockClient(
        (r) async => switch (r.url.pathSegments.last) {
          'versao.json' => http.Response.bytes(
            utf8.encode(
              jsonEncode({
                'numero': 20,
                'nome': '1.0.20',
                'bytes': 4,
                'novidades': ['Nova tela Início', ''],
              }),
            ),
            200,
          ),
          _ => http.Response.bytes(apk, 200),
        },
      ),
    );

/// Dados em memória, com o mesmo comportamento que as telas esperam do Neon.
class RepositorioFalso extends Repositorio {
  RepositorioFalso({bool comDados = true}) {
    if (!comDados) return;
    void lancar(Tipo tipo, String categoria, String descricao, int centavos, DateTime quando) =>
        itens.add(
          Movimento(
            id: '${itens.length}',
            tipo: tipo,
            centavos: centavos,
            descricao: descricao,
            quando: quando,
            categoriaId: categoria,
          ),
        );
    lancar(
      Tipo.receita,
      'vendas',
      'Notebook Lenovo i5 usado',
      186300,
      DateTime(2025, 11, 23, 12, 29),
    );
    lancar(
      Tipo.receita,
      'formatacao',
      'Garota do atacarejo',
      18000,
      DateTime(2025, 11, 22, 12, 29),
    );
    lancar(
      Tipo.receita,
      'obra',
      'Transferir SSD do Pc antigo',
      23000,
      DateTime(2025, 11, 20, 5, 11),
    );
    lancar(Tipo.despesa, 'mercado', 'Compras do mês', 64000, DateTime(2025, 11, 15, 18, 40));
    lancar(Tipo.despesa, 'transporte', 'Combustível', 44000, DateTime(2025, 11, 12, 8, 5));
    lancar(Tipo.receita, 'vendas', 'Computador completo', 522200, DateTime(2025, 11, 5, 10, 0));
    lancar(Tipo.receita, 'vendas', 'Vendas de outubro', 610000, DateTime(2025, 10, 10, 9));
    lancar(Tipo.despesa, 'mercado', '', 198000, DateTime(2025, 10, 9, 9));
    lancar(Tipo.receita, 'vendas', 'Vendas de setembro', 500000, DateTime(2025, 9, 10, 9));
    lancar(Tipo.despesa, 'mercado', '', 240000, DateTime(2025, 9, 9, 9));
    lancar(Tipo.receita, 'vendas', 'Vendas de agosto', 425000, DateTime(2025, 8, 10, 9));
    lancar(Tipo.despesa, 'mercado', '', 150000, DateTime(2025, 8, 9, 9));
    lancar(Tipo.receita, 'vendas', 'Vendas de julho', 365000, DateTime(2025, 7, 10, 9));
    lancar(Tipo.despesa, 'mercado', '', 410000, DateTime(2025, 7, 9, 9));
  }

  final itens = <Movimento>[];
  Object? falharCom;

  /// Quantas consultas as telas já fizeram.
  int buscas = 0;

  @override
  final categorias = [
    const Categoria(id: 'formatacao', nome: 'Formatação', tipo: Tipo.receita, icone: 'notebook'),
    const Categoria(id: 'obra', nome: 'Mão de obra', tipo: Tipo.receita, icone: 'servico'),
    const Categoria(id: 'mercado', nome: 'Mercado', tipo: Tipo.despesa, icone: 'carrinho'),
    const Categoria(id: 'transporte', nome: 'Transporte', tipo: Tipo.despesa, icone: 'carro'),
    const Categoria(id: 'vendas', nome: 'Vendas', tipo: Tipo.receita, icone: 'vendas'),
  ];

  final _contas = [
    const Conta(id: 'c1', nome: 'Carteira', principal: true, saldo: 541500),
    const Conta(id: 'c2', nome: 'Banco', principal: false, saldo: 100000),
  ];
  final _transferencias = [
    Transferencia(
      id: 't1',
      origemId: 'c1',
      destinoId: 'c2',
      centavos: 100000,
      quando: DateTime(2025, 11, 21, 10),
    ),
  ];

  bool _noMes(Movimento m, DateTime mes) =>
      m.quando.year == mes.year && m.quando.month == mes.month;

  void _verificar() {
    buscas++;
    if (falharCom case final erro?) throw erro;
  }

  @override
  Future<List<ResumoMes>> evolucao(DateTime ate, int meses) async {
    _verificar();
    int somar(Tipo tipo, DateTime mes) =>
        itens.where((m) => m.tipo == tipo && _noMes(m, mes)).fold(0, (s, m) => s + m.centavos);
    return [
      for (var i = meses - 1; i >= 0; i--)
        ResumoMes(
          mes: somarMeses(ate, -i),
          receitas: somar(Tipo.receita, somarMeses(ate, -i)),
          despesas: somar(Tipo.despesa, somarMeses(ate, -i)),
        ),
    ];
  }

  @override
  Future<List<ResumoMes>> evolucaoAnual(int ate, int anos) async {
    _verificar();
    int somar(Tipo tipo, int ano) => itens
        .where((m) => m.tipo == tipo && m.quando.year == ano)
        .fold(0, (s, m) => s + m.centavos);
    return [
      for (var ano = ate - anos + 1; ano <= ate; ano++)
        ResumoMes(
          mes: DateTime(ano),
          receitas: somar(Tipo.receita, ano),
          despesas: somar(Tipo.despesa, ano),
        ),
    ];
  }

  @override
  Future<List<TotalCategoria>> porCategoria(DateTime mes, Tipo tipo, {int meses = 1}) async {
    _verificar();
    bool dentro(DateTime d) => !d.isBefore(mes) && d.isBefore(somarMeses(mes, meses));
    final totais = [
      for (final c in categorias)
        TotalCategoria(
          id: c.id,
          nome: c.nome,
          icone: c.icone,
          centavos: itens
              .where((m) => m.categoriaId == c.id && m.tipo == tipo && dentro(m.quando))
              .fold(0, (s, m) => s + m.centavos),
        ),
    ];
    return totais.where((t) => t.centavos > 0).toList()
      ..sort((a, b) => b.centavos.compareTo(a.centavos));
  }

  @override
  Future<List<Movimento>> movimentos(
    FiltroMovimentos filtro, {
    int limite = 50,
    int pular = 0,
  }) async {
    _verificar();
    final busca = filtro.busca.toLowerCase();
    final achados =
        itens
            .where(
              (m) =>
                  (filtro.tipo == null || m.tipo == filtro.tipo) &&
                  (filtro.mes == null || _noMes(m, filtro.mes!)) &&
                  (filtro.categoriaId == null || m.categoriaId == filtro.categoriaId) &&
                  (m.descricao.toLowerCase().contains(busca) ||
                      (categoria(m.categoriaId)?.nome.toLowerCase().contains(busca) ?? false)),
            )
            .toList()
          ..sort((a, b) => b.quando.compareTo(a.quando));
    return achados.skip(pular).take(limite).toList();
  }

  List<Importacao> historico = [];
  final _importados = <String, List<Movimento>>{};

  @override
  Future<Set<int>> repetidos(List<ItemImportado> novos) async => {
    for (final (i, n) in novos.indexed)
      if (itens.any(
        (m) =>
            m.tipo == n.tipo &&
            m.centavos == n.centavos &&
            m.descricao == n.descricao &&
            dataIso(m.quando) == dataIso(n.quando),
      ))
        i,
  };

  @override
  Future<int> importar(String arquivo, List<ItemImportado> todos, Set<int> marcados) async {
    _verificar();
    final novos = [for (final i in marcados) todos[i]];
    final id = 'imp${historico.length}';
    _importados[id] = [
      for (final (i, n) in novos.indexed)
        Movimento(
          id: '$id-$i',
          tipo: n.tipo,
          centavos: n.centavos,
          descricao: n.descricao,
          quando: n.quando,
          categoriaId: categorias
              .where((c) => c.tipo == n.tipo && c.nome == n.categoria)
              .firstOrNull
              ?.id,
        ),
    ];
    itens.addAll(_importados[id]!);
    historico = [
      Importacao(id: id, arquivo: arquivo, quantidade: novos.length, quando: agoraFixo),
      ...historico,
    ];
    notifyListeners();
    return novos.length;
  }

  @override
  Future<List<Importacao>> importacoes() async => historico;

  @override
  Future<void> desfazerImportacao(String id) async {
    final ids = {for (final m in _importados[id]!) m.id};
    itens.removeWhere((m) => ids.contains(m.id));
    historico = [
      for (final i in historico)
        if (i.id != id) i,
    ];
    notifyListeners();
  }

  @override
  Future<void> salvarMovimento(Movimento m) async {
    _verificar();
    itens.removeWhere((i) => i.id == m.id);
    itens.add(
      Movimento(
        id: m.id ?? 'novo${itens.length}',
        tipo: m.tipo,
        centavos: m.centavos,
        descricao: m.descricao,
        quando: m.quando,
        categoriaId: m.categoriaId,
      ),
    );
    notifyListeners();
  }

  @override
  Future<void> excluirMovimento(String id) async {
    itens.removeWhere((m) => m.id == id);
    notifyListeners();
  }

  @override
  Future<List<Categoria>> carregarCategorias() async => List.of(categorias);

  @override
  Future<void> salvarCategoria({
    String? id,
    required String nome,
    required Tipo tipo,
    required String icone,
  }) async {
    categorias
      ..removeWhere((c) => c.id == id)
      ..add(Categoria(id: id ?? nome, nome: nome, tipo: tipo, icone: icone));
    notifyListeners();
  }

  @override
  Future<void> excluirCategoria(String id) async {
    categorias.removeWhere((c) => c.id == id);
    notifyListeners();
  }

  @override
  Future<DadosExportados> exportar() async {
    _verificar();
    String conta(String id) => _contas.firstWhere((c) => c.id == id).nome;
    return DadosExportados(
      carteira: carteira!.nome,
      lancamentos: [
        for (final m in itens)
          (
            quando: m.quando,
            tipo: m.tipo,
            centavos: m.centavos,
            descricao: m.descricao,
            categoria: categoria(m.categoriaId)?.nome,
            conta: 'Carteira',
          ),
      ],
      transferencias: [
        for (final t in _transferencias)
          (
            quando: t.quando,
            centavos: t.centavos,
            de: conta(t.origemId),
            para: conta(t.destinoId),
          ),
      ],
      categorias: [for (final c in categorias) (nome: c.nome, tipo: c.tipo)],
      contas: [for (final c in _contas) (nome: c.nome, saldo: c.saldo)],
    );
  }

  // Recursos do PRO --------------------------------------------------------

  void _soNoPro() {
    _verificar();
    if (!temPro) throw const ErroApp(Falha.precisaPro);
  }

  @override
  Future<AnaliseDeCategorias> analisarCategorias(
    DateTime mes,
    Tipo tipo, {
    int meses = 1,
    required DateTime hoje,
  }) async {
    _soNoPro();
    Iterable<Movimento> entre(String categoria, DateTime de, DateTime ate) => itens.where(
      (m) =>
          m.categoriaId == categoria &&
          m.tipo == tipo &&
          !m.quando.isBefore(de) &&
          m.quando.isBefore(ate),
    );
    int soma(Iterable<Movimento> lista) => lista.fold(0, (s, m) => s + m.centavos);
    final lista = [
      for (final c in categorias)
        if (c.tipo == tipo)
          CategoriaAnalisada(
            id: c.id,
            nome: c.nome,
            icone: c.icone,
            total: soma(entre(c.id, mes, somarMeses(mes, meses))),
            ateHoje: soma(entre(c.id, mes, somarMeses(mes, meses))),
            anterior: soma(entre(c.id, somarMeses(mes, -meses), mes)),
            quantidade: entre(c.id, mes, somarMeses(mes, meses)).length,
          ),
    ];
    return AnaliseDeCategorias(
      parcial: false,
      categorias: lista.where((c) => c.total + c.anterior > 0).toList()
        ..sort((a, b) => b.total.compareTo(a.total)),
    );
  }

  @override
  Future<DetalheDaCategoria> analisarCategoria(
    String? id,
    Tipo tipo,
    DateTime mes, {
    int meses = 1,
  }) async {
    _soNoPro();
    final dela = [
      for (final m in itens)
        if (m.categoriaId == id && m.tipo == tipo) m,
    ];
    final agora = dela.where((m) => _noMes(m, mes)).toList()
      ..sort((a, b) => b.centavos.compareTo(a.centavos));
    return DetalheDaCategoria(
      historico: [
        for (var i = 11; i >= 0; i--)
          (
            mes: somarMeses(mes, -i),
            total: dela
                .where((m) => _noMes(m, somarMeses(mes, -i)))
                .fold(0, (s, m) => s + m.centavos),
          ),
      ],
      quantidade: agora.length,
      maiores: [
        for (final m in agora)
          (quando: m.quando, descricao: m.descricao, centavos: m.centavos),
      ],
      descricoes: [
        for (final m in agora)
          if (m.descricao.isNotEmpty) (descricao: m.descricao, centavos: m.centavos, vezes: 1),
      ],
    );
  }

  List<Automatica> listaDeAutomaticas = [];

  @override
  Future<List<Automatica>> automaticas() async {
    _soNoPro();
    return List.of(listaDeAutomaticas);
  }

  @override
  Future<void> salvarAutomatica(Automatica a) async {
    _soNoPro();
    listaDeAutomaticas = [
      for (final x in listaDeAutomaticas)
        if (x.id != a.id) x,
      Automatica(
        id: a.id ?? 'a${listaDeAutomaticas.length}',
        tipo: a.tipo,
        centavos: a.centavos,
        descricao: a.descricao,
        categoriaId: a.categoriaId,
        frequencia: a.frequencia,
        inicio: a.inicio,
        vezes: a.vezes,
        proxima: a.inicio,
      ),
    ];
    notifyListeners();
  }

  @override
  Future<void> pausarAutomatica(String id, {required bool pausada}) async {
    listaDeAutomaticas = [
      for (final x in listaDeAutomaticas)
        x.id != id
            ? x
            : Automatica(
                id: x.id,
                tipo: x.tipo,
                centavos: x.centavos,
                descricao: x.descricao,
                categoriaId: x.categoriaId,
                frequencia: x.frequencia,
                inicio: x.inicio,
                vezes: x.vezes,
                feitas: x.feitas,
                pausada: pausada,
                proxima: x.proxima,
              ),
    ];
    notifyListeners();
  }

  @override
  Future<void> excluirAutomatica(String id) async {
    listaDeAutomaticas = [
      for (final x in listaDeAutomaticas)
        if (x.id != id) x,
    ];
    notifyListeners();
  }

  List<Meta> _metas = [];
  final _valores = <String, List<ValorDaMeta>>{};

  @override
  Future<List<Meta>> metas() async {
    _soNoPro();
    return [
      for (final m in _metas)
        Meta(
          id: m.id,
          nome: m.nome,
          icone: m.icone,
          alvo: m.alvo,
          prazo: m.prazo,
          guardado: (_valores[m.id] ?? const []).fold(0, (s, v) => s + v.centavos),
        ),
    ];
  }

  @override
  Future<void> salvarMeta(Meta m) async {
    _soNoPro();
    _metas = [
      for (final x in _metas)
        if (x.id != m.id) x,
      Meta(id: m.id ?? 'm${_metas.length}', nome: m.nome, icone: m.icone, alvo: m.alvo, prazo: m.prazo),
    ];
    notifyListeners();
  }

  @override
  Future<void> excluirMeta(String id) async {
    _metas = [
      for (final x in _metas)
        if (x.id != id) x,
    ];
    notifyListeners();
  }

  @override
  Future<List<ValorDaMeta>> valoresDaMeta(String id) async => List.of(_valores[id] ?? const []);

  @override
  Future<void> guardarNaMeta(String id, int centavos, DateTime data) async {
    final lista = _valores.putIfAbsent(id, () => []);
    lista.insert(0, ValorDaMeta(id: '$id-${lista.length}', centavos: centavos, data: data));
    notifyListeners();
  }

  @override
  Future<void> excluirValorDaMeta(String id) async {
    for (final lista in _valores.values) {
      lista.removeWhere((v) => v.id == id);
    }
    notifyListeners();
  }

  /// Por lançamento.
  final notasNoBanco = <String, NotaFiscal>{};

  @override
  Future<void> guardarNota(
    NotaFiscal nota, {
    required String descricao,
    required String categoriaId,
  }) async {
    if (notasNoBanco.values.any((n) => n.chave == nota.chave)) throw Falha.notaRepetida;
    final id = 'nota${notasNoBanco.length}';
    itens.add(
      Movimento(
        id: id,
        tipo: Tipo.despesa,
        centavos: nota.centavos,
        descricao: descricao,
        quando: nota.quando!,
        categoriaId: categoriaId,
      ),
    );
    notasNoBanco[id] = nota;
    notasGuardadas++;
    notifyListeners();
  }

  @override
  Future<List<NotaGuardada>> notas() async => [
    for (final MapEntry(key: id, value: n) in notasNoBanco.entries)
      NotaGuardada(
        movimentoId: id,
        loja: n.loja,
        quantos: n.itens.length,
        centavos: n.centavos,
        quando: n.quando!,
      ),
  ];

  @override
  Future<DetalheDaNota?> notaDoMovimento(String movimentoId) async {
    final n = notasNoBanco[movimentoId];
    return n == null ? null : (loja: n.loja, desconto: n.desconto, itens: n.itens);
  }

  @override
  Future<List<ItemEncontrado>> buscarItens(String busca) async => [
    for (final n in notasNoBanco.values)
      for (final i in n.itens)
        if (i.nome.toLowerCase().contains(busca.toLowerCase()))
          (quando: n.quando!, loja: n.loja, item: i),
  ];

  @override
  Future<List<Conta>> contas() async => List.of(_contas);

  @override
  Future<void> salvarConta({String? id, required String nome}) async {
    _contas.add(Conta(id: nome, nome: nome, principal: false, saldo: 0));
    notifyListeners();
  }

  @override
  Future<void> excluirConta(String id) async {
    _contas.removeWhere((c) => c.id == id);
    notifyListeners();
  }

  @override
  Future<List<Transferencia>> transferencias() async => List.of(_transferencias);

  @override
  Future<void> transferir({
    required String origemId,
    required String destinoId,
    required int centavos,
    required DateTime quando,
  }) async {
    _transferencias.insert(
      0,
      Transferencia(
        id: 't${_transferencias.length + 1}',
        origemId: origemId,
        destinoId: destinoId,
        centavos: centavos,
        quando: quando,
      ),
    );
    notifyListeners();
  }

  // Carteiras e assinatura --------------------------------------------------

  static const _principal = Carteira(
    id: 'w1',
    nome: 'Pessoal',
    icone: 'carteira',
    principal: true,
    dono: true,
    papel: Papel.admin,
    pessoas: 1,
  );

  @override
  List<Carteira> carteiras = [_principal];
  String carteiraId = 'w1';

  @override
  Carteira? get carteira => carteiras.where((c) => c.id == carteiraId).firstOrNull;

  @override
  final planos = const [
    Plano(id: 'individual', centavosMes: 990, descontoAnual: 20, maxPessoas: 1, maxCarteiras: 10),
    Plano(id: 'familia', centavosMes: 1490, descontoAnual: 20, maxPessoas: 5, maxCarteiras: 10),
  ];

  @override
  Assinatura? assinatura;

  List<Pessoa> participantes = const [
    Pessoa(id: 'u1', nome: 'Eric Ikeda', papel: Papel.admin, dono: true, voce: true),
  ];

  Papel? papelDoConvite;

  void assinarFamilia({DateTime? validaAte}) => assinatura = Assinatura(
    planoId: 'familia',
    periodo: Periodo.mensal,
    cancelada: false,
    deTeste: true,
    inicio: DateTime(2025, 11, 23),
    validaAte: validaAte ?? DateTime(2025, 12, 23),
  );

  @override
  Future<void> preparar() async {}

  @override
  Future<void> recarregar() async => notifyListeners();

  @override
  Future<void> usarCarteira(String id) async {
    carteiraId = id;
    notifyListeners();
  }

  @override
  Future<void> criarCarteira(String nome, String icone) async {
    if (assinatura == null) throw const ErroApp(Falha.limiteCarteiras);
    carteiras = [
      ...carteiras,
      Carteira(
        id: nome,
        nome: nome,
        icone: icone,
        principal: false,
        dono: true,
        papel: Papel.admin,
        pessoas: 1,
      ),
    ];
    await usarCarteira(nome);
  }

  @override
  Future<void> editarCarteira(String id, String nome, String icone) async => notifyListeners();

  @override
  Future<void> excluirCarteira(String id) async {
    carteiras = [
      for (final c in carteiras)
        if (c.id != id) c,
    ];
    await usarCarteira('w1');
  }

  @override
  Future<List<Pessoa>> pessoas(String carteiraId) async => participantes;

  @override
  Future<String> criarConvite(String carteiraId, Papel papel) async {
    papelDoConvite = papel;
    return 'ABCD-1234-EF56';
  }

  @override
  Future<void> aceitarConvite(String codigo) async {
    if (codigo != 'ABCD') throw const ErroApp(Falha.conviteInvalido);
    carteiras = [
      ...carteiras,
      const Carteira(
        id: 'w9',
        nome: 'Casa da Mãe',
        icone: 'familia',
        principal: false,
        dono: false,
        papel: Papel.leitura,
        pessoas: 2,
      ),
    ];
    await usarCarteira('w9');
  }

  @override
  Future<void> mudarPapel(String carteiraId, String pessoaId, Papel papel) async {
    participantes = [
      for (final p in participantes)
        p.id == pessoaId
            ? Pessoa(id: p.id, nome: p.nome, papel: papel, dono: p.dono, voce: p.voce)
            : p,
    ];
    notifyListeners();
  }

  @override
  Future<void> removerPessoa(String carteiraId, String pessoaId) async {
    participantes = [
      for (final p in participantes)
        if (p.id != pessoaId) p,
    ];
    notifyListeners();
  }

  @override
  Future<void> cancelarAssinatura() async {
    final a = assinatura!;
    assinatura = Assinatura(
      planoId: a.planoId,
      periodo: a.periodo,
      cancelada: true,
      deTeste: a.deTeste,
      inicio: a.inicio,
      validaAte: a.validaAte,
    );
    notifyListeners();
  }

  @override
  Future<List<Cobranca>> cobrancas() async => const [];

  SituacaoPix situacaoDoPix = SituacaoPix.aguardando;

  @override
  Future<CobrancaPix> criarPix(String planoId, Periodo periodo) async {
    _verificar();
    return CobrancaPix(
      id: 'p1',
      centavos: planos.firstWhere((p) => p.id == planoId).centavosMes,
      copiaECola: '00020126CODIGO',
      qr: null,
      venceEm: agoraFixo.add(const Duration(days: 1)),
      deTeste: false,
    );
  }

  @override
  Future<SituacaoPix> verPix(String id) async {
    if (situacaoDoPix == SituacaoPix.pago) {
      assinatura = Assinatura(
        planoId: 'individual',
        periodo: Periodo.mensal,
        cancelada: false,
        deTeste: false,
        porPix: true,
        inicio: agoraFixo,
        validaAte: DateTime(2025, 12, 23),
      );
    }
    return situacaoDoPix;
  }

  bool usuarioExcluido = false;

  @override
  Future<void> excluirUsuario() async {
    _verificar();
    usuarioExcluido = true;
  }

  @override
  Future<void> excluirTransferencia(String id) async {
    _transferencias.removeWhere((t) => t.id == id);
    notifyListeners();
  }
}

Future<Preferencias> preferenciasDeTeste([Map<String, Object> valores = const {}]) async {
  SharedPreferences.setMockInitialValues(valores);
  return Preferencias(await SharedPreferences.getInstance());
}

/// Abre o app inteiro com dados falsos, em uma tela de celular.
Future<RepositorioFalso> abrirApp(
  WidgetTester tester, {
  RepositorioFalso? repositorio,
  bool logado = true,
  Map<String, Object> preferencias = const {'tema': 'light'},
  Size tela = const Size(390, 844),
  Atualizacao? atualizacao,
}) async {
  await initializeDateFormatting();
  tester.view
    ..devicePixelRatio = 2
    ..physicalSize = tela * 2;
  addTearDown(tester.view.reset);

  final repo = repositorio ?? RepositorioFalso();
  final sessao = Sessao(
    cliente: MockClient((_) async => http.Response('{}', 200)),
    cofre: CofreFalso(
      logado
          ? jsonEncode({'cookie': 'a=b', 'nome': 'Eric Ikeda', 'email': 'eric@exemplo.com'})
          : null,
    ),
  );
  await sessao.iniciar();
  await tester.pumpWidget(
    AppFinanceiro(
      preferencias: await preferenciasDeTeste(preferencias),
      sessao: sessao,
      repositorio: repo,
      atualizacao: atualizacao,
      agora: () => agoraFixo,
    ),
  );
  await tester.pumpAndSettle();
  return repo;
}

/// Sem isto, os testes desenham quadrados no lugar das letras e dos ícones.
Future<void> carregarFontes() async {
  TestWidgetsFlutterBinding.ensureInitialized();
  Future<void> carregar(String familia, List<String> arquivos) async {
    final fonte = FontLoader(familia);
    for (final caminho in arquivos) {
      final arquivo = File(caminho);
      if (arquivo.existsSync()) {
        fonte.addFont(arquivo.readAsBytes().then((b) => ByteData.sublistView(b)));
      }
    }
    await fonte.load();
  }

  await carregar('Inter', [
    for (final peso in ['400Regular', '500Medium', '600SemiBold', '700Bold'])
      'assets/fontes/Inter_$peso.ttf',
  ]);
  final raiz = Platform.environment['FLUTTER_ROOT'];
  await carregar('MaterialIcons', [
    '$raiz/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
  ]);
  await carregar('Noto Color Emoji', ['/usr/share/fonts/truetype/noto/NotoColorEmoji.ttf']);
}

/// Uma compra inventada.
final notaDeExemplo = NotaFiscal(
  chave: '41251111222333000181650010000123451234567891',
  loja: 'MERCADO DO BAIRRO LTDA',
  quando: DateTime(2025, 11, 20, 18, 42),
  centavos: 4710,
  desconto: 125,
  itens: const [
    ItemDaNota(nome: 'CAFÉ 500G', quantidade: 2, unidade: 'UN', unitario: 18.9, centavos: 3780),
    ItemDaNota(nome: 'CEBOLA KG', quantidade: 0.79, unidade: 'KG', unitario: 2.98, centavos: 235),
    ItemDaNota(nome: 'LEITE INTEGRAL 1L', quantidade: 4, unidade: 'UN', unitario: 2.05, centavos: 820),
  ],
);
