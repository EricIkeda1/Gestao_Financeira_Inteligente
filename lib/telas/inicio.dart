import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../avisos.dart';
import '../dados/modelos.dart';
import '../dados/pro.dart';
import '../escopo.dart';
import '../tema.dart';
import '../widgets/comuns.dart';
import '../widgets/linha_do_saldo.dart';
import '../widgets/linha_movimento.dart';
import 'atualizacao.dart';
import 'minha_assinatura.dart';
import 'minhas_carteiras.dart';

typedef _Dados = ({
  /// Seis meses, até o escolhido.
  List<ResumoMes> meses,
  List<Movimento> ultimos,
  ResumoMes mesAtual,
  DateTime? ultimoLancamento,
});

class TelaInicio extends StatelessWidget {
  const TelaInicio({
    super.key,
    required this.mes,
    required this.aoMudarMes,
    required this.aoAbrirAba,
  });

  final DateTime mes;
  final ValueChanged<DateTime> aoMudarMes;
  final ValueChanged<int> aoAbrirAba;

  Future<_Dados> _buscar(BuildContext context) async {
    final repo = context.repositorio;
    final atual = inicioDoMes(context.agora);
    final (meses, ultimos) = await (
      repo.evolucao(mes, 6),
      repo.movimentos(FiltroMovimentos(mes: mes), limite: 5),
    ).wait.onError<ParallelWaitError>((erro, _) => throw _primeiroErro(erro));

    // No mês atual, que é o mais visto, os avisos usam o que já foi buscado.
    final noMesAtual = mes == atual;
    final recente = noMesAtual && ultimos.isNotEmpty
        ? ultimos
        : await repo.movimentos(const FiltroMovimentos(), limite: 1);
    return (
      meses: meses,
      ultimos: ultimos,
      mesAtual: noMesAtual ? meses.last : (await repo.evolucao(atual, 1)).single,
      ultimoLancamento: recente.firstOrNull?.quando,
    );
  }

