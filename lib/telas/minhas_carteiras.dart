import 'package:material_ui/material_ui.dart';

import '../dados/pro.dart';
import '../escopo.dart';
import '../tema.dart';
import '../widgets/campo_formulario.dart';
import '../widgets/comuns.dart';
import '../widgets/itens_opcoes.dart';
import 'carteira_compartilhada.dart';
import 'permissao.dart';

const _icones = <String, IconData>{
  'carteira': Icons.account_balance_wallet_outlined,
  'familia': Icons.groups_outlined,
  'trabalho': Icons.work_outline_rounded,
  'viagem': Icons.flight_takeoff_rounded,
  'casa': Icons.home_outlined,
  'estudo': Icons.school_outlined,
  'loja': Icons.storefront_outlined,
  'reserva': Icons.savings_outlined,
};

IconData iconeDaCarteira(String nome) => _icones[nome] ?? _icones['carteira']!;

enum _Acao { pessoas, editar, excluir }

class TelaMinhasCarteiras extends StatefulWidget {
  const TelaMinhasCarteiras({super.key});

  @override
  State<TelaMinhasCarteiras> createState() => _TelaMinhasCarteirasState();
}

class _TelaMinhasCarteirasState extends State<TelaMinhasCarteiras> {
  /// Carteira que está sendo aberta.
  String? _abrindo;

