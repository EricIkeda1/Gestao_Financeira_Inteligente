import 'package:material_ui/material_ui.dart';

import '../dados/modelos.dart';
import '../escopo.dart';
import '../tema.dart';
import '../widgets/campo_formulario.dart';
import '../widgets/comuns.dart';
import '../widgets/icone_categoria.dart';

class TelaCategorias extends StatefulWidget {
  const TelaCategorias({super.key});

  @override
  State<TelaCategorias> createState() => _TelaCategoriasState();
}

class _TelaCategoriasState extends State<TelaCategorias> {
  Tipo _tipo = Tipo.despesa;

  Future<void> _excluir(Categoria c) async {
    if (!podeEditar(context)) return;
    final confirmou = await confirmarExclusao(
      context,
      context.t('Excluir "${c.nome}"?', 'Delete "${c.nome}"?'),
      context.t(
        'Os lançamentos dessa categoria continuam salvos, só que sem categoria.',
        'Entries in this category are kept, but without a category.',
      ),
    );
    if (!confirmou || !mounted) return;
    try {
      await context.repositorio.excluirCategoria(c.id);
    } catch (erro) {
      if (mounted) avisar(context, explicarErro(context, erro));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: Cabecalho(titulo: context.t('Editar categorias', 'Edit categories')),
    floatingActionButton: FloatingActionButton.extended(
      backgroundColor: context.cores.destaque,
      foregroundColor: context.cores.sobreDestaque,
      onPressed: () => editarCategoria(context, tipo: _tipo),
      icon: const Icon(Icons.add_rounded),
      label: Text(context.t('Nova categoria', 'New category')),
    ),
    body: Coluna(
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(margem - 4, 4, margem - 4, 8),
            child: Capsulas<Tipo>(
              opcoes: {
                Tipo.despesa: context.t('Despesas', 'Expenses'),
                Tipo.receita: context.t('Receitas', 'Income'),
              },
              escolhida: _tipo,
              aoEscolher: (t) => setState(() => _tipo = t),
            ),
          ),
          Expanded(
            child: Carregador<List<Categoria>>(
              chave: 0,
              buscar: context.repositorio.carregarCategorias,
              construir: (context, todas) => ListView(
                padding: const EdgeInsets.only(bottom: 96),
                children: [
                  for (final c in todas)
                    if (c.tipo == _tipo)
                      ListTile(
                        contentPadding: const EdgeInsets.only(left: margem, right: 8),
                        leading: IconeCategoria(icone: c.icone),
                        title: Text(c.nome, style: const TextStyle(fontWeight: FontWeight.w600)),
                        onTap: () => editarCategoria(context, tipo: _tipo, categoria: c),
                        trailing: IconButton(
                          icon: const Icon(Icons.delete_outline_rounded),
                          tooltip: context.t('Excluir ${c.nome}', 'Delete ${c.nome}'),
                          onPressed: () => _excluir(c),
                        ),
                      ),
                ],
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

Future<void> editarCategoria(BuildContext context, {required Tipo tipo, Categoria? categoria}) async {
  if (!podeEditar(context)) return;
  await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _FolhaCategoria(tipo: tipo, categoria: categoria),
    );
}

class _FolhaCategoria extends StatefulWidget {
  const _FolhaCategoria({required this.tipo, this.categoria});
  final Tipo tipo;
  final Categoria? categoria;

  @override
  State<_FolhaCategoria> createState() => _FolhaCategoriaState();
}

class _FolhaCategoriaState extends State<_FolhaCategoria> {
  late final _nome = TextEditingController(text: widget.categoria?.nome);
  late String _icone = widget.categoria?.icone ?? 'etiqueta';
  String? _erro;
  bool _ocupado = false;

  @override
  void dispose() {
    _nome.dispose();
    super.dispose();
  }

  Future<void> _salvar() async {
    final nome = _nome.text.trim();
    if (nome.isEmpty) {
      setState(() => _erro = context.t('Dê um nome.', 'Enter a name.'));
      return;
    }
    setState(() {
      _erro = null;
      _ocupado = true;
    });
    try {
      await context.repositorio.salvarCategoria(
        id: widget.categoria?.id,
        nome: nome,
        tipo: widget.tipo,
        icone: _icone,
      );
      if (mounted) Navigator.pop(context);
    } catch (erro) {
      if (!mounted) return;
      setState(() {
        _ocupado = false;
        _erro = explicarErro(context, erro);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.cores;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                widget.categoria == null
                    ? context.t('Nova categoria', 'New category')
                    : context.t('Editar categoria', 'Edit category'),
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _nome,
                maxLength: 40,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(
                  labelText: context.t('Nome', 'Name'),
                  counterText: '',
                  errorText: _erro,
                ),
              ),
              const SizedBox(height: 16),
              Text(context.t('Ícone', 'Icon'), style: const TextStyle(fontWeight: FontWeight.w600)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final icone in figuras.keys)
                    Semantics(
                      button: true,
                      selected: icone == _icone,
                      label: icone,
                      child: GestureDetector(
                        onTap: () => setState(() => _icone = icone),
                        child: Container(
                          padding: const EdgeInsets.all(3),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(
                              width: 2,
                              color: icone == _icone ? c.destaque : Colors.transparent,
                            ),
                          ),
                          child: IconeCategoria(icone: icone, tamanho: 42),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 20),
              BotaoSalvar(texto: context.t('Salvar', 'Save'), ocupado: _ocupado, aoTocar: _salvar),
            ],
          ),
        ),
      ),
    );
  }
}
