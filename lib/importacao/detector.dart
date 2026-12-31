import '../dados/modelos.dart';
import 'planilha.dart';
import 'textos.dart';

/// O que uma coluna pode ser.
enum Campo { data, descricao, valor, entrada, saida, tipo, categoria, hora }

/// Um lançamento encontrado na planilha.
class Lancamento {
  const Lancamento({
    required this.tipo,
    required this.centavos,
    required this.descricao,
    required this.quando,
    this.categoria,
  });

  final Tipo tipo;
  final int centavos;
  final String descricao;
  final DateTime quando;

  /// Nome que está na planilha, se houver.
  final String? categoria;
}

/// Uma tabela com o que foi entendido dela.
class TabelaLida {
  const TabelaLida({
    required this.tabela,
    required this.titulos,
    required this.inicio,
    required this.colunas,
    this.porMes = false,
  });

  final Tabela tabela;

  /// Nome de cada coluna, ou vazio quando a planilha não tem cabeçalho.
  final List<String> titulos;

  /// Primeira linha de dados.
  final int inicio;
  final Map<Campo, int> colunas;

  /// Tabela com um mês por coluna, comum em planilhas de orçamento.
  final bool porMes;

  bool get entendida => porMes || _serve(colunas);

  /// Primeiros valores de uma coluna, para a pessoa reconhecer qual é.
  String exemplo(int coluna) => [
    for (final linha in tabela.linhas.skip(inicio).take(30))
      if (coluna < linha.length && linha[coluna] != null) _comoTexto(linha[coluna]),
  ].take(2).join(' • ');
}

class Leitura {
  const Leitura({
    required this.lancamentos,
    required this.tabelas,
    required this.ignoradas,
    required this.semSinal,
    required this.semData,
    this.emCentavos,
    this.tabelasDoBanco = const {},
  });

  final List<Lancamento> lancamentos;
  final List<TabelaLida> tabelas;

  /// Linhas com valor que não viraram lançamento, como totais e saldos.
  final int ignoradas;

  /// Nada na planilha dizia o que é receita ou despesa.
  final bool semSinal;

  /// A planilha não tinha datas; foi usado o mês escolhido.
  final bool semData;

  /// Se os valores inteiros do banco foram lidos como centavos; nulo quando não
  /// há dúvida.
  final bool? emCentavos;

  /// Nome e quantidade de linhas das tabelas do banco, para trocar a escolhida.
  final Map<String, int> tabelasDoBanco;

  /// A tabela que a tela mostra para corrigir as colunas.
  TabelaLida? get principal {
    TabelaLida? maior;
    for (final t in tabelas) {
      if (t.porMes) continue;
      if (maior == null || t.tabela.linhas.length > maior.tabela.linhas.length) maior = t;
    }
    return maior;
  }
}

bool _serve(Map<Campo, int> c) =>
    (c.containsKey(Campo.valor) || c.containsKey(Campo.entrada) || c.containsKey(Campo.saida)) &&
    (c.containsKey(Campo.data) || c.containsKey(Campo.descricao));

