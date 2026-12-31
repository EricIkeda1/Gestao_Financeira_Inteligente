import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../dados/pro.dart';
import '../escopo.dart';
import '../tema.dart';
import '../widgets/comuns.dart';
import '../widgets/itens_opcoes.dart';
import 'minha_assinatura.dart';
import 'permissao.dart';
import 'planos.dart';

/// Escolhe como enviar o convite, depois a permissão, e mostra o código.
class TelaConvidar extends StatefulWidget {
  const TelaConvidar({super.key, required this.carteira});
  final Carteira carteira;

  @override
  State<TelaConvidar> createState() => _TelaConvidarState();
}

class _TelaConvidarState extends State<TelaConvidar> {
  bool _porEmail = false;

  Future<void> _continuar() async {
    final codigo = await Navigator.push<String>(
      context,
      MaterialPageRoute(builder: (_) => TelaPermissao(carteiraId: widget.carteira.id)),
    );
    if (codigo == null || !mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) =>
          _FolhaCodigo(codigo: codigo, carteira: widget.carteira.nome, porEmail: _porEmail),
    );
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: Cabecalho(titulo: context.t('Convidar participante', 'Invite someone')),
    body: Coluna(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(margem, 12, margem, 24),
        children: [
          const Center(child: IconeRedondo(icone: Icons.mail_rounded, tamanho: 104)),
          const SizedBox(height: 18),
          Text(
            context.t('Convide um novo participante', 'Invite a new member'),
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 6),
          Text(
            context.t(
              'Escolha como deseja enviar o convite.',
              'Choose how to send the invite.',
            ),
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 15),
          ),
          const SizedBox(height: 26),
          OpcaoMarcavel(
            marca: Icon(Icons.key_rounded, size: 28, color: context.cores.destaque),
            nome: context.t('Código de convite', 'Invite code'),
            texto: context.t('Copie e envie por onde quiser.', 'Copy and send it anywhere.'),
            marcada: !_porEmail,
            aoTocar: () => setState(() => _porEmail = false),
          ),
          OpcaoMarcavel(
            marca: Icon(Icons.mail_outline_rounded, size: 28, color: context.cores.destaque),
            nome: context.t('E-mail', 'Email'),
            texto: context.t(
              'Abre seu app de e-mail com o convite pronto.',
              'Opens your email app with the invite ready.',
            ),
            marcada: _porEmail,
            aoTocar: () => setState(() => _porEmail = true),
          ),
        ],
      ),
    ),
    bottomNavigationBar: BarraDeAcao(
      texto: context.t('Continuar', 'Continue'),
      iconeFinal: Icons.arrow_forward_rounded,
      aoTocar: _continuar,
    ),
  );
}

class _FolhaCodigo extends StatefulWidget {
  const _FolhaCodigo({required this.codigo, required this.carteira, required this.porEmail});
  final String codigo;
  final String carteira;
  final bool porEmail;

  @override
  State<_FolhaCodigo> createState() => _FolhaCodigoState();
}

class _FolhaCodigoState extends State<_FolhaCodigo> {
  String get codigo => widget.codigo;
  String get carteira => widget.carteira;
  bool get porEmail => widget.porEmail;

  /// O aviso comum ficaria escondido atrás da folha.
  bool _copiado = false;

  String _mensagem(BuildContext context) {
    final nome = context.sessao.primeiroNome;
    return context.t(
      '$nome convidou você para a carteira "$carteira" no Gestão Financeira.\n\n'
          'No app, vá em Mais > Minhas carteiras > Entrar com código e digite:\n'
          '$codigo\n\nO código vale por 7 dias e para uma pessoa.',
      '$nome invited you to the "$carteira" wallet in Smart Finance.\n\n'
          'In the app, go to More > My wallets > Enter code and type:\n'
          '$codigo\n\nThe code is valid for 7 days and for one person.',
    );
  }

  Future<void> _copiar(BuildContext context) async {
    await Clipboard.setData(ClipboardData(text: _mensagem(context)));
    if (mounted) setState(() => _copiado = true);
  }

  Future<void> _email(BuildContext context) => abrirLink(
    context,
    Uri.parse(
      'mailto:?subject=${Uri.encodeComponent(context.t('Convite para a carteira $carteira', 'Invite to the $carteira wallet'))}'
      '&body=${Uri.encodeComponent(_mensagem(context))}',
    ),
  );

  @override
  Widget build(BuildContext context) {
    final c = context.cores;
    final copiar = _copiado
        ? context.t('Copiado!', 'Copied!')
        : context.t('Copiar convite', 'Copy invite');
    return FolhaFormulario(
      titulo: context.t('Convite pronto', 'Invite ready'),
      filhos: [
        Container(
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 12),
          decoration: BoxDecoration(
            color: c.destaqueSuave,
            borderRadius: BorderRadius.circular(16),
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: SelectableText(
              codigo,
              style: const TextStyle(
                fontSize: 26,
                letterSpacing: 1.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        Text(
          context.t(
            'Vale por 7 dias e para uma pessoa. Ele não aparece de novo depois que você fechar.',
            'Valid for 7 days and one person. It will not be shown again after you close this.',
          ),
          style: TextStyle(height: 1.4, color: c.textoSuave),
        ),
        const SizedBox(height: 18),
        FilledButton.icon(
          onPressed: () => porEmail ? _email(context) : _copiar(context),
          icon: Icon(
            porEmail
                ? Icons.mail_outline_rounded
                : _copiado
                ? Icons.check_rounded
                : Icons.copy_rounded,
          ),
          label: Text(
            porEmail
                ? context.t('Abrir e-mail', 'Open email')
                : copiar,
          ),
        ),
        const SizedBox(height: 6),
        TextButton(
          onPressed: () => porEmail ? _copiar(context) : _email(context),
          child: Text(
            porEmail
                ? copiar
                : context.t('Enviar por e-mail', 'Send by email'),
          ),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(context.t('Concluir', 'Done')),
        ),
      ],
    );
  }
}
