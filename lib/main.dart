import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';

import 'avisos.dart';
import 'dados/atualizacao.dart';
import 'dados/repositorio.dart';
import 'dados/sem_internet.dart';
import 'dados/sessao.dart';
import 'escopo.dart';
import 'preferencias.dart';
import 'telas/casca.dart';
import 'telas/entrar.dart';
import 'tema.dart';
import 'widgets/transicoes.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting();
  final preferencias = await Preferencias.abrir();
  final sessao = Sessao();
  final repositorio = RepositorioNeon(
    sessao,
    carteiraSalva: () => preferencias.carteira,
    aoTrocarCarteira: (id) => preferencias.carteira = id,
    guarda: kIsWeb ? null : GuardaNoAparelho(),
    aoGuardar: agendarEnvio,
  );
  aoVoltarInternet(() async {
    await repositorio.sincronizar();
    return repositorio.pendentes > 0;
  });
  await sessao.iniciar();
  runApp(AppFinanceiro(preferencias: preferencias, sessao: sessao, repositorio: repositorio));
}

/// O Android chama quando a internet volta e o app está fechado (`EnvioPendente.kt`).
/// Não há tela: só envia o que ficou guardado.
@pragma('vm:entry-point')
Future<void> enviarPendentes() async {
  WidgetsFlutterBinding.ensureInitialized();
  var falta = true;
  try {
    final sessao = Sessao();
    final repositorio = RepositorioNeon(sessao, guarda: GuardaNoAparelho());
    await sessao.iniciar();
    // Sem ninguém logado, a fila espera a pessoa entrar de novo.
    falta = sessao.estado == EstadoSessao.dentro && await repositorio.enviarGuardados();
  } catch (erro) {
    debugPrint('Envio não terminou: $erro');
  }
  await terminarEnvio(falta: falta);
}

class AppFinanceiro extends StatefulWidget {
  const AppFinanceiro({
    super.key,
    required this.preferencias,
    required this.sessao,
    required this.repositorio,
    this.atualizacao,
    this.agora = DateTime.now,
  });

  final Preferencias preferencias;
  final Sessao sessao;
  final Repositorio repositorio;

  /// Os testes passam a própria, para não usar a internet.
  final Atualizacao? atualizacao;
  final DateTime Function() agora;

  @override
  State<AppFinanceiro> createState() => _AppFinanceiroState();
}

class _AppFinanceiroState extends State<AppFinanceiro> {
  final _navegador = GlobalKey<NavigatorState>();
  late final _atualizacao = widget.atualizacao ?? Atualizacao();

  @override
  void initState() {
    super.initState();
    widget.sessao.addListener(_aoMudarSessao);
    final ingles = widget.preferencias.idioma == Idioma.ingles;
    avisarVersaoNova(_atualizacao, ingles: ingles);
  }

  @override
  void dispose() {
    widget.sessao.removeListener(_aoMudarSessao);
    super.dispose();
  }

  void _aoMudarSessao() {
    // Ao sair, fecha o que estiver aberto por cima da tela de login.
    if (widget.sessao.estado == EstadoSessao.fora) {
      _navegador.currentState?.popUntil((rota) => rota.isFirst);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.preferencias;
    return Escopo(
      preferencias: p,
      sessao: widget.sessao,
      repositorio: widget.repositorio,
      atualizacao: _atualizacao,
      agora: widget.agora,
      child: ListenableBuilder(
        listenable: p,
        builder: (context, _) => MaterialApp(
          navigatorKey: _navegador,
          onGenerateTitle: (context) => context.t('Gestão Financeira Inteligente', 'Smart Finance'),
          debugShowCheckedModeBanner: false,
          theme: criarTema(p.destaque, Brightness.light),
          darkTheme: criarTema(p.destaque, Brightness.dark),
          themeMode: p.tema,
          locale: p.idioma.locale,
          supportedLocales: [for (final i in Idioma.values) i.locale],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          builder: (context, tela) => AnnotatedRegion<SystemUiOverlayStyle>(
            value: estiloDoSistema(context.cores),
            child: tela!,
          ),
          home: ListenableBuilder(
            listenable: widget.sessao,
            builder: (context, _) => AnimatedSwitcher(
              duration: duracaoPara(context),
              child: switch (widget.sessao.estado) {
                EstadoSessao.carregando => const Scaffold(),
                EstadoSessao.fora => const TelaEntrar(),
                EstadoSessao.dentro => const Casca(),
              },
            ),
          ),
        ),
      ),
    );
  }
}
