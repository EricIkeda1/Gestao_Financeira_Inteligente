import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

import '../dados/erros.dart';
import '../dados/sessao.dart';
import '../escopo.dart';
import '../tema.dart';
import '../widgets/ondas.dart';
import '../widgets/regras_da_senha.dart';
import '../widgets/transicoes.dart';
import 'inicio.dart';
import 'termos.dart';

enum _Modo { entrar, cadastrar, pedirCodigo, novaSenha }

/// Entrar, criar conta e recuperar a senha.
class TelaEntrar extends StatefulWidget {
  const TelaEntrar({super.key});

  @override
  State<TelaEntrar> createState() => _TelaEntrarState();
}

class _TelaEntrarState extends State<TelaEntrar> {
  final _formulario = GlobalKey<FormState>();
  final _nome = TextEditingController();
  final _email = TextEditingController();
  final _senha = TextEditingController();
  final _confirmacao = TextEditingController();
  final _codigo = TextEditingController();
  late final _verTermos = TapGestureRecognizer()..onTap = () => _abrirTermos(privacidade: false);
  late final _verPrivacidade = TapGestureRecognizer()
    ..onTap = () => _abrirTermos(privacidade: true);
  late final AppLifecycleListener _ciclo;
  _Modo _modo = _Modo.entrar;
  bool _manter = true;
  bool _ocupado = false;
  String? _erro;

  @override
  void initState() {
    super.initState();
    _ciclo = AppLifecycleListener(onResume: _voltouDoGoogle);
    WidgetsBinding.instance.addPostFrameCallback((_) => _voltouDoGoogle());
  }

  @override
  void dispose() {
    _ciclo.dispose();
    for (final c in [_nome, _email, _senha, _confirmacao, _codigo]) {
      c.dispose();
    }
    _verTermos.dispose();
    _verPrivacidade.dispose();
    super.dispose();
  }

  void _abrirTermos({required bool privacidade}) => Navigator.push(
    context,
    MaterialPageRoute<void>(builder: (_) => TelaTermos(privacidade: privacidade)),
  );

  /// O e-mail continua preenchido de uma tela para a outra; a senha, não.
  void _mudar(_Modo modo) => setState(() {
    _modo = modo;
    _erro = null;
    _senha.clear();
    _confirmacao.clear();
    _codigo.clear();
  });

  void _voltar() {
    if (_ocupado) return;
    _mudar(_modo == _Modo.novaSenha ? _Modo.pedirCodigo : _Modo.entrar);
  }

  Future<void> _enviar() async {
    if (_ocupado || !_formulario.currentState!.validate()) return;
    final sessao = context.sessao;
    await _esperar(() async {
      switch (_modo) {
        case _Modo.entrar:
          await sessao.entrar(_email.text, _senha.text, manter: _manter);
        case _Modo.cadastrar:
          await sessao.cadastrar(_nome.text, _email.text, _senha.text);
        case _Modo.pedirCodigo:
          await sessao.pedirCodigo(_email.text);
          if (mounted) _mudar(_Modo.novaSenha);
        case _Modo.novaSenha:
          await sessao.trocarSenha(_email.text, _codigo.text, _senha.text);
          await sessao.entrar(_email.text, _senha.text, manter: _manter);
      }
    });
  }

  Future<void> _entrarComGoogle() async {
    final sessao = context.sessao;
    // Ao entrar, esta tela já não existe.
    final avisos = ScaffoldMessenger.of(context);
    final semSenha = context.t(
      'Você entrou com o Google. A senha antiga deixou de valer; para criar outra, use '
          '"Esqueceu a senha?" na tela de entrada.',
      'You signed in with Google. Your old password no longer works; to create another, use '
          '"Forgot password?" on the sign-in screen.',
    );
    await _esperar(() => sessao.comecarGoogle(manter: _manter));
    if (sessao.estado == EstadoSessao.dentro && sessao.senhaRemovida) {
      avisos.showSnackBar(
        SnackBar(content: Text(semSenha), duration: const Duration(seconds: 8)),
      );
    }
  }

  /// A aba do Google chamou o app de volta: termina o login.
  Future<void> _voltouDoGoogle() async {
    if (!mounted || _ocupado || !context.sessao.esperandoGoogle) return;
    await _esperar(context.sessao.terminarGoogle);
  }

