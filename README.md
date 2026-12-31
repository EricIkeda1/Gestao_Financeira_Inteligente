# Gestão Financeira Inteligente

App em Flutter para controlar receitas e despesas, com banco de dados Neon (Postgres).

| Modo noturno | Modo claro |
| --- | --- |
| ![Início no modo noturno](docs/telas/1_inicio_dark.png) | ![Início no modo claro](docs/telas/1_inicio_light.png) |

## O que tem

- **Início**: receitas, despesas e saldo do mês, atalhos e últimos movimentos.
- **Adicionar e editar** receitas e despesas, com categoria, descrição, data e hora.
- **Movimentos**: agrupados por dia, com busca e filtros por tipo, mês e categoria.
- **Relatórios**: visão geral, gastos por categoria e evolução mensal.
- **Opções**: categorias, moeda, data e hora, transferências entre contas, tema, cor, idioma, avisos,
  planos e minha conta (nome, senha e exclusão).
- **Carteiras**: separe os gastos e convide pessoas por código, como administrador, editor ou
  leitura. O banco confere os limites do plano e as permissões.
- **PRO**: telas de planos, pagamento e assinatura. A cobrança pelo Google Play ainda não foi ligada.
- **Login** por e-mail e senha. Cada pessoa vê só as carteiras dela e as que foram compartilhadas.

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

O arquivo sai em `build/app/outputs/flutter-apk/app-release.apk`. Ele é assinado com a chave de
testes; para publicar na Play Store, configure uma
[chave própria](https://docs.flutter.dev/deployment/android#sign-the-app).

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

## Pastas

| Pasta | Conteúdo |
| --- | --- |
| `lib/dados` | Login, acesso ao Neon e modelos |
| `lib/telas` | As telas do app |
| `lib/widgets` | Peças usadas em várias telas, como gráficos e campos |
| `banco` | Estrutura do banco |
| `test` | Testes automáticos |

```bash
flutter analyze
flutter test
```