/// Entende as tabelas e devolve os lançamentos, do mais novo para o mais antigo.
///
/// [colunas] é a correção feita pela pessoa; vale para todas as abas com os
/// mesmos títulos. [mes] é usado quando a planilha não tem datas. Em um banco de
/// dados, [tabela] e [emCentavos] trocam o que foi deduzido.
Leitura detectar(
  List<Tabela> tabelas, {
  required String arquivo,
  required DateTime hoje,
  Map<Campo, int>? colunas,
  DateTime? mes,
  bool inverter = false,
  String? tabela,
  bool? emCentavos,
}) {
  final contexto = _Contexto(
    arquivo: arquivo,
    hoje: hoje,
    mes: mes,
    inverter: inverter,
    emCentavos: emCentavos,
  );
  var lidas = [for (final t in tabelas) _entender(t, contexto)];
  final doBanco = {
    for (final t in tabelas)
      if (t.banco) t.nome: t.linhas.length - 1,
  };
  if (doBanco.isNotEmpty) {
    lidas = tabela == null
        ? _escolherDoBanco(lidas)
        : [for (final t in lidas) if (t.tabela.nome == tabela) t];
  } else {
    // Passar dinheiro entre as próprias contas não é receita nem despesa.
    final outras = [
      for (final t in lidas)
        if (!RegExp('^transf').hasMatch(normalizar(t.tabela.nome))) t,
    ];
    if (outras.any((t) => t.entendida)) lidas = outras;
  }

  if (colunas != null) {
    final principal = Leitura(
      lancamentos: const [],
      tabelas: lidas,
      ignoradas: 0,
      semSinal: false,
      semData: false,
    ).principal;
    lidas = [
      for (final t in lidas)
        if (principal != null &&
            !t.porMes &&
            (identical(t, principal) ||
                t.titulos.isNotEmpty && t.titulos.join('|') == principal.titulos.join('|')))
          TabelaLida(tabela: t.tabela, titulos: t.titulos, inicio: t.inicio, colunas: colunas)
        else
          t,
    ];
  }

  // Uma aba de resumo sem datas não entra se outra aba tem lançamentos datados.
  final temDatas = lidas.any((t) => t.porMes || t.entendida && t.colunas.containsKey(Campo.data));
  final lancamentos = <Lancamento>[];
  for (final t in lidas) {
    if (t.porMes) {
      lancamentos.addAll(_lerPorMes(t, contexto));
    } else if (t.entendida && (t.colunas.containsKey(Campo.data) || !temDatas)) {
      lancamentos.addAll(_lerLinhas(t, contexto));
    }
  }
  lancamentos.sort((a, b) => b.quando.compareTo(a.quando));
  return Leitura(
    lancamentos: lancamentos,
    tabelas: lidas,
    ignoradas: contexto.ignoradas,
    semSinal: contexto.semSinal,
    semData: contexto.semData && lancamentos.isNotEmpty,
    emCentavos: contexto.dividiu,
    tabelasDoBanco: doBanco,
  );
}

/// Um app guarda contas, metas, orçamentos… Os lançamentos ficam na tabela com
/// data e valor que tem o nome certo ou mais linhas; ou em duas, uma de receitas
/// e outra de despesas.
List<TabelaLida> _escolherDoBanco(List<TabelaLida> lidas) {
  final candidatas = [
    for (final t in lidas)
      if (t.entendida && t.colunas.containsKey(Campo.data)) t,
  ];
  if (candidatas.isEmpty) {
    // Nenhuma serve sozinha: mostra a maior para a pessoa dizer as colunas.
    final porTamanho = [...lidas]
      ..sort((a, b) => b.tabela.linhas.length.compareTo(a.tabela.linhas.length));
    return porTamanho.take(1).toList();
  }
  final divididas = [
    for (final t in candidatas)
      if (_secaoDaTabela(t.tabela.nome) != null) t,
  ];
  if ({for (final t in divididas) _secaoDaTabela(t.tabela.nome)}.length == 2) return divididas;

  final certo = RegExp(r'transac|transaction|trx|moviment|lancament|record|registro|entries|inoutcome|extrato|expense|gasto');
  final errado = RegExp(r'budget|orcament|recorr|recurr|template|schedul|goal|meta|transfer|lembrete|remind|log|cache');
  int pontos(TabelaLida t) {
    final nome = normalizar(t.tabela.nome).replaceAll(' ', '');
    final base = errado.hasMatch(nome) ? 0 : certo.hasMatch(nome) ? 2 : 1;
    return base * 1000000 + t.tabela.linhas.length;
  }

  return [candidatas.reduce((a, b) => pontos(b) > pontos(a) ? b : a)];
}

