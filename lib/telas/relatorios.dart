import 'package:material_ui/material_ui.dart';

import '../dados/modelos.dart';
import '../escopo.dart';
import '../tema.dart';
import '../widgets/comuns.dart';
import '../widgets/graficos.dart';
import '../widgets/icone_categoria.dart';

enum _Visao { geral, categorias, evolucao }

class TelaRelatorios extends StatefulWidget {
  const TelaRelatorios({
    super.key,
    required this.mes,
    required this.aoMudarMes,
    required this.aoVoltar,
  });

  final DateTime mes;
  final ValueChanged<DateTime> aoMudarMes;
  final VoidCallback aoVoltar;

  @override
  State<TelaRelatorios> createState() => _TelaRelatoriosState();
}

class _TelaRelatoriosState extends State<TelaRelatorios> {
  _Visao _visao = _Visao.geral;
  bool _anual = false;
  Tipo _tipo = Tipo.despesa;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: Cabecalho(titulo: context.t('Relatórios', 'Reports'), aoVoltar: widget.aoVoltar),
    body: Coluna(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(margem, 4, margem, 24),
        children: [
          Capsulas<_Visao>(
            opcoes: {
              _Visao.geral: context.t('Geral', 'Overview'),
              _Visao.categorias: context.t('Categorias', 'Categories'),
              _Visao.evolucao: context.t('Evolução', 'Trend'),
            },
            escolhida: _visao,
            aoEscolher: (v) => setState(() => _visao = v),
          ),
          const SizedBox(height: 14),
          Capsulas<bool>(
            opcoes: {
              false: context.t('Mensal', 'Monthly'),
              true: context.t('Anual', 'Yearly'),
            },
            escolhida: _anual,
            aoEscolher: (v) => setState(() => _anual = v),
          ),
          const SizedBox(height: 14),
          if (_anual)
            _SeletorDeAno(
              ano: widget.mes.year,
              aoMudar: (ano) => widget.aoMudarMes(DateTime(ano, widget.mes.month)),
            )
          else
            SeletorDeMes(mes: widget.mes, aoMudar: widget.aoMudarMes, setas: false),
          const SizedBox(height: 18),
          switch (_visao) {
            // Dois anos, para comparar o escolhido com o anterior.
            _Visao.geral when _anual => Carregador<List<ResumoMes>>(
              key: const ValueKey('geral-ano'),
              chave: widget.mes.year,
              buscar: () => context.repositorio.evolucao(DateTime(widget.mes.year, 12), 24),
              construir: _geralDoAno,
            ),
            _Visao.evolucao when _anual => Carregador<List<ResumoMes>>(
              key: const ValueKey('evolucao-ano'),
              chave: widget.mes.year,
              buscar: () => context.repositorio.evolucaoAnual(widget.mes.year, 5),
              construir: _evolucao,
            ),
            _Visao.geral => Carregador<List<ResumoMes>>(
              key: const ValueKey('geral'),
              chave: widget.mes,
              buscar: () => context.repositorio.evolucao(widget.mes, 5),
              construir: _geral,
            ),
            _Visao.categorias => _categorias(context),
            _Visao.evolucao => Carregador<List<ResumoMes>>(
              key: const ValueKey('evolucao'),
              chave: widget.mes,
              buscar: () => context.repositorio.evolucao(widget.mes, 6),
              construir: _evolucao,
            ),
          },
        ],
      ),
    ),
  );

  Widget _geral(BuildContext context, List<ResumoMes> meses) {
    final c = context.cores;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _RoscaComLegenda(resumo: meses.last),
        const SizedBox(height: 24),
        _Subtitulo(
          context.t('Evolução mensal', 'Monthly trend'),
          context.t('Receitas dos últimos 5 meses', 'Income over the last 5 months'),
        ),
        const SizedBox(height: 12),
        BarrasMensais(
          meses: meses,
          series: [
            SerieDeBarras(
              nome: context.t('Receitas', 'Income'),
              cor: c.barraGrafico,
              valor: (m) => m.receitas,
            ),
          ],
        ),
      ],
    );
  }

  Widget _geralDoAno(BuildContext context, List<ResumoMes> doisAnos) {
    final c = context.cores;
    final f = context.formatos;
    ResumoMes somar(Iterable<ResumoMes> meses) => ResumoMes(
      mes: meses.first.mes,
      receitas: meses.fold(0, (s, m) => s + m.receitas),
      despesas: meses.fold(0, (s, m) => s + m.despesas),
    );
    final anterior = somar(doisAnos.take(12));
    final meses = doisAnos.skip(12).toList();
    final ano = somar(meses);
    // No ano atual, os meses que ainda não chegaram não entram na média.
    final hoje = context.agora;
    final decorridos = ano.mes.year == hoje.year ? hoje.month : 12;
    final variacao = f.variacao(anterior.saldo, ano.saldo);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _RoscaComLegenda(resumo: ano),
        const SizedBox(height: 18),
        _LinhaDoAno(
          nome: context.t('Saldo do ano', 'Balance for the year'),
          valor: f.dinheiro(ano.saldo),
          cor: ano.saldo < 0 ? c.vermelhoTexto : c.verdeTexto,
          detalhe: variacao == null
              ? null
              : context.t(
                  '$variacao em relação a ${anterior.mes.year}',
                  '$variacao compared with ${anterior.mes.year}',
                ),
        ),
        const Divider(),
        _LinhaDoAno(
          nome: context.t('Média de receitas por mês', 'Average monthly income'),
          valor: f.dinheiro((ano.receitas / decorridos).round()),
        ),
        const Divider(),
        _LinhaDoAno(
          nome: context.t('Média de despesas por mês', 'Average monthly expenses'),
          valor: f.dinheiro((ano.despesas / decorridos).round()),
        ),
        const SizedBox(height: 24),
        _Subtitulo(
          context.t('Mês a mês', 'Month by month'),
          context.t(
            'Receitas e despesas de ${ano.mes.year}',
            'Income and expenses in ${ano.mes.year}',
          ),
        ),
        const SizedBox(height: 12),
        BarrasMensais(
          meses: meses,
          series: [
            SerieDeBarras(
              nome: context.t('Receitas', 'Income'),
              cor: c.verde,
              valor: (m) => m.receitas,
            ),
            SerieDeBarras(
              nome: context.t('Despesas', 'Expenses'),
              cor: c.rosa,
              valor: (m) => m.despesas,
            ),
          ],
        ),
      ],
    );
  }

  Widget _categorias(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Capsulas<Tipo>(
        opcoes: {
          Tipo.despesa: context.t('Despesas', 'Expenses'),
          Tipo.receita: context.t('Receitas', 'Income'),
        },
        escolhida: _tipo,
        aoEscolher: (t) => setState(() => _tipo = t),
      ),
      const SizedBox(height: 12),
      Carregador<List<TotalCategoria>>(
        key: ValueKey((_tipo, _anual)),
        chave: _anual ? widget.mes.year : widget.mes,
        buscar: () => _anual
            ? context.repositorio.porCategoria(DateTime(widget.mes.year), _tipo, meses: 12)
            : context.repositorio.porCategoria(widget.mes, _tipo),
        construir: (context, totais) {
          if (totais.isEmpty) {
            return Recado(
              icone: Icons.pie_chart_outline_rounded,
              texto: _anual
                  ? context.t('Nada lançado neste ano.', 'Nothing added this year.')
                  : context.t('Nada lançado neste mês.', 'Nothing added this month.'),
            );
          }
          final soma = totais.fold(0, (s, t) => s + t.centavos);
          return Column(
            children: [
              for (final t in totais)
                _BarraDaCategoria(
                  total: t,
                  soma: soma,
                  maior: totais.first.centavos,
                  cor: _tipo == Tipo.receita ? context.cores.verde : context.cores.rosa,
                ),
            ],
          );
        },
      ),
    ],
  );

  Widget _evolucao(BuildContext context, List<ResumoMes> meses) {
    final c = context.cores;
    final f = context.formatos;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Subtitulo(
          context.t('Receitas e despesas', 'Income and expenses'),
          _anual
              ? context.t('Últimos 5 anos', 'Last 5 years')
              : context.t('Últimos 6 meses', 'Last 6 months'),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 18,
          children: [
            _Ponto(cor: c.verde, nome: context.t('Receitas', 'Income')),
            _Ponto(cor: c.rosa, nome: context.t('Despesas', 'Expenses')),
          ],
        ),
        const SizedBox(height: 12),
        BarrasMensais(
          meses: meses,
          altura: 210,
          porAno: _anual,
          series: [
            SerieDeBarras(
              nome: context.t('Receitas', 'Income'),
              cor: c.verde,
              valor: (m) => m.receitas,
            ),
            SerieDeBarras(
              nome: context.t('Despesas', 'Expenses'),
              cor: c.rosa,
              valor: (m) => m.despesas,
            ),
          ],
        ),
        const SizedBox(height: 20),
        Text(
          _anual
              ? context.t('Saldo de cada ano', 'Balance by year')
              : context.t('Saldo de cada mês', 'Balance by month'),
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 6),
        for (final m in meses.reversed) ...[
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Row(
              children: [
                Expanded(child: Text(_anual ? '${m.mes.year}' : f.mesAno(m.mes))),
                Text(
                  f.dinheiro(m.saldo),
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: m.saldo < 0 ? c.vermelhoTexto : c.verdeTexto,
                  ),
                ),
              ],
            ),
          ),
          const Divider(),
        ],
      ],
    );
  }
}