  @override
  Widget build(BuildContext context) => SafeArea(
    bottom: false,
    child: Coluna(
      child: RefreshIndicator(
        onRefresh: () async {
          // Puxar para baixo também procura versão nova, para o sino.
          context.atualizacao.verificar(agora: true).ignore();
          try {
            await context.repositorio.recarregar();
          } catch (erro) {
            if (context.mounted) avisar(context, explicarErro(context, erro));
          }
        },
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(margem, 8, margem, 24),
          children: [
            Carregador<_Dados>(
              chave: mes,
              buscar: () => _buscar(context),
              construir: (context, dados) => _conteudo(context, dados),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _conteudo(BuildContext context, _Dados dados) {
    final c = context.cores;
    final f = context.formatos;
    final p = context.preferencias;
    final resumo = dados.meses.last;
    final avisos = calcularAvisos(
      mesAtual: dados.mesAtual,
      ultimoLancamento: dados.ultimoLancamento,
      agora: context.agora,
      avisarGastos: p.avisarGastos,
      avisarSemLancamentos: p.avisarSemLancamentos,
      planoAcabando: context.repositorio.assinatura?.acabando(context.agora) ?? false,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Logotipo(tamanho: 48),
            const SizedBox(width: 12),
            Expanded(
              child: Text.rich(
                TextSpan(
                  text: context.t('Gestão Financeira\n', 'Smart\n'),
                  style: const TextStyle(fontWeight: FontWeight.w700),
                  children: [
                    TextSpan(
                      text: context.t('Inteligente', 'Finance'),
                      style: const TextStyle(fontWeight: FontWeight.w500),
                    ),
                  ],
                ),
                style: const TextStyle(fontSize: 16, height: 1.25),
              ),
            ),
            ListenableBuilder(
              listenable: context.atualizacao,
              builder: (context, _) {
                final quantos = avisos.length + (context.atualizacao.temNova ? 1 : 0);
                return IconButton(
                  tooltip: context.t('Avisos', 'Alerts'),
                  icon: Badge(
                    isLabelVisible: quantos > 0,
                    backgroundColor: c.rosa,
                    textColor: Cores.sobreVivo,
                    label: Text('$quantos'),
                    child: const Icon(Icons.notifications_none_rounded, size: 30),
                  ),
                  onPressed: () => _mostrarAvisos(context, avisos),
                );
              },
            ),
          ],
        ),
        const SizedBox(height: 20),
        ListenableBuilder(
          listenable: context.sessao,
          builder: (context, _) => Text(
            '${context.t('Olá', 'Hi')}, ${context.sessao.primeiroNome}! 👋',
            style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w700),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          context.t(
            'Acompanhe suas finanças e mantenha o controle do seu dinheiro.',
            'Track your finances and stay in control of your money.',
          ),
          style: TextStyle(fontSize: 15, color: c.textoSuave, height: 1.35),
        ),
        if (context.repositorio.carteiras.length > 1) ...[
          const SizedBox(height: 12),
          _CarteiraAberta(carteira: context.repositorio.carteira!),
        ],
        const SizedBox(height: 16),
        SeletorDeMes(mes: mes, aoMudar: aoMudarMes),
        const SizedBox(height: 18),
        _Saldo(meses: dados.meses),
        const SizedBox(height: 6),
        _LinhaResumo(
          icone: Icons.arrow_upward_rounded,
          cor: c.escuro ? c.verdeTexto : const Color(0xFF43AD0B),
          nome: context.t('Receitas', 'Income'),
          valor: f.dinheiro(resumo.receitas),
        ),
        const Divider(indent: 46),
        _LinhaResumo(
          icone: Icons.arrow_downward_rounded,
          cor: c.escuro ? c.rosa : const Color(0xFFEE4583),
          nome: context.t('Despesas', 'Expenses'),
          valor: f.dinheiro(resumo.despesas),
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: Text(
                context.t('Últimos movimentos', 'Latest entries'),
                style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
              ),
            ),
            TextButton(
              onPressed: () => aoAbrirAba(1),
              child: Text(
                context.t('Ver todos', 'See all'),
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: c.textoDestaque,
                ),
              ),
            ),
          ],
        ),
        if (dados.ultimos.isEmpty)
          Recado(
            icone: Icons.receipt_long_outlined,
            texto: context.t(
              'Nenhum lançamento em ${f.mesAno(mes).toLowerCase()}. Toque no + para começar.',
              'No entries in ${f.mesAno(mes)}. Tap + to start.',
            ),
          )
        else
          for (final m in dados.ultimos) LinhaMovimento(movimento: m, resumida: true),
      ],
    );
  }

  void _mostrarAvisos(BuildContext context, List<Aviso> avisos) {
    final c = context.cores;
    final atualizacao = context.atualizacao;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.only(bottom: 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TituloDaFolha(context.t('Avisos', 'Alerts')),
              if (atualizacao.temNova)
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 4),
                  leading: Icon(Icons.system_update_rounded, color: c.textoDestaque),
                  title: Text(
                    context.t(
                      'Nova versão do app: ${atualizacao.publicada!.nome}',
                      'New app version: ${atualizacao.publicada!.nome}',
                    ),
                  ),
                  subtitle: Text(context.t('Toque para baixar e instalar.', 'Tap to download and install.')),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => Navigator.of(context)
                    ..pop()
                    ..push(MaterialPageRoute<void>(builder: (_) => const TelaAtualizacao(instalarJa: true))),
                )
              else if (avisos.isEmpty)
                Recado(
                  icone: Icons.check_circle_outline_rounded,
                  texto: context.t('Tudo certo por aqui.', 'All good here.'),
                ),
              for (final aviso in avisos)
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 4),
                  leading: Icon(
                    switch (aviso) {
                      Aviso.semLancamentos => Icons.edit_calendar_outlined,
                      Aviso.planoAcabando => Icons.workspace_premium_outlined,
                      _ => Icons.trending_down_rounded,
                    },
                    color: switch (aviso) {
                      Aviso.semLancamentos || Aviso.planoAcabando => c.textoDestaque,
                      _ => c.vermelhoTexto,
                    },
                  ),
                  trailing: aviso == Aviso.planoAcabando
                      ? const Icon(Icons.chevron_right_rounded)
                      : null,
                  onTap: aviso == Aviso.planoAcabando
                      ? () => Navigator.of(context)
                          ..pop()
                          ..push(MaterialPageRoute<void>(builder: (_) => const TelaMinhaAssinatura()))
                      : null,
                  title: Text(switch (aviso) {
                    Aviso.planoAcabando => context.t(
                      'Seu plano PRO acaba em ${context.formatos.dataCompleta(context.repositorio.assinatura!.validaAte)}. '
                          'Toque para renovar.',
                      'Your PRO plan ends on ${context.formatos.dataCompleta(context.repositorio.assinatura!.validaAte)}. '
                          'Tap to renew.',
                    ),
                    Aviso.gastosAcimaDasReceitas => context.t(
                      'Suas despesas deste mês passaram das receitas.',
                      'This month you spent more than you earned.',
                    ),
                    Aviso.gastosAltos => context.t(
                      'Suas despesas já passam de 80% das receitas deste mês.',
                      'You have spent over 80% of this month\'s income.',
                    ),
                    Aviso.semLancamentos => context.t(
                      'Faz alguns dias que você não lança nada.',
                      'You have not added anything for a few days.',
                    ),
                  }),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

