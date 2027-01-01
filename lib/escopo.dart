import 'package:material_ui/material_ui.dart';

import 'dados/atualizacao.dart';
import 'dados/erros.dart';
import 'dados/repositorio.dart';
import 'dados/sessao.dart';
import 'formatos.dart';
import 'preferencias.dart';

/// Entrega sessão, dados e preferências para todas as telas. Mudar uma
/// preferência reconstrói quem a usa.
class Escopo extends InheritedNotifier<Preferencias> {
  const Escopo({
    super.key,
    required Preferencias preferencias,
    required this.sessao,
    required this.repositorio,
    required this.atualizacao,
    this.agora = DateTime.now,
    required super.child,
  }) : super(notifier: preferencias);

  final Sessao sessao;
  final Repositorio repositorio;
  final Atualizacao atualizacao;
  final DateTime Function() agora;
}

extension EscopoDoContexto on BuildContext {
  /// Para `build`: a tela acompanha as mudanças de preferência.
  Preferencias get preferencias => dependOnInheritedWidgetOfExactType<Escopo>()!.notifier!;
  Formatos get formatos => Formatos.de(preferencias);

  Escopo get _escopo => getInheritedWidgetOfExactType<Escopo>()!;
  Repositorio get repositorio => _escopo.repositorio;
  Sessao get sessao => _escopo.sessao;
  Atualizacao get atualizacao => _escopo.atualizacao;
  DateTime get agora => _escopo.agora();

  /// Texto no idioma escolhido.
  String t(String portugues, String ingles) =>
      preferencias.idioma == Idioma.ingles ? ingles : portugues;
}

String explicarErro(BuildContext context, Object erro) {
  final falha = erro is ErroApp ? erro.falha : Falha.desconhecida;
  return switch (falha) {
    Falha.semConexao => context.t(
      'Sem conexão. Confira a internet e tente de novo.',
      'No connection. Check your internet and try again.',
    ),
    Falha.credenciais => context.t('E-mail ou senha incorretos.', 'Wrong email or password.'),
    Falha.senhaAtual => context.t(
      'A senha atual está incorreta.',
      'The current password is wrong.',
    ),
    Falha.googleIndisponivel => context.t(
      'Não foi possível entrar com o Google. Confira se há uma conta Google no celular ou use '
          'e-mail e senha.',
      'Could not sign in with Google. Check that there is a Google account on the phone or use '
          'email and password.',
    ),
    Falha.googleNaoLigado => context.t(
      'Este e-mail já tem uma conta com senha. Entre com a senha e toque em Minha conta > '
          'Confirmar e-mail. Depois disso, o Google também funciona.',
      'This email already has an account with a password. Sign in with the password and go to My '
          'account > Confirm email. After that, Google works too.',
    ),
    Falha.googleOutraConta => context.t(
      'Você escolheu outra conta Google. Use a mesma com que entrou no app.',
      'You picked another Google account. Use the one you signed in with.',
    ),
    Falha.emailEmUso => context.t(
      'Já existe uma conta com esse e-mail. Entre com ela.',
      'An account with this email already exists. Sign in instead.',
    ),
    Falha.emailInvalido => context.t(
      'Esse e-mail não parece válido.',
      'That email does not look valid.',
    ),
    Falha.senhaCurta => context.t(
      'A senha precisa ter pelo menos 8 caracteres.',
      'The password needs at least 8 characters.',
    ),
    Falha.codigoInvalido => context.t(
      'Código incorreto ou vencido. Peça um novo.',
      'Wrong or expired code. Request a new one.',
    ),
    Falha.muitasTentativas => context.t(
      'Muitas tentativas. Espere um minuto e tente de novo.',
      'Too many attempts. Wait a minute and try again.',
    ),
    Falha.sessaoExpirada => context.t(
      'Sua sessão terminou. Entre de novo.',
      'Your session ended. Sign in again.',
    ),
    Falha.emUso => context.t(
      'Não dá para excluir: há lançamentos ligados a este item.',
      'Cannot delete: there are entries linked to this item.',
    ),
    Falha.nomeRepetido => context.t(
      'Já existe um item com esse nome.',
      'There is already an item with that name.',
    ),
    Falha.limiteCarteiras => context.t(
      'Seu plano não permite mais carteiras. No Gratuito é uma; no PRO, até 10.',
      'Your plan does not allow more wallets. Free has one; PRO has up to 10.',
    ),
    Falha.precisaFamilia => context.t(
      'Compartilhar a carteira faz parte do PRO Família.',
      'Sharing a wallet is part of PRO Family.',
    ),
    Falha.precisaPro => context.t(
      'Isto faz parte dos planos PRO.',
      'This is part of the PRO plans.',
    ),
    Falha.pixIndisponivel => context.t(
      'O pagamento por Pix ainda não está disponível. Nada foi cobrado.',
      'Paying with Pix is not available yet. Nothing was charged.',
    ),
    Falha.planoPermanente => context.t(
      'Seu plano é permanente: não precisa pagar nada.',
      'Your plan is lifetime: there is nothing to pay.',
    ),
    Falha.carteiraCheia => context.t(
      'Esta carteira já está com o máximo de pessoas.',
      'This wallet already has the maximum number of people.',
    ),
    Falha.conviteInvalido => context.t(
      'Código inválido, vencido ou já usado. Peça um novo convite.',
      'Invalid, expired or already used code. Ask for a new invite.',
    ),
    Falha.jaParticipa => context.t(
      'Você já participa desta carteira.',
      'You are already in this wallet.',
    ),
    Falha.semPermissao => context.t(
      'Você não tem permissão para fazer isso.',
      'You do not have permission to do that.',
    ),
    Falha.desconhecida => context.t(
      'Algo deu errado. Tente de novo.',
      'Something went wrong. Try again.',
    ),
  };
}

void avisar(BuildContext context, String texto) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(texto)));
}

/// Quem tem o perfil Leitura vê tudo, mas não altera. Avisa e devolve falso.
bool podeEditar(BuildContext context) {
  if (context.repositorio.podeEditar) return true;
  avisar(
    context,
    context.t(
      'Nesta carteira, seu perfil é só de leitura.',
      'In this wallet, your profile is view-only.',
    ),
  );
  return false;
}
