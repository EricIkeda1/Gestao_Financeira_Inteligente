import 'package:material_ui/material_ui.dart';

import '../dados/pro.dart';
import '../escopo.dart';
import '../tema.dart';
import '../widgets/comuns.dart';
import '../widgets/coroa.dart';
import '../widgets/itens_opcoes.dart';
import 'convidar.dart';
import 'minha_conta.dart';
import 'permissao.dart';
import 'planos.dart';

/// As pessoas da carteira aberta.
class TelaCarteiraCompartilhada extends StatelessWidget {
  const TelaCarteiraCompartilhada({super.key});

  /// O dono precisa do PRO Família; o banco confere de novo ao gerar o convite.
  Future<void> _convidar(BuildContext context, Carteira carteira) async {
    final repositorio = context.repositorio;
    if (carteira.dono && !(repositorio.assinatura?.familia ?? false)) {
      final ver = await confirmar(
        context,
        titulo: context.t('Faz parte do PRO Família', 'Part of PRO Family'),
        texto: context.t(
          'Com o PRO Família, você convida até 4 pessoas para usar esta carteira com você.',
          'With PRO Family, you can invite up to 4 people to use this wallet with you.',
        ),
        acao: context.t('Ver planos', 'See plans'),
      );
      if (!ver || !context.mounted) return;
      await Navigator.push(
        context,
        MaterialPageRoute<void>(builder: (_) => const TelaPlanos()),
      );
      return;
    }
    await Navigator.push(
      context,
      MaterialPageRoute<void>(builder: (_) => TelaConvidar(carteira: carteira)),
    );
  }

  Future<void> _tentar(BuildContext context, Future<void> Function() acao) async {
    try {
      await acao();
    } catch (erro) {
      if (context.mounted) avisar(context, explicarErro(context, erro));
    }
  }

  Future<void> _gerenciar(BuildContext context, Carteira carteira, Pessoa pessoa) async {
    final repositorio = context.repositorio;
    final remover = await showModalBottomSheet<bool>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TituloDaFolha(pessoa.nome),
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 24),
              leading: const Icon(Icons.tune_rounded),
              title: Text(context.t('Mudar permissão', 'Change permission')),
              onTap: () => Navigator.pop(context, false),
            ),
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 24),
              iconColor: context.cores.erro,
              textColor: context.cores.erro,
              leading: const Icon(Icons.person_remove_outlined),
              title: Text(context.t('Remover da carteira', 'Remove from wallet')),
              onTap: () => Navigator.pop(context, true),
            ),
            const SizedBox(height: 12),
          ],
        ),
      ),
    );
    if (remover == null || !context.mounted) return;
    if (!remover) {
      await Navigator.push(
        context,
        MaterialPageRoute<void>(
          builder: (_) => TelaPermissao(carteiraId: carteira.id, pessoa: pessoa),
        ),
      );
      return;
    }
    final confirmou = await confirmar(
      context,
      titulo: context.t('Remover ${pessoa.nome}?', 'Remove ${pessoa.nome}?'),
      texto: context.t(
        'A pessoa perde o acesso agora. O que ela lançou continua na carteira.',
        'They lose access now. What they added stays in the wallet.',
      ),
      acao: context.t('Remover', 'Remove'),
    );
    if (!confirmou || !context.mounted) return;
    await _tentar(context, () => repositorio.removerPessoa(carteira.id, pessoa.id));
  }

  Future<void> _sair(BuildContext context, Carteira carteira, Pessoa eu) async {
    final repositorio = context.repositorio;
    final confirmou = await confirmar(
      context,
      titulo: context.t('Sair de "${carteira.nome}"?', 'Leave "${carteira.nome}"?'),
      texto: context.t(
        'Para voltar, você vai precisar de um novo convite.',
        'You will need a new invite to come back.',
      ),
      acao: context.t('Sair da carteira', 'Leave wallet'),
    );
    if (!confirmou || !context.mounted) return;
    await _tentar(context, () => repositorio.removerPessoa(carteira.id, eu.id));
  }

  void _verPermissoes(BuildContext context) => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (context) => FolhaFormulario(
      titulo: context.t('Permissões dos perfis', 'Profile permissions'),
      filhos: [
        for (final papel in Papel.values)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Row(
              children: [
                SizedBox(
                  width: 44,
                  child: Center(child: ExcludeSemantics(child: marcaDoPapel(context, papel))),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        nomeDoPapel(context, papel),
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        textoDoPapel(context, papel),
                        style: TextStyle(color: context.cores.textoSuave),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: context.repositorio,
    builder: (context, _) {
      final carteira = context.repositorio.carteira;
      final admin = carteira?.papel == Papel.admin;
      return Scaffold(
        appBar: Cabecalho(
          titulo: context.t('Carteira compartilhada', 'Shared wallet'),
          acoes: [
            if (carteira != null && admin)
              IconButton(
                icon: const Icon(Icons.add_rounded, size: 30),
                tooltip: context.t('Convidar pessoa', 'Invite someone'),
                onPressed: () => _convidar(context, carteira),
              ),
          ],
        ),
        body: Coluna(
          child: carteira == null
              ? const Center(child: CircularProgressIndicator())
              : ListView(
                  padding: const EdgeInsets.fromLTRB(margem, 4, margem, 24),
                  children: [
                    const _Ilustracao(),
                    const SizedBox(height: 14),
                    Text(
                      context.t('Gerencie as pessoas da carteira', 'Manage the wallet members'),
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      context.t(
                        'Quem você convidar vê e usa a carteira "${carteira.nome}". '
                            'As outras continuam só suas.',
                        'People you invite can see and use the "${carteira.nome}" wallet. '
                            'Your other wallets stay private.',
                      ),
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 15, height: 1.35),
                    ),
                    const SizedBox(height: 18),
                    Carregador<List<Pessoa>>(
                      chave: carteira.id,
                      buscar: () => context.repositorio.pessoas(carteira.id),
                      construir: (context, pessoas) =>
                          _participantes(context, carteira, pessoas, admin: admin),
                    ),
                    const SizedBox(height: 14),
                    ItemOpcao(
                      icone: Icons.shield_outlined,
                      nome: context.t('Permissões dos perfis', 'Profile permissions'),
                      aoTocar: () => _verPermissoes(context),
                      ultimo: true,
                    ),
                  ],
                ),
        ),
      );
    },
  );

  Widget _participantes(
    BuildContext context,
    Carteira carteira,
    List<Pessoa> pessoas, {
    required bool admin,
  }) {
    final c = context.cores;
    final maximo = context.repositorio.plano('familia')?.maxPessoas ?? 5;
    final eu = pessoas.where((p) => p.voce).firstOrNull;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: c.barra,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: c.borda),
          ),
          child: Material(
            type: MaterialType.transparency,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  color: c.campo,
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  child: Text(
                    context.t(
                      'Participantes (${pessoas.length}/$maximo)',
                      'Members (${pessoas.length}/$maximo)',
                    ),
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                  ),
                ),
                for (final (i, pessoa) in pessoas.indexed) ...[
                  if (i > 0) const Divider(indent: 14, endIndent: 14),
                  _LinhaPessoa(
                    pessoa: pessoa,
                    aoTocar: admin && !pessoa.dono && !pessoa.voce
                        ? () => _gerenciar(context, carteira, pessoa)
                        : null,
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        if (admin)
          FilledButton.icon(
            style: FilledButton.styleFrom(
              shape: const StadiumBorder(),
              backgroundColor: c.destaqueSuave,
              foregroundColor: c.texto,
              disabledBackgroundColor: c.campo,
            ),
            onPressed: pessoas.length >= maximo ? null : () => _convidar(context, carteira),
            icon: const Icon(Icons.person_add_alt_1_outlined),
            label: Text(context.t('Convidar pessoa', 'Invite someone')),
          ),
        if (eu != null && !eu.dono)
          ItemOpcao(
            estilo: EstiloItem.perigo,
            icone: Icons.logout_rounded,
            nome: context.t('Sair da carteira', 'Leave wallet'),
            aoTocar: () => _sair(context, carteira, eu),
          ),
      ],
    );
  }
}

