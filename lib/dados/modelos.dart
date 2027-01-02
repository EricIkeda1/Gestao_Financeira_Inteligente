/// Modelos do app. Dinheiro é sempre guardado em centavos (int), para não
/// acumular erro de arredondamento.
library;

enum Tipo {
  receita,
  despesa;

  static Tipo de(String nome) => nome == 'receita' ? receita : despesa;
}

int centavosDe(Object? valor) {
  final numero = valor is num ? valor : num.parse(valor.toString());
  return (numero * 100).round();
}

/// Texto decimal que o Postgres entende, sem passar por double.
String decimalDe(int centavos) {
  final sinal = centavos < 0 ? '-' : '';
  final absoluto = centavos.abs();
  return '$sinal${absoluto ~/ 100}.${(absoluto % 100).toString().padLeft(2, '0')}';
}

/// Data e hora locais, sem fuso: "2025-11-23T12:29:00".
String dataHoraIso(DateTime d) {
  String dois(int n) => n.toString().padLeft(2, '0');
  return '${dataIso(d)}T${dois(d.hour)}:${dois(d.minute)}:00';
}

String dataIso(DateTime d) {
  String dois(int n) => n.toString().padLeft(2, '0');
  return '${d.year.toString().padLeft(4, '0')}-${dois(d.month)}-${dois(d.day)}';
}

DateTime inicioDoMes(DateTime d) => DateTime(d.year, d.month);
DateTime somarMeses(DateTime d, int meses) => DateTime(d.year, d.month + meses);

class Categoria {
  const Categoria({required this.id, required this.nome, required this.tipo, required this.icone});

  factory Categoria.deJson(Map<String, dynamic> j) => Categoria(
    id: j['id'] as String,
    nome: j['nome'] as String,
    tipo: Tipo.de(j['tipo'] as String),
    icone: j['icone'] as String,
  );

  final String id;
  final String nome;
  final Tipo tipo;
  final String icone;
}

class Movimento {
  const Movimento({
    this.id,
    required this.tipo,
    required this.centavos,
    required this.descricao,
    required this.quando,
    this.categoriaId,
  });

  factory Movimento.deJson(Map<String, dynamic> j) => Movimento(
    id: j['id'] as String,
    tipo: Tipo.de(j['tipo'] as String),
    centavos: centavosDe(j['valor']),
    descricao: j['descricao'] as String? ?? '',
    quando: DateTime.parse(j['data_hora'] as String),
    categoriaId: j['categoria_id'] as String?,
  );

  /// Quando só o id importa, como ao apagar.
  Movimento.soId(String this.id)
    : tipo = Tipo.despesa,
      centavos = 0,
      descricao = '',
      quando = DateTime(2000),
      categoriaId = null;

  final String? id;
  final Tipo tipo;
  final int centavos;
  final String descricao;
  final DateTime quando;
  final String? categoriaId;

  Movimento comId(String id) => Movimento(
    id: id,
    tipo: tipo,
    centavos: centavos,
    descricao: descricao,
    quando: quando,
    categoriaId: categoriaId,
  );

  int get comSinal => tipo == Tipo.receita ? centavos : -centavos;

  Map<String, dynamic> paraJson() => {
    'tipo': tipo.name,
    'valor': decimalDe(centavos),
    'descricao': descricao,
    'categoria_id': categoriaId,
    'data_hora': dataHoraIso(quando),
  };
}

class ResumoMes {
  const ResumoMes({required this.mes, required this.receitas, required this.despesas});

  factory ResumoMes.deJson(Map<String, dynamic> j) => ResumoMes(
    mes: DateTime.parse(j['mes'] as String),
    receitas: centavosDe(j['receitas']),
    despesas: centavosDe(j['despesas']),
  );

  final DateTime mes;
  final int receitas;
  final int despesas;

  int get saldo => receitas - despesas;
  int get total => receitas + despesas;
}

class TotalCategoria {
  const TotalCategoria({
    required this.id,
    required this.nome,
    required this.icone,
    required this.centavos,
  });

  factory TotalCategoria.deJson(Map<String, dynamic> j) => TotalCategoria(
    id: j['categoria_id'] as String?,
    nome: j['nome'] as String,
    icone: j['icone'] as String,
    centavos: centavosDe(j['total']),
  );

  /// Nulo quando os movimentos estão sem categoria.
  final String? id;
  final String nome;
  final String icone;
  final int centavos;
}

class Conta {
  const Conta({required this.id, required this.nome, required this.principal, required this.saldo});

  factory Conta.deJson(Map<String, dynamic> j) => Conta(
    id: j['id'] as String,
    nome: j['nome'] as String,
    principal: j['principal'] as bool,
    saldo: centavosDe(j['saldo']),
  );

  final String id;
  final String nome;
  final bool principal;
  final int saldo;
}

class Transferencia {
  const Transferencia({
    required this.id,
    required this.origemId,
    required this.destinoId,
    required this.centavos,
    required this.quando,
  });

  factory Transferencia.deJson(Map<String, dynamic> j) => Transferencia(
    id: j['id'] as String,
    origemId: j['origem_id'] as String,
    destinoId: j['destino_id'] as String,
    centavos: centavosDe(j['valor']),
    quando: DateTime.parse(j['data_hora'] as String),
  );

  final String id;
  final String origemId;
  final String destinoId;
  final int centavos;
  final DateTime quando;
}

class FiltroMovimentos {
  const FiltroMovimentos({this.tipo, this.busca = '', this.categoriaId, this.mes});

  final Tipo? tipo;
  final String busca;
  final String? categoriaId;
  final DateTime? mes;
}

/// Um lançamento pronto para ser importado. A categoria vai pelo nome: o banco
/// usa a que já existe ou cria.
class ItemImportado {
  const ItemImportado({
    required this.tipo,
    required this.centavos,
    required this.descricao,
    required this.quando,
    this.categoria,
    this.icone,
  });

  final Tipo tipo;
  final int centavos;
  final String descricao;
  final DateTime quando;
  final String? categoria;
  final String? icone;

  Map<String, Object?> paraJson() => {
    'tipo': tipo.name,
    'valor': decimalDe(centavos),
    'descricao': descricao,
    'data_hora': dataHoraIso(quando),
    'categoria': categoria,
    'icone': icone,
  };
}

/// Uma planilha importada, no histórico.
class Importacao {
  const Importacao({
    required this.id,
    required this.arquivo,
    required this.quantidade,
    required this.quando,
  });

  factory Importacao.deJson(Map<String, dynamic> j) => Importacao(
    id: j['id'] as String,
    arquivo: j['arquivo'] as String,
    quantidade: j['quantidade'] as int,
    quando: DateTime.parse(j['criada_em'] as String).toLocal(),
  );

  final String id;
  final String arquivo;
  final int quantidade;
  final DateTime quando;
}
