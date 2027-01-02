/// Endereços públicos do projeto Neon "projgestaointeligente".
///
/// Não são segredos: quem protege os dados é o login (Neon Auth) somado ao RLS
/// do banco. A senha do Postgres nunca entra no app.
/// Para usar outro projeto: `flutter run --dart-define-from-file=neon.json`.
const neonAuthUrl = String.fromEnvironment(
  'NEON_AUTH_URL',
  defaultValue: 'https://ep-rapid-wave-b60ly5mc.neonauth.c-2.sa-east-1.aws.neon.tech/neondb/auth',
);

const neonDataApiUrl = String.fromEnvironment(
  'NEON_DATA_API_URL',
  defaultValue: 'https://ep-rapid-wave-b60ly5mc.apirest.c-2.sa-east-1.aws.neon.tech/neondb/rest/v1',
);

/// Serviço que cria e confere os pagamentos por Pix (pasta servico/pix).
const pagamentosUrl = String.fromEnvironment(
  'PAGAMENTOS_URL',
  defaultValue: 'https://br-little-cherry-bm3e6w8t-pix.compute.c-18.us-east-1.aws.neon.tech',
);

/// O Neon Auth exige um cabeçalho Origin confiável; localhost já vem liberado.
const origemConfiavel = String.fromEnvironment(
  'NEON_AUTH_ORIGIN',
  defaultValue: 'https://localhost',
);

/// Identifica o app no login com o Google. É público; a chave secreta fica só no
/// Neon.
const googleClientId = String.fromEnvironment(
  'GOOGLE_CLIENT_ID',
  defaultValue: '605864048016-gts3m5qi8ohqk5isod6au8jsteu2qaum.apps.googleusercontent.com',
);

/// Serviço que confere a conta Google escolhida no aparelho (pasta servico/entrar).
const entradaUrl = String.fromEnvironment(
  'ENTRADA_URL',
  defaultValue: 'https://br-little-cherry-bm3e6w8t-entrar.compute.c-18.us-east-1.aws.neon.tech',
);

/// Para onde a aba volta depois do login com o Google. O Android abre o app
/// direto neste endereço; se não abrir, a página tem um botão. Precisa estar nos
/// domínios confiáveis do Neon Auth e no AndroidManifest.xml.
const retornoDoGoogle = 'https://gestaofinanceirainteligente.vercel.app/entrar';

/// Para onde vai o "Fale com o suporte". Vazio enquanto não houver um canal.
const emailSuporte = String.fromEnvironment('EMAIL_SUPORTE');

/// Número da versão, definido pelo GitHub ao publicar. Zero em versões de teste.
const versaoInstalada = int.fromEnvironment('VERSAO');

/// De onde o app baixa as próprias atualizações.
const paginaDeVersoes =
    'https://github.com/EricIkeda1/Gestao_Financeira_Inteligente/releases';

/// Página do Google Play onde a pessoa troca o cartão ou cancela.
const assinaturasGooglePlay = 'https://play.google.com/store/account/subscriptions';
