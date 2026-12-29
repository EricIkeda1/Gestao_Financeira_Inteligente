import 'package:material_ui/material_ui.dart';

import '../dados/erros.dart';
import '../escopo.dart';
import '../tema.dart';
import '../widgets/campo_formulario.dart';
import 'inicio.dart';

enum _Modo { entrar, cadastrar, pedirCodigo, novaSenha }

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
  final _codigo = TextEditingController();
  _Modo _modo = _Modo.entrar;
  bool _verSenha = false;
  bool _ocupado = false;
  String? _erro;

  @override
  void dispose() {
    for (final c in [_nome, _email, _senha, _codigo]) {
      c.dispose();
    }
    super.dispose();
  }

  void _mudar(_Modo modo) => setState(() {
    _modo = modo;
    _erro = null;
    if (modo == _Modo.novaSenha) _senha.clear();
  });

  Future<void> _enviar() async {
    if (_ocupado || !_formulario.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _ocupado = true;
      _erro = null;
    });
    final sessao = context.sessao;
    try {
      switch (_modo) {
        case _Modo.entrar:
          await sessao.entrar(_email.text, _senha.text);
        case _Modo.cadastrar:
          await sessao.cadastrar(_nome.text, _email.text, _senha.text);
        case _Modo.pedirCodigo:
          await sessao.pedirCodigo(_email.text);
          if (mounted) _mudar(_Modo.novaSenha);
        case _Modo.novaSenha:
          await sessao.trocarSenha(_email.text, _codigo.text, _senha.text);
          await sessao.entrar(_email.text, _senha.text);
      }
    } catch (erro) {
      if (!mounted) return;
      if (erro is ErroApp && erro.falha == Falha.emailEmUso) _modo = _Modo.entrar;
      setState(() => _erro = explicarErro(context, erro));
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.cores;
    final (titulo, botao) = switch (_modo) {
      _Modo.entrar => (
        context.t('Entre na sua conta', 'Sign in to your account'),
        context.t('Entrar', 'Sign in'),
      ),
      _Modo.cadastrar => (
        context.t('Crie sua conta', 'Create your account'),
        context.t('Criar conta', 'Create account'),
      ),
      _Modo.pedirCodigo => (
        context.t('Recupere sua senha', 'Reset your password'),
        context.t('Enviar código', 'Send code'),
      ),
      _Modo.novaSenha => (
        context.t('Escolha uma nova senha', 'Choose a new password'),
        context.t('Trocar senha', 'Change password'),
      ),
    };
    const espaco = SizedBox(height: 14);

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: AutofillGroup(
                child: Form(
                  key: _formulario,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Center(child: Logotipo(tamanho: 72)),
                      const SizedBox(height: 18),
                      Text(
                        context.t('Gestão Financeira Inteligente', 'Smart Finance'),
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        titulo,
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 16, color: c.textoSuave),
                      ),
                      const SizedBox(height: 28),
                      if (_modo == _Modo.cadastrar) ...[
                        TextFormField(
                          controller: _nome,
                          textCapitalization: TextCapitalization.words,
                          textInputAction: TextInputAction.next,
                          autofillHints: const [AutofillHints.name],
                          decoration: InputDecoration(labelText: context.t('Nome', 'Name')),
                          validator: (v) => (v ?? '').trim().isEmpty
                              ? context.t('Diga seu nome.', 'Enter your name.')
                              : null,
                        ),
                        espaco,
                      ],
                      if (_modo == _Modo.novaSenha) ...[
                        Text(
                          context.t(
                            'Enviamos um código para ${_email.text.trim()}.',
                            'We sent a code to ${_email.text.trim()}.',
                          ),
                          textAlign: TextAlign.center,
                        ),
                        espaco,
                        TextFormField(
                          controller: _codigo,
                          keyboardType: TextInputType.number,
                          textInputAction: TextInputAction.next,
                          autofillHints: const [AutofillHints.oneTimeCode],
                          decoration: InputDecoration(labelText: context.t('Código', 'Code')),
                          validator: (v) => (v ?? '').trim().isEmpty
                              ? context.t('Digite o código.', 'Enter the code.')
                              : null,
                        ),
                      ] else
                        TextFormField(
                          controller: _email,
                          keyboardType: TextInputType.emailAddress,
                          textInputAction: _modo == _Modo.pedirCodigo
                              ? TextInputAction.done
                              : TextInputAction.next,
                          autocorrect: false,
                          autofillHints: const [AutofillHints.email],
                          onFieldSubmitted: _modo == _Modo.pedirCodigo ? (_) => _enviar() : null,
                          decoration: InputDecoration(labelText: context.t('E-mail', 'Email')),
                          validator: (v) => RegExp(r'^\S+@\S+\.\S+$').hasMatch((v ?? '').trim())
                              ? null
                              : context.t('Digite um e-mail válido.', 'Enter a valid email.'),
                        ),
                      if (_modo != _Modo.pedirCodigo) ...[
                        espaco,
                        TextFormField(
                          controller: _senha,
                          obscureText: !_verSenha,
                          textInputAction: TextInputAction.done,
                          autofillHints: [
                            _modo == _Modo.entrar
                                ? AutofillHints.password
                                : AutofillHints.newPassword,
                          ],
                          onFieldSubmitted: (_) => _enviar(),
                          decoration: InputDecoration(
                            labelText: _modo == _Modo.novaSenha
                                ? context.t('Nova senha', 'New password')
                                : context.t('Senha', 'Password'),
                            helperText: _modo == _Modo.entrar
                                ? null
                                : context.t('Pelo menos 8 caracteres', 'At least 8 characters'),
                            suffixIcon: IconButton(
                              icon: Icon(
                                _verSenha
                                    ? Icons.visibility_off_outlined
                                    : Icons.visibility_outlined,
                              ),
                              tooltip: _verSenha
                                  ? context.t('Esconder senha', 'Hide password')
                                  : context.t('Mostrar senha', 'Show password'),
                              onPressed: () => setState(() => _verSenha = !_verSenha),
                            ),
                          ),
                          validator: (v) => (v ?? '').length < 8
                              ? context.t(
                                  'A senha tem pelo menos 8 caracteres.',
                                  'Passwords have at least 8 characters.',
                                )
                              : null,
                        ),
                      ],
                      if (_modo == _Modo.entrar)
                        Align(
                          alignment: Alignment.centerRight,
                          child: TextButton(
                            onPressed: () => _mudar(_Modo.pedirCodigo),
                            child: Text(context.t('Esqueci a senha', 'Forgot password')),
                          ),
                        )
                      else
                        const SizedBox(height: 20),
                      if (_erro != null)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: Semantics(
                            liveRegion: true,
                            child: Text(
                              _erro!,
                              textAlign: TextAlign.center,
                              style: TextStyle(color: c.erro, fontWeight: FontWeight.w600),
                            ),
                          ),
                        ),
                      BotaoSalvar(texto: botao, ocupado: _ocupado, aoTocar: _enviar, icone: null),
                      const SizedBox(height: 10),
                      TextButton(
                        onPressed: _ocupado
                            ? null
                            : () => _mudar(_modo == _Modo.entrar ? _Modo.cadastrar : _Modo.entrar),
                        child: Text(switch (_modo) {
                          _Modo.entrar => context.t(
                            'Não tem conta? Criar agora',
                            'No account? Create one',
                          ),
                          _Modo.cadastrar => context.t(
                            'Já tem conta? Entrar',
                            'Have an account? Sign in',
                          ),
                          _ => context.t('Voltar para o login', 'Back to sign in'),
                        }),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
