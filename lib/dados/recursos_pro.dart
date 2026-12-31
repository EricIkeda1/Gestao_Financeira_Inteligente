/// O que só existe em carteira com plano PRO: operações automáticas, metas e
/// relatórios avançados.
library;

import 'dart:math' as math;

import 'modelos.dart';

enum Frequencia {
  semanal(52),
  quinzenal(26),
  mensal(12),
  anual(1);

  const Frequencia(this.porAno);
  final int porAno;
}

/// Uma receita ou despesa que o banco lança sozinho quando chega o dia.
class Automatica {
  const Automatica({
    this.id,
    required this.tipo,
    required this.centavos,
    required this.descricao,
    required this.categoriaId,
    required this.frequencia,
    required this.inicio,
    this.vezes,
    this.feitas = 0,
    this.pausada = false,
    this.proxima,
  });

  factory Automatica.deJson(Map<String, dynamic> j) => Automatica(
    id: j['id'] as String,
    tipo: Tipo.de(j['tipo'] as String),
    centavos: centavosDe(j['valor']),
    descricao: j['descricao'] as String,
    categoriaId: j['categoria_id'] as String?,
    frequencia: Frequencia.values.byName(j['frequencia'] as String),
    inicio: DateTime.parse(j['inicio'] as String),
    vezes: j['vezes'] as int?,
    feitas: j['feitas'] as int,
    pausada: j['pausada'] as bool,
    proxima: _data(j['proxima']),
  );

  final String? id;
  final Tipo tipo;
  final int centavos;
  final String descricao;
  final String? categoriaId;
  final Frequencia frequencia;
  final DateTime inicio;

  /// Nulo repete para sempre.
  final int? vezes;
  final int feitas;
  final bool pausada;

  /// Nula quando já lançou todas as vezes.
  final DateTime? proxima;

  bool get concluida => id != null && proxima == null;
  int? get faltam => vezes == null ? null : vezes! - feitas;

  /// Quanto pesa em um mês comum.
  int get centavosPorMes => (centavos * frequencia.porAno / 12).round();

  Map<String, Object?> paraJson() => {
    'valor': decimalDe(centavos),
    'descricao': descricao,
    'categoria_id': categoriaId,
    'frequencia': frequencia.name,
    'inicio': dataIso(inicio),
    'vezes': vezes,
  };
}

class Meta {
  const Meta({
    this.id,
    required this.nome,
    required this.icone,
    required this.alvo,
    this.prazo,
    this.guardado = 0,
  });

  factory Meta.deJson(Map<String, dynamic> j) => Meta(
    id: j['id'] as String,
    nome: j['nome'] as String,
    icone: j['icone'] as String,
    alvo: centavosDe(j['alvo']),
    prazo: _data(j['prazo']),
    guardado: centavosDe(j['guardado']),
  );

  final String? id;
  final String nome;
  final String icone;
  final int alvo;
  final DateTime? prazo;
  final int guardado;

  bool get conquistada => guardado >= alvo;
  int get falta => math.max(alvo - guardado, 0);
  double get parte => (guardado / alvo).clamp(0, 1).toDouble();

  bool venceu(DateTime hoje) => prazo?.isBefore(DateTime(hoje.year, hoje.month, hoje.day)) ?? false;

  /// Quanto guardar por mês para chegar no prazo.
  int? porMes(DateTime hoje) {
    final prazo = this.prazo;
    if (prazo == null || conquistada || venceu(hoje)) return null;
    final meses = (prazo.year - hoje.year) * 12 + prazo.month - hoje.month;
    return (falta / math.max(meses, 1)).ceil();
  }

  Map<String, Object?> paraJson() => {
    'nome': nome,
    'icone': icone,
    'alvo': decimalDe(alvo),
    'prazo': prazo == null ? null : dataIso(prazo!),
  };
}

/// Um valor guardado em uma meta, ou retirado dela, quando negativo.
class ValorDaMeta {
  const ValorDaMeta({required this.id, required this.centavos, required this.data});

