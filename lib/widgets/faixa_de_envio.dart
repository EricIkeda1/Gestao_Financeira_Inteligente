import 'package:material_ui/material_ui.dart';

import '../dados/modelos.dart';
import '../dados/repositorio.dart';
import '../dados/sem_internet.dart';
import '../escopo.dart';
import '../tema.dart';
import 'comuns.dart';

/// Acima da barra de baixo: avisa que o app está sem internet, quantos lançamentos
/// esperam para ser enviados e se algum foi recusado. Some quando está tudo certo.
class FaixaDeEnvio extends StatelessWidget {
  const FaixaDeEnvio({super.key});

  @override
  Widget build(BuildContext context) {
    final repositorio = context.repositorio;
    return ListenableBuilder(
      listenable: repositorio,
      builder: (context, _) {
        final recusados = repositorio.recusados.length;
        final guardados = repositorio.pendentes;
        if (recusados == 0 && guardados == 0 && !repositorio.semInternet) {
          return const SizedBox.shrink();
        }
        final c = context.cores;
        final texto = recusados > 0
            ? context.t(
                recusados == 1
                    ? '1 lançamento não foi aceito. Toque para ver.'
                    : '$recusados lançamentos não foram aceitos. Toque para ver.',
                recusados == 1
                    ? '1 entry was not accepted. Tap to see.'
                    : '$recusados entries were not accepted. Tap to see.',
              )
            : guardados == 0
            ? context.t(
                'Sem internet. Pode lançar normalmente.',
                'Offline. You can keep adding entries.',
              )
            : !repositorio.semInternet
            ? context.t('Enviando o que ficou guardado…', 'Syncing saved entries…')
            : context.t(
                guardados == 1
                    ? 'Sem internet. 1 lançamento para enviar.'
                    : 'Sem internet. $guardados lançamentos para enviar.',
                guardados == 1
                    ? 'Offline. 1 entry to sync.'
                    : 'Offline. $guardados entries to sync.',
              );
        return Material(
          color: c.destaqueSuave,
          child: InkWell(
            onTap: () => recusados > 0 ? _mostrarRecusados(context) : _tentar(context),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: margem, vertical: 10),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    recusados > 0
                        ? Icons.error_outline_rounded
                        : repositorio.semInternet
                        ? Icons.cloud_off_rounded
                        : Icons.cloud_upload_outlined,
                    size: 18,
                    color: c.textoDestaque,
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      texto,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: c.textoDestaque,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Future<void> _tentar(BuildContext context) async {
    try {
      await context.repositorio.sincronizar();
    } catch (erro) {
      if (context.mounted) avisar(context, explicarErro(context, erro));
    }
  }

  void _mostrarRecusados(BuildContext context) => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => const _Recusados(),
  );
}

class _Recusados extends StatelessWidget {
  const _Recusados();

  @override
  Widget build(BuildContext context) {
    final repositorio = context.repositorio;
    return ListenableBuilder(
      listenable: repositorio,
      builder: (context, _) => SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TituloDaFolha(context.t('Não foram aceitos', 'Not accepted')),
              if (repositorio.recusados.isEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
                  child: Text(context.t('Tudo resolvido.', 'All sorted.')),
                ),
              for (final envio in repositorio.recusados) _Recusado(envio, repositorio),
              const SizedBox(height: 12),
            ],
          ),
        ),
      ),
    );
  }
}

class _Recusado extends StatelessWidget {
  const _Recusado(this.envio, this.repositorio);
  final Envio envio;
  final Repositorio repositorio;

  Future<void> _tentarDeNovo(BuildContext context) async {
    try {
      await repositorio.reenviar(envio);
    } catch (erro) {
      if (context.mounted) avisar(context, explicarErro(context, erro));
    }
  }

  @override
  Widget build(BuildContext context) {
    final f = context.formatos;
    final m = envio.movimento;
    final nome = m.descricao.isNotEmpty
        ? m.descricao
        : repositorio.categoria(m.categoriaId)?.nome ??
              (m.tipo == Tipo.receita
                  ? context.t('Receita', 'Income')
                  : context.t('Despesa', 'Expense'));
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '$nome · ${f.comSinal(m.comSinal)} · ${f.diaEHora(m.quando)}',
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 4),
          Text(
            envio.semPermissao
                ? context.t(
                    'Você não pode mais mudar esta carteira.',
                    'You can no longer change this wallet.',
                  )
                : explicarErro(context, erroDoEnvio(envio.erro)),
            style: TextStyle(color: context.cores.textoSuave),
          ),
          // Com letra grande, um botão fica embaixo do outro.
          OverflowBar(
            alignment: MainAxisAlignment.end,
            overflowAlignment: OverflowBarAlignment.end,
            children: [
              TextButton(
                onPressed: () => repositorio.descartar(envio),
                child: Text(context.t('Descartar', 'Discard')),
              ),
              TextButton(
                onPressed: () => _tentarDeNovo(context),
                child: Text(
                  envio.sumiu
                      ? context.t('Lançar de novo', 'Add again')
                      : context.t('Tentar de novo', 'Try again'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
