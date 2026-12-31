import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../dados/modelos.dart';
import '../dados/repositorio.dart';
import '../escopo.dart';
import '../tema.dart';
import '../widgets/comuns.dart';
import '../widgets/icone_categoria.dart';
import '../widgets/linha_movimento.dart';

const _pagina = 50;

class TelaMovimentos extends StatefulWidget {
  const TelaMovimentos({super.key, required this.aoVoltar});
  final VoidCallback aoVoltar;

  @override
  State<TelaMovimentos> createState() => _TelaMovimentosState();
}

class _TelaMovimentosState extends State<TelaMovimentos> {
  Repositorio? _repositorio;
  final _campoBusca = TextEditingController();
  Timer? _espera;

  Tipo? _tipo;
  DateTime? _mes;
  String? _categoriaId;
  bool _buscando = false;

  List<Movimento> _itens = const [];
  bool _temMais = false;
  bool _carregando = true;
  Object? _erro;
  int _pedido = 0;

  /// Escondida atrás de outra aba ou tela, só recarrega quando voltar a aparecer.
  bool _visivel = false;
  bool _desatualizado = true;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _repositorio ??= context.repositorio..addListener(_aoMudarDados);
    _visivel = TickerMode.valuesOf(context).enabled;
    if (_visivel && _desatualizado) _recarregar();
  }

  void _aoMudarDados() {
    _desatualizado = true;
    if (_visivel) _recarregar();
  }

  @override
  void dispose() {
    _repositorio?.removeListener(_aoMudarDados);
    _espera?.cancel();
    _campoBusca.dispose();
    super.dispose();
  }

  FiltroMovimentos get _filtro => FiltroMovimentos(
    tipo: _tipo,
    mes: _mes,
    categoriaId: _categoriaId,
    busca: _buscando ? _campoBusca.text : '',
  );

  /// Relê do início, mantendo a quantidade já aberta na tela.
  void _recarregar() {
    _desatualizado = false;
    unawaited(_buscar(limite: _itens.length > _pagina ? _itens.length : _pagina, doInicio: true));
  }

  Future<void> _buscar({required int limite, required bool doInicio}) async {
    final pedido = ++_pedido;
    setState(() {
      _carregando = true;
      _erro = null;
    });
    try {
      // Pede um a mais para saber se ainda há o que carregar.
      final novos = await _repositorio!.movimentos(
        _filtro,
        limite: limite + 1,
        pular: doInicio ? 0 : _itens.length,
      );
      if (!mounted || pedido != _pedido) return;
      setState(() {
        _itens = [if (!doInicio) ..._itens, ...novos.take(limite)];
        _temMais = novos.length > limite;
        _carregando = false;
      });
    } catch (erro) {
      if (!mounted || pedido != _pedido) return;
      setState(() {
        _erro = erro;
        _carregando = false;
      });
    }
  }

  void _mudarFiltro(VoidCallback mudanca) {
    setState(() {
      mudanca();
      _itens = const [];
      _temMais = false;
    });
    _recarregar();
  }

  void _aoDigitar(String _) {
    _espera?.cancel();
    _espera = Timer(const Duration(milliseconds: 350), () => _mudarFiltro(() {}));
  }

  @override
  Widget build(BuildContext context) {
    final filtrando = _mes != null || _categoriaId != null;
    return Scaffold(
      appBar: Cabecalho(
        titulo: context.t('Movimentos', 'Entries'),
        aoVoltar: widget.aoVoltar,
        acoes: [
          IconButton(
            icon: Icon(_buscando ? Icons.close_rounded : Icons.search_rounded),
            tooltip: _buscando
                ? context.t('Fechar busca', 'Close search')
                : context.t('Buscar', 'Search'),
            onPressed: () {
              final tinhaTexto = _campoBusca.text.isNotEmpty;
              _espera?.cancel();
              _campoBusca.clear();
              if (tinhaTexto) {
                _mudarFiltro(() => _buscando = !_buscando);
              } else {
                setState(() => _buscando = !_buscando);
              }
            },
          ),
          IconButton(
            icon: Badge(
              isLabelVisible: filtrando,
              backgroundColor: context.cores.rosa,
              smallSize: 9,
              child: const Icon(Icons.filter_list_rounded),
            ),
            tooltip: context.t('Filtrar', 'Filter'),
            onPressed: _abrirFiltros,
          ),
        ],
      ),
      body: Coluna(
        child: Column(
          children: [
            if (_buscando)
              Padding(
                padding: const EdgeInsets.fromLTRB(margem, 0, margem, 10),
                child: TextField(
                  controller: _campoBusca,
                  autofocus: true,
                  textInputAction: TextInputAction.search,
                  onChanged: _aoDigitar,
                  decoration: InputDecoration(
                    hintText: context.t('Descrição ou categoria', 'Description or category'),
                    prefixIcon: const Icon(Icons.search_rounded),
                  ),
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(margem - 4, 4, margem - 4, 8),
              child: Capsulas<Tipo?>(
                opcoes: {
                  null: context.t('Todos', 'All'),
                  Tipo.receita: context.t('Receitas', 'Income'),
                  Tipo.despesa: context.t('Despesas', 'Expenses'),
                },
                escolhida: _tipo,
                aoEscolher: (tipo) => _mudarFiltro(() {
                  _tipo = tipo;
                  // Uma categoria só existe em um dos tipos.
                  final categoria = context.repositorio.categoria(_categoriaId);
                  if (tipo != null && categoria?.tipo != tipo) _categoriaId = null;
                }),
              ),
            ),
            if (filtrando) _filtrosAtivos(context),
            Expanded(child: _lista(context)),
          ],
        ),
      ),
    );
  }

  Widget _filtrosAtivos(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: margem),
    child: Align(
      alignment: Alignment.centerLeft,
      child: Wrap(
        spacing: 8,
        children: [
          if (_mes != null)
            InputChip(
              label: Text(context.formatos.mesAno(_mes!)),
              onDeleted: () => _mudarFiltro(() => _mes = null),
            ),
          if (_categoriaId != null)
            InputChip(
              label: Text(context.repositorio.categoria(_categoriaId)?.nome ?? ''),
              onDeleted: () => _mudarFiltro(() => _categoriaId = null),
            ),
        ],
      ),
    ),
  );

  Widget _lista(BuildContext context) {
    if (_itens.isEmpty) {
      final erro = _erro;
      if (erro != null) {
        return SingleChildScrollView(
          child: Recado(
            icone: Icons.cloud_off_rounded,
            texto: explicarErro(context, erro),
            botao: context.t('Tentar de novo', 'Try again'),
            aoTocar: _recarregar,
          ),
        );
      }
      if (_carregando) return const Center(child: CircularProgressIndicator());
      return SingleChildScrollView(
        child: Recado(
          icone: Icons.receipt_long_outlined,
          texto: context.t('Nenhum lançamento encontrado.', 'No entries found.'),
        ),
      );
    }

    final grupos = agruparPorDia(_itens);
    return RefreshIndicator(
      onRefresh: () => _buscar(limite: _pagina, doInicio: true),
      child: NotificationListener<ScrollNotification>(
        onNotification: (rolagem) {
          if (rolagem.metrics.axis == Axis.vertical &&
              rolagem.metrics.extentAfter < 300 &&
              _temMais &&
              !_carregando &&
              _erro == null) {
            unawaited(_buscar(limite: _pagina, doInicio: false));
          }
          return false;
        },
        child: ListView.builder(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(margem, 8, margem, 24),
          itemCount: grupos.length + 1,
          itemBuilder: (context, i) {
            if (i == grupos.length) return _rodape(context);
            // O último dia pode estar incompleto enquanto há mais páginas.
            final completo = !_temMais || i < grupos.length - 1;
            return _dia(context, grupos[i], mostrarTotal: completo);
          },
        ),
      ),
    );
  }

  Widget _rodape(BuildContext context) {
    if (_erro != null) {
      return TextButton(
        onPressed: () => _buscar(limite: _pagina, doInicio: false),
        child: Text(context.t('Carregar mais', 'Load more')),
      );
    }
    return _temMais
        ? const Padding(
            padding: EdgeInsets.all(16),
            child: Center(child: CircularProgressIndicator()),
          )
        : const SizedBox();
  }

  Widget _dia(BuildContext context, List<Movimento> itens, {required bool mostrarTotal}) {
    final c = context.cores;
    final f = context.formatos;
    final total = itens.fold(0, (soma, m) => soma + m.comSinal);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  f.tituloDoDia(itens.first.quando, context.agora),
                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                ),
              ),
              if (mostrarTotal)
                Text(
                  f.dinheiro(total),
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: total < 0 ? c.vermelhoTexto : c.verdeTexto,
                  ),
                ),
            ],
          ),
        ),
        const Divider(),
        for (final m in itens) LinhaMovimento(movimento: m),
        const Divider(),
        const SizedBox(height: 8),
      ],
    );
  }

  Future<void> _abrirFiltros() async {
    final escolha = await showModalBottomSheet<({DateTime? mes, String? categoriaId})>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _FolhaDeFiltros(mes: _mes, categoriaId: _categoriaId, tipo: _tipo),
    );
    if (escolha == null || !mounted) return;
    _mudarFiltro(() {
      _mes = escolha.mes;
      _categoriaId = escolha.categoriaId;
    });
  }
}

