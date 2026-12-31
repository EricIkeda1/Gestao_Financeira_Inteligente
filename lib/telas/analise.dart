import 'package:material_ui/material_ui.dart';

import '../dados/modelos.dart';
import '../dados/recursos_pro.dart';
import '../escopo.dart';
import '../tema.dart';
import '../widgets/comuns.dart';
import '../widgets/filtros.dart';
import '../widgets/graficos.dart';
import '../widgets/icone_categoria.dart';
import 'automaticas.dart';
import 'recurso_pro.dart';

String _nomeDa(BuildContext context, String? id, String nome) =>
    id == null ? context.t('Sem categoria', 'No category') : nome;

/// Gastar mais é ruim; receber mais é bom.
Color _corDaMudanca(BuildContext context, Tipo tipo, int mudou) {
  final c = context.cores;
  if (mudou == 0) return c.textoSuave;
  return (mudou > 0) == (tipo == Tipo.receita) ? c.verdeTexto : c.vermelhoTexto;
}

Widget _soNoPro(BuildContext context, WidgetBuilder tela) => SoNoPro(
  icone: Icons.query_stats_rounded,
  nome: context.t('Relatórios avançados', 'Advanced reports'),
  texto: context.t(
    'Veja o que subiu e o que caiu em cada categoria, a média por mês e onde você mais gasta.',
    'See what went up and down in each category, the monthly average and where you spend most.',
  ),
  tela: tela,
);

typedef _Analise = ({AnaliseDeCategorias dados, Tipo tipo, bool anual});

/// Cada categoria comparada com o período anterior.
class TelaAnalise extends StatefulWidget {
  const TelaAnalise({super.key, this.mes, this.anual = false, this.tipo = Tipo.despesa});

  /// Sem ele, começa no mês atual.
  final DateTime? mes;
  final bool anual;
  final Tipo tipo;

  @override
  State<TelaAnalise> createState() => _TelaAnaliseState();
}

class _TelaAnaliseState extends State<TelaAnalise> {
  late DateTime _mes = widget.mes ?? inicioDoMes(context.agora);
  late bool _anual = widget.anual;
  late Tipo _tipo = widget.tipo;

