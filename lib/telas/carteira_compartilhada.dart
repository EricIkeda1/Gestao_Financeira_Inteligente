import 'package:material_ui/material_ui.dart';

import '../escopo.dart';
import '../tema.dart';
import '../widgets/comuns.dart';
import '../widgets/coroa.dart';
import '../widgets/itens_opcoes.dart';
import 'minha_conta.dart';
import 'planos.dart';

const _maximoDePessoas = 5;
const _dourado = Color(0xFFF5A800);

/// Mostra como será a carteira em grupo. O convite ainda não existe, então só
/// a própria pessoa aparece na lista.
class TelaCarteiraCompartilhada extends StatelessWidget {
  const TelaCarteiraCompartilhada({super.key});

  Future<void> _convidar(BuildContext context) => showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(context.t('Convites em breve', 'Invites coming soon')),
      content: Text(
        context.t(
          'Convidar pessoas fará parte do PRO Família, que ainda não está disponível. '
              'Por enquanto, só você acessa seus lançamentos.',
          'Inviting people will be part of PRO Family, which is not available yet. '
              'For now, only you can access your entries.',
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(context.t('Entendi', 'Got it')),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final c = context.cores;
    final sessao = context.sessao;
    final verdeSuave = c.escuro ? const Color(0xFF1E3524) : const Color(0xFFE4F4DD);

    return Scaffold(
      appBar: Cabecalho(
        titulo: context.t('Carteira compartilhada', 'Shared wallet'),
        acoes: [
          IconButton(
            icon: const Icon(Icons.add_rounded, size: 30),
            tooltip: context.t('Convidar pessoa', 'Invite someone'),
            onPressed: () => _convidar(context),
          ),
        ],
      ),
      body: Coluna(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(margem, 4, margem, 24),
          children: [
            const _Ilustracao(),
            const SizedBox(height: 14),
            Text(
              context.t('Gerencie as finanças em conjunto', 'Manage finances together'),
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 6),
            Text(
              context.t(
                'Convide outras pessoas para usar a mesma carteira, com controle e segurança.',
                'Invite other people to use the same wallet, with control and safety.',
              ),
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 15, height: 1.35),
            ),
            const SizedBox(height: 12),
            Center(child: Selo(context.t('Em breve', 'Coming soon'))),
            const SizedBox(height: 18),
            _Quadro(
              titulo: context.t(
                'Participantes (1/$_maximoDePessoas)',
                'Members (1/$_maximoDePessoas)',
              ),
              filhos: [
                Row(
                  children: [
                    const ExcludeSemantics(child: Coroa(cor: _dourado, tamanho: 24)),
                    const SizedBox(width: 8),
                    ExcludeSemantics(
                      child: CircleAvatar(
                        radius: 21,
                        backgroundColor: c.destaqueSuave,
                        foregroundColor: c.textoDestaque,
                        child: Text(
                          iniciais(sessao.nome),
                          textScaler: TextScaler.noScaling,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text.rich(
                        TextSpan(
                          text: sessao.nome,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                          children: [
                            TextSpan(
                              text: context.t(' (Você)', ' (You)'),
                              style: const TextStyle(fontWeight: FontWeight.w400),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Selo(context.t('Administrador', 'Administrator'), discreto: true),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 16),
            _Quadro(
              titulo: context.t('Permissões dos perfis', 'Profile permissions'),
              filhos: [
                _Permissao(
                  marca: const Coroa(cor: _dourado, tamanho: 26),
                  nome: context.t('Administrador', 'Administrator'),
                  texto: context.t(
                    'Gerencia usuários, carteiras e configurações.',
                    'Manages users, wallets and settings.',
                  ),
                ),
                _Permissao(
                  marca: Icon(Icons.edit_outlined, color: c.destaque),
                  nome: context.t('Editor', 'Editor'),
                  texto: context.t(
                    'Pode lançar, editar e excluir movimentações.',
                    'Can add, edit and delete entries.',
                  ),
                ),
                _Permissao(
                  marca: Icon(Icons.visibility_outlined, color: c.destaque),
                  nome: context.t('Leitura', 'Viewer'),
                  texto: context.t(
                    'Apenas visualiza as movimentações e relatórios.',
                    'Can only view entries and reports.',
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: verdeSuave,
                borderRadius: BorderRadius.circular(18),
              ),
              child: Row(
                children: [
                  ExcludeSemantics(
                    child: CircleAvatar(
                      radius: 27,
                      backgroundColor: c.verdeTexto.withValues(alpha: .16),
                      foregroundColor: c.verdeTexto,
                      child: const Icon(Icons.rocket_launch_outlined, size: 28),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          context.t('Diferencial PRO', 'PRO advantage'),
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: c.verdeTexto,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          context.t(
                            'Ideal para famílias, casais, pequenos negócios ou controle de '
                                'finanças em grupo.',
                            'Great for families, couples, small businesses or managing '
                                'finances as a group.',
                          ),
                          style: const TextStyle(height: 1.35),
                        ),
                      ],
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
                child: Icon(
                  Icons.account_balance_wallet_rounded,
                  size: 70,
                  color: c.destaque,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Moldura com o título em uma faixa e as linhas separadas por divisores.
class _Quadro extends StatelessWidget {
  const _Quadro({required this.titulo, required this.filhos});
  final String titulo;
  final List<Widget> filhos;

  @override
  Widget build(BuildContext context) {
    final c = context.cores;
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: c.barra,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: c.borda),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            color: c.campo,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Text(
              titulo,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
          ),
          for (final (i, filho) in filhos.indexed) ...[
            if (i > 0) const Divider(indent: 14, endIndent: 14),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
              child: filho,
            ),
          ],
        ],
      ),
    );
  }
}

class _Permissao extends StatelessWidget {
  const _Permissao({required this.marca, required this.nome, required this.texto});
  final Widget marca;
  final String nome;
  final String texto;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Row(
      children: [
        SizedBox(width: 44, child: Center(child: ExcludeSemantics(child: marca))),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(nome, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
              const SizedBox(height: 2),
              Text(
                texto,
                style: TextStyle(fontSize: 13, height: 1.3, color: context.cores.textoSuave),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}