/// Junta lançamentos seguidos do mesmo dia (a lista já vem ordenada).
@visibleForTesting
List<List<Movimento>> agruparPorDia(List<Movimento> itens) {
  final grupos = <List<Movimento>>[];
  for (final m in itens) {
    if (grupos.isNotEmpty && DateUtils.isSameDay(grupos.last.first.quando, m.quando)) {
      grupos.last.add(m);
    } else {
      grupos.add([m]);
    }
  }
  return grupos;
}

class _FolhaDeFiltros extends StatefulWidget {
  const _FolhaDeFiltros({this.mes, this.categoriaId, this.tipo});
  final DateTime? mes;
  final String? categoriaId;
  final Tipo? tipo;

  @override
  State<_FolhaDeFiltros> createState() => _FolhaDeFiltrosState();
}

class _FolhaDeFiltrosState extends State<_FolhaDeFiltros> {
  late DateTime? _mes = widget.mes;
  late String? _categoriaId = widget.categoriaId;

  @override
  Widget build(BuildContext context) {
    final categorias = [
      for (final c in context.repositorio.categorias)
        if (widget.tipo == null || c.tipo == widget.tipo) c,
    ];
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              context.t('Filtrar movimentos', 'Filter entries'),
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 18),
            Text(context.t('Mês', 'Month'), style: const TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            Row(
              children: [
                ChoiceChip(
                  label: Text(context.t('Todos', 'All')),
                  selected: _mes == null,
                  onSelected: (_) => setState(() => _mes = null),
                ),
                const SizedBox(width: 8),
                ChoiceChip(
                  label: Text(
                    _mes == null
                        ? context.t('Escolher mês', 'Pick a month')
                        : context.formatos.mesAno(_mes!),
                  ),
                  selected: _mes != null,
                  onSelected: (_) async {
                    final mes = await escolherMes(context, _mes ?? inicioDoMes(context.agora));
                    if (mes != null && mounted) setState(() => _mes = mes);
                  },
                ),
              ],
            ),
            const SizedBox(height: 18),
            Text(
              context.t('Categoria', 'Category'),
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                ChoiceChip(
                  label: Text(context.t('Todas', 'All')),
                  selected: _categoriaId == null,
                  onSelected: (_) => setState(() => _categoriaId = null),
                ),
                for (final c in categorias)
                  ChoiceChip(
                    avatar: IconeCategoria(icone: c.icone, tamanho: 24),
                    showCheckmark: false,
                    label: Text(c.nome),
                    selected: _categoriaId == c.id,
                    onSelected: (_) => setState(() => _categoriaId = c.id),
                  ),
              ],
            ),
            const SizedBox(height: 22),
            FilledButton(
              onPressed: () => Navigator.pop(context, (mes: _mes, categoriaId: _categoriaId)),
              child: Text(context.t('Aplicar', 'Apply')),
            ),
          ],
        ),
      ),
    );
  }
}
