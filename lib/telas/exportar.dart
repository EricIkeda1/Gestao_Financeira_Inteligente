import 'package:material_ui/material_ui.dart';

import '../escopo.dart';
import '../exportacao/dados.dart';
import '../exportacao/entrega.dart';
import '../preferencias.dart';
import '../tema.dart';
import '../widgets/comuns.dart';
import '../widgets/itens_opcoes.dart';
import 'planos.dart';

/// Gera um arquivo com tudo da carteira aberta e manda para outro app.
class TelaExportar extends StatefulWidget {
  const TelaExportar({super.key, this.entrega = const Entrega()});

  /// Os testes trocam a parte que conversa com o aparelho.
  final Entrega entrega;

  @override
  State<TelaExportar> createState() => _TelaExportarState();
}

class _TelaExportarState extends State<TelaExportar> {
  var _formato = Formato.excel;
  var _destinos = const <Destino>[];

  /// O que está sendo preparado agora.
  Destino? _ocupado;

  @override
  void initState() {
    super.initState();
    widget.entrega.destinos().then((lista) {
      if (mounted) setState(() => _destinos = lista);
    });
  }

  Future<void> _entregar(Destino destino) async {
    if (_ocupado != null) return;
    setState(() => _ocupado = destino);
    final repositorio = context.repositorio;
    final ingles = context.preferencias.idioma == Idioma.ingles;
    final hoje = context.agora;
    try {
      final dados = await repositorio.exportar();
      final arquivo = prepararArquivo(dados, _formato, hoje: hoje, ingles: ingles);
      final feito = await widget.entrega.entregar(arquivo, destino);
      if (mounted && feito && destino == Destino.salvar) {
        avisar(context, context.t('Arquivo salvo.', 'File saved.'));
      }
    } catch (erro) {
      if (mounted) avisar(context, explicarErro(context, erro));
    } finally {
      if (mounted) setState(() => _ocupado = null);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: context.repositorio,
    builder: (context, _) => _tela(context),
  );

  Widget _tela(BuildContext context) {
    final c = context.cores;
    final repositorio = context.repositorio;
    final liberado = repositorio.podeExportar;
    final carteira = repositorio.carteira?.nome ?? '';
    return Scaffold(
      appBar: Cabecalho(titulo: context.t('Exportar dados', 'Export data')),
      body: Coluna(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(margem, 12, margem, 24),
          children: [
            const Center(child: IconeRedondo(icone: Icons.ios_share_rounded, tamanho: 92)),
            const SizedBox(height: 16),
            Text(
              context.t('Leve seus dados com você', 'Take your data with you'),
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 6),
            Text(
              context.t(
                'Um arquivo com todos os lançamentos, transferências, contas e categorias da '
                    'carteira "$carteira".',
                'One file with every entry, transfer, account and category in the '
                    '"$carteira" wallet.',
              ),
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 15, height: 1.4),
            ),
            SecaoOpcoes(context.t('Formato', 'Format')),
            const SizedBox(height: 6),
            OpcaoMarcavel(
              marca: Icon(Icons.table_chart_outlined, size: 28, color: c.destaque),
              nome: 'Excel (.xlsx)',
              texto: context.t(
                'Abre no Excel, no Google Planilhas e no próprio celular.',
                'Opens in Excel, Google Sheets and on your phone.',
              ),
              marcada: _formato == Formato.excel,
              aoTocar: () => setState(() => _formato = Formato.excel),
            ),
            OpcaoMarcavel(
              marca: Icon(Icons.storage_rounded, size: 28, color: c.destaque),
              nome: 'SQLite (.sqlite)',
              texto: context.t(
                'Banco de dados, para backup e para outros programas.',
                'A database, for backups and other programs.',
              ),
              marcada: _formato == Formato.sqlite,
              aoTocar: () => setState(() => _formato = Formato.sqlite),
            ),
            if (liberado) ...[
              SecaoOpcoes(context.t('Enviar para', 'Send to')),
              for (final destino in _destinos) _itemDe(context, destino),
              const SizedBox(height: 14),
            ] else
              const SizedBox(height: 6),
            Text(
              liberado
                  ? context.t(
                      'O arquivo não tem senha: envie só para quem pode ver suas finanças.',
                      'The file has no password: send it only to people who may see your finances.',
                    )
                  : context.t(
                      'Exportar faz parte do PRO Individual e do PRO Família.',
                      'Exporting is part of PRO Individual and PRO Family.',
                    ),
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 14, height: 1.4, color: c.textoSuave),
            ),
          ],
        ),
      ),
      bottomNavigationBar: liberado
          ? null
          : BarraDeAcao(
              texto: context.t('Ver planos', 'See plans'),
              aoTocar: () => Navigator.push(
                context,
                MaterialPageRoute<void>(builder: (_) => const TelaPlanos()),
              ),
            ),
    );
  }

  Widget _itemDe(BuildContext context, Destino destino) {
    final (icone, nome, detalhe) = switch (destino) {
      Destino.whatsapp => (Icons.chat_outlined, 'WhatsApp', null),
      Destino.drive => (Icons.add_to_drive_rounded, 'Google Drive', null),
      Destino.email => (Icons.mail_outline_rounded, context.t('E-mail', 'Email'), null),
      Destino.outros => (
        Icons.share_rounded,
        context.t('Outros apps', 'Other apps'),
        context.t('Telegram, Bluetooth e o que mais você tiver.', 'Telegram, Bluetooth and more.'),
      ),
      Destino.salvar => (
        Icons.download_rounded,
        context.t('Salvar no aparelho', 'Save to device'),
        context.t('Você escolhe a pasta.', 'You choose the folder.'),
      ),
    };
    return ItemOpcao(
      icone: icone,
      nome: nome,
      detalhe: detalhe,
      selo: _ocupado == destino
          ? const SizedBox.square(
              dimension: 20,
              child: CircularProgressIndicator(strokeWidth: 2.5),
            )
          : null,
      ultimo: destino == _destinos.last,
      aoTocar: () => _entregar(destino),
    );
  }
}