Object _primeiroErro(ParallelWaitError<dynamic, dynamic> erro) {
  final (a, b) = erro.errors as (AsyncError?, AsyncError?);
  return (a ?? b)!.error;
}

class Logotipo extends StatelessWidget {
  const Logotipo({super.key, required this.tamanho});
  final double tamanho;

  @override
  Widget build(BuildContext context) {
    final d = context.preferencias.destaque;
    return ExcludeSemantics(
      child: Container(
        width: tamanho,
        height: tamanho,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(tamanho * .27),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color.lerp(d.noClaro, d.noEscuro, .45)!, d.noClaro],
          ),
        ),
        child: Icon(Icons.bar_chart_rounded, color: Colors.white, size: tamanho * .66),
      ),
    );
  }
}

/// Mostra qual carteira está aberta e leva à troca.
class _CarteiraAberta extends StatelessWidget {
  const _CarteiraAberta({required this.carteira});
  final Carteira carteira;

  @override
  Widget build(BuildContext context) {
    final c = context.cores;
    return Align(
      alignment: Alignment.centerLeft,
      child: Material(
        color: c.destaqueSuave,
        shape: const StadiumBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute<void>(builder: (_) => const TelaMinhasCarteiras()),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(iconeDaCarteira(carteira.icone), size: 20),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    carteira.nome,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
                const SizedBox(width: 4),
                const Icon(Icons.keyboard_arrow_down_rounded, size: 20),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Saldo do mês, quanto mudou desde o mês anterior e a curva dos últimos meses.
class _Saldo extends StatelessWidget {
  const _Saldo({required this.meses});
  final List<ResumoMes> meses;

  @override
  Widget build(BuildContext context) {
    final c = context.cores;
    final f = context.formatos;
    final atual = meses.last;
    final anterior = meses[meses.length - 2];
    final variacao = f.variacao(anterior.saldo, atual.saldo);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: MergeSemantics(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      context.t('Saldo atual', 'Balance'),
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w500),
                    ),
                    const SizedBox(height: 2),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        f.dinheiro(atual.saldo),
                        style: TextStyle(
                          fontSize: 34,
                          height: 1.2,
                          fontWeight: FontWeight.w700,
                          color: atual.saldo < 0 ? c.vermelhoTexto : c.verdeTexto,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (variacao != null) ...[
              const SizedBox(width: 10),
              _Variacao(
                texto: variacao,
                subiu: atual.saldo >= anterior.saldo,
                mesAnterior: f.mesAno(anterior.mes).toLowerCase(),
              ),
            ],
          ],
        ),
        const SizedBox(height: 4),
        LinhaDoSaldo(meses: meses),
      ],
    );
  }
}

/// "↑ +12,4%". Tocar explica com qual mês está comparando.
class _Variacao extends StatelessWidget {
  const _Variacao({required this.texto, required this.subiu, required this.mesAnterior});
  final String texto;
  final bool subiu;
  final String mesAnterior;

  @override
  Widget build(BuildContext context) {
    final c = context.cores;
    final cor = subiu ? c.verdeTexto : c.vermelhoTexto;
    return Tooltip(
      message: context.t(
        'Saldo comparado com $mesAnterior',
        'Balance compared with $mesAnterior',
      ),
      triggerMode: TooltipTriggerMode.tap,
      child: Container(
        margin: const EdgeInsets.only(top: 4),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: ShapeDecoration(
          color: c.escuro
              ? Color.alphaBlend(cor.withValues(alpha: .22), c.fundo)
              : subiu
              ? const Color(0xFFD8F4C0)
              : c.faixaRosa,
          shape: const StadiumBorder(),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              subiu ? Icons.arrow_upward_rounded : Icons.arrow_downward_rounded,
              size: 16,
              color: cor,
            ),
            const SizedBox(width: 4),
            Text(
              texto,
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: cor),
            ),
          ],
        ),
      ),
    );
  }
}

class _LinhaResumo extends StatelessWidget {
  const _LinhaResumo({
    required this.icone,
    required this.cor,
    required this.nome,
    required this.valor,
  });

  final IconData icone;
  final Color cor;
  final String nome;
  final String valor;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 11),
    child: MergeSemantics(
      child: Row(
        children: [
          SizedBox(width: 46, child: Center(child: Icon(icone, size: 27, color: cor))),
          Text(nome, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
          const SizedBox(width: 8),
          Expanded(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerRight,
              child: Text(
                valor,
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}