/// "tb_despesas" → despesa
Tipo? _secaoDaTabela(String nome) =>
    normalizar(nome).split(' ').take(2).map(_secaoDe).nonNulls.firstOrNull;

class _Contexto {
  _Contexto({
    required this.arquivo,
    required this.hoje,
    required this.mes,
    required this.inverter,
    this.emCentavos,
  });
  final String arquivo;
  final DateTime hoje;
  final DateTime? mes;
  final bool inverter;
  int ignoradas = 0;
  bool semSinal = false;
  bool semData = false;

  /// Escolha da pessoa e o que valeu no fim.
  final bool? emCentavos;
  bool? dividiu;
}

// Entender a tabela -----------------------------------------------------------------

const _nomes = <Campo, List<String>>{
  Campo.data: [
    'data', 'date', 'dia', 'dt', 'quando', 'data hora', 'data e hora', 'data lancamento',
    'data do lancamento', 'data da compra', 'data compra', 'data da transacao', 'data transacao',
    'data movimento', 'data mov', 'data pagamento', 'data do pagamento', 'transaction date',
    'posted date', 'started date', 'vencimento', 'data vencimento', 'competencia', 'mes', 'month', //
  ],
  Campo.hora: ['hora', 'horario', 'time'],
  Campo.descricao: [
    'descricao', 'description', 'historico', 'lancamento', 'lancamentos', 'estabelecimento',
    'titulo', 'title', 'memo', 'detalhes', 'detalhe', 'nome', 'name', 'merchant', 'payee', 'item',
    'produto', 'servico', 'movimentacao', 'transacao', 'referencia', 'favorecido', 'beneficiario',
    'gasto', 'local', 'observacao', 'observacoes', 'obs', 'nota', 'notas', 'notes', 'note', //
  ],
  Campo.valor: [
    'valor', 'amount', 'value', 'preco', 'price', 'quantia', 'montante', 'valor total',
    'valor final', 'valor pago', 'custo', 'money', 'total', //
  ],
  Campo.entrada: [
    'entrada', 'entradas', 'credito', 'creditos', 'receita', 'receitas', 'recebido', 'recebidos',
    'recebimento', 'recebimentos', 'ganho', 'ganhos', 'credit', 'income', 'deposit', 'deposits', //
  ],
  Campo.saida: [
    'saida', 'saidas', 'debito', 'debitos', 'despesa', 'despesas', 'gasto', 'gastos', 'pago',
    'pagamentos',
    'debit', 'expense', 'expenses', 'withdrawal', 'withdrawals', //
  ],
  Campo.tipo: [
    'tipo', 'type', 'natureza', 'd c', 'c d', 'dc', 'cd', 'tipo de lancamento', 'tipo lancamento',
    'tipo de transacao', 'tipo transacao', 'tipo de movimento', 'entrada saida', 'receita despesa',
    'operacao', 'transaction type', //
  ],
  Campo.categoria: [
    'categoria', 'category', 'categorias', 'grupo', 'classificacao', 'classe', 'etiqueta', 'tag',
    'tags', 'setor', 'plano de contas', //
  ],
};

/// 2 quando o título é exatamente um dos nomes; 1 quando contém um deles.
int _combina(Campo campo, String titulo) {
  if (titulo.isEmpty || RegExp(r'\b(saldo|balance|identificador|id|parcela)\b').hasMatch(titulo)) {
    return 0;
  }
  final nomes = _nomes[campo]!;
  if (nomes.contains(titulo)) return 2;
  if (titulo.split(' ').length > 5) return 0;
  return nomes.any((n) => n.length > 2 && ' $titulo '.contains(' $n ')) ? 1 : 0;
}

/// "Crédito (R$)" → "credito"
String _titulo(Object? celula) => celula is String
    ? normalizar(celula).replaceAll(RegExp(r'\s+(r|rs|brl|reais|em reais)$'), '').trim()
    : '';

