import 'package:material_ui/material_ui.dart';

import '../dados/pro.dart';
import '../escopo.dart';
import '../tema.dart';
import '../widgets/comuns.dart';
import '../widgets/coroa.dart';
import '../widgets/itens_opcoes.dart';
import 'minha_conta.dart';
import 'planos.dart';

const dourado = Color(0xFFF5A800);

String nomeDoPapel(BuildContext context, Papel papel) => switch (papel) {
  Papel.admin => context.t('Administrador', 'Administrator'),
  Papel.editor => 'Editor',
  Papel.leitura => context.t('Leitura', 'Viewer'),
};

String textoDoPapel(BuildContext context, Papel papel) => switch (papel) {
  Papel.admin => context.t(
    'Lança, edita e gerencia as pessoas da carteira.',
    'Adds, edits and manages the people in the wallet.',
  ),
  Papel.editor => context.t(
    'Pode lançar, editar e excluir movimentações.',
    'Can add, edit and delete entries.',
  ),
  Papel.leitura => context.t(
    'Apenas visualiza movimentações e relatórios.',
    'Can only view entries and reports.',
  ),
};

Widget marcaDoPapel(BuildContext context, Papel papel) => switch (papel) {
  Papel.admin => const Coroa(cor: dourado, tamanho: 30),
  Papel.editor => Icon(Icons.edit_outlined, size: 26, color: context.cores.destaque),
  Papel.leitura => Icon(Icons.visibility_outlined, size: 26, color: context.cores.destaque),
};

/// Escolhe o nível de acesso. Para alguém que já participa, grava a mudança;
/// para um convite novo, devolve o código gerado.
class TelaPermissao extends StatefulWidget {
  const TelaPermissao({super.key, required this.carteiraId, this.pessoa});
  final String carteiraId;
  final Pessoa? pessoa;

  @override
  State<TelaPermissao> createState() => _TelaPermissaoState();
}

class _TelaPermissaoState extends State<TelaPermissao> {
  late Papel _papel = widget.pessoa?.papel ?? Papel.editor;
  bool _ocupado = false;

  Future<void> _continuar() async {
    setState(() => _ocupado = true);
    final repositorio = context.repositorio;
    final pessoa = widget.pessoa;
    try {
      String? codigo;
      if (pessoa == null) {
        codigo = await repositorio.criarConvite(widget.carteiraId, _papel);
      } else {
        await repositorio.mudarPapel(widget.carteiraId, pessoa.id, _papel);
      }
      if (mounted) Navigator.pop(context, codigo);
    } catch (erro) {
      if (!mounted) return;
      setState(() => _ocupado = false);
      avisar(context, explicarErro(context, erro));
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.cores;
    final nome = widget.pessoa?.nome ?? context.t('Novo participante', 'New member');
    return Scaffold(
      appBar: Cabecalho(titulo: context.t('Definir permissão', 'Set permission')),
      body: Coluna(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(margem, 8, margem, 24),
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                ExcludeSemantics(
                  child: CircleAvatar(
                    radius: 27,
                    backgroundColor: c.destaqueSuave,
                    foregroundColor: c.textoDestaque,
                    child: Text(
                      iniciais(nome),
                      textScaler: TextScaler.noScaling,
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Flexible(
                  child: Text(
                    nome,
                    style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 24),
            Text(
              context.t('Escolha o nível de acesso:', 'Choose the access level:'),
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 12),
            for (final papel in Papel.values)
              OpcaoMarcavel(
                marca: marcaDoPapel(context, papel),
                nome: nomeDoPapel(context, papel),
                texto: textoDoPapel(context, papel),
                marcada: papel == _papel,
                aoTocar: () => setState(() => _papel = papel),
              ),
          ],
        ),
      ),
      bottomNavigationBar: BarraDeAcao(
        texto: widget.pessoa == null
            ? context.t('Gerar convite', 'Create invite')
            : context.t('Salvar', 'Save'),
        icone: widget.pessoa == null ? Icons.person_add_alt_1_rounded : Icons.check_rounded,
        ocupado: _ocupado,
        aoTocar: _continuar,
      ),
    );
  }
}
