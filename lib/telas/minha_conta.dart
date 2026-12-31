import 'package:material_ui/material_ui.dart';

import '../escopo.dart';
import '../tema.dart';
import '../widgets/campo_formulario.dart';
import '../widgets/comuns.dart';
import '../widgets/itens_opcoes.dart';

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
    return Scaffold(
      appBar: Cabecalho(titulo: context.t('Minha conta', 'My account')),
      body: Coluna(
        child: ListenableBuilder(
          listenable: sessao,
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
                ultimo: true,
              ),
              SecaoOpcoes(context.t('Segurança', 'Security')),
              ItemOpcao(
                icone: Icons.lock_outline_rounded,
                nome: context.t('Trocar senha', 'Change password'),
                aoTocar: () => _abrir(context, const _FolhaSenha()),
                ultimo: true,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// "Eric Ikeda" → "EI"
@visibleForTesting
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
      _erroNova = _nova.text.length < 8
          ? context.t('Use pelo menos 8 caracteres.', 'Use at least 8 characters.')
          : null;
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
          helperText: context.t('Pelo menos 8 caracteres', 'At least 8 characters'),
          counterText: '',
          errorText: _erroNova,
        ),
      ),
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
