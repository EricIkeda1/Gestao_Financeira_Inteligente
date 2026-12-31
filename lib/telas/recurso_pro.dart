import 'package:material_ui/material_ui.dart';

import '../escopo.dart';
import '../tema.dart';
import '../widgets/comuns.dart';
import '../widgets/itens_opcoes.dart';
import 'planos.dart';

/// Mostra [tela] só em carteira com plano. No Gratuito, explica o recurso e leva
/// aos planos. O banco confere de novo: esta tela é só a explicação.
class SoNoPro extends StatelessWidget {
  const SoNoPro({
    super.key,
    required this.icone,
    required this.nome,
    required this.texto,
    required this.tela,
  });

  final IconData icone;
  final String nome;
  final String texto;
  final WidgetBuilder tela;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: context.repositorio,
    builder: (context, _) =>
        context.repositorio.temPro ? tela(context) : _bloqueado(context),
  );

  Widget _bloqueado(BuildContext context) {
    final c = context.cores;
    return Scaffold(
      appBar: Cabecalho(titulo: nome),
      body: Coluna(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(margem, 28, margem, 24),
          children: [
            Center(
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  IconeRedondo(icone: icone, tamanho: 104),
                  Positioned(
                    right: -2,
                    bottom: -2,
                    child: CircleAvatar(
                      radius: 18,
                      backgroundColor: c.destaque,
                      foregroundColor: c.sobreDestaque,
                      child: const Icon(Icons.lock_rounded, size: 20),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 22),
            Text(
              nome,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            Text(
              texto,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 16, height: 1.45),
            ),
            const SizedBox(height: 18),
            Text(
              context.t(
                'Faz parte do PRO Individual e do PRO Família.',
                'Part of PRO Individual and PRO Family.',
              ),
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 14, color: c.textoSuave),
            ),
          ],
        ),
      ),
      bottomNavigationBar: BarraDeAcao(
        texto: context.t('Ver planos', 'See plans'),
        aoTocar: () => Navigator.push(
          context,
          MaterialPageRoute<void>(builder: (_) => const TelaPlanos()),
        ),
      ),
    );
  }
}
