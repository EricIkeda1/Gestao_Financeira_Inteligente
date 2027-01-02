import 'package:material_ui/material_ui.dart';

import '../config.dart';
import '../escopo.dart';
import '../tema.dart';
import '../widgets/comuns.dart';

/// Os Termos de Uso ou a Política de Privacidade.
class TelaTermos extends StatelessWidget {
  const TelaTermos({super.key, required this.privacidade});
  final bool privacidade;

  @override
  Widget build(BuildContext context) {
    final partes = privacidade ? _privacidade(context) : _termos(context);
    return Scaffold(
      appBar: Cabecalho(
        titulo: privacidade
            ? context.t('Política de Privacidade', 'Privacy Policy')
            : context.t('Termos de Uso', 'Terms of Use'),
      ),
      body: Coluna(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(margem, 8, margem, 32),
          children: [
            Text(
              context.t('Atualizado em 1º de janeiro de 2027', 'Updated January 1, 2027'),
              style: TextStyle(fontSize: 13, color: context.cores.textoSuave),
            ),
            for (final (titulo, texto) in partes) ...[
              const SizedBox(height: 20),
              Semantics(
                header: true,
                child: Text(
                  titulo,
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                ),
              ),
              const SizedBox(height: 6),
              Text(texto, style: const TextStyle(height: 1.5)),
            ],
          ],
        ),
      ),
    );
  }
}

List<(String, String)> _termos(BuildContext context) => [
  (
    context.t('O que é o app', 'What the app is'),
    context.t(
      'O Gestão Financeira Inteligente ajuda você a anotar e acompanhar suas receitas e despesas. '
          'Ele não é um banco, não guarda nem movimenta o seu dinheiro e não dá conselho de '
          'investimento.',
      'Smart Finance helps you record and follow your income and expenses. It is not a bank, does '
          'not hold or move your money and does not give investment advice.',
    ),
  ),
  (
    context.t('Sua conta', 'Your account'),
    context.t(
      'Use um e-mail seu e não conte sua senha a ninguém. Você é responsável pelo que é lançado na '
          'sua conta. Confira os valores antes de tomar decisões com base neles.',
      'Use your own email and keep your password private. You are responsible for what is added to '
          'your account. Check the numbers before making decisions based on them.',
    ),
  ),
  (
    context.t('Planos e pagamento', 'Plans and payment'),
    context.t(
      'O plano Gratuito não tem custo. Os planos PRO são pagos por Pix, por mês ou por ano, e valem '
          'até a data mostrada no app. Não há cobrança automática: para continuar, você faz um '
          'novo pagamento. Sem um novo pagamento, a conta volta ao Gratuito e seus lançamentos '
          'continuam salvos.',
      'The Free plan costs nothing. PRO plans are paid by Pix, monthly or yearly, and are valid '
          'until the date shown in the app. There are no automatic charges: to continue, you make a '
          'new payment. Without one, the account goes back to Free and your entries stay saved.',
    ),
  ),
  (
    context.t('Carteiras compartilhadas', 'Shared wallets'),
    context.t(
      'Quem você convida vê os lançamentos da carteira e, se você permitir, também altera. Você '
          'pode remover uma pessoa quando quiser.',
      'People you invite can see the wallet entries and, if you allow it, change them. You can '
          'remove a person at any time.',
    ),
  ),
  (
    context.t('Funcionamento', 'Availability'),
    context.t(
      'O app precisa de internet e pode ficar fora do ar por um tempo, para manutenção ou por falha '
          'de algum serviço. Recursos podem mudar nas próximas versões.',
      'The app needs internet and may be unavailable for a while, for maintenance or because a '
          'service failed. Features may change in future versions.',
    ),
  ),
  (
    context.t('Encerrar', 'Ending'),
    context.t(
      'Você pode parar de usar quando quiser e apagar sua conta em Minha conta. Se estes termos '
          'mudarem, a nova versão aparece aqui, com a data.',
      'You can stop using the app at any time and delete your account in My account. If these terms '
          'change, the new version appears here, with its date.',
    ),
  ),
  ..._contato(context),
];