/// "‹ 2025 ›"
class _SeletorDeAno extends StatelessWidget {
  const _SeletorDeAno({required this.ano, required this.aoMudar});
  final int ano;
  final ValueChanged<int> aoMudar;

  @override
  Widget build(BuildContext context) {
    final c = context.cores;
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        IconButton(
          icon: const Icon(Icons.chevron_left_rounded, size: 30),
          tooltip: context.t('Ano anterior', 'Previous year'),
          onPressed: ano > 2000 ? () => aoMudar(ano - 1) : null,
        ),
        Container(
          width: 150,
          constraints: const BoxConstraints(minHeight: 46),
          alignment: Alignment.center,
          decoration: ShapeDecoration(
            color: c.barra,
            shape: StadiumBorder(side: BorderSide(color: c.linha)),
          ),
          child: Text(
            '$ano',
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
          ),
        ),
        IconButton(
          icon: const Icon(Icons.chevron_right_rounded, size: 30),
          tooltip: context.t('Próximo ano', 'Next year'),
          onPressed: ano < 2099 ? () => aoMudar(ano + 1) : null,
        ),
      ],
    );
  }
}

class _RoscaComLegenda extends StatelessWidget {
  const _RoscaComLegenda({required this.resumo});
  final ResumoMes resumo;