class _LinhaPessoa extends StatelessWidget {
  const _LinhaPessoa({required this.pessoa, this.aoTocar});
  final Pessoa pessoa;
  final VoidCallback? aoTocar;

  @override
  Widget build(BuildContext context) {
    final c = context.cores;
    return MergeSemantics(
      child: InkWell(
        onTap: aoTocar,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
          child: Row(
            children: [
              if (pessoa.dono) ...[
                const ExcludeSemantics(child: Coroa(cor: dourado, tamanho: 24)),
                const SizedBox(width: 8),
              ],
              ExcludeSemantics(
                child: CircleAvatar(
                  radius: 21,
                  backgroundColor: c.destaqueSuave,
                  foregroundColor: c.textoDestaque,
                  child: Text(
                    iniciais(pessoa.nome),
                    textScaler: TextScaler.noScaling,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text.rich(
                  TextSpan(
                    text: pessoa.nome,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                    children: [
                      if (pessoa.voce)
                        TextSpan(
                          text: context.t(' (Você)', ' (You)'),
                          style: const TextStyle(fontWeight: FontWeight.w400),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Selo(nomeDoPapel(context, pessoa.papel), discreto: true),
              if (aoTocar != null) Icon(Icons.chevron_right_rounded, color: c.texto),
            ],
          ),
        ),
      ),
    );
  }
}

class _Ilustracao extends StatelessWidget {
  const _Ilustracao();

  @override
  Widget build(BuildContext context) {
    final c = context.cores;
    return ExcludeSemantics(
      child: Center(
        child: Container(
          width: 250,
          height: 96,
          decoration: BoxDecoration(
            color: c.destaqueSuave,
            borderRadius: const BorderRadius.vertical(
              top: Radius.elliptical(125, 80),
              bottom: Radius.circular(18),
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              const IconeRedondo(icone: Icons.group_rounded, tamanho: 74),
              const SizedBox(width: 6),
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Icon(Icons.account_balance_wallet_rounded, size: 70, color: c.destaque),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
