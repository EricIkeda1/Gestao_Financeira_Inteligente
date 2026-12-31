import 'package:material_ui/material_ui.dart';

import '../escopo.dart';
import '../tema.dart';
import '../widgets/comuns.dart';
import '../widgets/coroa.dart';
import '../widgets/itens_opcoes.dart';

/// Mostra o plano atual. O PRO ainda não está à venda, então a tela não cobra
/// nem simula assinatura.
class TelaPlanos extends StatelessWidget {
  const TelaPlanos({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.cores;
    return Scaffold(
      appBar: Cabecalho(titulo: context.t('Planos e assinatura', 'Plans and subscription')),
      body: Coluna(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(margem, 8, margem, 24),
          children: [
            _Plano(
              nome: context.t('Gratuito', 'Free'),
              selo: Selo(context.t('Seu plano', 'Your plan'), discreto: true),
              recursos: [
                context.t('Receitas, despesas e transferências', 'Income, expenses and transfers'),
                context.t('Categorias, busca e filtros', 'Categories, search and filters'),
                context.t('Relatórios por mês e categoria', 'Reports by month and category'),
                context.t('Temas, cores e idiomas', 'Themes, colors and languages'),
              ],
            ),
            const SizedBox(height: 14),
            _Plano(
              nome: 'PRO',
              emDestaque: true,
              selo: Selo(context.t('Em breve', 'Coming soon')),
              texto: context.t(
                'Estamos definindo os recursos e o preço. Quando o PRO for lançado, '
                    'você poderá assinar e gerenciar tudo por aqui.',
                'We are still defining features and pricing. Once PRO launches, '
                    'you can subscribe and manage it here.',
              ),
            ),
            const SizedBox(height: 18),
            Text(
              context.t(
                'Hoje o app é gratuito e nada é cobrado.',
                'The app is free today and nothing is charged.',
              ),
              textAlign: TextAlign.center,
              style: TextStyle(color: c.textoSuave),
            ),
          ],
        ),
      ),
    );
  }
}

class _Plano extends StatelessWidget {
  const _Plano({
    required this.nome,
    required this.selo,
    this.recursos = const [],
    this.texto,
    this.emDestaque = false,
  });

  final String nome;
  final Widget selo;
  final List<String> recursos;
  final String? texto;
  final bool emDestaque;

  @override
  Widget build(BuildContext context) {
    final c = context.cores;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: emDestaque ? c.destaqueSuave : c.barra,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: emDestaque ? c.destaque : c.linha),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (emDestaque) ...[
                ExcludeSemantics(child: Coroa(cor: c.destaque)),
                const SizedBox(width: 10),
              ],
              Expanded(
                child: Text(
                  nome,
                  style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
                ),
              ),
              selo,
            ],
          ),
          const SizedBox(height: 12),
          if (texto != null) Text(texto!, style: const TextStyle(height: 1.45)),
          for (final recurso in recursos)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.check_rounded, size: 20, color: c.verdeTexto),
                  const SizedBox(width: 10),
                  Expanded(child: Text(recurso)),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
