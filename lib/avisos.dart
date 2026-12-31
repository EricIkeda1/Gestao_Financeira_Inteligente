import 'dados/atualizacao.dart';
import 'dados/modelos.dart';

enum Aviso { planoAcabando, gastosAltos, gastosAcimaDasReceitas, semLancamentos }

/// Avisos mostrados no sino. São calculados com os dados do mês atual.
List<Aviso> calcularAvisos({
  required ResumoMes mesAtual,
  required DateTime? ultimoLancamento,
  required DateTime agora,
  required bool avisarGastos,
  required bool avisarSemLancamentos,
  bool planoAcabando = false,
}) => [
  if (planoAcabando) Aviso.planoAcabando,
  if (avisarGastos && mesAtual.despesas > 0)
    if (mesAtual.despesas > mesAtual.receitas)
      Aviso.gastosAcimaDasReceitas
    else if (mesAtual.despesas * 100 >= mesAtual.receitas * 80)
      Aviso.gastosAltos,
  if (avisarSemLancamentos &&
      (ultimoLancamento == null || agora.difference(ultimoLancamento).inDays >= 3))
    Aviso.semLancamentos,
];

/// Pede ao Android para avisar quando sair uma versão nova do app.
Future<void> avisarVersaoNova(Atualizacao atualizacao, {required bool ingles}) =>
    atualizacao.avisarPeloAndroid(
      titulo: ingles ? 'New app version:' : 'Nova versão do app:',
      texto: ingles ? 'Tap to download and install.' : 'Toque para baixar e instalar.',
      nomeDoCanal: ingles ? 'App updates' : 'Atualizações do app',
      desligar: ingles ? 'Turn off alerts' : 'Desativar avisos',
      desligado: ingles
          ? 'Alerts are off. Turn them on in More > Notifications.'
          : 'Avisos desativados. Para ligar: Mais > Notificações.',
    );