TabelaLida _entender(Tabela tabela, _Contexto contexto) {
  final linhas = tabela.linhas;
  final porMes = _cabecalhoDeMeses(tabela, contexto);
  if (porMes != null) {
    return TabelaLida(
      tabela: tabela,
      titulos: const [],
      inicio: porMes + 1,
      colunas: const {},
      porMes: true,
    );
  }

  var melhor = -1;
  var colunas = <Campo, int>{};
  for (var i = 0; i < linhas.length && i < 40; i++) {
    final titulos = [for (final c in linhas[i]) _titulo(c)];
    if (titulos.where((t) => t.isNotEmpty).length < 2) continue;
    final achadas = _colunasPeloTitulo(titulos, linhas.sublist(i + 1));
    if (_serve(achadas) && achadas.length > colunas.length) {
      melhor = i;
      colunas = achadas;
    }
  }

  if (melhor < 0) {
    return TabelaLida(
      tabela: tabela,
      titulos: const [],
      inicio: 0,
      colunas: _colunasPeloConteudo(linhas, const {}),
    );
  }
  final corpo = linhas.sublist(melhor + 1);
  // O cabeçalho pode ter nomes que não conheço; o conteúdo completa.
  if (!colunas.containsKey(Campo.data) || !colunas.containsKey(Campo.descricao)) {
    colunas = _colunasPeloConteudo(corpo, colunas);
  }
  return TabelaLida(
    tabela: tabela,
    titulos: [for (final c in linhas[melhor]) c == null ? '' : _comoTexto(c)],
    inicio: melhor + 1,
    colunas: colunas,
  );
}

Map<Campo, int> _colunasPeloTitulo(List<String> titulos, List<List<Object?>> corpo) {
  final achadas = <Campo, int>{};
  for (final exigido in const [2, 1]) {
    for (final campo in Campo.values) {
      if (achadas.containsKey(campo)) continue;
      for (final (i, titulo) in titulos.indexed) {
        if (achadas.containsValue(i) || _combina(campo, titulo) != exigido) continue;
        if (!_condiz(campo, i, corpo)) continue;
        achadas[campo] = i;
        break;
      }
    }
  }
  // "Total" ao lado de entradas e saídas é só a soma delas.
  if (achadas.containsKey(Campo.entrada) && achadas.containsKey(Campo.saida)) {
    achadas.remove(Campo.valor);
  }
  return achadas;
}

/// O título diz uma coisa, mas o conteúdo confirma?
bool _condiz(Campo campo, int coluna, List<List<Object?>> corpo) {
  final valores = _amostra(corpo, coluna);
  if (valores.isEmpty) return false;
  double parte(bool Function(Object) teste) => valores.where(teste).length / valores.length;
  return switch (campo) {
    Campo.data => parte((v) => _ehData(v) || _serialDeData(v)) >= .5,
    Campo.valor || Campo.entrada || Campo.saida => parte((v) => centavosDoTexto(v) != null) >= .5,
    Campo.tipo => parte((v) => tipoDoTexto(v) != null) >= .6,
    Campo.hora => parte((v) => _horaDe(v) != null) >= .5,
    Campo.descricao || Campo.categoria => parte((v) => v is String && !_ehData(v)) >= .5,
  };
}

List<Object> _amostra(List<List<Object?>> corpo, int coluna) => [
  for (final linha in corpo.take(300))
    if (coluna < linha.length) ?linha[coluna],
];

