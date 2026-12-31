import 'package:material_ui/material_ui.dart';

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
    this.agora = DateTime.now,
    required super.child,
  }) : super(notifier: preferencias);

  final Sessao sessao;
  final Repositorio repositorio;
  final DateTime Function() agora;
}

extension EscopoDoContexto on BuildContext {
  /// Para `build`: a tela acompanha as mudanças de preferência.
  Preferencias get preferencias => dependOnInheritedWidgetOfExactType<Escopo>()!.notifier!;
  Formatos get formatos => Formatos.de(preferencias);

  Escopo get _escopo => getInheritedWidgetOfExactType<Escopo>()!;
  Repositorio get repositorio => _escopo.repositorio;
  Sessao get sessao => _escopo.sessao;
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
