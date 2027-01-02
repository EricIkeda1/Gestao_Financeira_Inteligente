# Gestão Financeira Inteligente

App em Flutter para controlar receitas e despesas, com banco de dados Neon (Postgres).

| Modo noturno | Modo claro |
| --- | --- |
| ![Início no modo noturno](docs/telas/1_inicio_dark.png) | ![Início no modo claro](docs/telas/1_inicio_light.png) |

## O que tem

- **Início**: receitas, despesas e saldo do mês, atalhos e últimos movimentos.
- **Adicionar e editar** receitas e despesas, com categoria, descrição, data e hora.
- **Movimentos**: agrupados por dia, com busca e filtros por tipo, mês e categoria.
- **Relatórios**: visão geral, gastos por categoria e evolução, por mês ou por ano.
- **Opções**: categorias, moeda, data e hora, transferências entre contas, tema, cor, idioma, avisos,
  planos, atualização e minha conta (nome, senha e exclusão).
- **Carteiras**: separe os gastos e convide pessoas por código, como administrador, editor ou
  leitura. O banco confere os limites do plano e as permissões.
- **PRO**: telas de planos, pagamento e assinatura. O pagamento é por Pix, pelo Mercado Pago; o Google
  Play ainda não foi ligado.
- **Importar dados**: lê Excel (.xlsx), CSV, tabela colada, extrato em OFX e banco SQLite de outro
  app (.sqlite, .db ou um backup em .zip). O app descobre as colunas, evita lançamentos repetidos e guarda um histórico que dá para desfazer.
- **Relatórios avançados** (PRO): cada categoria comparada com o período anterior, com média, histórico
  e os maiores lançamentos.
- **Operações automáticas** (PRO): receitas e despesas que se repetem. Quem lança é o banco, quando o
  app abre, inclusive o que venceu com ele fechado.
- **Metas** (PRO): quanto juntar, até quando e quanto guardar por mês.
- **Exportar dados** (PRO): a carteira inteira em Excel (.xlsx) ou SQLite, salva no aparelho ou enviada
  para o Google Drive, e-mail, WhatsApp e outros apps do Android.
- **Sem internet**: o app abre com a cópia guardada no celular, e dá para lançar, mudar e apagar. Quando a
  conexão volta, tudo vai para o banco sozinho, mesmo com o app fechado, sem duplicar.
- **Login** por e-mail e senha ou com o Google. Cada pessoa vê só as carteiras dela e as que foram compartilhadas.

## Como rodar

Você precisa do [Flutter](https://docs.flutter.dev/get-started/install) 3.50 ou mais novo.

No computador, pelo Chrome (a porta fixa mantém você conectado entre uma vez e outra):

```bash
flutter pub get
flutter run -d chrome --web-port 5000
```

Em um celular Android/iPhone conectado ou emulador:

```bash
flutter run
```

Para gerar o instalador do Android:

```bash
flutter build apk --release
```

O arquivo sai em `build/app/outputs/flutter-apk/app-release.apk`, assinado com a chave de testes do
seu computador.

### Atualização pelo próprio app

A cada envio para a `main`, o GitHub confere o código, gera o APK e publica a versão em
[Releases](https://github.com/EricIkeda1/Gestao_Financeira_Inteligente/releases). O app avisa no sino
e por notificação do Android (que confere a cada hora, mesmo com o app fechado, e pode ser desativada
nela mesma ou em **Mais > Notificações**), e instala por **Mais > Atualização do app**. Só funciona no Android.

O Android só aceita atualizações com a mesma assinatura, então é preciso criar uma chave, uma vez só:

1. No PowerShell, na pasta do projeto, rode
   `powershell -ExecutionPolicy Bypass -File ferramentas\criar_chave.ps1`.
2. Em **Settings > Secrets and variables > Actions**, crie `ANDROID_CHAVE_BASE64` (a chave, que já
   está copiada) e `ANDROID_CHAVE_SENHA` (a senha que você criou).
3. Guarde uma cópia da chave. Sem ela, quem já tem o app precisa desinstalar para atualizar.

Ao publicar na Play Store, remova a permissão `REQUEST_INSTALL_PACKAGES` do `AndroidManifest.xml`: lá,
quem atualiza o app é a própria loja.

No navegador, o login funciona em `localhost`. Para publicar o app em um site, adicione o endereço
dele aos domínios confiáveis do Neon Auth.

## Banco de dados

O app conversa com o projeto **projgestaointeligente** do Neon por HTTPS:

1. O **Neon Auth** faz o login e entrega um token de curta duração.
2. A **Neon Data API** recebe esse token e consulta o Postgres.
3. O **RLS** (segurança por linha) do banco libera só as carteiras do usuário do token.

Os endereços em `lib/config.dart` são públicos e não são senhas. A senha do Postgres não fica no
app nem neste repositório.

Para usar outro projeto do Neon:

1. Ative o Neon Auth e a Data API no projeto.
2. Rode os arquivos da pasta `banco` no SQL Editor, na ordem dos números.
3. Na página da Data API, clique em **Refresh schema cache**.
4. Copie `neon.example.json` para `neon.json`, preencha os endereços e rode
   `flutter run --dart-define-from-file=neon.json`.

## Pagamento por Pix

O serviço em `servico/pix` cria a cobrança no Mercado Pago e libera o plano quando ela é paga. Ele roda
no Neon Functions, em um projeto separado (`gestao-pagamentos`), porque a região do banco ainda não tem
Functions. O app não conhece o token, e o serviço só consegue chamar as funções `interno.pix_*`.

O GitHub publica o serviço a cada mudança na pasta, com estes secrets em **Settings > Secrets and
variables > Actions**:

- `NEON_API_KEY`: chave de API da organização no Neon.
- `MERCADOPAGO_TOKEN_TESTE`: Access Token de teste. O Pix é de mentira e só aparece para quem está na
  tabela `interno.testadores`.
- `MERCADOPAGO_TOKEN`: Access Token de produção. Com ele, o Pix passa a cobrar de verdade, de todos.

## Pastas

| Pasta | Conteúdo |
| --- | --- |
| `lib/dados` | Login, acesso ao Neon e modelos |
| `lib/importacao` | Leitura de planilhas e detecção das colunas |
| `lib/exportacao` | Geração dos arquivos Excel e SQLite e o envio para outros apps |
| `lib/telas` | As telas do app |
| `lib/widgets` | Peças usadas em várias telas, como gráficos e campos |
| `banco` | Estrutura do banco |
| `servico/pix` | Serviço de pagamentos por Pix |
| `servico/entrar` | Serviço que confere a conta no login com o Google |
| `test` | Testes automáticos |

```bash
flutter analyze
flutter test
```