/// Sem títulos que ajudem, olha o que há em cada coluna.
Map<Campo, int> _colunasPeloConteudo(List<List<Object?>> linhas, Map<Campo, int> conhecidas) {
  final achadas = {...conhecidas};
  final largura = linhas.fold(0, (m, l) => l.length > m ? l.length : m);
  final livres = [
    for (var i = 0; i < largura; i++)
      if (!achadas.containsValue(i)) i,
  ];
  bool temValor() =>
      achadas.containsKey(Campo.valor) ||
      achadas.containsKey(Campo.entrada) ||
      achadas.containsKey(Campo.saida);
  double parte(int coluna, bool Function(Object) teste) {
    final valores = _amostra(linhas, coluna);
    return valores.length < 2 ? 0 : valores.where(teste).length / valores.length;
  }

  void escolher(Campo campo, int coluna) {
    achadas[campo] = coluna;
    livres.remove(coluna);
  }

  if (!achadas.containsKey(Campo.data)) {
    final data = livres.where((i) => parte(i, _ehData) >= .6).firstOrNull;
    if (data != null) escolher(Campo.data, data);
  }
  if (!achadas.containsKey(Campo.tipo)) {
    // Poucos valores diferentes: "Compra na padaria" é descrição, e não tipo.
    final tipo = livres
        .where(
          (i) =>
              parte(i, (v) => tipoDoTexto(v) != null) >= .8 &&
              _amostra(linhas, i).toSet().length <= 6,
        )
        .firstOrNull;
    if (tipo != null) escolher(Campo.tipo, tipo);
  }
  if (!temValor()) {
    final numeros = [
      for (final i in livres)
        if (parte(i, (v) => centavosDoTexto(v) != null && !_ehData(v)) >= .6 && !_ehSaldo(linhas, i, livres))
          i,
    ];
    // Valor em dinheiro costuma ter centavos ou símbolo; código e documento, não.
    bool dinheiro(Object v) =>
        v is num ? v != v.roundToDouble() : RegExp(r'[.,]\d{2}\b|R\$').hasMatch('$v');
    numeros.sort((a, b) => parte(b, dinheiro).compareTo(parte(a, dinheiro)));
    if (numeros.isNotEmpty) escolher(Campo.valor, numeros.first);
  }
  if (!achadas.containsKey(Campo.descricao)) {
    // A descrição é o texto mais variado e comprido.
    var maior = 0.0;
    int? melhor;
    for (final i in livres) {
      final textos = _amostra(linhas, i).whereType<String>().where((t) => centavosDoTexto(t) == null);
      if (textos.length < 2) continue;
      final media = textos.fold(0, (s, t) => s + t.length) / textos.length;
      final pontos = media * textos.toSet().length / textos.length * parte(i, (v) => v is String);
      if (pontos > maior) {
        maior = pontos;
        melhor = i;
      }
    }
    if (melhor != null) escolher(Campo.descricao, melhor);
  }
  return achadas;
}

/// Saldo é a coluna em que cada linha é a anterior mais o valor de outra coluna.
bool _ehSaldo(List<List<Object?>> linhas, int coluna, List<int> colunas) {
  int? ler(List<Object?> linha, int i) => i < linha.length ? centavosDoTexto(linha[i]) : null;
  for (final outra in colunas) {
    if (outra == coluna) continue;
    var certas = 0;
    var total = 0;
    for (var i = 1; i < linhas.length && i < 100; i++) {
      final (antes, agora) = (ler(linhas[i - 1], coluna), ler(linhas[i], coluna));
      final (valor, anterior) = (ler(linhas[i], outra), ler(linhas[i - 1], outra));
      if (antes == null || agora == null || valor == null || anterior == null) continue;
      total++;
      // Do mais antigo para o mais novo, ou o contrário.
      if (antes + valor == agora || agora + anterior == antes) certas++;
    }
    if (total >= 2 && certas / total >= .7) return true;
  }
  return false;
}

// Ler linha por linha -------------------------------------------------------------------

