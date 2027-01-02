# Gestão Financeira Inteligente

App para controlar receitas e despesas, sozinho ou com a família, mesmo sem internet. Feito em Flutter,
com banco de dados Neon (Postgres).

[**Baixar para Android**](https://github.com/EricIkeda1/Gestao_Financeira_Inteligente/releases/latest)
· [Site](https://gestaofinanceirainteligente.vercel.app)
· [Privacidade](https://gestaofinanceirainteligente.vercel.app/privacidade)
· [Termos de Uso](https://gestaofinanceirainteligente.vercel.app/termos)

| Início | Modo noturno | Relatórios | Sem internet |
| --- | --- | --- | --- |
| <img src="docs/telas/1_inicio_light.png" width="200" alt="Tela Início no modo claro"> | <img src="docs/telas/1_inicio_dark.png" width="200" alt="Tela Início no modo noturno"> | <img src="docs/telas/4_relatorios_light.png" width="200" alt="Tela Relatórios"> | <img src="docs/telas/20_sem_internet_light.png" width="200" alt="Tela Início sem internet, com um lançamento para enviar"> |

## O que tem

Para todos:

- **Início**: receitas, despesas e saldo do mês, atalhos, avisos e últimos movimentos.
- **Lançamentos**: receitas e despesas com categoria, descrição, data e hora, agrupados por dia, com
  busca e filtros por tipo, mês e categoria.
- **Relatórios**: visão geral, gastos por categoria e evolução, por mês ou por ano.
- **Sem internet**: dá para abrir o app, lançar, mudar e apagar. Tudo vai para o banco quando a conexão
  volta ([como funciona](#sem-internet)).
- **Importar dados**: Excel (.xlsx), CSV, tabela colada, extrato em OFX e banco SQLite de outro app
  (.sqlite, .db ou backup em .zip). O app descobre as colunas, evita repetidos e guarda um histórico que
  dá para desfazer.
- **Contas e transferências**, categorias próprias, moeda, tema, cor e idioma (português e inglês).
- **Login** por e-mail e senha ou com o Google. Cada pessoa vê só as carteiras dela e as que foram
  compartilhadas com ela.

Nos planos PRO, pagos por Pix:

- **Várias carteiras** e, no PRO Família, convite por código para outras pessoas, como administrador,
  editor ou leitura.
- **Relatórios avançados**: cada categoria comparada com o período anterior, com média, histórico e os
  maiores lançamentos.
- **Operações automáticas**: receitas e despesas que se repetem. Quem lança é o banco, quando o app
  abre, inclusive o que venceu com ele fechado.
- **Metas**: quanto juntar, até quando e quanto guardar por mês.
- **Exportar dados**: a carteira inteira em Excel (.xlsx) ou SQLite, salva no aparelho ou enviada para o
  Google Drive, e-mail, WhatsApp e outros apps.

## Como rodar

Você precisa do [Flutter](https://docs.flutter.dev/get-started/install) 3.50 ou mais novo.

No computador, pelo Chrome (a porta fixa mantém você conectado entre uma vez e outra):

```bash
flutter pub get
flutter run -d chrome --web-port 5000
```

Em um celular conectado ou emulador:

```bash
flutter run
```

Para gerar o instalador do Android:

```bash
flutter build apk --release
```

O arquivo sai em `build/app/outputs/flutter-apk/app-release.apk`, assinado com a chave de testes do
seu computador.

O app é feito para Android. No navegador ele serve para desenvolver: o login com o Google, o modo sem
internet e a atualização não funcionam lá.

### Atualização pelo próprio app

A cada envio para a `main` que muda o app, o GitHub confere o código, abre o APK em um celular virtual e
publica a versão em [Releases](https://github.com/EricIkeda1/Gestao_Financeira_Inteligente/releases). O app avisa no sino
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

## Sem internet

O app guarda no celular uma cópia da carteira aberta e uma fila do que foi lançado (`lib/dados/sem_internet.dart`).

- As telas mostram a cópia, com a fila por cima, e fazem as mesmas contas do banco. Olhar os dados não
  depende da internet nem acorda o banco.
- A cópia é conferida ao abrir o app, se a última vez já faz 15 minutos ou se o dia virou, e sempre que a
  pessoa puxa a tela Início. Só vêm os meses que mudaram.
- Quando a conexão volta, a fila é enviada. Com o app fechado, quem acorda o envio é o Android
  (`EnvioPendente.kt`).
- O número de cada lançamento nasce no celular. Por isso, enviar de novo o que já tinha chegado não duplica.
- O que o banco recusa não some: o app mostra, e a pessoa decide.
- Os arquivos ficam na pasta particular do app, fora do backup do Android. Ao sair da conta, só fica o que
  ainda não foi enviado.

Categorias, transferências, metas, operações automáticas, relatórios avançados, importar, exportar e pagar
precisam de internet.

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

## Login com o Google

A pessoa escolhe a conta na janela do Android. O serviço em `servico/entrar` confere a escolha com o Google
e devolve um código de uso único, que o app troca pela sessão. Ele também roda no Neon Functions, é
publicado pelo GitHub com o secret `NEON_API_KEY` e não consegue ler as contas.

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
| `android` | Notificações, atualização, exportação e envio com o app fechado |
| `ferramentas` | Chave de assinatura e o teste no celular virtual |
| `docs/telas` | Fotos das telas, feitas pelo GitHub |
| `test` | Testes automáticos |

```bash
flutter analyze
flutter test
```

## Licença

Autor: [EricIkeda1](https://github.com/EricIkeda1). Copyright © 2026-2027. **Todos os direitos reservados.**

O código está público só para consulta: não é permitido copiar, modificar, distribuir ou vender sem
autorização por escrito. Veja [LICENSE](LICENSE).