List<(String, String)> _privacidade(BuildContext context) => [
  (
    context.t('O que guardamos', 'What we store'),
    context.t(
      'Seu nome, e-mail e senha (a senha fica embaralhada, ninguém consegue ler), o que você lança '
          'no app e o seu plano com o histórico de pagamentos.',
      'Your name, email and password (the password is scrambled, nobody can read it), what you add '
          'to the app and your plan with its payment history.',
    ),
  ),
  (
    context.t('Se você entra com o Google', 'If you sign in with Google'),
    context.t(
      'Recebemos do Google só o seu nome, e-mail e foto do perfil, para criar e abrir a sua conta. '
          'Não temos acesso aos seus e-mails, contatos ou arquivos, nem à sua senha do Google.',
      'We only receive your name, email and profile photo from Google, to create and open your '
          'account. We have no access to your emails, contacts or files, or to your Google '
          'password.',
    ),
  ),
  (
    context.t('Para que usamos', 'What we use it for'),
    context.t(
      'Só para o app funcionar: entrar na conta, mostrar seus lançamentos e relatórios e liberar o '
          'plano. Não vendemos seus dados e não mostramos anúncios.',
      'Only to make the app work: signing in, showing your entries and reports and unlocking your '
          'plan. We do not sell your data and we do not show ads.',
    ),
  ),
  (
    context.t('Onde ficam', 'Where it is stored'),
    context.t(
      'No banco de dados da empresa Neon, em servidores em São Paulo. O login com o '
          'Google é conferido por um serviço nos Estados Unidos. Os pagamentos passam por outro, '
          'também lá, e pelo Mercado Pago, que recebe seu e-mail e o valor. O app recebe só a '
          'confirmação, sem os dados do seu banco. Uma cópia dos seus lançamentos fica no seu '
          'celular, para o app funcionar sem internet, e some quando você sai da conta. Só o que '
          'ainda não foi enviado continua nele.',
      'In a database run by Neon, on servers in São Paulo. Google sign-in is checked by a '
          'service in the United States. Payments go through another one there and Mercado Pago, '
          'which receives your email and the amount. The app only receives the confirmation, '
          'without your bank details. A copy of your entries stays on your phone so the app works '
          'offline, and is removed when you sign out. Only what was not synced yet remains.',
    ),
  ),
  (
    context.t('Quem pode ver', 'Who can see it'),
    context.t(
      'Você e as pessoas que convidar para uma carteira compartilhada. Quem mantém o app tem acesso '
          'técnico ao banco de dados, usado para manutenção e para ajudar quando você pede.',
      'You and the people you invite to a shared wallet. Whoever maintains the app has technical '
          'access to the database, used for maintenance and to help when you ask.',
    ),
  ),
  (
    context.t('Apagar seus dados', 'Deleting your data'),
    context.t(
      'Em Minha conta > Deletar conta, tudo é apagado para sempre. Se você tiver um plano em dia, '
          'fica guardado só ele, ligado a um código gerado do seu e-mail, para voltar se você criar '
          'a conta de novo. Se essa opção não aparecer para você, peça a exclusão a quem mantém o '
          'app.',
      'In My account > Delete account, everything is deleted forever. If you have an active plan, '
          'only the plan is kept, linked to a code made from your email, so it comes back if you '
          'sign up again. If you do not see this option, ask whoever maintains the app to delete '
          'your account.',
    ),
  ),
  (
    context.t('Seus direitos', 'Your rights'),
    context.t(
      'Pela Lei Geral de Proteção de Dados (LGPD), você pode pedir para ver, corrigir, levar uma '
          'cópia ou apagar seus dados.',
      'Under the Brazilian data protection law (LGPD), you can ask to see, correct, get a copy of '
          'or delete your data.',
    ),
  ),
  ..._contato(context),
];

List<(String, String)> _contato(BuildContext context) => [
  if (emailSuporte.isNotEmpty) (context.t('Fale com a gente', 'Contact us'), emailSuporte),
];