Iterable<Lancamento> _lerLinhas(TabelaLida t, _Contexto contexto) sync* {
  final linhas = t.tabela.linhas.sublist(t.inicio);
  Object? em(List<Object?> linha, Campo campo) {
    final coluna = t.colunas[campo];
    return coluna == null || coluna >= linha.length ? null : linha[coluna];
  }

  final colunaData = t.colunas[Campo.data];
  final mesPrimeiro =
      colunaData != null &&
      mesVemPrimeiro([for (final l in linhas) if (colunaData < l.length) l[colunaData]]);
  final ano = anoEm(t.tabela.nome) ?? anoEm(contexto.arquivo) ?? contexto.hoje.year;
  // Sem coluna de data: o mês pode estar no nome da aba ("Março 2025").
  final mesDaAba = mesEm(t.tabela.nome, ano);
  final mesFixo = mesDaAba ?? contexto.mes ?? DateTime(contexto.hoje.year, contexto.hoje.month);
  if (colunaData == null && mesDaAba == null) contexto.semData = true;

  // Bancos costumam guardar centavos em número inteiro: 4590 é R$ 45,90.
  final dividir = _guardaCentavos(t, linhas, contexto);
  int? dinheiro(List<Object?> linha, Campo campo) {
    final v = centavosDoTexto(em(linha, campo));
    return v == null || !dividir ? v : (v / 100).round();
  }

  final valores = [
    for (final l in linhas)
      if (centavosDoTexto(em(l, Campo.valor)) case final v? when v != 0) v,
  ];
  final temNegativo = valores.any((v) => v < 0);
  // Fatura de cartão: a compra vem positiva, e o pagamento, negativo.
  final titulos = {for (final titulo in t.titulos) _titulo(titulo)};
  final cartao =
      titulos.containsAll(const {'date', 'title', 'amount'}) ||
      normalizar(contexto.arquivo).contains('fatura');

  DateTime? ultimaData;
  for (final linha in linhas) {
    final unico = dinheiro(linha, Campo.valor);
    final entrada = dinheiro(linha, Campo.entrada);
    final saida = dinheiro(linha, Campo.saida);
    final temAlgum = [unico, entrada, saida].any((v) => v != null && v != 0);

    final celulaData = em(linha, Campo.data);
    var quando = colunaData == null
        ? mesFixo
        : dataDoTexto(celulaData, mesPrimeiro: mesPrimeiro, ano: ano);
    // Em planilha feita à mão, a data costuma aparecer só na primeira linha do dia.
    if (quando != null) {
      ultimaData = quando;
    } else if (celulaData == null && colunaData != null) {
      quando = ultimaData;
    }
    if (!temAlgum) continue;

    final texto = em(linha, Campo.descricao);
    var descricao = texto == null ? '' : _comoTexto(texto).replaceAll(RegExp(r'\s+'), ' ');
    if (descricao.length > 140) descricao = descricao.substring(0, 140);
    final primeira = descricao.isNotEmpty
        ? descricao
        : linha.whereType<String>().where((c) => centavosDoTexto(c) == null).firstOrNull ?? '';
    // Valor solto embaixo da coluna é a soma dela.
    final solto = colunaData != null && celulaData == null && descricao.isEmpty;
    if (quando == null || solto || _ehTotal(primeira)) {
      contexto.ignoradas++;
      continue;
    }
    if (_horaDe(em(linha, Campo.hora)) case (final h, final m)?) {
      quando = DateTime(quando.year, quando.month, quando.day, h, m);
    }

    final celulaCategoria = em(linha, Campo.categoria);
    final categoria = celulaCategoria is String && _categoriaServe(celulaCategoria)
        ? celulaCategoria
        : null;
    Lancamento criar(int centavos, Tipo tipo) => Lancamento(
      tipo: contexto.inverter ? (tipo == Tipo.receita ? Tipo.despesa : Tipo.receita) : tipo,
      centavos: centavos.abs(),
      descricao: descricao,
      quando: quando!,
      categoria: categoria,
    );

    if (entrada != null && entrada != 0) yield criar(entrada, Tipo.receita);
    if (saida != null && saida != 0) yield criar(saida, Tipo.despesa);
    if (unico == null || unico == 0) continue;
    final Tipo tipo;
    if (tipoDoTexto(em(linha, Campo.tipo)) case final informado?) {
      tipo = informado;
      if (t.tabela.tipoDeduzido) contexto.semSinal = true;
    } else if (cartao) {
      tipo = unico < 0 ? Tipo.receita : Tipo.despesa;
    } else if (temNegativo) {
      tipo = unico < 0 ? Tipo.despesa : Tipo.receita;
    } else {
      // Aba "Receitas" ou "Gastos de março".
      final secao = t.tabela.banco
          ? _secaoDaTabela(t.tabela.nome)
          : _secaoDe(t.tabela.nome);
      if (secao == null) contexto.semSinal = true;
      tipo =
          secao ??
          (pareceReceita('${categoria ?? ''} $descricao') ? Tipo.receita : Tipo.despesa);
    }
    yield criar(unico, tipo);
  }
}

