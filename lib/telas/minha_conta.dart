import 'package:material_ui/material_ui.dart';

import '../escopo.dart';
import '../tema.dart';
import '../widgets/campo_formulario.dart';
import '../widgets/comuns.dart';
import '../widgets/coroa.dart';
import '../widgets/itens_opcoes.dart';
import '../widgets/regras_da_senha.dart';
import 'minha_assinatura.dart';
import 'planos.dart';

class TelaMinhaConta extends StatelessWidget {
  const TelaMinhaConta({super.key});

  Future<void> _abrir(BuildContext context, Widget folha) => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => folha,
  );

  @override
  Widget build(BuildContext context) {
    final c = context.cores;
    final sessao = context.sessao;
    final repositorio = context.repositorio;
    return Scaffold(
      appBar: Cabecalho(titulo: context.t('Minha conta', 'My account')),
      body: Coluna(
        child: ListenableBuilder(
          listenable: Listenable.merge([sessao, repositorio]),
          builder: (context, _) => ListView(
            padding: const EdgeInsets.fromLTRB(margem, 12, margem, 24),
            children: [
              ExcludeSemantics(
                child: Center(
                  child: CircleAvatar(
                    radius: 40,
                    backgroundColor: c.destaque,
                    foregroundColor: c.sobreDestaque,
                    child: Text(
                      iniciais(sessao.nome),
                      textScaler: TextScaler.noScaling,
                      style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                sessao.nome,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
              ),
              SecaoOpcoes(context.t('Seus dados', 'Your details')),
              ItemOpcao(
                icone: Icons.person_outline_rounded,
                nome: context.t('Nome', 'Name'),
                detalhe: sessao.nome,
                aoTocar: () => _abrir(context, const _FolhaNome()),
              ),
              ItemOpcao(
                icone: Icons.mail_outline_rounded,
                nome: context.t('E-mail', 'Email'),
                detalhe: sessao.email,
              ),
              _linhaDoPlano(context),
              SecaoOpcoes(context.t('Segurança', 'Security')),
              if (sessao.google.disponivel && !sessao.comGoogle && !sessao.emailConfirmado)
                ItemOpcao(
                  icone: Icons.mark_email_read_outlined,
                  nome: context.t('Confirmar e-mail', 'Confirm email'),
                  detalhe: context.t(
                    'Assim a senha continua valendo se você entrar com o Google.',
                    'So your password keeps working if you sign in with Google.',
                  ),
                  aoTocar: () => _abrir(context, const _FolhaConfirmarEmail()),
                ),
              if (sessao.comGoogle)
                ItemOpcao(
                  icone: Icons.verified_user_outlined,
                  nome: context.t('Entrada pelo Google', 'Signed in with Google'),
                  detalhe: [
                    context.t(
                      'A senha é a da sua conta Google.',
                      'Your password is the one from your Google account.',
                    ),
                    if (sessao.motivoDaAba.isNotEmpty) '(${sessao.motivoDaAba})',
                  ].join('\n'),
                  ultimo: true,
                )
              else
                ItemOpcao(
                  icone: Icons.lock_outline_rounded,
                  nome: context.t('Trocar senha', 'Change password'),
                  aoTocar: () => _abrir(context, const _FolhaSenha()),
                  ultimo: true,
                ),
              // Quem tem o plano permanente não apaga a conta por aqui. Antes de
              // carregar, ainda não dá para saber.
              if (repositorio.carteira != null &&
                  !(repositorio.assinatura?.permanente ?? false))
                ItemOpcao(
                  estilo: EstiloItem.perigo,
                  icone: Icons.delete_forever_outlined,
                  nome: context.t('Deletar conta', 'Delete account'),
                  detalhe: context.t(
                    'Apaga sua conta e todos os lançamentos.',
                    'Deletes your account and all entries.',
                  ),
                  aoTocar: () => _abrir(context, const _FolhaDeletar()),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _linhaDoPlano(BuildContext context) {
    final assinatura = context.repositorio.assinatura;
    final plano = planoDaConta(context);
    return ItemOpcao(
      marca: Coroa(cor: context.cores.destaque, tamanho: 28),
      nome: context.t('Plano', 'Plan'),
      detalhe: assinatura == null
          ? plano
          : '$plano\n${validadeDaAssinatura(context, assinatura)}',
      aoTocar: () => Navigator.push(
        context,
        MaterialPageRoute<void>(
          builder: (_) => assinatura == null ? const TelaPlanos() : const TelaMinhaAssinatura(),
        ),
      ),
      ultimo: true,
    );
  }
}

/// "Eric Ikeda" → "EI"
String iniciais(String nome) {
  final partes = nome.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
  if (partes.isEmpty) return '?';
  final letras = partes.length == 1 ? [partes.first] : [partes.first, partes.last];
  return letras.map((p) => p.characters.first.toUpperCase()).join();
}

class _FolhaNome extends StatefulWidget {
  const _FolhaNome();

  @override
  State<_FolhaNome> createState() => _FolhaNomeState();
}

class _FolhaNomeState extends State<_FolhaNome> {
  late final _nome = TextEditingController(text: context.sessao.nome);
  String? _erro;
  bool _ocupado = false;

  @override
  void dispose() {
    _nome.dispose();
    super.dispose();
  }

  Future<void> _salvar() async {
    if (_nome.text.trim().isEmpty) {
      setState(() => _erro = context.t('Diga seu nome.', 'Enter your name.'));
      return;
    }
    setState(() {
      _erro = null;
      _ocupado = true;
    });
    try {
      await context.sessao.mudarNome(_nome.text);
      if (mounted) Navigator.pop(context);
    } catch (erro) {
      if (!mounted) return;
      setState(() {
        _ocupado = false;
        _erro = explicarErro(context, erro);
      });
    }
  }

  @override
  Widget build(BuildContext context) => FolhaFormulario(
    titulo: context.t('Seu nome', 'Your name'),
    filhos: [
      TextField(
        controller: _nome,
        maxLength: 60,
        textCapitalization: TextCapitalization.words,
        onSubmitted: (_) => _salvar(),
        decoration: InputDecoration(
          labelText: context.t('Nome', 'Name'),
          counterText: '',
          errorText: _erro,
        ),
      ),
      const SizedBox(height: 20),
      BotaoSalvar(texto: context.t('Salvar', 'Save'), ocupado: _ocupado, aoTocar: _salvar),
    ],
  );
}

class _FolhaSenha extends StatefulWidget {
  const _FolhaSenha();

  @override
  State<_FolhaSenha> createState() => _FolhaSenhaState();
}

class _FolhaSenhaState extends State<_FolhaSenha> {
  final _atual = TextEditingController();
  final _nova = TextEditingController();
  String? _erroAtual;
  String? _erroNova;
  bool _verSenhas = false;
  bool _ocupado = false;

  @override
  void dispose() {
    _atual.dispose();
    _nova.dispose();
    super.dispose();
  }

  Future<void> _salvar() async {
    setState(() {
      _erroAtual = _atual.text.isEmpty
          ? context.t('Digite a senha atual.', 'Enter your current password.')
          : null;
      _erroNova = erroDaSenhaNova(context, _nova.text);
    });
    if (_erroAtual != null || _erroNova != null) return;

    setState(() => _ocupado = true);
    try {
      await context.sessao.mudarSenha(atual: _atual.text, nova: _nova.text);
      if (!mounted) return;
      avisar(context, context.t('Senha trocada.', 'Password changed.'));
      Navigator.pop(context);
    } catch (erro) {
      if (!mounted) return;
      setState(() {
        _ocupado = false;
        _erroAtual = explicarErro(context, erro);
      });
    }
  }

  @override
  Widget build(BuildContext context) => FolhaFormulario(
    titulo: context.t('Trocar senha', 'Change password'),
    filhos: [
      TextField(
        controller: _atual,
        obscureText: !_verSenhas,
        maxLength: 128,
        autofillHints: const [AutofillHints.password],
        textInputAction: TextInputAction.next,
        decoration: InputDecoration(
          labelText: context.t('Senha atual', 'Current password'),
          counterText: '',
          errorText: _erroAtual,
        ),
      ),
      const SizedBox(height: 14),
      TextField(
        controller: _nova,
        obscureText: !_verSenhas,
        maxLength: 128,
        autofillHints: const [AutofillHints.newPassword],
        onSubmitted: (_) => _salvar(),
        decoration: InputDecoration(
          labelText: context.t('Nova senha', 'New password'),
          counterText: '',
          errorText: _erroNova,
        ),
      ),
      const SizedBox(height: 14),
      RegrasDaSenha(senha: _nova),
      CheckboxListTile(
        contentPadding: EdgeInsets.zero,
        controlAffinity: ListTileControlAffinity.leading,
        title: Text(context.t('Mostrar senhas', 'Show passwords')),
        value: _verSenhas,
        onChanged: (v) => setState(() => _verSenhas = v ?? false),
      ),
      Text(
        context.t(
          'Os outros aparelhos conectados à sua conta terão que entrar de novo.',
          'Other devices signed in to your account will need to sign in again.',
        ),
        style: TextStyle(fontSize: 13, color: context.cores.textoSuave),
      ),
      const SizedBox(height: 16),
      BotaoSalvar(
        texto: context.t('Trocar senha', 'Change password'),
        ocupado: _ocupado,
        aoTocar: _salvar,
      ),
    ],
  );
}

/// Manda um código para o e-mail e confere.
class _FolhaConfirmarEmail extends StatefulWidget {
  const _FolhaConfirmarEmail();

  @override
  State<_FolhaConfirmarEmail> createState() => _FolhaConfirmarEmailState();
}

class _FolhaConfirmarEmailState extends State<_FolhaConfirmarEmail> {
  final _codigo = TextEditingController();
  String? _erro;
  bool _enviado = false;
  bool _ocupado = false;

  @override
  void dispose() {
    _codigo.dispose();
    super.dispose();
  }

  Future<void> _seguir() async {
    if (_enviado && _codigo.text.trim().isEmpty) {
      setState(() => _erro = context.t('Digite o código.', 'Enter the code.'));
      return;
    }
    setState(() {
      _erro = null;
      _ocupado = true;
    });
    final sessao = context.sessao;
    try {
      if (!_enviado) {
        await sessao.pedirCodigoDeConfirmacao();
        if (mounted) setState(() => _enviado = true);
        return;
      }
      await sessao.confirmarEmail(_codigo.text);
      if (!mounted) return;
      avisar(
        context,
        context.t(
          'E-mail confirmado. Você pode entrar com a senha ou com o Google.',
          'Email confirmed. You can sign in with your password or with Google.',
        ),
      );
      Navigator.pop(context);
    } catch (erro) {
      if (mounted) setState(() => _erro = explicarErro(context, erro));
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final email = context.sessao.email;
    return FolhaFormulario(
      titulo: context.t('Confirmar e-mail', 'Confirm email'),
      filhos: [
        Text(
          _enviado
              ? context.t(
                  'Enviamos um código para $email. Veja também a caixa de spam.',
                  'We sent a code to $email. Check your spam folder too.',
                )
              : context.t(
                  'Vamos enviar um código para $email.',
                  'We will send a code to $email.',
                ),
          style: const TextStyle(height: 1.45),
        ),
        const SizedBox(height: 16),
        if (_enviado) ...[
          TextField(
            controller: _codigo,
            keyboardType: TextInputType.number,
            autofillHints: const [AutofillHints.oneTimeCode],
            onSubmitted: (_) => _seguir(),
            decoration: InputDecoration(labelText: context.t('Código', 'Code'), errorText: _erro),
          ),
          const SizedBox(height: 16),
        ] else if (_erro case final erro?) ...[
          Text(erro, style: TextStyle(color: context.cores.erro)),
          const SizedBox(height: 12),
        ],
        BotaoSalvar(
          texto: _enviado
              ? context.t('Confirmar', 'Confirm')
              : context.t('Enviar código', 'Send code'),
          ocupado: _ocupado,
          aoTocar: _seguir,
        ),
      ],
    );
  }
}

class _FolhaDeletar extends StatefulWidget {
  const _FolhaDeletar();

  @override
  State<_FolhaDeletar> createState() => _FolhaDeletarState();
}

class _FolhaDeletarState extends State<_FolhaDeletar> {
  /// A senha ou, para quem entrou pelo Google, o código mandado por e-mail.
  final _senha = TextEditingController();
  bool _codigoEnviado = false;
  String? _erro;
  bool _entendi = false;
  bool _ocupado = false;

  @override
  void dispose() {
    _senha.dispose();
    super.dispose();
  }

  Future<void> _deletar() async {
    final comGoogle = context.sessao.comGoogle;
    if ((!comGoogle || _codigoEnviado) && _senha.text.trim().isEmpty) {
      setState(
        () => _erro = comGoogle
            ? context.t('Digite o código.', 'Enter the code.')
            : context.t('Digite sua senha.', 'Enter your password.'),
      );
      return;
    }
    setState(() {
      _erro = null;
      _ocupado = true;
    });
    final sessao = context.sessao;
    final repositorio = context.repositorio;
    // Ao terminar, o app volta ao login e esta folha já não existe.
    final avisos = ScaffoldMessenger.of(context);
    final sucesso = context.t('Conta deletada.', 'Account deleted.');
    try {
      if (!comGoogle) {
        await sessao.conferirSenha(_senha.text);
      } else if (_codigoEnviado) {
        await sessao.conferirCodigo(_senha.text);
      } else {
        await sessao.pedirCodigoParaConferir();
        if (!mounted) return;
        setState(() {
          _codigoEnviado = true;
          _ocupado = false;
        });
        return;
      }
      await repositorio.excluirUsuario();
      await sessao.esquecer();
      avisos.showSnackBar(SnackBar(content: Text(sucesso)));
    } catch (erro) {
      if (!mounted) return;
      setState(() {
        _ocupado = false;
        _erro = explicarErro(context, erro);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.cores;
    final assinatura = context.repositorio.assinatura;
    final comGoogle = context.sessao.comGoogle;
    return FolhaFormulario(
      titulo: context.t('Deletar conta', 'Delete account'),
      filhos: [
        Text(
          context.t(
            'Seu login, lançamentos, categorias, contas e transferências serão apagados '
                'para sempre. Não dá para desfazer.',
            'Your login, entries, categories, accounts and transfers will be deleted '
                'forever. This cannot be undone.',
          ),
          style: const TextStyle(height: 1.45),
        ),
        if (assinatura != null) ...[
          const SizedBox(height: 12),
          Text(
            context.t(
              'Só o seu plano fica guardado (${nomeDoPlano(context, assinatura.planoId)}, até '
                  '${context.formatos.dataCompleta(assinatura.validaAte)}). Para ele voltar, crie a '
                  'conta com este mesmo e-mail.',
              'Only your plan is kept (${nomeDoPlano(context, assinatura.planoId)}, until '
                  '${context.formatos.dataCompleta(assinatura.validaAte)}). To get it back, sign up '
                  'with this same email.',
            ),
            style: const TextStyle(height: 1.45, fontWeight: FontWeight.w600),
          ),
        ],
        const SizedBox(height: 16),
        if (comGoogle)
          Text(
            _codigoEnviado
                ? context.t(
                    'Enviamos um código para ${context.sessao.email}. Veja também a caixa de spam.',
                    'We sent a code to ${context.sessao.email}. Check your spam folder too.',
                  )
                : context.t(
                    'Para confirmar que é você, vamos mandar um código para '
                        '${context.sessao.email}.',
                    'To confirm it is you, we will send a code to ${context.sessao.email}.',
                  ),
            style: const TextStyle(height: 1.45),
          ),
        if (comGoogle && !_codigoEnviado) ...[
          if (_erro case final erro?)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(erro, style: TextStyle(color: c.erro)),
            ),
        ] else ...[
          if (comGoogle) const SizedBox(height: 12),
          TextField(
            controller: _senha,
            obscureText: !comGoogle,
            keyboardType: comGoogle ? TextInputType.number : null,
            maxLength: 128,
            autofillHints: [comGoogle ? AutofillHints.oneTimeCode : AutofillHints.password],
            decoration: InputDecoration(
              labelText: comGoogle
                  ? context.t('Código', 'Code')
                  : context.t('Sua senha', 'Your password'),
              counterText: '',
              errorText: _erro,
            ),
          ),
        ],
        CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          title: Text(
            context.t(
              'Entendo que vou perder todos os meus dados',
              'I understand I will lose all my data',
            ),
          ),
          value: _entendi,
          onChanged: _ocupado ? null : (v) => setState(() => _entendi = v ?? false),
        ),
        const SizedBox(height: 12),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: c.escuro ? c.erro : const Color(0xFFC00707),
            foregroundColor: c.escuro ? Cores.sobreVivo : Colors.white,
          ),
          onPressed: _entendi && !_ocupado ? _deletar : null,
          child: Text(
            comGoogle && !_codigoEnviado
                ? context.t('Enviar código', 'Send code')
                : _ocupado
                ? context.t('Deletando...', 'Deleting...')
                : context.t('Deletar para sempre', 'Delete forever'),
          ),
        ),
        const SizedBox(height: 4),
        TextButton(
          onPressed: _ocupado ? null : () => Navigator.pop(context),
          child: Text(context.t('Cancelar', 'Cancel')),
        ),
      ],
    );
  }
}
