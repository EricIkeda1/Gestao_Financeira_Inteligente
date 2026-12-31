import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../dados/modelos.dart';
import '../escopo.dart';
import '../importacao/arquivo.dart';
import '../tema.dart';
import '../widgets/comuns.dart';
import '../widgets/itens_opcoes.dart';
import 'conferir_planilha.dart';

/// Escolhe a planilha e mostra o histórico do que já foi importado.
class TelaImportar extends StatefulWidget {
  const TelaImportar({super.key, this.escolher = escolherArquivo});

  /// Os testes trocam o seletor de arquivos do aparelho.
  final Future<ArquivoRecebido?> Function() escolher;

  @override
  State<TelaImportar> createState() => _TelaImportarState();
}

class _TelaImportarState extends State<TelaImportar> {
  Future<void> _conferir(ArquivoRecebido arquivo) => Navigator.push(
    context,
    MaterialPageRoute<void>(builder: (_) => TelaConferirPlanilha(arquivo: arquivo)),
  );

  Future<void> _escolher() async {
    if (!podeEditar(context)) return;
    try {
      final arquivo = await widget.escolher();
      if (arquivo != null && mounted) await _conferir(arquivo);
    } catch (_) {
      if (!mounted) return;
      avisar(
        context,
        context.t('Não foi possível abrir o arquivo.', 'Could not open the file.'),
      );
    }
  }

  Future<void> _colar() async {
    if (!podeEditar(context)) return;
    final texto = (await Clipboard.getData(Clipboard.kTextPlain))?.text ?? '';
    if (!mounted) return;
    if (!texto.trim().contains('\n')) {
      avisar(
        context,
        context.t(
          'Copie as linhas da planilha antes, com os títulos das colunas.',
          'First copy the spreadsheet rows, with the column titles.',
        ),
      );
      return;
    }
    await _conferir(
      ArquivoRecebido(context.t('Tabela colada', 'Pasted table'), utf8.encode(texto)),
    );
  }

  Future<void> _desfazer(Importacao i) async {
    if (!podeEditar(context)) return;
    final repositorio = context.repositorio;
    final confirmou = await confirmar(
      context,
      titulo: context.t('Desfazer importação?', 'Undo import?'),
      texto: context.t(
        'Os ${i.quantidade} lançamentos de "${i.arquivo}" serão apagados, inclusive os que '
            'você editou depois.',
        'The ${i.quantidade} entries from "${i.arquivo}" will be deleted, including any you '
            'edited later.',
      ),
      acao: context.t('Desfazer', 'Undo'),
    );
    if (!confirmou || !mounted) return;
    try {
      await repositorio.desfazerImportacao(i.id);
    } catch (erro) {
      if (mounted) avisar(context, explicarErro(context, erro));
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.cores;
    final suave = TextStyle(fontSize: 14, height: 1.4, color: c.textoSuave);
    return Scaffold(
      appBar: Cabecalho(titulo: context.t('Importar planilha', 'Import spreadsheet')),
      body: Coluna(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(margem, 12, margem, 24),
          children: [
            const Center(child: IconeRedondo(icone: Icons.table_chart_outlined, tamanho: 92)),
            const SizedBox(height: 16),
            Text(
              context.t('Traga seus lançamentos', 'Bring your entries'),
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 6),
            Text(
              context.t(
                'O app descobre sozinho as datas, os valores, as descrições e as categorias. '
                    'Você confere tudo antes de salvar.',
                'The app finds the dates, amounts, descriptions and categories by itself. '
                    'You review everything before saving.',
              ),
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 15, height: 1.4),
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: _escolher,
              icon: const Icon(Icons.upload_file_rounded),
              label: Text(context.t('Escolher arquivo', 'Choose file')),
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(50)),
              onPressed: _colar,
              icon: const Icon(Icons.content_paste_rounded),
              label: Text(context.t('Colar tabela copiada', 'Paste copied table')),
            ),
            const SizedBox(height: 12),
            Text(
              [
                context.t(
                  'Aceita Excel (.xlsx), CSV, extrato em OFX e banco de dados de outro app '
                      '(.sqlite ou .db).',
                  'Accepts Excel (.xlsx), CSV, OFX statements and databases from other apps '
                      '(.sqlite or .db).',
                ),
                if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android)
                  context.t(
                    'Em outros apps, você também pode tocar em Compartilhar e escolher este.',
                    'In other apps, you can also tap Share and choose this one.',
                  ),
              ].join(' '),
              textAlign: TextAlign.center,
              style: suave,
            ),
            const SizedBox(height: 10),
            SecaoOpcoes(context.t('Histórico', 'History')),
            Carregador<List<Importacao>>(
              chave: 0,
              buscar: context.repositorio.importacoes,
              construir: (context, importacoes) => importacoes.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.symmetric(vertical: 18),
                      child: Text(
                        context.t(
                          'As planilhas importadas aparecem aqui, e dá para desfazer.',
                          'Imported spreadsheets show up here, and you can undo them.',
                        ),
                        textAlign: TextAlign.center,
                        style: suave,
                      ),
                    )
                  : Column(children: [for (final i in importacoes) _linha(context, i)]),
            ),
          ],
        ),
      ),
    );
  }

  Widget _linha(BuildContext context, Importacao i) => ListTile(
    contentPadding: const EdgeInsets.only(left: 4),
    leading: const IconeRedondo(icone: Icons.description_outlined, tamanho: 42),
    title: Text(
      i.arquivo,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(fontWeight: FontWeight.w600),
    ),
    subtitle: Text(
      '${quantosLancamentos(context, i.quantidade)} • ${context.formatos.dataCompleta(i.quando)}',
    ),
    trailing: IconButton(
      icon: const Icon(Icons.undo_rounded),
      tooltip: context.t('Desfazer ${i.arquivo}', 'Undo ${i.arquivo}'),
      onPressed: () => _desfazer(i),
    ),
  );
}