  factory ValorDaMeta.deJson(Map<String, dynamic> j) => ValorDaMeta(
    id: j['id'] as String,
    centavos: centavosDe(j['valor']),
    data: DateTime.parse(j['data'] as String),
  );

  final String id;
  final int centavos;
  final DateTime data;
}

class CategoriaAnalisada {
  const CategoriaAnalisada({
    required this.id,
    required this.nome,
    required this.icone,
    required this.total,
    required this.ateHoje,
    required this.anterior,
    required this.quantidade,
  });

  factory CategoriaAnalisada.deJson(Map<String, dynamic> j) => CategoriaAnalisada(
    id: j['id'] as String?,
    nome: j['nome'] as String,
    icone: j['icone'] as String,
    total: centavosDe(j['total']),
    ateHoje: centavosDe(j['ate_hoje']),
    anterior: centavosDe(j['anterior']),
    quantidade: j['quantidade'] as int,
  );

  final String? id;
  final String nome;
  final String icone;
  final int total;

  /// Igual ao total, menos no período em andamento, que para no dia de hoje.
  final int ateHoje;

  /// O período anterior, até o mesmo ponto.
  final int anterior;
  final int quantidade;

  int get mudou => ateHoje - anterior;
}

class AnaliseDeCategorias {
  const AnaliseDeCategorias({required this.parcial, required this.categorias});

  factory AnaliseDeCategorias.deJson(Map<String, dynamic> j) => AnaliseDeCategorias(
    parcial: j['parcial'] as bool,
    categorias: [
      for (final c in j['categorias'] as List)
        CategoriaAnalisada.deJson(c as Map<String, dynamic>),
    ],
  );

  /// O período ainda não acabou; a comparação para no mesmo dia do anterior.
  final bool parcial;
  final List<CategoriaAnalisada> categorias;
}

/// Uma categoria por dentro.
class DetalheDaCategoria {
  const DetalheDaCategoria({
    required this.historico,
    required this.quantidade,
    required this.maiores,
    required this.descricoes,
  });

  factory DetalheDaCategoria.deJson(Map<String, dynamic> j) => DetalheDaCategoria(
    historico: [
      for (final h in (j['historico'] as List).cast<Map<String, dynamic>>())
        (mes: DateTime.parse(h['mes'] as String), total: centavosDe(h['total'])),
    ],
    quantidade: j['quantidade'] as int,
    maiores: [
      for (final m in (j['maiores'] as List).cast<Map<String, dynamic>>())
        (
          quando: DateTime.parse(m['data_hora'] as String),
          descricao: m['descricao'] as String,
          centavos: centavosDe(m['valor']),
        ),
    ],
    descricoes: [
      for (final d in (j['descricoes'] as List).cast<Map<String, dynamic>>())
        (
          descricao: d['descricao'] as String,
          centavos: centavosDe(d['total']),
          vezes: d['vezes'] as int,
        ),
    ],
  );

  /// Meses ou anos, terminando no escolhido.
  final List<({DateTime mes, int total})> historico;
  final int quantidade;
  final List<({DateTime quando, String descricao, int centavos})> maiores;
  final List<({String descricao, int centavos, int vezes})> descricoes;

  int get total => historico.last.total;

  /// Desde o primeiro período com valor. O que está em andamento ([hoje]) fica
  /// de fora, se houver outro, para não puxar a média para baixo.
  int media(DateTime hoje, {required bool anual}) {
    final usados = historico.skipWhile((h) => h.total == 0).toList();
    final ultimo = historico.last.mes;
    if (usados.length > 1 && ultimo.year == hoje.year && (anual || ultimo.month == hoje.month)) {
      usados.removeLast();
    }
    if (usados.isEmpty) return 0;
    return (usados.fold(0, (s, h) => s + h.total) / usados.length).round();
  }
}

DateTime? _data(Object? texto) => texto == null ? null : DateTime.parse(texto as String);
