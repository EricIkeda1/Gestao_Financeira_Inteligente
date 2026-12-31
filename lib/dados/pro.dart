/// Carteiras, pessoas e assinatura.
library;

enum Papel {
  admin,
  editor,
  leitura;

  static Papel de(String nome) => values.asNameMap()[nome] ?? leitura;

  bool get podeEditar => this != leitura;
}

class Carteira {
  const Carteira({
    required this.id,
    required this.nome,
    required this.icone,
    required this.principal,
    required this.dono,
    required this.papel,
    required this.pessoas,
  });

  factory Carteira.deJson(Map<String, dynamic> j) => Carteira(
    id: j['id'] as String,
    nome: j['nome'] as String,
    icone: j['icone'] as String,
    principal: j['principal'] as bool,
    dono: j['dono'] as bool,
    papel: Papel.de(j['papel'] as String? ?? ''),
    pessoas: j['pessoas'] as int,
  );

  final String id;
  final String nome;
  final String icone;

  /// A que nasce com a conta; não pode ser excluída.
  final bool principal;

  /// Se é da própria pessoa, e não de quem a convidou.
  final bool dono;
  final Papel papel;
  final int pessoas;
}

class Pessoa {
  const Pessoa({
    required this.id,
    required this.nome,
    required this.papel,
    required this.dono,
    required this.voce,
  });

  factory Pessoa.deJson(Map<String, dynamic> j) => Pessoa(
    id: j['user_id'] as String,
    nome: j['nome'] as String,
    papel: Papel.de(j['papel'] as String),
    dono: j['dono'] as bool,
    voce: j['voce'] as bool,
  );

  final String id;
  final String nome;
  final Papel papel;
  final bool dono;
  final bool voce;
}

class Plano {
  const Plano({
    required this.id,
    required this.centavosMes,
    required this.descontoAnual,
    required this.maxPessoas,
    required this.maxCarteiras,
  });

  factory Plano.deJson(Map<String, dynamic> j) => Plano(
    id: j['id'] as String,
    centavosMes: j['centavos_mes'] as int,
    descontoAnual: j['desconto_anual'] as int,
    maxPessoas: j['max_pessoas'] as int,
    maxCarteiras: j['max_carteiras'] as int,
  );

  final String id;
  final int centavosMes;

  /// Em porcentagem.
  final int descontoAnual;
  final int maxPessoas;
  final int maxCarteiras;

  bool get familia => id == 'familia';

  /// Doze meses com o desconto.
  int get centavosAno => centavosMes * 12 * (100 - descontoAnual) ~/ 100;

  int centavosPorMes(Periodo periodo) =>
      periodo == Periodo.anual ? centavosAno ~/ 12 : centavosMes;
}

enum Periodo { mensal, anual }

class Assinatura {
  const Assinatura({
    required this.planoId,
    required this.periodo,
    required this.cancelada,
    required this.deTeste,
    this.porPix = false,
    required this.inicio,
    required this.validaAte,
  });

  factory Assinatura.deJson(Map<String, dynamic> j) => Assinatura(
    planoId: j['plano_id'] as String,
    periodo: j['periodo'] == 'anual' ? Periodo.anual : Periodo.mensal,
    cancelada: j['situacao'] == 'cancelada',
    deTeste: j['origem'] == 'teste',
    porPix: j['origem'] == 'pix',
    inicio: DateTime.parse(j['inicio'] as String).toLocal(),
    validaAte: DateTime.parse(j['valida_ate'] as String).toLocal(),
  );

  final String planoId;
  final Periodo periodo;

  /// Não renova, mas vale até [validaAte].
  final bool cancelada;

  /// Ativada à mão no banco, sem pagamento.
  final bool deTeste;

  /// Paga por período: vale até a data e não renova sozinha.
  final bool porPix;
  final DateTime inicio;
  final DateTime validaAte;

  bool get familia => planoId == 'familia';

  /// Dada de presente no banco, com validade em 2099.
  bool get permanente => validaAte.year >= 2090;

  /// Faltam poucos dias para acabar, e só continua com um novo pagamento.
  bool acabando(DateTime agora) => porPix && validaAte.difference(agora).inDays < 5;

  /// Identifica esta contratação, para comemorar uma vez só.
  String get chave => '$planoId ${inicio.toUtc().toIso8601String()}';
}

/// Uma cobrança por Pix esperando o pagamento.
class CobrancaPix {
  const CobrancaPix({
    required this.id,
    required this.centavos,
    required this.copiaECola,
    required this.qr,
    required this.venceEm,
    required this.deTeste,
  });

  factory CobrancaPix.deJson(Map<String, dynamic> j) => CobrancaPix(
    id: j['id'] as String,
    centavos: j['centavos'] as int,
    copiaECola: j['copia_e_cola'] as String,
    qr: j['qr'] as String?,
    venceEm: DateTime.parse(j['vence_em'] as String).toLocal(),
    deTeste: j['teste'] as bool,
  );

  final String id;
  final int centavos;
  final String copiaECola;

  /// Imagem PNG em base64.
  final String? qr;
  final DateTime venceEm;

  /// Modo de teste do Mercado Pago: aprova sozinho e não cobra.
  final bool deTeste;
}

enum SituacaoPix { aguardando, pago, vencido }

enum SituacaoCobranca { paga, estornada, falhou }

class Cobranca {
  const Cobranca({
    required this.planoId,
    required this.centavos,
    required this.situacao,
    required this.quando,
  });

  factory Cobranca.deJson(Map<String, dynamic> j) => Cobranca(
    planoId: j['plano_id'] as String,
    centavos: j['centavos'] as int,
    situacao: SituacaoCobranca.values.byName(j['situacao'] as String),
    quando: DateTime.parse(j['cobrada_em'] as String).toLocal(),
  );

  final String planoId;
  final int centavos;
  final SituacaoCobranca situacao;
  final DateTime quando;
}