  @override
  Widget build(BuildContext context) {
    final c = context.cores;
    final f = context.formatos;
    return Row(
      children: [
        Flexible(
          flex: 5,
          child: FittedBox(child: Rosca(resumo: resumo)),
        ),
        const SizedBox(width: 20),
        Flexible(
          flex: 4,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _Legenda(
                cor: c.verde,
                nome: context.t('Receitas', 'Income'),
                valor: f.dinheiro(resumo.receitas),
                parte: f.porcentagem(resumo.receitas, resumo.total),
              ),
              const SizedBox(height: 14),
              _Legenda(
                cor: c.rosa,
                nome: context.t('Despesas', 'Expenses'),
                valor: f.dinheiro(resumo.despesas),
                parte: f.porcentagem(resumo.despesas, resumo.total),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _LinhaDoAno extends StatelessWidget {
  const _LinhaDoAno({required this.nome, required this.valor, this.detalhe, this.cor});
  final String nome;
  final String valor;
  final String? detalhe;
  final Color? cor;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 11),
      child: Row(
        children: [
          Expanded(
            flex: 3,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(nome),
                if (detalhe case final detalhe?)
                  Text(
                    detalhe,
                    style: TextStyle(fontSize: 13, color: context.cores.textoSuave),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            flex: 2,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerRight,
              child: Text(valor, style: TextStyle(fontWeight: FontWeight.w700, color: cor)),
            ),
          ),
        ],
      ),
    ),
  );
}

class _Subtitulo extends StatelessWidget {
  const _Subtitulo(this.titulo, this.detalhe);
  final String titulo;
  final String detalhe;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(titulo, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
      const SizedBox(height: 2),
      Text(detalhe, style: TextStyle(fontSize: 13, color: context.cores.textoSuave)),
    ],
  );
}

class _Ponto extends StatelessWidget {
  const _Ponto({required this.cor, required this.nome});
  final Color cor;
  final String nome;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      CircleAvatar(radius: 6, backgroundColor: cor),
      const SizedBox(width: 8),
      Flexible(
        child: Text(nome, style: const TextStyle(fontWeight: FontWeight.w500)),
      ),
    ],
  );
}

class _Legenda extends StatelessWidget {
  const _Legenda({required this.cor, required this.nome, required this.valor, required this.parte});

  final Color cor;
  final String nome;
  final String valor;
  final String parte;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _Ponto(cor: cor, nome: nome),
        Padding(
          padding: const EdgeInsets.only(left: 20, top: 2),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(valor, style: const TextStyle(fontWeight: FontWeight.w600)),
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(left: 20, top: 2),
          child: Text('($parte)', style: TextStyle(color: context.cores.textoSuave)),
        ),
      ],
    ),
  );
}

class _BarraDaCategoria extends StatelessWidget {
  const _BarraDaCategoria({
    required this.total,
    required this.soma,
    required this.maior,
    required this.cor,
  });

  final TotalCategoria total;
  final int soma;
  final int maior;
  final Color cor;

  @override
  Widget build(BuildContext context) {
    final c = context.cores;
    final f = context.formatos;
    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          children: [
            IconeCategoria(icone: total.icone, tamanho: 40),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          total.id == null ? context.t('Sem categoria', 'No category') : total.nome,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        f.dinheiro(total.centavos),
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      SizedBox(
                        width: 58,
                        child: Text(
                          f.porcentagem(total.centavos, soma),
                          textAlign: TextAlign.right,
                          style: TextStyle(fontSize: 13, color: c.textoSuave),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 7),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: total.centavos / maior,
                      minHeight: 8,
                      color: cor,
                      backgroundColor: c.campo,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