  Future<void> _folha(Widget folha) => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => folha,
  );

  Future<bool> _usar(Carteira carteira) async {
    setState(() => _abrindo = carteira.id);
    try {
      await context.repositorio.usarCarteira(carteira.id);
      return true;
    } catch (erro) {
      if (mounted) avisar(context, explicarErro(context, erro));
      return false;
    } finally {
      if (mounted) setState(() => _abrindo = null);
    }
  }

  Future<void> _executar(_Acao acao, Carteira carteira) async {
    switch (acao) {
      case _Acao.pessoas:
        // A tela de pessoas mostra sempre a carteira aberta.
        if (!await _usar(carteira) || !mounted) return;
        await Navigator.push(
          context,
          MaterialPageRoute<void>(builder: (_) => const TelaCarteiraCompartilhada()),
        );
      case _Acao.editar:
        await _folha(_FolhaCarteira(carteira: carteira));
      case _Acao.excluir:
        final repositorio = context.repositorio;
        final confirmou = await confirmarExclusao(
          context,
          context.t('Excluir "${carteira.nome}"?', 'Delete "${carteira.nome}"?'),
          context.t(
            'Todos os lançamentos, categorias e contas dela serão apagados para sempre'
                '${carteira.pessoas > 1 ? ', para todos os participantes' : ''}.',
            'All of its entries, categories and accounts will be deleted forever'
                '${carteira.pessoas > 1 ? ', for every member' : ''}.',
          ),
        );
        if (!confirmou || !mounted) return;
        try {
          await repositorio.excluirCarteira(carteira.id);
        } catch (erro) {
          if (mounted) avisar(context, explicarErro(context, erro));
        }
    }
  }

  String _detalhe(Carteira c) {
    if (!c.dono) {
      return context.t(
        'Compartilhada com você • ${nomeDoPapel(context, c.papel)}',
        'Shared with you • ${nomeDoPapel(context, c.papel)}',
      );
    }
    if (c.pessoas > 1) {
      return context.t('Compartilhada • ${c.pessoas} pessoas', 'Shared • ${c.pessoas} people');
    }
    return c.principal
        ? context.t('Carteira principal', 'Main wallet')
        : context.t('Só você', 'Only you');
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: Cabecalho(
      titulo: context.t('Minhas carteiras', 'My wallets'),
      acoes: [
        IconButton(
          icon: const Icon(Icons.add_rounded, size: 30),
          tooltip: context.t('Nova carteira', 'New wallet'),
          onPressed: () => _folha(const _FolhaCarteira()),
        ),
      ],
    ),
    body: Coluna(
      child: ListenableBuilder(
        listenable: context.repositorio,
        builder: (context, _) => ListView(
          padding: const EdgeInsets.fromLTRB(margem, 8, margem, 24),
          children: [
            Carregador<List<Carteira>>(
              chave: 0,
              buscar: () async {
                final repositorio = context.repositorio;
                await repositorio.preparar();
                return repositorio.carteiras;
              },
              construir: (context, carteiras) => Column(
                children: [for (final c in carteiras) _linha(context, c)],
              ),
            ),
            const SizedBox(height: 18),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(50)),
              onPressed: () => _folha(const _FolhaEntrar()),
              icon: const Icon(Icons.key_rounded),
              label: Text(context.t('Entrar com código', 'Enter code')),
            ),
            const SizedBox(height: 8),
            Text(
              context.t(
                'Recebeu um convite? Digite o código para usar a carteira de outra pessoa.',
                'Got an invite? Enter the code to use someone else\'s wallet.',
              ),
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: context.cores.textoSuave),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _linha(BuildContext context, Carteira carteira) {
    final c = context.cores;
    final aberta = carteira.id == context.repositorio.carteira?.id;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: aberta ? c.destaqueSuave : Colors.transparent,
        borderRadius: BorderRadius.circular(18),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: aberta || _abrindo != null ? null : () => _usar(carteira),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
            child: Row(
              children: [
                IconeRedondo(icone: iconeDaCarteira(carteira.icone), tamanho: 48),
                const SizedBox(width: 14),
                Expanded(
                  child: MergeSemantics(
                    child: Semantics(
                      selected: aberta,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            carteira.nome,
                            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            _detalhe(carteira),
                            style: TextStyle(fontSize: 13, color: c.textoSuave),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                if (_abrindo == carteira.id)
                  const SizedBox.square(
                    dimension: 22,
                    child: CircularProgressIndicator(strokeWidth: 2.5),
                  )
                else if (aberta)
                  Icon(Icons.check_rounded, color: c.destaque),
                PopupMenuButton<_Acao>(
                  tooltip: context.t(
                    'Opções de ${carteira.nome}',
                    'Options for ${carteira.nome}',
                  ),
                  icon: const Icon(Icons.more_vert_rounded),
                  onSelected: (acao) => _executar(acao, carteira),
                  itemBuilder: (context) => [
                    PopupMenuItem(
                      value: _Acao.pessoas,
                      child: Text(context.t('Ver pessoas', 'See people')),
                    ),
                    if (carteira.papel == Papel.admin)
                      PopupMenuItem(
                        value: _Acao.editar,
                        child: Text(context.t('Editar', 'Edit')),
                      ),
                    if (carteira.dono && !carteira.principal)
                      PopupMenuItem(
                        value: _Acao.excluir,
                        child: Text(context.t('Excluir', 'Delete')),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Cria ou edita uma carteira.
class _FolhaCarteira extends StatefulWidget {
  const _FolhaCarteira({this.carteira});
  final Carteira? carteira;

  @override
  State<_FolhaCarteira> createState() => _FolhaCarteiraState();
}

class _FolhaCarteiraState extends State<_FolhaCarteira> {
  late final _nome = TextEditingController(text: widget.carteira?.nome);
  late String _icone = widget.carteira?.icone ?? 'carteira';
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
    final repositorio = context.repositorio;
    final carteira = widget.carteira;
    try {
      carteira == null
          ? await repositorio.criarCarteira(nome, _icone)
          : await repositorio.editarCarteira(carteira.id, nome, _icone);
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
    return FolhaFormulario(
      titulo: widget.carteira == null
          ? context.t('Nova carteira', 'New wallet')
          : context.t('Editar carteira', 'Edit wallet'),
      filhos: [
        TextField(
          controller: _nome,
          maxLength: 40,
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(
            labelText: context.t('Nome', 'Name'),
            hintText: context.t('Ex.: Família, Trabalho', 'E.g. Family, Work'),
            counterText: '',
            errorText: _erro,
          ),
        ),
        const SizedBox(height: 16),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final MapEntry(key: nome, value: icone) in _icones.entries)
              Semantics(
                button: true,
                selected: nome == _icone,
                label: nome,
                child: GestureDetector(
                  onTap: () => setState(() => _icone = nome),
                  child: Container(
                    padding: const EdgeInsets.all(3),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        width: 2,
                        color: nome == _icone ? c.destaque : Colors.transparent,
                      ),
                    ),
                    child: IconeRedondo(icone: icone, tamanho: 46),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 20),
        BotaoSalvar(texto: context.t('Salvar', 'Save'), ocupado: _ocupado, aoTocar: _salvar),
      ],
    );
  }
}

/// Aceita um convite pelo código.
class _FolhaEntrar extends StatefulWidget {
  const _FolhaEntrar();

  @override
  State<_FolhaEntrar> createState() => _FolhaEntrarState();
}

class _FolhaEntrarState extends State<_FolhaEntrar> {
  final _codigo = TextEditingController();
  String? _erro;
  bool _ocupado = false;

  @override
  void dispose() {
    _codigo.dispose();
    super.dispose();
  }

  Future<void> _entrar() async {
    if (_codigo.text.trim().isEmpty) {
      setState(() => _erro = context.t('Digite o código.', 'Enter the code.'));
      return;
    }
    setState(() {
      _erro = null;
      _ocupado = true;
    });
    final repositorio = context.repositorio;
    try {
      await repositorio.aceitarConvite(_codigo.text);
      if (!mounted) return;
      avisar(
        context,
        context.t(
          'Você entrou em "${repositorio.carteira?.nome}".',
          'You joined "${repositorio.carteira?.nome}".',
        ),
      );
      Navigator.pop(context);
    } catch (erro) {
      if (!mounted) return;
      setState(() {
        _ocupado = false;
        _erro = explicarErro(context, erro);
      });
    }
  }

  @override
  Widget build(BuildContext context) => FolhaFormulario(
    titulo: context.t('Entrar com código', 'Enter code'),
    filhos: [
      TextField(
        controller: _codigo,
        autocorrect: false,
        textCapitalization: TextCapitalization.characters,
        onSubmitted: (_) => _entrar(),
        decoration: InputDecoration(
          labelText: context.t('Código do convite', 'Invite code'),
          hintText: 'XXXX-XXXX-XXXX',
          errorText: _erro,
        ),
      ),
      const SizedBox(height: 20),
      BotaoSalvar(
        texto: context.t('Entrar na carteira', 'Join wallet'),
        ocupado: _ocupado,
        aoTocar: _entrar,
      ),
    ],
  );
}