  /// Com o código do erro, quem dá suporte descobre o que aconteceu.
  String _explicar(Object erro) {
    final texto = explicarErro(context, erro);
    final semExplicacao =
        erro is ErroApp &&
        erro.detalhe.isNotEmpty &&
        (erro.falha == Falha.desconhecida || erro.falha == Falha.googleIndisponivel);
    return semExplicacao ? '$texto\n(${erro.detalhe})' : texto;
  }

  Future<void> _reenviar() => _esperar(() async {
    await context.sessao.pedirCodigo(_email.text);
    if (mounted) avisar(context, context.t('Enviamos outro código.', 'We sent another code.'));
  });

  Future<void> _esperar(Future<void> Function() acao) async {
    FocusScope.of(context).unfocus();
    setState(() {
      _ocupado = true;
      _erro = null;
    });
    try {
      await acao();
    } catch (erro) {
      if (!mounted) return;
      if (erro is ErroApp && erro.falha == Falha.emailEmUso) _mudar(_Modo.entrar);
      setState(() => _erro = _explicar(erro));
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final inicial = _modo == _Modo.entrar;
    return PopScope(
      canPop: inicial,
      onPopInvokedWithResult: (saiu, _) {
        if (!saiu) _voltar();
      },
      child: Scaffold(
        body: FundoDeOndas(
          child: SafeArea(
            child: Column(
              children: [
                if (!inicial)
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: Padding(
                      padding: const EdgeInsets.only(left: 8, top: 4),
                      child: IconButton(
                        icon: const Icon(Icons.arrow_back_rounded),
                        tooltip: context.t('Voltar', 'Back'),
                        onPressed: _voltar,
                      ),
                    ),
                  ),
                Expanded(
                  child: Center(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(26, 8, 26, 24),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 420),
                        child: _comEstilo(
                          AutofillGroup(
                            child: Form(
                              key: _formulario,
                              child: TweenAnimationBuilder<double>(
                                key: ValueKey(_modo),
                                tween: Tween(begin: 0, end: 1),
                                duration: duracaoPara(context),
                                curve: Curves.easeOutCubic,
                                builder: (context, t, conteudo) => Opacity(
                                  opacity: t,
                                  child: Transform.translate(
                                    offset: Offset(0, 16 * (1 - t)),
                                    child: conteudo,
                                  ),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.stretch,
                                  children: switch (_modo) {
                                    _Modo.entrar => _entrar(context),
                                    _Modo.cadastrar => _cadastrar(context),
                                    _Modo.pedirCodigo => _pedirCodigo(context),
                                    _Modo.novaSenha => _novaSenha(context),
                                  },
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Campos mais altos e arredondados que os do resto do app.
  Widget _comEstilo(Widget filho) {
    final tema = Theme.of(context);
    final c = context.cores;
    OutlineInputBorder contorno(Color cor, double largura) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(16),
      borderSide: BorderSide(color: cor, width: largura),
    );
    return Theme(
      data: tema.copyWith(
        inputDecorationTheme: tema.inputDecorationTheme.copyWith(
          fillColor: c.escuro ? c.campo : Colors.white.withValues(alpha: .7),
          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
          prefixIconColor: c.textoSuave,
          suffixIconColor: c.textoSuave,
          labelStyle: TextStyle(fontSize: 15, color: c.textoSuave),
          enabledBorder: contorno(c.borda, 1.5),
          focusedBorder: contorno(c.destaque, 2),
          errorBorder: contorno(c.erro, 1.5),
          focusedErrorBorder: contorno(c.erro, 2),
        ),
      ),
      child: filho,
    );
  }

  static const _espaco = SizedBox(height: 14);

  List<Widget> _entrar(BuildContext context) => [
    ..._titulo(
      context.t('Gestão Financeira\nInteligente', 'Smart Finance'),
      context.t(
        'Controle suas finanças, de forma simples e inteligente.',
        'Manage your money in a simple, smart way.',
      ),
      logotipo: 78,
    ),
    _campoEmail(),
    _espaco,
    _CampoSenha(
      controle: _senha,
      rotulo: context.t('Senha', 'Password'),
      dica: AutofillHints.password,
      aoEnviar: _enviar,
      validar: (v) => v.isEmpty ? context.t('Digite sua senha.', 'Enter your password.') : null,
    ),
    Align(
      alignment: AlignmentDirectional.centerEnd,
      child: TextButton(
        onPressed: _ocupado ? null : () => _mudar(_Modo.pedirCodigo),
        child: Text(context.t('Esqueceu a senha?', 'Forgot password?')),
      ),
    ),
    CheckboxListTile(
      contentPadding: EdgeInsets.zero,
      dense: true,
      controlAffinity: ListTileControlAffinity.leading,
      title: Text(
        context.t('Manter conectado neste dispositivo', 'Stay signed in on this device'),
        style: const TextStyle(fontSize: 14),
      ),
      value: _manter,
      onChanged: (v) => setState(() => _manter = v ?? true),
    ),
    const SizedBox(height: 8),
    ..._acao(context.t('Entrar', 'Sign in'), Icons.arrow_forward_rounded),
    if (context.sessao.google.disponivel) ...[
      _ou(context),
      _botaoGoogle(context, context.t('Continuar com o Google', 'Continue with Google')),
    ],
    const SizedBox(height: 14),
    _trocar(
      context.t('Não tem conta?', 'No account?'),
      context.t('Criar agora', 'Create one'),
      _Modo.cadastrar,
    ),
    const SizedBox(height: 6),
    _aceite(context),
  ];

  List<Widget> _cadastrar(BuildContext context) => [
    ..._titulo(
      context.t('Criar sua conta', 'Create your account'),
      context.t('É rápido, fácil e gratuito.', 'Quick, easy and free.'),
      logotipo: 66,
    ),
    if (context.sessao.google.disponivel) ...[
      _botaoGoogle(context, context.t('Cadastrar com o Google', 'Sign up with Google')),
      _ou(context),
    ],
    TextFormField(
      controller: _nome,
      maxLength: 60,
      textCapitalization: TextCapitalization.words,
      textInputAction: TextInputAction.next,
      autofillHints: const [AutofillHints.name],
      decoration: InputDecoration(
        labelText: context.t('Nome completo', 'Full name'),
        prefixIcon: const Icon(Icons.person_outline_rounded),
        counterText: '',
      ),
      validator: (v) =>
          (v ?? '').trim().isEmpty ? context.t('Diga seu nome.', 'Enter your name.') : null,
    ),
    _espaco,
    _campoEmail(),
    _espaco,
    ..._senhaNova(context, context.t('Senha', 'Password')),
    const SizedBox(height: 18),
    ..._acao(context.t('Criar conta', 'Create account'), Icons.check_rounded),
    const SizedBox(height: 10),
    _trocar(
      context.t('Já tem conta?', 'Have an account?'),
      context.t('Entrar', 'Sign in'),
      _Modo.entrar,
    ),
  ];

  List<Widget> _pedirCodigo(BuildContext context) => [
    ..._titulo(
      context.t('Recuperar sua senha', 'Reset your password'),
      context.t(
        'Enviaremos um código de verificação para o seu e-mail.',
        'We will send a verification code to your email.',
      ),
      logotipo: 78,
    ),
    _campoEmail(ultimo: true),
    const SizedBox(height: 24),
    ..._acao(context.t('Enviar código', 'Send code'), Icons.send_rounded),
    const SizedBox(height: 28),
    _naoRecebeu(context),
    const SizedBox(height: 20),
    _voltarAoLogin(context),
  ];

  List<Widget> _novaSenha(BuildContext context) => [
    ..._titulo(
      context.t('Criar nova senha', 'Create a new password'),
      context.t(
        'Enviamos um código para ${_email.text.trim()}.',
        'We sent a code to ${_email.text.trim()}.',
      ),
      logotipo: 66,
    ),
    TextFormField(
      controller: _codigo,
      keyboardType: TextInputType.number,
      textInputAction: TextInputAction.next,
      autofillHints: const [AutofillHints.oneTimeCode],
      decoration: InputDecoration(
        labelText: context.t('Código', 'Code'),
        prefixIcon: const Icon(Icons.pin_outlined),
      ),
      validator: (v) =>
          (v ?? '').trim().isEmpty ? context.t('Digite o código.', 'Enter the code.') : null,
    ),
    _espaco,
    ..._senhaNova(context, context.t('Nova senha', 'New password')),
    const SizedBox(height: 18),
    ..._acao(context.t('Trocar senha', 'Change password'), Icons.check_rounded),
    const SizedBox(height: 20),
    _naoRecebeu(context, reenviar: true),
    const SizedBox(height: 12),
    _voltarAoLogin(context),
  ];

  List<Widget> _titulo(String titulo, String texto, {required double logotipo}) => [
    Center(child: Logotipo(tamanho: logotipo)),
    const SizedBox(height: 18),
    Semantics(
      header: true,
      child: Text(
        titulo,
        textAlign: TextAlign.center,
        style: const TextStyle(fontSize: 26, height: 1.2, fontWeight: FontWeight.w700),
      ),
    ),
    const SizedBox(height: 8),
    Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Text(
        texto,
        textAlign: TextAlign.center,
        style: TextStyle(fontSize: 15, height: 1.4, color: context.cores.textoSuave),
      ),
    ),
    const SizedBox(height: 26),
  ];

  Widget _campoEmail({bool ultimo = false}) => TextFormField(
    controller: _email,
    keyboardType: TextInputType.emailAddress,
    textInputAction: ultimo ? TextInputAction.done : TextInputAction.next,
    autocorrect: false,
    autofillHints: const [AutofillHints.email],
    onFieldSubmitted: ultimo ? (_) => _enviar() : null,
    decoration: InputDecoration(
      labelText: context.t('E-mail', 'Email'),
      prefixIcon: const Icon(Icons.mail_outline_rounded),
    ),
    validator: (v) => RegExp(r'^\S+@\S+\.\S+$').hasMatch((v ?? '').trim())
        ? null
        : context.t('Digite um e-mail válido.', 'Enter a valid email.'),
  );

  List<Widget> _senhaNova(BuildContext context, String rotulo) => [
    _CampoSenha(
      controle: _senha,
      rotulo: rotulo,
      dica: AutofillHints.newPassword,
      validar: (v) => erroDaSenhaNova(context, v),
    ),
    _espaco,
    _CampoSenha(
      controle: _confirmacao,
      rotulo: context.t('Confirmar senha', 'Confirm password'),
      dica: AutofillHints.newPassword,
      aoEnviar: _enviar,
      validar: (v) => v == _senha.text
          ? null
          : context.t('As senhas não são iguais.', 'The passwords do not match.'),
    ),
    _espaco,
    RegrasDaSenha(senha: _senha),
  ];

  List<Widget> _acao(String texto, IconData icone) => [
    if (_erro case final erro?)
      Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Semantics(
          liveRegion: true,
          child: Text(
            erro,
            textAlign: TextAlign.center,
            style: TextStyle(color: context.cores.erro, fontWeight: FontWeight.w600),
          ),
        ),
      ),
    _BotaoPrincipal(texto: texto, icone: icone, ocupado: _ocupado, aoTocar: _enviar),
  ];

  Widget _ou(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 16),
    child: Row(
      children: [
        const Expanded(child: Divider()),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Text(
            context.t('ou', 'or'),
            style: TextStyle(color: context.cores.textoSuave),
          ),
        ),
        const Expanded(child: Divider()),
      ],
    ),
  );

  Widget _botaoGoogle(BuildContext context, String texto) {
    final c = context.cores;
    return OutlinedButton(
      style: OutlinedButton.styleFrom(
        backgroundColor: c.escuro ? c.campo : Colors.white,
        foregroundColor: c.texto,
        side: BorderSide(color: c.borda, width: 1.5),
        shape: const StadiumBorder(),
        minimumSize: const Size.fromHeight(54),
      ),
      onPressed: _ocupado ? null : _entrarComGoogle,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Image.asset('assets/marcas/google.png', width: 22, height: 22, excludeFromSemantics: true),
          const SizedBox(width: 14),
          Flexible(
            child: Text(
              texto,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }

  Widget _trocar(String pergunta, String acao, _Modo modo) => Wrap(
    alignment: WrapAlignment.center,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: [
      Text(pergunta, style: TextStyle(fontSize: 15, color: context.cores.textoSuave)),
      TextButton(
        onPressed: _ocupado ? null : () => _mudar(modo),
        child: Text(acao, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
      ),
    ],
  );

  Widget _voltarAoLogin(BuildContext context) => Center(
    child: TextButton(
      onPressed: _ocupado ? null : () => _mudar(_Modo.entrar),
      child: Text(
        context.t('Voltar para o login', 'Back to sign in'),
        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
      ),
    ),
  );

  Widget _aceite(BuildContext context) {
    final link = TextStyle(color: context.cores.textoDestaque, fontWeight: FontWeight.w600);
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(text: context.t('Ao continuar, você concorda com os ', 'By continuing, you agree to the ')),
          TextSpan(
            text: context.t('Termos de Uso', 'Terms of Use'),
            style: link,
            recognizer: _verTermos,
          ),
          TextSpan(text: context.t(' e a ', ' and the ')),
          TextSpan(
            text: context.t('Política de Privacidade', 'Privacy Policy'),
            style: link,
            recognizer: _verPrivacidade,
          ),
          const TextSpan(text: '.'),
        ],
      ),
      textAlign: TextAlign.center,
      style: TextStyle(fontSize: 13, height: 1.6, color: context.cores.textoSuave),
    );
  }

  Widget _naoRecebeu(BuildContext context, {bool reenviar = false}) {
    final c = context.cores;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: c.destaque.withValues(alpha: .08),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.info_outline_rounded, size: 28, color: c.textoDestaque),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  context.t('Não recebeu o e-mail?', 'Did not get the email?'),
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 4),
                Text(
                  context.t(
                    'Verifique sua caixa de spam ou aguarde alguns minutos.',
                    'Check your spam folder or wait a few minutes.',
                  ),
                  style: TextStyle(fontSize: 14, height: 1.4, color: c.textoSuave),
                ),
                if (reenviar)
                  TextButton(
                    style: TextButton.styleFrom(padding: EdgeInsets.zero),
                    onPressed: _ocupado ? null : _reenviar,
                    child: Text(context.t('Enviar outro código', 'Send another code')),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Cada campo de senha tem o próprio olho.
class _CampoSenha extends StatefulWidget {
  const _CampoSenha({
    required this.controle,
    required this.rotulo,
    required this.dica,
    required this.validar,
    this.aoEnviar,
  });

  final TextEditingController controle;
  final String rotulo;
  final String dica;
  final String? Function(String) validar;

  /// Só no último campo: o "pronto" do teclado envia.
  final VoidCallback? aoEnviar;

  @override
  State<_CampoSenha> createState() => _CampoSenhaState();
}

class _CampoSenhaState extends State<_CampoSenha> {
  bool _ver = false;

  @override
  Widget build(BuildContext context) => TextFormField(
    controller: widget.controle,
    obscureText: !_ver,
    maxLength: 128,
    textInputAction: widget.aoEnviar == null ? TextInputAction.next : TextInputAction.done,
    autofillHints: [widget.dica],
    onFieldSubmitted: (_) => widget.aoEnviar?.call(),
    decoration: InputDecoration(
      labelText: widget.rotulo,
      prefixIcon: const Icon(Icons.lock_outline_rounded),
      counterText: '',
      suffixIcon: IconButton(
        icon: Icon(_ver ? Icons.visibility_off_outlined : Icons.visibility_outlined),
        tooltip: _ver
            ? context.t('Esconder senha', 'Hide password')
            : context.t('Mostrar senha', 'Show password'),
        onPressed: () => setState(() => _ver = !_ver),
      ),
    ),
    validator: (v) => widget.validar(v ?? ''),
  );
}

/// Botão em degradê, com o ícone encostado na direita.
class _BotaoPrincipal extends StatelessWidget {
  const _BotaoPrincipal({
    required this.texto,
    required this.icone,
    required this.ocupado,
    required this.aoTocar,
  });

  final String texto;
  final IconData icone;
  final bool ocupado;
  final VoidCallback aoTocar;

  @override
  Widget build(BuildContext context) {
    final cor = context.preferencias.destaque.noClaro;
    return DecoratedBox(
      decoration: ShapeDecoration(
        shape: const StadiumBorder(),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color.lerp(cor, Colors.white, .06)!, Color.lerp(cor, Colors.black, .25)!],
        ),
        shadows: [
          BoxShadow(color: cor.withValues(alpha: .25), blurRadius: 14, offset: const Offset(0, 5)),
        ],
      ),
      child: FilledButton(
        style: FilledButton.styleFrom(
          backgroundColor: Colors.transparent,
          disabledBackgroundColor: Colors.transparent,
          foregroundColor: Colors.white,
          disabledForegroundColor: Colors.white,
          shadowColor: Colors.transparent,
          shape: const StadiumBorder(),
          minimumSize: const Size.fromHeight(56),
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
        ),
        onPressed: ocupado ? null : aoTocar,
        child: Row(
          children: [
            const SizedBox(width: 24),
            Expanded(
              child: Text(texto, textAlign: TextAlign.center, style: const TextStyle(fontSize: 17)),
            ),
            SizedBox.square(
              dimension: 24,
              child: ocupado
                  ? const CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white)
                  : Icon(icone, size: 24),
            ),
          ],
        ),
      ),
    );
  }
}