bool _guardaCentavos(TabelaLida t, List<List<Object?>> linhas, _Contexto contexto) {
  if (!t.tabela.banco) return false;
  final colunas = [
    for (final campo in const [Campo.valor, Campo.entrada, Campo.saida]) ?t.colunas[campo],
  ];
  final valores = [
    for (final linha in linhas)
      for (final c in colunas)
        if (c < linha.length) ?linha[c],
  ];
  if (valores.isEmpty || !valores.every((v) => v is num && v == v.roundToDouble())) return false;
  final peloNome = colunas.any((c) => RegExp('cent').hasMatch(t.titulos.elementAtOrNull(c) ?? ''));
  final deduzido =
      peloNome ||
      colunas.every(t.tabela.inteiras.contains) && valores.any((v) => (v as num).abs() >= 1000);
  return contexto.dividiu = contexto.emCentavos ?? deduzido;
}

bool _categoriaServe(String nome) {
  final limpo = nome.trim();
  return limpo.length <= 40 && !const {'', 'outros', 'outras', 'sem categoria', 'n a'}.contains(normalizar(limpo));
}

/// "Total", "Saldo anterior" e parecidos não são lançamentos.
bool _ehTotal(String texto) => RegExp(
  r'^(sub ?total|total|totais|saldo|soma|resultado|sobra|lucro|balance)\b',
).hasMatch(normalizar(texto));

// Um mês por coluna --------------------------------------------------------------------------

/// Linha com três meses ou mais, um em cada coluna.
int? _cabecalhoDeMeses(Tabela tabela, _Contexto contexto) {
  if (tabela.banco) return null;
  for (final (i, linha) in tabela.linhas.take(20).indexed) {
    if (_mesesDa(linha, contexto.hoje.year).length >= 3) return i;
  }
  return null;
}

/// Coluna → mês, sem repetir mês: datas em sequência de lançamentos não contam.
Map<int, DateTime> _mesesDa(List<Object?> linha, int ano) {
  final meses = <int, DateTime>{};
  for (final (i, celula) in linha.indexed) {
    final mes = switch (celula) {
      // Só o dia 1º: compra, vencimento e pagamento na mesma linha não são meses.
      final DateTime d when d.day == 1 && d.hour == 0 => DateTime(d.year, d.month),
      final String s when s.length <= 20 => mesSozinho(s, ano),
      _ => null,
    };
    if (mes == null) continue;
    if (meses.containsValue(mes)) return const {};
    meses[i] = mes;
  }
  return meses;
}

