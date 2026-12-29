import 'package:material_ui/material_ui.dart';

import '../dados/modelos.dart';
import '../escopo.dart';
import '../tema.dart';
import '../widgets/campo_formulario.dart';
import '../widgets/campo_valor.dart';
import '../widgets/comuns.dart';

typedef _Dados = ({List<Conta> contas, List<Transferencia> transferencias});

/// Contas do usuário e o dinheiro que passa de uma para outra.
/// Receitas e despesas entram sempre na conta principal.
class TelaTransferencias extends StatelessWidget {
  const TelaTransferencias({super.key});

  Future<_Dados> _buscar(BuildContext context) async {
    final repo = context.repositorio;
    final contas = await repo.contas();
    return (contas: contas, transferencias: await repo.transferencias());
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: Cabecalho(titulo: context.t('Transferências', 'Transfers')),
    body: Coluna(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(margem, 4, margem, 24),
        children: [
          Carregador<_Dados>(chave: 0, buscar: () => _buscar(context), construir: _conteudo),
        ],
      ),
    ),
  );

  Widget _conteudo(BuildContext context, _Dados dados) {
    final c = context.cores;
    final f = context.formatos;
    final nomes = {for (final conta in dados.contas) conta.id: conta.nome};
    const subtitulo = TextStyle(fontSize: 16, fontWeight: FontWeight.w600);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(child: Text(context.t('Contas', 'Accounts'), style: subtitulo)),
            TextButton.icon(
              onPressed: () => _editarConta(context),
              icon: const Icon(Icons.add_rounded),
              label: Text(context.t('Nova conta', 'New account')),
            ),
          ],
        ),
        for (final conta in dados.contas)
          ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 4),
            leading: CircleAvatar(
              backgroundColor: c.destaqueSuave,
              foregroundColor: c.texto,
              child: Icon(conta.principal ? Icons.wallet_rounded : Icons.account_balance_outlined),
            ),
            title: Text(conta.nome, style: const TextStyle(fontWeight: FontWeight.w600)),
            subtitle: conta.principal
                ? Text(context.t('Recebe as receitas e despesas', 'Holds your income and expenses'))
                : null,
            trailing: Text(
              f.dinheiro(conta.saldo),
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: conta.saldo < 0 ? c.vermelhoTexto : c.verdeTexto,
              ),
            ),
            onTap: () => _editarConta(context, conta),
          ),
        const SizedBox(height: 12),
        FilledButton.icon(
          onPressed: dados.contas.length < 2
              ? null
              : () => showModalBottomSheet<void>(
                  context: context,
                  isScrollControlled: true,
                  useSafeArea: true,
                  builder: (_) => _FolhaTransferir(contas: dados.contas),
                ),
          icon: const Icon(Icons.swap_horiz_rounded),
          label: Text(context.t('Transferir', 'Transfer')),
        ),
        if (dados.contas.length < 2)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              context.t(
                'Crie uma segunda conta para transferir entre elas.',
                'Create a second account to transfer between them.',
              ),
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: c.textoSuave),
            ),
          ),
        const SizedBox(height: 24),
        Text(context.t('Histórico', 'History'), style: subtitulo),
        if (dados.transferencias.isEmpty)
          Recado(
            icone: Icons.swap_horiz_rounded,
            texto: context.t('Nenhuma transferência ainda.', 'No transfers yet.'),
          ),
        for (final t in dados.transferencias)
          ListTile(
            contentPadding: const EdgeInsets.only(left: 4),
            title: Text(
              '${nomes[t.origemId] ?? ''} → ${nomes[t.destinoId] ?? ''}',
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            subtitle: Text('${f.dataCompleta(t.quando)}, ${f.hora(t.quando)}'),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(f.dinheiro(t.centavos), style: const TextStyle(fontSize: 15)),
                IconButton(
                  icon: const Icon(Icons.delete_outline_rounded),
                  tooltip: context.t('Excluir transferência', 'Delete transfer'),
                  onPressed: () => _excluir(context, t),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Future<void> _excluir(BuildContext context, Transferencia t) async {
    final confirmou = await confirmarExclusao(
      context,
      context.t('Excluir transferência?', 'Delete transfer?'),
      context.t('O valor volta para a conta de origem.', 'The amount returns to its account.'),
    );
    if (!confirmou || !context.mounted) return;
    try {
      await context.repositorio.excluirTransferencia(t.id);
    } catch (erro) {
      if (context.mounted) avisar(context, explicarErro(context, erro));
    }
  }

  Future<void> _editarConta(BuildContext context, [Conta? conta]) => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _FolhaConta(conta: conta),
  );
}

class _FolhaConta extends StatefulWidget {
  const _FolhaConta({this.conta});
  final Conta? conta;

  @override
  State<_FolhaConta> createState() => _FolhaContaState();
}

class _FolhaContaState extends State<_FolhaConta> {
  late final _nome = TextEditingController(text: widget.conta?.nome);
  String? _erro;
  bool _ocupado = false;

  @override
  void dispose() {
    _nome.dispose();
    super.dispose();
  }

  Future<void> _executar(Future<void> Function() acao) async {
    setState(() {
      _erro = null;
      _ocupado = true;
    });
    try {
      await acao();
      if (mounted) Navigator.pop(context);
    } catch (erro) {
      if (!mounted) return;
      setState(() {
        _ocupado = false;
        _erro = explicarErro(context, erro);
      });
    }
  }

  void _salvar() {
    final nome = _nome.text.trim();
    if (nome.isEmpty) {
      setState(() => _erro = context.t('Dê um nome.', 'Enter a name.'));
      return;
    }
    _executar(() => context.repositorio.salvarConta(id: widget.conta?.id, nome: nome));
  }

  @override
  Widget build(BuildContext context) {
    final conta = widget.conta;
    return _Folha(
      titulo: conta == null
          ? context.t('Nova conta', 'New account')
          : context.t('Editar conta', 'Edit account'),
      filhos: [
        TextField(
          controller: _nome,
          maxLength: 40,
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(
            labelText: context.t('Nome', 'Name'),
            hintText: context.t('Ex.: Banco, Poupança', 'E.g. Bank, Savings'),
            counterText: '',
            errorText: _erro,
          ),
        ),
        const SizedBox(height: 20),
        BotaoSalvar(texto: context.t('Salvar', 'Save'), ocupado: _ocupado, aoTocar: _salvar),
        if (conta != null && !conta.principal)
          TextButton(
            style: TextButton.styleFrom(foregroundColor: context.cores.erro),
            onPressed: _ocupado
                ? null
                : () => _executar(() => context.repositorio.excluirConta(conta.id)),
            child: Text(context.t('Excluir conta', 'Delete account')),
          ),
      ],
    );
  }
}

class _FolhaTransferir extends StatefulWidget {
  const _FolhaTransferir({required this.contas});
  final List<Conta> contas;

  @override
  State<_FolhaTransferir> createState() => _FolhaTransferirState();
}

class _FolhaTransferirState extends State<_FolhaTransferir> {
  late Conta _origem = widget.contas[0];
  late Conta _destino = widget.contas[1];
  int _centavos = 0;
  String? _erro;
  bool _ocupado = false;

  Future<Conta?> _escolher(String titulo, Conta atual) async {
    final id = await escolherOpcao<String>(
      context,
      titulo: titulo,
      atual: atual.id,
      opcoes: {for (final c in widget.contas) c.id: c.nome},
    );
    for (final c in widget.contas) {
      if (c.id == id) return c;
    }
    return null;
  }

  Future<void> _transferir() async {
    if (_centavos == 0) {
      setState(() => _erro = context.t('Informe um valor.', 'Enter an amount.'));
      return;
    }
    setState(() {
      _erro = null;
      _ocupado = true;
    });
    try {
      await context.repositorio.transferir(
        origemId: _origem.id,
        destinoId: _destino.id,
        centavos: _centavos,
        quando: context.agora,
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
    final de = context.t('De', 'From');
    final para = context.t('Para', 'To');
    return _Folha(
      titulo: context.t('Transferir', 'Transfer'),
      filhos: [
        LinhaCampo(
          marca: const Icon(Icons.north_east_rounded),
          rotulo: de,
          campo: CampoEscolha(
            texto: '${_origem.nome} (${context.formatos.dinheiro(_origem.saldo)})',
            aoTocar: () async {
              final nova = await _escolher(de, _origem);
              if (nova == null || !mounted) return;
              setState(() {
                // Escolher a mesma conta nos dois lados troca as duas.
                if (nova.id == _destino.id) _destino = _origem;
                _origem = nova;
              });
            },
          ),
        ),
        LinhaCampo(
          marca: const Icon(Icons.south_west_rounded),
          rotulo: para,
          campo: CampoEscolha(
            texto: '${_destino.nome} (${context.formatos.dinheiro(_destino.saldo)})',
            aoTocar: () async {
              final nova = await _escolher(para, _destino);
              if (nova == null || !mounted) return;
              setState(() {
                if (nova.id == _origem.id) _origem = _destino;
                _destino = nova;
              });
            },
          ),
        ),
        LinhaCampo(
          marca: const Icon(Icons.payments_outlined),
          rotulo: context.t('Valor', 'Amount'),
          obrigatorio: true,
          campo: CampoValor(inicial: 0, aoMudar: (v) => _centavos = v, erro: _erro),
        ),
        BotaoSalvar(
          texto: context.t('Transferir', 'Transfer'),
          ocupado: _ocupado,
          aoTocar: _transferir,
        ),
      ],
    );
  }
}

class _Folha extends StatelessWidget {
  const _Folha({required this.titulo, required this.filhos});
  final String titulo;
  final List<Widget> filhos;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
    child: SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(titulo, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            const SizedBox(height: 16),
            ...filhos,
          ],
        ),
      ),
    ),
  );
}
