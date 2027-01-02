import 'package:material_ui/material_ui.dart';

import '../avisos.dart';
import '../escopo.dart';
import '../formatos.dart';
import '../preferencias.dart';
import '../tema.dart';
import '../widgets/comuns.dart';
import '../widgets/coroa.dart';
import '../widgets/itens_opcoes.dart';
import 'analise.dart';
import 'atualizacao.dart';
import 'automaticas.dart';
import 'carteira_compartilhada.dart';
import 'categorias.dart';
import 'exportar.dart';
import 'importar.dart';
import 'metas.dart';
import 'minha_assinatura.dart';
import 'minha_conta.dart';
import 'minhas_carteiras.dart';
import 'planos.dart';
import 'transferencias.dart';

class TelaOpcoes extends StatelessWidget {
  const TelaOpcoes({super.key});

  void _abrir(BuildContext context, Widget tela) =>
      Navigator.push(context, MaterialPageRoute<void>(builder: (_) => tela));

  @override
  Widget build(BuildContext context) {
    final p = context.preferencias;
    final temas = {
      ThemeMode.dark: context.t('Escuro', 'Dark'),
      ThemeMode.light: context.t('Claro', 'Light'),
      ThemeMode.system: context.t('Igual ao do aparelho', 'Same as device'),
    };

    return Scaffold(
      appBar: Cabecalho(titulo: context.t('Opções', 'Options')),
      body: Coluna(
        child: ListenableBuilder(
          listenable: Listenable.merge([context.repositorio, context.atualizacao]),
          builder: (context, _) => ListView(
            padding: const EdgeInsets.fromLTRB(margem, 4, margem, 24),
            children: [
              SecaoOpcoes(context.t('Dados', 'Data')),
              ItemOpcao(
                icone: Icons.upload_file_rounded,
                nome: context.t('Importar dados', 'Import data'),
                detalhe: context.t(
                  'Envie Excel, CSV, SQLite ou extrato do banco.',
                  'Send Excel, CSV, SQLite or a bank statement.',
                ),
                aoTocar: () => _abrir(context, const TelaImportar()),
              ),
              ItemOpcao(
                icone: Icons.edit_square,
                nome: context.t('Editar categorias', 'Edit categories'),
                aoTocar: () => _abrir(context, const TelaCategorias()),
              ),
              ItemOpcao(
                icone: Icons.swap_horiz_rounded,
                nome: context.t('Transferências', 'Transfers'),
                aoTocar: () => _abrir(context, const TelaTransferencias()),
                ultimo: true,
              ),
              SecaoOpcoes(context.t('Configurações básicas', 'Basic settings')),
              ItemOpcao(
                marca: Text(
                  p.moeda.simbolo,
                  textScaler: TextScaler.noScaling,
                  style: TextStyle(
                    fontSize: p.moeda.simbolo.length > 2 ? 14 : 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                nome: context.t('Formato de moeda', 'Currency format'),
                aoTocar: () async {
                  final nova = await escolherOpcao<Moeda>(
                    context,
                    titulo: context.t('Formato de moeda', 'Currency format'),
                    atual: p.moeda,
                    opcoes: {
                      Moeda.real: context.t('Real: R\$ 1.234,56', 'Real: R\$ 1.234,56'),
                      Moeda.dolar: context.t('Dólar: US\$ 1,234.56', 'Dollar: US\$ 1,234.56'),
                      Moeda.euro: 'Euro: € 1.234,56',
                    },
                  );
                  if (nova != null) p.moeda = nova;
                },
              ),
              ItemOpcao(
                icone: Icons.calendar_today_outlined,
                nome: context.t('Formato de data e hora', 'Date and time format'),
                aoTocar: () => _abrir(context, const TelaDataHora()),
              ),
              ItemOpcao(
                icone: Icons.language_rounded,
                nome: context.t('Idioma', 'Language'),
                detalhe: p.idioma.nome,
                aoTocar: () async {
                  final novo = await escolherOpcao<Idioma>(
                    context,
                    titulo: context.t('Idioma', 'Language'),
                    atual: p.idioma,
                    opcoes: {for (final i in Idioma.values) i: i.nome},
                  );
                  if (novo != null) p.idioma = novo;
                },
              ),
              ItemOpcao(
                icone: Icons.notifications_none_rounded,
                nome: context.t('Notificações', 'Notifications'),
                aoTocar: () => _abrir(context, const TelaNotificacoes()),
                ultimo: true,
              ),
              SecaoOpcoes(context.t('Aparência', 'Appearance')),
              ItemOpcao(
                icone: p.tema == ThemeMode.light
                    ? Icons.light_mode_outlined
                    : Icons.dark_mode_outlined,
                nome: context.t('Tema', 'Theme'),
                detalhe: temas[p.tema],
                aoTocar: () async {
                  final novo = await escolherOpcao<ThemeMode>(
                    context,
                    titulo: context.t('Tema', 'Theme'),
                    atual: p.tema,
                    opcoes: temas,
                  );
                  if (novo != null) p.tema = novo;
                },
              ),
              ItemOpcao(
                icone: Icons.palette_outlined,
                nome: context.t('Alterar cores', 'Change colors'),
                detalhe: context.t(p.destaque.nome, p.destaque.nomeIngles),
                aoTocar: () async {
                  final escuro = context.cores.escuro;
                  final nova = await escolherOpcao<Destaque>(
                    context,
                    titulo: context.t('Cor do app', 'App color'),
                    atual: p.destaque,
                    opcoes: {for (final d in Destaque.values) d: context.t(d.nome, d.nomeIngles)},
                    marca: (d) =>
                        CircleAvatar(radius: 14, backgroundColor: escuro ? d.noEscuro : d.noClaro),
                  );
                  if (nova != null) p.destaque = nova;
                },
                ultimo: true,
              ),
              ..._assinatura(context),
              SecaoOpcoes(context.t('Atualização', 'Update')),
              _linhaDaAtualizacao(context),
              SecaoOpcoes(context.t('Conta', 'Account')),
              ItemOpcao(
                icone: Icons.person_outline_rounded,
                nome: context.t('Minha conta', 'My account'),
                detalhe: context.t('Seus dados e preferências.', 'Your details and preferences.'),
                aoTocar: () => _abrir(context, const TelaMinhaConta()),
                ultimo: true,
              ),
              ItemOpcao(
                estilo: EstiloItem.perigo,
                icone: Icons.logout_rounded,
                nome: context.t('Sair da conta', 'Sign out'),
                detalhe: context.t(
                  'Encerra sua sessão no aplicativo.',
                  'Ends your session in the app.',
                ),
                aoTocar: () => _sair(context),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _linhaDaAtualizacao(BuildContext context) {
    final a = context.atualizacao;
    return ItemOpcao(
      estilo: a.temNova ? EstiloItem.cartao : EstiloItem.normal,
      icone: Icons.system_update_rounded,
      nome: a.temNova
          ? context.t('Nova versão disponível', 'New version available')
          : context.t('Atualização do app', 'App update'),
      detalhe: a.temNova
          ? context.t('Toque para ver o que mudou na ${a.publicada!.nome}.', 'Tap to see what changed in ${a.publicada!.nome}.')
          : nomeDaVersao(context, a.instalada),
      selo: a.temNova ? Selo(context.t('NOVA', 'NEW')) : null,
      aoTocar: () => _abrir(context, const TelaAtualizacao()),
      ultimo: true,
    );
  }

  /// Antes de assinar, apresenta o PRO; depois, mostra o plano e as pessoas.
  List<Widget> _assinatura(BuildContext context) {
    final repositorio = context.repositorio;
    final assinatura = repositorio.assinatura;
    final carteira = repositorio.carteira;
    final carteiras = ItemOpcao(
      icone: Icons.account_balance_wallet_outlined,
      nome: context.t('Minhas carteiras', 'My wallets'),
      detalhe: carteira == null
          ? null
          : context.t('Aberta: ${carteira.nome}', 'Open: ${carteira.nome}'),
      aoTocar: () => _abrir(context, const TelaMinhasCarteiras()),
      ultimo: true,
    );
    ItemOpcao recurso(IconData icone, String nome, String detalhe, Widget tela) => ItemOpcao(
      icone: icone,
      nome: nome,
      detalhe: detalhe,
      selo: repositorio.temPro ? null : const Selo('PRO'),
      aoTocar: () => _abrir(context, tela),
    );
    final recursos = [
      recurso(
        Icons.query_stats_rounded,
        context.t('Relatórios avançados', 'Advanced reports'),
        context.t('O que subiu e o que caiu por categoria.', 'What went up and down by category.'),
        const TelaAnalise(),
      ),
      recurso(
        Icons.event_repeat_outlined,
        context.t('Operações automáticas', 'Automatic entries'),
        context.t('Receitas e despesas que se repetem.', 'Income and expenses that repeat.'),
        const TelaAutomaticas(),
      ),
      recurso(
        Icons.flag_outlined,
        context.t('Metas e objetivos', 'Goals'),
        context.t('Planeje e conquiste seus objetivos.', 'Plan and reach your goals.'),
        const TelaMetas(),
      ),
      recurso(
        Icons.ios_share_rounded,
        context.t('Exportar dados', 'Export data'),
        context.t(
          'Excel ou SQLite, para o Drive, e-mail ou WhatsApp.',
          'Excel or SQLite, to Drive, email or WhatsApp.',
        ),
        const TelaExportar(),
      ),
    ];
    if (assinatura == null) {
      return [
        SecaoOpcoes(context.t('Assinatura', 'Subscription')),
        ItemOpcao(
          estilo: EstiloItem.cartao,
          marca: Coroa(cor: context.cores.destaque, tamanho: 32),
          nome: context.t('Planos e assinatura', 'Plans and subscription'),
          detalhe: context.t(
            'Seu plano: ${planoDaConta(context)}. Conheça os recursos do PRO.',
            'Your plan: ${planoDaConta(context)}. See the PRO features.',
          ),
          selo: const Selo('PRO'),
          aoTocar: () => _abrir(context, const TelaPlanos()),
        ),
        ...recursos,
        carteiras,
      ];
    }
    final maximo = repositorio.plano('familia')?.maxPessoas ?? 5;
    return [
      SecaoOpcoes(context.t('Assinatura', 'Subscription')),
      ItemOpcao(
        marca: Coroa(cor: context.cores.destaque, tamanho: 30),
        nome: context.t('Plano atual', 'Current plan'),
        detalhe: planoDaConta(context),
        aoTocar: () => _abrir(context, const TelaPlanos()),
      ),
      ItemOpcao(
        icone: Icons.credit_card_rounded,
        nome: context.t('Gerenciar assinatura', 'Manage subscription'),
        aoTocar: () => _abrir(context, const TelaMinhaAssinatura()),
      ),
      ItemOpcao(
        icone: Icons.groups_outlined,
        nome: context.t('Carteira compartilhada', 'Shared wallet'),
        detalhe: carteira == null
            ? null
            : context.t(
                '${carteira.pessoas} de $maximo pessoas',
                '${carteira.pessoas} of $maximo people',
              ),
        aoTocar: () => _abrir(context, const TelaCarteiraCompartilhada()),
      ),
      ...recursos,
      carteiras,
    ];
  }

  Future<void> _sair(BuildContext context) async {
    final sessao = context.sessao;
    final guardados = context.repositorio.pendentes;
    final confirmou = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(context.t('Sair da conta?', 'Sign out?')),
        content: Text(
          guardados == 0
              ? context.t(
                  'Seus lançamentos continuam salvos. É só entrar de novo.',
                  'Your entries stay saved. Just sign in again.',
                )
              : context.t(
                  'Há lançamentos que ainda não foram enviados ($guardados). Eles ficam neste '
                      'celular e só vão para a sua conta quando você entrar de novo nele.',
                  'Some entries were not synced yet ($guardados). They stay on this phone and '
                      'only reach your account when you sign in here again.',
                ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(context.t('Cancelar', 'Cancel')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(context.t('Sair', 'Sign out')),
          ),
        ],
      ),
    );
    if (confirmou ?? false) await sessao.sair();
  }
}

class TelaDataHora extends StatelessWidget {
  const TelaDataHora({super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.preferencias;
    final agora = context.agora;
    final f = context.formatos;
    return Scaffold(
      appBar: Cabecalho(titulo: context.t('Data e hora', 'Date and time')),
      body: Coluna(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(margem, 4, margem, 24),
          children: [
            SecaoOpcoes(context.t('Data', 'Date')),
            RadioGroup<FormatoData>(
              groupValue: p.formatoData,
              onChanged: (v) {
                if (v != null) p.formatoData = v;
              },
              child: Column(
                children: [
                  for (final formato in FormatoData.values)
                    RadioListTile<FormatoData>(
                      value: formato,
                      contentPadding: EdgeInsets.zero,
                      title: Text(_exemplo(f, formato, agora)),
                    ),
                ],
              ),
            ),
            SecaoOpcoes(context.t('Hora', 'Time')),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(context.t('Relógio de 24 horas', '24-hour clock')),
              subtitle: Text(f.hora(agora)),
              value: p.relogio24h,
              onChanged: (v) => p.relogio24h = v,
            ),
          ],
        ),
      ),
    );
  }

  static String _exemplo(Formatos f, FormatoData formato, DateTime agora) => Formatos(
    idioma: f.idioma,
    moeda: f.moeda,
    data: formato,
    relogio24h: f.relogio24h,
  ).dataCompleta(agora);
}

class TelaNotificacoes extends StatelessWidget {
  const TelaNotificacoes({super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.preferencias;
    return Scaffold(
      appBar: Cabecalho(titulo: context.t('Notificações', 'Notifications')),
      body: Coluna(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(margem, 4, margem, 24),
          children: [
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                context.t(
                  'Os avisos aparecem no sino da tela Início.',
                  'Alerts show up on the bell in the Home screen.',
                ),
                style: TextStyle(color: context.cores.textoSuave),
              ),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(context.t('Gastos altos no mês', 'High spending this month')),
              subtitle: Text(
                context.t(
                  'Quando as despesas passam de 80% das receitas',
                  'When expenses go over 80% of income',
                ),
              ),
              value: p.avisarGastos,
              onChanged: (v) => p.avisarGastos = v,
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(context.t('Dias sem lançar', 'Days without entries')),
              subtitle: Text(
                context.t(
                  'Quando você fica 3 dias sem registrar nada',
                  'When you go 3 days without adding anything',
                ),
              ),
              value: p.avisarSemLancamentos,
              onChanged: (v) => p.avisarSemLancamentos = v,
            ),
            if (context.atualizacao.suportada) const _AvisoDeVersao(),
          ],
        ),
      ),
    );
  }
}

/// O aviso que o Android mostra com o app fechado. A escolha fica guardada no
/// Android, porque a própria notificação tem um botão para desativar.
class _AvisoDeVersao extends StatefulWidget {
  const _AvisoDeVersao();

  @override
  State<_AvisoDeVersao> createState() => _AvisoDeVersaoState();
}

class _AvisoDeVersaoState extends State<_AvisoDeVersao> {
  bool? _ligado;

  /// A pessoa pode ter ido liberar as notificações nos ajustes do Android.
  late final AppLifecycleListener _ciclo;

  @override
  void initState() {
    super.initState();
    _ciclo = AppLifecycleListener(onResume: _ler);
    WidgetsBinding.instance.addPostFrameCallback((_) => _ler());
  }

  @override
  void dispose() {
    _ciclo.dispose();
    super.dispose();
  }

  Future<void> _ler() async {
    if (!mounted) return;
    final ligado = await context.atualizacao.avisosLigados();
    if (mounted) setState(() => _ligado = ligado);
  }

  Future<void> _mudar(bool ligado) async {
    final atualizacao = context.atualizacao;
    final ingles = context.preferencias.idioma == Idioma.ingles;
    setState(() => _ligado = ligado);
    try {
      await atualizacao.ligarAvisos(ligados: ligado);
      if (ligado) await avisarVersaoNova(atualizacao, ingles: ingles);
    } catch (erro) {
      if (mounted) avisar(context, explicarErro(context, erro));
    }
    await _ler();
  }

  @override
  Widget build(BuildContext context) => SwitchListTile(
    contentPadding: EdgeInsets.zero,
    title: Text(context.t('Atualizações do app', 'App updates')),
    subtitle: Text(
      context.t(
        'Notificação do Android quando sai uma versão nova. Desligada, a novidade aparece só no sino.',
        'Android notification when a new version comes out. When off, it only shows on the bell.',
      ),
    ),
    value: _ligado ?? true,
    onChanged: _ligado == null ? null : _mudar,
  );
}