Iterable<Lancamento> _lerPorMes(TabelaLida t, _Contexto contexto) sync* {
  final linhas = t.tabela.linhas;
  final acima = linhas.take(t.inicio - 1).expand((l) => l).map((c) => c is DateTime ? '' : '${c ?? ''}');
  final ano = [t.tabela.nome, ...acima, contexto.arquivo].map(anoEm).nonNulls.firstOrNull ?? contexto.hoje.year;
  final meses = _mesesDa(linhas[t.inicio - 1], ano);
  final primeira = meses.keys.reduce((a, b) => a < b ? a : b);

  Tipo? secao;
  // "Receitas | 5000 | 5200" pode ser o título com a soma do grupo ou, se não
  // houver nada embaixo, o próprio valor.
  var pendentes = <Lancamento>[];
  // A seção também pode estar na linha do cabeçalho ("DESPESAS | jan | fev").
  final canto = linhas[t.inicio - 1].take(primeira).whereType<String>().join(' ');
  secao = _secaoDe(canto) ?? _secaoDe(t.tabela.nome);

  for (final linha in linhas.skip(t.inicio)) {
    final nome = linha.take(primeira).whereType<String>().join(' ').replaceAll(RegExp(r'\s+'), ' ').trim();
    final valores = {
      for (final MapEntry(key: coluna, value: mes) in meses.entries)
        if (coluna < linha.length)
          if (centavosDoTexto(linha[coluna]) case final v? when v != 0) mes: v,
    };
    if (nome.isEmpty) {
      contexto.ignoradas += valores.isEmpty ? 0 : 1;
      continue;
    }
    if (_ehTotal(nome)) {
      if (valores.isNotEmpty) contexto.ignoradas++;
      continue;
    }
    final novaSecao = _secaoDe(nome);
    final tipo = novaSecao ?? secao ?? (pareceReceita(nome) ? Tipo.receita : Tipo.despesa);
    if (novaSecao == null && secao == null && valores.isNotEmpty) contexto.semSinal = true;
    final itens = [
      for (final MapEntry(key: mes, value: v) in valores.entries)
        Lancamento(
          tipo: contexto.inverter ? (tipo == Tipo.receita ? Tipo.despesa : Tipo.receita) : tipo,
          centavos: v.abs(),
          descricao: nome.length > 140 ? nome.substring(0, 140) : nome,
          quando: mes,
        ),
    ];
    if (novaSecao != null) {
      yield* pendentes;
      pendentes = itens;
      secao = novaSecao;
    } else if (itens.isNotEmpty) {
      if (pendentes.isNotEmpty) contexto.ignoradas++;
      pendentes = [];
      yield* itens;
    }
  }
  yield* pendentes;
}

/// "RECEITAS", "Despesas fixas", "Gastos variáveis"
Tipo? _secaoDe(String texto) {
  final palavra = normalizar(texto).split(' ').first;
  if (const {'receita', 'receitas', 'entrada', 'entradas', 'ganhos', 'rendas', 'income'}.contains(palavra)) {
    return Tipo.receita;
  }
  if (const {'despesa', 'despesas', 'saida', 'saidas', 'gastos', 'custos', 'expenses'}.contains(palavra)) {
    return Tipo.despesa;
  }
  return null;
}

// Células --------------------------------------------------------------------------------------

bool _ehData(Object? v) =>
    v is! num &&
    (dataDoTexto(v, mesPrimeiro: false, ano: 2000) != null ||
        dataDoTexto(v, mesPrimeiro: true, ano: 2000) != null);

/// Data que o Excel mostrava como número, por falta de formato na célula.
bool _serialDeData(Object? v) => v is num && v > 20000 && v < 80000;

(int, int)? _horaDe(Object? v) {
  if (v is DateTime) return (v.hour, v.minute);
  final achado = v is String ? RegExp(r'^(\d{1,2})[:h](\d{2})').firstMatch(v.trim()) : null;
  if (achado == null) return null;
  final (h, m) = (int.parse(achado[1]!), int.parse(achado[2]!));
  return h < 24 && m < 60 ? (h, m) : null;
}

String _comoTexto(Object? v) => switch (v) {
  null => '',
  final DateTime d =>
    '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}',
  final double n when n == n.roundToDouble() && n.abs() < 1e15 => '${n.round()}',
  _ => '$v'.trim(),
};
