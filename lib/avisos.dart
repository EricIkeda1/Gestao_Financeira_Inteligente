import 'dados/modelos.dart';

enum Aviso { gastosAltos, gastosAcimaDasReceitas, semLancamentos }

/// Avisos mostrados no sino. São calculados com os dados do mês atual.
List<Aviso> calcularAvisos({
  required ResumoMes mesAtual,
  required DateTime? ultimoLancamento,
  required DateTime agora,
  required bool avisarGastos,
  required bool avisarSemLancamentos,
}) => [
  if (avisarGastos && mesAtual.despesas > 0)
    if (mesAtual.despesas > mesAtual.receitas)
      Aviso.gastosAcimaDasReceitas
    else if (mesAtual.despesas * 100 >= mesAtual.receitas * 80)
      Aviso.gastosAltos,
  if (avisarSemLancamentos &&
      (ultimoLancamento == null || agora.difference(ultimoLancamento).inDays >= 3))
    Aviso.semLancamentos,
];
