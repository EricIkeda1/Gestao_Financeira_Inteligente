import 'package:material_ui/material_ui.dart';

import '../dados/modelos.dart';
import '../escopo.dart';
import '../tema.dart';
import '../widgets/comuns.dart';
import '../widgets/filtros.dart';
import '../widgets/graficos.dart';
import '../widgets/icone_categoria.dart';
import '../widgets/itens_opcoes.dart';
import '../widgets/transicoes.dart';
import 'analise.dart';

enum _Visao { geral, categorias, evolucao }

typedef _Periodos = ({List<ResumoMes> lista, bool anual});
typedef _Categorias = ({List<TotalCategoria> lista, Tipo tipo, DateTime mes, bool anual});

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
          AbasDeTexto<_Visao>(
            opcoes: {
              _Visao.geral: context.t('Geral', 'Overview'),
              _Visao.categorias: context.t('Categorias', 'Categories'),
              _Visao.evolucao: context.t('Evolução', 'Trend'),
            },
            escolhida: _visao,
            aoEscolher: (v) => setState(() => _visao = v),
          ),
          const SizedBox(height: 14),
          SeletorDePeriodo(
            periodo: (mes: widget.mes, anual: _anual),
            aoMudar: (p) {
              setState(() => _anual = p.anual);
              widget.aoMudarMes(p.mes);
            },
          ),
          const SizedBox(height: 18),
          TrocaSuave(
            child: KeyedSubtree(
              key: ValueKey(_visao),
              child: switch (_visao) {
                _Visao.geral => _carregar(5, _geral),
                _Visao.categorias => _categorias(context),
                _Visao.evolucao => _carregar(6, _evolucao),
              },
            ),
          ),
        ],
      ),
    ),
  );

  /// Os últimos meses ou anos, terminando no escolhido. Trocar de período não
  /// refaz a tela: as barras e os valores caminham até os novos.
  Widget _carregar(int quantos, Widget Function(BuildContext, _Periodos) construir) {
    final (mes, anual) = (widget.mes, _anual);
    final repositorio = context.repositorio;
    return Carregador<_Periodos>(
      chave: (anual ? DateTime(mes.year) : mes, anual),
      buscar: () async => (
        anual: anual,
        lista: anual
            ? await repositorio.evolucaoAnual(mes.year, quantos)
            : await repositorio.evolucao(mes, quantos),
      ),
      construir: construir,
    );
  }

  Widget _geral(BuildContext context, _Periodos periodos) {
    final c = context.cores;
    final f = context.formatos;
    final (:lista, :anual) = periodos;
    final atual = lista.last;
    final anterior = lista[lista.length - 2];
    final nomeDoAnterior = anual
        ? '${anterior.mes.year}'
        : f.mesAno(anterior.mes).toLowerCase();
    final variacao = f.variacao(anterior.saldo, atual.saldo);
    // No ano atual, os meses que ainda não chegaram não entram na média.
    final hoje = context.agora;
    final meses = atual.mes.year == hoje.year ? hoje.month : 12;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _RoscaComLegenda(resumo: atual),
        const SizedBox(height: 18),
        _LinhaDeResumo(
          nome: anual
              ? context.t('Saldo do ano', 'Balance for the year')
              : context.t('Saldo do mês', 'Balance for the month'),
          centavos: atual.saldo,
          cor: atual.saldo < 0 ? c.vermelhoTexto : c.verdeTexto,
          detalhe: variacao == null
              ? null
              : context.t(
                  '$variacao em relação a $nomeDoAnterior',
                  '$variacao compared with $nomeDoAnterior',
                ),
        ),
        AnimatedSize(
          duration: duracaoPara(context),
          curve: Curves.easeInOutCubic,
          alignment: Alignment.topCenter,
          child: !anual
              ? const SizedBox(width: double.infinity)
              : Column(
                  children: [
                    const Divider(),
                    _LinhaDeResumo(
                      nome: context.t('Média de receitas por mês', 'Average monthly income'),
                      centavos: (atual.receitas / meses).round(),
                    ),
                    const Divider(),
                    _LinhaDeResumo(
                      nome: context.t('Média de despesas por mês', 'Average monthly expenses'),
                      centavos: (atual.despesas / meses).round(),
                    ),
                  ],
                ),
        ),
        const SizedBox(height: 24),
        _Subtitulo(
          anual
              ? context.t('Evolução anual', 'Yearly trend')
              : context.t('Evolução mensal', 'Monthly trend'),
          anual
              ? context.t('Receitas dos últimos 5 anos', 'Income over the last 5 years')
              : context.t('Receitas dos últimos 5 meses', 'Income over the last 5 months'),
        ),
        const SizedBox(height: 12),
        BarrasMensais(
          meses: lista,
          porAno: anual,
          realcarUltimo: true,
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

  Widget _categorias(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Segmentado<Tipo>(
        opcoes: {
          Tipo.despesa: context.t('Despesas', 'Expenses'),
          Tipo.receita: context.t('Receitas', 'Income'),
        },
        escolhida: _tipo,
        aoEscolher: (t) => setState(() => _tipo = t),
      ),
      const SizedBox(height: 12),
      _carregarCategorias(),
    ],
  );

  Widget _carregarCategorias() {
    final (tipo, anual) = (_tipo, _anual);
    final repositorio = context.repositorio;
    final mes = anual ? DateTime(widget.mes.year) : widget.mes;
    return Carregador<_Categorias>(
      chave: (tipo, mes, anual),
      buscar: () async => (
        lista: await repositorio.porCategoria(mes, tipo, meses: anual ? 12 : 1),
        tipo: tipo,
        mes: mes,
        anual: anual,
      ),
      construir: (context, dados) => TrocaSuave(
        child: KeyedSubtree(
          key: ValueKey((dados.tipo, dados.mes, dados.anual)),
          child: _listaDeCategorias(context, dados),
        ),
      ),
    );
  }

  void _abrir(Widget tela) =>
      Navigator.push(context, MaterialPageRoute<void>(builder: (_) => tela));

  Widget _listaDeCategorias(BuildContext context, _Categorias dados) {
    final totais = dados.lista;
    if (totais.isEmpty) {
      return Recado(
        icone: Icons.pie_chart_outline_rounded,
        texto: dados.anual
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
            cor: dados.tipo == Tipo.receita ? context.cores.verde : context.cores.rosa,
            aoTocar: () => _abrir(
              TelaAnaliseCategoria(
                id: t.id,
                nome: t.nome,
                icone: t.icone,
                tipo: dados.tipo,
                mes: widget.mes,
                anual: dados.anual,
              ),
            ),
          ),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(50)),
          onPressed: () => _abrir(
            TelaAnalise(mes: widget.mes, anual: dados.anual, tipo: dados.tipo),
          ),
          icon: const Icon(Icons.query_stats_rounded),
          label: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(child: Text(context.t('Relatório avançado', 'Advanced report'))),
              if (!context.repositorio.temPro) ...[const SizedBox(width: 10), const Selo('PRO')],
            ],
          ),
        ),
      ],
    );
  }

  Widget _evolucao(BuildContext context, _Periodos periodos) {
    final c = context.cores;
    final f = context.formatos;
    final (lista: meses, :anual) = periodos;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Subtitulo(
          context.t('Receitas e despesas', 'Income and expenses'),
          anual
              ? context.t('Últimos 6 anos', 'Last 6 years')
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
          porAno: anual,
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
          anual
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
                Expanded(child: Text(anual ? '${m.mes.year}' : f.mesAno(m.mes))),
                DinheiroSuave(
                  m.saldo,
                  estilo: TextStyle(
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
                centavos: resumo.receitas,
                parte: f.porcentagem(resumo.receitas, resumo.total),
              ),
              const SizedBox(height: 14),
              _Legenda(
                cor: c.rosa,
                nome: context.t('Despesas', 'Expenses'),
                centavos: resumo.despesas,
                parte: f.porcentagem(resumo.despesas, resumo.total),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _LinhaDeResumo extends StatelessWidget {
  const _LinhaDeResumo({required this.nome, required this.centavos, this.detalhe, this.cor});
  final String nome;
  final int centavos;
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
              child: DinheiroSuave(
                centavos,
                estilo: TextStyle(fontWeight: FontWeight.w700, color: cor),
              ),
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
  const _Legenda({
    required this.cor,
    required this.nome,
    required this.centavos,
    required this.parte,
  });

  final Color cor;
  final String nome;
  final int centavos;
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
            child: DinheiroSuave(centavos, estilo: const TextStyle(fontWeight: FontWeight.w600)),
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
    required this.aoTocar,
  });

  final VoidCallback aoTocar;
  final TotalCategoria total;
  final int soma;
  final int maior;
  final Color cor;

  @override
  Widget build(BuildContext context) {
    final c = context.cores;
    final f = context.formatos;
    return MergeSemantics(
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: aoTocar,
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
                      child: NumeroSuave(
                        valor: total.centavos / maior,
                        construir: (context, parte) => LinearProgressIndicator(
                          value: parte,
                          minHeight: 8,
                          color: cor,
                          backgroundColor: c.campo,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