  @override
  Widget build(BuildContext context) => _soNoPro(
    context,
    (context) => Scaffold(
      appBar: Cabecalho(titulo: context.t('Relatórios avançados', 'Advanced reports')),
      body: Coluna(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(margem, 4, margem, 24),
          children: [
            SeletorDePeriodo(
              periodo: (mes: _mes, anual: _anual),
              aoMudar: (p) => setState(() {
                _mes = p.mes;
                _anual = p.anual;
              }),
            ),
            const SizedBox(height: 14),
            Segmentado<Tipo>(
              opcoes: {
                Tipo.despesa: context.t('Despesas', 'Expenses'),
                Tipo.receita: context.t('Receitas', 'Income'),
              },
              escolhida: _tipo,
              aoEscolher: (t) => setState(() => _tipo = t),
            ),
            const SizedBox(height: 18),
            _carregar(context),
          ],
        ),
      ),
    ),
  );

  Widget _carregar(BuildContext context) {
    final (tipo, anual) = (_tipo, _anual);
    final mes = anual ? DateTime(_mes.year) : _mes;
    final repositorio = context.repositorio;
    final hoje = context.agora;
    return Carregador<_Analise>(
      chave: (tipo, mes, anual),
      buscar: () async => (
        dados: await repositorio.analisarCategorias(mes, tipo, meses: anual ? 12 : 1, hoje: hoje),
        tipo: tipo,
        anual: anual,
      ),
      construir: (context, analise) => _conteudo(context, analise),
    );
  }

  Widget _conteudo(BuildContext context, _Analise analise) {
    final c = context.cores;
    final f = context.formatos;
    final (:dados, :tipo, :anual) = analise;
    final categorias = dados.categorias;
    if (categorias.isEmpty) {
      return Recado(
        icone: Icons.query_stats_rounded,
        texto: context.t(
          'Nada lançado neste período nem no anterior.',
          'Nothing added in this period or the previous one.',
        ),
      );
    }
    int somar(int Function(CategoriaAnalisada) valor) =>
        categorias.fold(0, (s, x) => s + valor(x));
    final total = somar((x) => x.total);
    final ateHoje = somar((x) => x.ateHoje);
    final anterior = somar((x) => x.anterior);
    final variacao = f.variacao(anterior, ateHoje);
    final subiu = categorias.reduce((a, b) => b.mudou > a.mudou ? b : a);
    final caiu = categorias.reduce((a, b) => b.mudou < a.mudou ? b : a);
    final comparado = switch ((dados.parcial, anual)) {
      (true, true) => context.t(
        'Comparado com o ano anterior até este mesmo dia',
        'Compared with last year up to this same day',
      ),
      (true, false) => context.t(
        'Comparado com o mês anterior até este mesmo dia',
        'Compared with last month up to this same day',
      ),
      (false, true) => context.t('Comparado com o ano anterior', 'Compared with the previous year'),
      (false, false) => context.t(
        'Comparado com o mês anterior',
        'Compared with the previous month',
      ),
    };
    const titulo = TextStyle(fontSize: 16, fontWeight: FontWeight.w600);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          tipo == Tipo.despesa
              ? context.t('Total gasto', 'Total spent')
              : context.t('Total recebido', 'Total received'),
          style: TextStyle(color: c.textoSuave),
        ),
        DinheiroSuave(
          total,
          estilo: const TextStyle(fontSize: 28, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 2),
        Text(
          variacao == null
              ? context.t(
                  'Sem valores no período anterior para comparar',
                  'No amounts in the previous period to compare',
                )
              : '$variacao • $comparado',
          style: TextStyle(
            fontSize: 14,
            height: 1.35,
            color: variacao == null
                ? c.textoSuave
                : _corDaMudanca(context, tipo, ateHoje - anterior),
          ),
        ),
        if (variacao != null && (subiu.mudou > 0 || caiu.mudou < 0)) ...[
          const SizedBox(height: 18),
          Text(context.t('O que mais mudou', 'What changed the most'), style: titulo),
          const SizedBox(height: 8),
          if (subiu.mudou > 0) _Destaque(categoria: subiu, tipo: tipo),
          if (caiu.mudou < 0) _Destaque(categoria: caiu, tipo: tipo),
        ],
        const SizedBox(height: 18),
        Text(context.t('Por categoria', 'By category'), style: titulo),
        Text(
          context.t('Toque em uma para ver os detalhes.', 'Tap one to see the details.'),
          style: TextStyle(fontSize: 13, color: c.textoSuave),
        ),
        const SizedBox(height: 6),
        for (final x in categorias) _linha(context, x, total, tipo, anual),
      ],
    );
  }

  Widget _linha(BuildContext context, CategoriaAnalisada x, int total, Tipo tipo, bool anual) {
    final c = context.cores;
    final f = context.formatos;
    final variacao = f.variacao(x.anterior, x.ateHoje);
    return MergeSemantics(
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute<void>(
            builder: (_) => TelaAnaliseCategoria(
              id: x.id,
              nome: x.nome,
              icone: x.icone,
              tipo: tipo,
              mes: _mes,
              anual: anual,
            ),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Row(
            children: [
              IconeCategoria(icone: x.icone, tamanho: 40),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _nomeDa(context, x.id, x.nome),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      context.t(
                        '${f.porcentagem(x.total, total)} do total • ${x.quantidade}x',
                        '${f.porcentagem(x.total, total)} of total • ${x.quantidade}x',
                      ),
                      style: TextStyle(fontSize: 13, color: c.textoSuave),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    f.dinheiro(x.total),
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    variacao ?? context.t('novo', 'new'),
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: _corDaMudanca(context, tipo, x.mudou),
                    ),
                  ),
                ],
              ),
              Icon(Icons.chevron_right_rounded, color: c.textoSuave),
            ],
          ),
        ),
      ),
    );
  }
}

/// "Mercado: R$ 200,00 a mais"
class _Destaque extends StatelessWidget {
  const _Destaque({required this.categoria, required this.tipo});
  final CategoriaAnalisada categoria;
  final Tipo tipo;

  @override
  Widget build(BuildContext context) {
    final mudou = categoria.mudou;
    final cor = _corDaMudanca(context, tipo, mudou);
    final valor = context.formatos.dinheiro(mudou.abs());
    final nome = _nomeDa(context, categoria.id, categoria.nome);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          Icon(
            mudou > 0 ? Icons.trending_up_rounded : Icons.trending_down_rounded,
            color: cor,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              mudou > 0
                  ? context.t('$nome: $valor a mais', '$nome: $valor more')
                  : context.t('$nome: $valor a menos', '$nome: $valor less'),
              style: const TextStyle(fontWeight: FontWeight.w500),
            ),
          ),
        ],
      ),
    );
  }
}

