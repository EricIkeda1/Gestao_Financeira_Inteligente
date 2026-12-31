import 'package:material_ui/material_ui.dart';

import '../dados/atualizacao.dart';
import '../escopo.dart';
import '../tema.dart';
import '../widgets/comuns.dart';
import '../widgets/itens_opcoes.dart';
import 'minha_assinatura.dart';
import 'planos.dart';

/// "Versão 1.0.17"
String nomeDaVersao(BuildContext context, int numero) => numero == 0
    ? context.t('Versão de teste', 'Test version')
    : context.t('Versão 1.0.$numero', 'Version 1.0.$numero');

/// Põe a notificação do Android de acordo com a preferência e o idioma.
Future<void> prepararAvisoDoAndroid(BuildContext context) =>
    context.atualizacao.avisarPeloAndroid(
      ligado: context.preferencias.avisarAtualizacao,
      titulo: context.t('Nova versão do app:', 'New app version:'),
      texto: context.t('Toque para baixar e instalar.', 'Tap to download and install.'),
      nomeDoCanal: context.t('Atualizações do app', 'App updates'),
    );

class TelaAtualizacao extends StatefulWidget {
  const TelaAtualizacao({super.key, this.instalarJa = false});

  /// Quem veio pelo aviso já pediu para atualizar: o download começa sozinho.
  final bool instalarJa;

  @override
  State<TelaAtualizacao> createState() => _TelaAtualizacaoState();
}

class _TelaAtualizacaoState extends State<TelaAtualizacao> {
  bool _falhouAoAtualizar = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (widget.instalarJa && context.atualizacao.temNova) {
        _atualizar();
      } else {
        _verificar();
      }
    });
  }

  Future<void> _verificar() async {
    try {
      await context.atualizacao.verificar(agora: true);
    } catch (erro) {
      if (mounted) avisar(context, explicarErro(context, erro));
    }
  }

  Future<void> _atualizar() async {
    setState(() => _falhouAoAtualizar = false);
    try {
      await context.atualizacao.atualizar();
    } catch (erro) {
      if (!mounted) return;
      setState(() => _falhouAoAtualizar = true);
      avisar(context, explicarErro(context, erro));
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: context.atualizacao,
    builder: (context, _) {
      final a = context.atualizacao;
      return Scaffold(
        appBar: Cabecalho(titulo: context.t('Atualização', 'Update')),
        body: Coluna(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(margem, 20, margem, 24),
            children: _conteudo(context, a),
          ),
        ),
        bottomNavigationBar: a.suportada ? _barra(context, a) : null,
      );
    },
  );

  List<Widget> _conteudo(BuildContext context, Atualizacao a) {
    final c = context.cores;
    final versao = a.publicada;
    final titulo = !a.suportada
        ? context.t('Disponível só no Android', 'Android only')
        : a.temNova
        ? context.t('Nova versão disponível', 'New version available')
        : a.verificando
        ? context.t('Procurando atualização…', 'Checking for updates…')
        : a.deTeste
        ? context.t('Esta é uma versão de teste', 'This is a test version')
        : context.t('Seu app está atualizado', 'Your app is up to date');
    final texto = !a.suportada
        ? context.t(
            'Neste aparelho, o app não se atualiza sozinho.',
            'On this device, the app cannot update itself.',
          )
        : a.temNova
        ? context.t(
            'Instalada: 1.0.${a.instalada}\nNova: ${versao!.nome} (${_megas(versao.bytes)})',
            'Installed: 1.0.${a.instalada}\nNew: ${versao.nome} (${_megas(versao.bytes)})',
          )
        : a.deTeste
        ? context.t(
            'Para receber as próximas pelo app: baixe a versão publicada, desinstale esta e '
                'abra o arquivo baixado.',
            'To get the next ones in the app: download the published version, uninstall this one '
                'and open the downloaded file.',
          )
        : nomeDaVersao(context, a.instalada);

    return [
      Center(
        child: IconeRedondo(
          icone: a.temNova || a.deTeste || !a.suportada
              ? Icons.system_update_rounded
              : Icons.check_rounded,
          tamanho: 96,
        ),
      ),
      const SizedBox(height: 18),
      Text(
        titulo,
        textAlign: TextAlign.center,
        style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
      ),
      const SizedBox(height: 8),
      Text(
        texto,
        textAlign: TextAlign.center,
        style: TextStyle(fontSize: 15, height: 1.45, color: c.textoSuave),
      ),
      if (a.temNova && versao!.novidades.isNotEmpty) ...[
        SecaoOpcoes(context.t('O que mudou', 'What changed')),
        for (final novidade in versao.novidades)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 6),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.check_rounded, size: 20, color: c.destaque),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(novidade, style: const TextStyle(fontSize: 15, height: 1.35)),
                ),
              ],
            ),
          ),
      ],
      if (versao != null && (_falhouAoAtualizar || a.suportada && a.deTeste)) ...[
        const SizedBox(height: 16),
        OutlinedButton.icon(
          // Direto no arquivo: o navegador só baixa, sem abrir página nenhuma.
          onPressed: () => abrirLink(context, versao.endereco),
          icon: const Icon(Icons.download_rounded),
          label: Text(context.t('Baixar o arquivo', 'Download the file')),
        ),
      ],
    ];
  }

  Widget _barra(BuildContext context, Atualizacao a) {
    if (!a.temNova) {
      return BarraDeAcao(
        texto: context.t('Procurar atualização', 'Check for updates'),
        icone: Icons.refresh_rounded,
        ocupado: a.verificando,
        aoTocar: _verificar,
      );
    }
    final c = context.cores;
    final progresso = a.progresso;
    return BarraDeAcao(
      texto: context.t('Instalar', 'Install'),
      icone: Icons.download_rounded,
      ocupado: progresso != null,
      aoTocar: _atualizar,
      rodape: progresso == null
          ? Text(
              context.t(
                'O Android vai pedir para confirmar. Seus dados continuam salvos.',
                'Android will ask you to confirm. Your data stays saved.',
              ),
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: c.textoSuave),
            )
          : Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                LinearProgressIndicator(
                  value: progresso == 0 ? null : progresso,
                  borderRadius: BorderRadius.circular(4),
                ),
                const SizedBox(height: 6),
                Text(
                  context.t(
                    'Baixando ${(progresso * 100).floor()}%',
                    'Downloading ${(progresso * 100).floor()}%',
                  ),
                  style: TextStyle(fontSize: 13, color: c.textoSuave),
                ),
              ],
            ),
    );
  }

  static String _megas(int bytes) =>
      '${(bytes / 1000000).toStringAsFixed(0)} MB';
}
