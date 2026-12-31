import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../avisos.dart';
import '../dados/modelos.dart';
import '../dados/pro.dart';
import '../escopo.dart';
import '../tema.dart';
import '../widgets/comuns.dart';
import '../widgets/linha_movimento.dart';
import 'formulario.dart';
import 'minhas_carteiras.dart';

typedef _Dados = ({
  ResumoMes resumo,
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
    final (resumo, ultimos) = await (
      repo.evolucao(mes, 1),
      repo.movimentos(FiltroMovimentos(mes: mes), limite: 5),
    ).wait.onError<ParallelWaitError>((erro, _) => throw _primeiroErro(erro));

    // No mês atual, que é o mais visto, os avisos usam o que já foi buscado.
    final noMesAtual = mes == atual;
    final recente = noMesAtual && ultimos.isNotEmpty
        ? ultimos
        : await repo.movimentos(const FiltroMovimentos(), limite: 1);
    return (
      resumo: resumo.single,
      ultimos: ultimos,
      mesAtual: noMesAtual ? resumo.single : (await repo.evolucao(atual, 1)).single,
      ultimoLancamento: recente.firstOrNull?.quando,
    );
  }

  @override
  Widget build(BuildContext context) => SafeArea(
    bottom: false,
    child: Coluna(
      child: RefreshIndicator(
        onRefresh: () async {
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
    final avisos = calcularAvisos(
      mesAtual: dados.mesAtual,
      ultimoLancamento: dados.ultimoLancamento,
      agora: context.agora,
      avisarGastos: p.avisarGastos,
      avisarSemLancamentos: p.avisarSemLancamentos,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Logotipo(tamanho: 44),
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
            IconButton(
              tooltip: context.t('Avisos', 'Alerts'),
              icon: Badge(
                isLabelVisible: avisos.isNotEmpty,
                backgroundColor: c.rosa,
                textColor: Cores.sobreVivo,
                label: Text('${avisos.length}'),
                child: const Icon(Icons.notifications_none_rounded, size: 28),
              ),
              onPressed: () => _mostrarAvisos(context, avisos),
            ),
          ],
        ),
        const SizedBox(height: 20),
        ListenableBuilder(
          listenable: context.sessao,
          builder: (context, _) => Text(
            '${context.t('Olá', 'Hi')}, ${context.sessao.primeiroNome}! 👋',
            style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          context.t(
            'Acompanhe suas finanças e mantenha o controle do seu dinheiro.',
            'Track your finances and stay in control of your money.',
          ),
          style: TextStyle(color: c.textoSuave, height: 1.35),
        ),
        if (context.repositorio.carteiras.length > 1) ...[
          const SizedBox(height: 12),
          _CarteiraAberta(carteira: context.repositorio.carteira!),
        ],
        const SizedBox(height: 16),
        SeletorDeMes(mes: mes, aoMudar: aoMudarMes),
        const SizedBox(height: 14),
        _LinhaResumo(
          icone: Icons.arrow_upward_rounded,
          corIcone: c.verde,
          faixa: c.faixaVerde,
          nome: context.t('Receitas', 'Income'),
          valor: f.dinheiro(dados.resumo.receitas),
        ),
        _LinhaResumo(
          icone: Icons.arrow_downward_rounded,
          corIcone: c.rosa,
          faixa: c.escuro ? Colors.transparent : c.faixaRosa,
          nome: context.t('Despesas', 'Expenses'),
          valor: f.dinheiro(dados.resumo.despesas),
        ),
        if (c.escuro) const Divider(indent: 8, endIndent: 8),
        _LinhaResumo(
          icone: Icons.drag_handle_rounded,
          corIcone: c.escuro ? c.destaque : Color.lerp(c.destaque, Colors.white, .55)!,
          faixa: c.faixaDestaque,
          nome: context.t('Saldo atual', 'Balance'),
          valor: f.dinheiro(dados.resumo.saldo),
          corValor: dados.resumo.saldo < 0 ? c.vermelhoTexto : c.verdeTexto,
        ),
        const SizedBox(height: 18),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _Atalho(
              icone: Icons.add_rounded,
              cor: c.verde,
              nome: context.t('Receita', 'Income'),
              aoTocar: () => abrirFormulario(context, Tipo.receita),
            ),
            _Atalho(
              icone: Icons.remove_rounded,
              cor: c.rosa,
              nome: context.t('Despesa', 'Expense'),
              aoTocar: () => abrirFormulario(context, Tipo.despesa),
            ),
            _Atalho(
              icone: Icons.format_list_bulleted_rounded,
              nome: context.t('Movimentos', 'Entries'),
              aoTocar: () => aoAbrirAba(1),
            ),
            _Atalho(
              icone: Icons.bar_chart_rounded,
              nome: context.t('Relatórios', 'Reports'),
              aoTocar: () => aoAbrirAba(2),
            ),
          ],
        ),
        const SizedBox(height: 18),
        Row(
          children: [
            Expanded(
              child: Text(
                context.t('Últimos movimentos', 'Latest entries'),
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
              ),
            ),
            TextButton(
              onPressed: () => aoAbrirAba(1),
              child: Text(
                context.t('Ver todos', 'See all'),
                style: TextStyle(fontWeight: FontWeight.w600, color: c.textoDestaque),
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
          for (final m in dados.ultimos) LinhaMovimento(movimento: m, mostrarDia: true),
      ],
    );
  }

  void _mostrarAvisos(BuildContext context, List<Aviso> avisos) {
    final c = context.cores;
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
              if (avisos.isEmpty)
                Recado(
                  icone: Icons.check_circle_outline_rounded,
                  texto: context.t('Tudo certo por aqui.', 'All good here.'),
                ),
              for (final aviso in avisos)
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 4),
                  leading: Icon(
                    aviso == Aviso.semLancamentos
                        ? Icons.edit_calendar_outlined
                        : Icons.trending_down_rounded,
                    color: aviso == Aviso.semLancamentos ? c.textoDestaque : c.vermelhoTexto,
                  ),
                  title: Text(switch (aviso) {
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

class _LinhaResumo extends StatelessWidget {
  const _LinhaResumo({
    required this.icone,
    required this.corIcone,
    required this.faixa,
    required this.nome,
    required this.valor,
    this.corValor,
  });

  final IconData icone;
  final Color corIcone;
  final Color faixa;
  final String nome;
  final String valor;
  final Color? corValor;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.symmetric(vertical: 3),
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
    decoration: BoxDecoration(color: faixa, borderRadius: BorderRadius.circular(10)),
    child: MergeSemantics(
      child: Row(
        children: [
          CircleAvatar(
            radius: 13,
            backgroundColor: corIcone,
            foregroundColor: Cores.sobreVivo,
            child: Icon(icone, size: 18),
          ),
          const SizedBox(width: 12),
          Text(nome, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w500)),
          const SizedBox(width: 8),
          Expanded(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerRight,
              child: Text(
                valor,
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: corValor),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

class _Atalho extends StatelessWidget {
  const _Atalho({required this.icone, required this.nome, required this.aoTocar, this.cor});

  final IconData icone;
  final String nome;
  final VoidCallback aoTocar;
  final Color? cor;

  @override
  Widget build(BuildContext context) {
    final c = context.cores;
    final fundo = cor ?? (c.escuro ? c.destaque : Color.lerp(c.destaque, Colors.white, .68)!);
    return Expanded(
      child: Semantics(
        button: true,
        label: nome,
        excludeSemantics: true,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: aoTocar,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Column(
              children: [
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(color: fundo, borderRadius: BorderRadius.circular(16)),
                  child: Icon(icone, size: 28, color: Cores.sobreVivo),
                ),
                const SizedBox(height: 8),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    nome,
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