/// Uma categoria por dentro: histórico, média, onde mais gastou e os maiores.
class TelaAnaliseCategoria extends StatelessWidget {
  const TelaAnaliseCategoria({
    super.key,
    required this.id,
    required this.nome,
    required this.icone,
    required this.tipo,
    required this.mes,
    required this.anual,
  });

  /// Nulo para o que está sem categoria.
  final String? id;
  final String nome;
  final String icone;
  final Tipo tipo;
  final DateTime mes;
  final bool anual;

  @override
  Widget build(BuildContext context) => _soNoPro(
    context,
    (context) => Scaffold(
      appBar: Cabecalho(titulo: _nomeDa(context, id, nome)),
      body: Coluna(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(margem, 4, margem, 24),
          children: [
            Carregador<DetalheDaCategoria>(
              chave: 0,
              buscar: () => context.repositorio.analisarCategoria(
                id,
                tipo,
                anual ? DateTime(mes.year) : mes,
                meses: anual ? 12 : 1,
              ),
              construir: _conteudo,
            ),
          ],
        ),
      ),
    ),
  );

  Widget _conteudo(BuildContext context, DetalheDaCategoria d) {
    final c = context.cores;
    final f = context.formatos;
    final cor = tipo == Tipo.receita ? c.verde : c.rosa;
    const titulo = TextStyle(fontSize: 16, fontWeight: FontWeight.w600);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            IconeCategoria(icone: icone, tamanho: 52),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    anual ? '${mes.year}' : f.mesAno(mes),
                    style: TextStyle(color: c.textoSuave),
                  ),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      f.dinheiro(d.total),
                      style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Totalzinho(
              nome: anual
                  ? context.t('Média por ano', 'Average per year')
                  : context.t('Média por mês', 'Average per month'),
              valor: f.dinheiro(d.media(context.agora, anual: anual)),
            ),
            const SizedBox(width: 10),
            Totalzinho(
              nome: context.t('Média por lançamento', 'Average per entry'),
              valor: f.dinheiro(d.quantidade == 0 ? 0 : (d.total / d.quantidade).round()),
            ),
          ],
        ),
        const SizedBox(height: 22),
        Text(
          anual
              ? context.t('Últimos 6 anos', 'Last 6 years')
              : context.t('Últimos 12 meses', 'Last 12 months'),
          style: titulo,
        ),
        const SizedBox(height: 12),
        BarrasMensais(
          meses: [
            for (final h in d.historico) ResumoMes(mes: h.mes, receitas: h.total, despesas: 0),
          ],
          porAno: anual,
          realcarUltimo: true,
          series: [
            SerieDeBarras(nome: _nomeDa(context, id, nome), cor: cor, valor: (m) => m.receitas),
          ],
        ),
        if (d.descricoes.isNotEmpty) ...[
          const SizedBox(height: 22),
          Text(
            tipo == Tipo.despesa
                ? context.t('Onde você mais gastou', 'Where you spent the most')
                : context.t('De onde mais veio', 'Where most came from'),
            style: titulo,
          ),
          const SizedBox(height: 4),
          for (final x in d.descricoes)
            _Linha(
              nome: x.descricao,
              detalhe: x.vezes == 1
                  ? context.t('1 lançamento', '1 entry')
                  : context.t('${x.vezes} lançamentos', '${x.vezes} entries'),
              centavos: x.centavos,
            ),
        ],
        if (d.maiores.isNotEmpty) ...[
          const SizedBox(height: 22),
          Text(context.t('Maiores lançamentos', 'Largest entries'), style: titulo),
          const SizedBox(height: 4),
          for (final x in d.maiores)
            _Linha(
              nome: x.descricao.isEmpty
                  ? context.t('Sem descrição', 'No description')
                  : x.descricao,
              detalhe: f.dataCompleta(x.quando),
              centavos: x.centavos,
            ),
        ],
      ],
    );
  }
}

class _Linha extends StatelessWidget {
  const _Linha({required this.nome, required this.detalhe, required this.centavos});
  final String nome;
  final String detalhe;
  final int centavos;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  nome,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w500),
                ),
                Text(
                  detalhe,
                  style: TextStyle(fontSize: 13, color: context.cores.textoSuave),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            context.formatos.dinheiro(centavos),
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
        ],
      ),
    ),
  );
}
