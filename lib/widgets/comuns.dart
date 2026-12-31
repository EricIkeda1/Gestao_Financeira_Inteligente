import 'package:material_ui/material_ui.dart';

import '../dados/modelos.dart';
import '../dados/repositorio.dart';
import '../escopo.dart';
import '../tema.dart';

const margem = 20.0;

/// Limita a largura em tablets e telas deitadas.
class Coluna extends StatelessWidget {
  const Coluna({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.topCenter,
    child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 560), child: child),
  );
}

/// Seta de voltar, título e ações.
class Cabecalho extends StatelessWidget implements PreferredSizeWidget {
  const Cabecalho({super.key, required this.titulo, this.aoVoltar, this.acoes = const []});

  final String titulo;
  final VoidCallback? aoVoltar;
  final List<Widget> acoes;

  @override
  Size get preferredSize => const Size.fromHeight(60);

  @override
  Widget build(BuildContext context) => AppBar(
    toolbarHeight: 60,
    backgroundColor: context.cores.fundo,
    surfaceTintColor: Colors.transparent,
    scrolledUnderElevation: 0,
    leading: IconButton(
      icon: const Icon(Icons.arrow_back_rounded),
      tooltip: context.t('Voltar', 'Back'),
      onPressed: aoVoltar ?? () => Navigator.maybePop(context),
    ),
    titleSpacing: 4,
    title: Text(titulo, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
    actions: [...acoes, const SizedBox(width: 8)],
  );
}

/// Busca dados, mostra espera e erro, e recarrega quando [chave] ou os dados
/// do repositório mudam. Mantém o conteúdo anterior na tela durante a recarga.
class Carregador<T> extends StatefulWidget {
  const Carregador({super.key, required this.chave, required this.buscar, required this.construir});

  final Object chave;
  final Future<T> Function() buscar;
  final Widget Function(BuildContext context, T dados) construir;

  @override
  State<Carregador<T>> createState() => _CarregadorState<T>();
}

class _CarregadorState<T> extends State<Carregador<T>> {
  Repositorio? _repositorio;
  int _pedido = 0;
  bool _temDados = false;
  late T _dados;
  Object? _erro;

  /// Uma tela escondida não busca nada; anota e recarrega quando aparecer.
  bool _visivel = false;
  bool _desatualizado = true;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _repositorio ??= context.repositorio..addListener(_aoMudar);
    _visivel = TickerMode.valuesOf(context).enabled;
    if (_visivel && _desatualizado) _carregar();
  }

  @override
  void didUpdateWidget(Carregador<T> antigo) {
    super.didUpdateWidget(antigo);
    if (antigo.chave != widget.chave) _aoMudar();
  }

  @override
  void dispose() {
    _repositorio?.removeListener(_aoMudar);
    super.dispose();
  }

  void _aoMudar() {
    _desatualizado = true;
    if (_visivel) _carregar();
  }

  Future<void> _carregar() async {
    _desatualizado = false;
    final pedido = ++_pedido;
    try {
      final dados = await widget.buscar();
      if (!mounted || pedido != _pedido) return;
      setState(() {
        _dados = dados;
        _temDados = true;
        _erro = null;
      });
    } catch (erro) {
      if (!mounted || pedido != _pedido) return;
      setState(() {
        _erro = erro;
        _temDados = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_temDados) return widget.construir(context, _dados);
    final erro = _erro;
    if (erro == null) {
      return const Padding(
        padding: EdgeInsets.all(48),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    return Recado(
      icone: Icons.cloud_off_rounded,
      texto: explicarErro(context, erro),
      botao: context.t('Tentar de novo', 'Try again'),
      aoTocar: () {
        setState(() => _erro = null);
        _carregar();
      },
    );
  }
}

/// Aviso centralizado para telas vazias e erros.
class Recado extends StatelessWidget {
  const Recado({super.key, required this.icone, required this.texto, this.botao, this.aoTocar});

  final IconData icone;
  final String texto;
  final String? botao;
  final VoidCallback? aoTocar;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 36),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icone, size: 36, color: context.cores.textoSuave),
        const SizedBox(height: 12),
        Text(
          texto,
          textAlign: TextAlign.center,
          style: TextStyle(color: context.cores.textoSuave, height: 1.4),
        ),
        if (botao != null) ...[
          const SizedBox(height: 16),
          OutlinedButton(onPressed: aoTocar, child: Text(botao!)),
        ],
      ],
    ),
  );
}

/// Botões em cápsula: Todos | Receitas | Despesas.
class Capsulas<T> extends StatelessWidget {
  const Capsulas({
    super.key,
    required this.opcoes,
    required this.escolhida,
    required this.aoEscolher,
  });

  final Map<T, String> opcoes;
  final T escolhida;
  final ValueChanged<T> aoEscolher;

  @override
  Widget build(BuildContext context) {
    final c = context.cores;
    return Row(
      children: [
        for (final MapEntry(key: valor, value: nome) in opcoes.entries)
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Semantics(
                selected: valor == escolhida,
                button: true,
                child: Material(
                  color: valor == escolhida ? c.destaque : c.campo,
                  shape: StadiumBorder(
                    side: BorderSide(color: valor == escolhida ? c.destaque : c.borda),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () => aoEscolher(valor),
                    child: Container(
                      constraints: const BoxConstraints(minHeight: 44),
                      alignment: Alignment.center,
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          nome,
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            color: valor == escolhida ? c.sobreDestaque : c.texto,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// "‹ Novembro 2025 ›"; tocar no nome abre a grade de meses.
class SeletorDeMes extends StatelessWidget {
  const SeletorDeMes({super.key, required this.mes, required this.aoMudar, this.setas = true});

  final DateTime mes;
  final ValueChanged<DateTime> aoMudar;
  final bool setas;

  @override
  Widget build(BuildContext context) {
    final c = context.cores;
    final capsula = Material(
      color: c.barra,
      shape: StadiumBorder(side: BorderSide(color: c.linha)),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () async {
          final escolhido = await escolherMes(context, mes);
          if (escolhido != null) aoMudar(escolhido);
        },
        child: Container(
          constraints: const BoxConstraints(minHeight: 46),
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.calendar_today_outlined, size: 18),
                const SizedBox(width: 10),
                Text(
                  context.formatos.mesAno(mes),
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                ),
                const SizedBox(width: 6),
                const Icon(Icons.keyboard_arrow_down_rounded, size: 20),
              ],
            ),
          ),
        ),
      ),
    );
    if (!setas) return Center(child: SizedBox(width: 250, child: capsula));
    return Row(
      children: [
        IconButton(
          icon: const Icon(Icons.chevron_left_rounded, size: 30),
          tooltip: context.t('Mês anterior', 'Previous month'),
          onPressed: () => aoMudar(somarMeses(mes, -1)),
        ),
        Expanded(
          child: Center(
            child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 240), child: capsula),
          ),
        ),
        IconButton(
          icon: const Icon(Icons.chevron_right_rounded, size: 30),
          tooltip: context.t('Próximo mês', 'Next month'),
          onPressed: () => aoMudar(somarMeses(mes, 1)),
        ),
      ],
    );
  }
}

Future<DateTime?> escolherMes(BuildContext context, DateTime atual) =>
    showModalBottomSheet<DateTime>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => _GradeDeMeses(atual: atual),
    );

class _GradeDeMeses extends StatefulWidget {
  const _GradeDeMeses({required this.atual});
  final DateTime atual;

  @override
  State<_GradeDeMeses> createState() => _GradeDeMesesState();
}

class _GradeDeMesesState extends State<_GradeDeMeses> {
  late int _ano = widget.atual.year;

  @override
  Widget build(BuildContext context) {
    final c = context.cores;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                IconButton(
                  icon: const Icon(Icons.chevron_left_rounded),
                  tooltip: context.t('Ano anterior', 'Previous year'),
                  onPressed: _ano > 2000 ? () => setState(() => _ano--) : null,
                ),
                SizedBox(
                  width: 80,
                  child: Text(
                    '$_ano',
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.chevron_right_rounded),
                  tooltip: context.t('Próximo ano', 'Next year'),
                  onPressed: _ano < 2099 ? () => setState(() => _ano++) : null,
                ),
              ],
            ),
            const SizedBox(height: 8),
            for (var linha = 0; linha < 4; linha++)
              Row(
                children: [
                  for (var mes = linha * 3 + 1; mes <= linha * 3 + 3; mes++)
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.all(4),
                        child: _botaoDoMes(context, c, DateTime(_ano, mes)),
                      ),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  Widget _botaoDoMes(BuildContext context, Cores c, DateTime mes) {
    final escolhido = mes == inicioDoMes(widget.atual);
    return TextButton(
      style: TextButton.styleFrom(
        minimumSize: const Size.fromHeight(48),
        backgroundColor: escolhido ? c.destaque : c.campo,
        foregroundColor: escolhido ? c.sobreDestaque : c.texto,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      onPressed: () => Navigator.pop(context, mes),
      child: Text(context.formatos.mesCurtoMaiusculo(mes)),
    );
  }
}

/// Lista de escolha única em uma folha inferior.
Future<T?> escolherOpcao<T>(
  BuildContext context, {
  required String titulo,
  required Map<T, String> opcoes,
  required T atual,
  Widget Function(T valor)? marca,
}) => showModalBottomSheet<T>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  builder: (context) => SafeArea(
    child: SingleChildScrollView(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TituloDaFolha(titulo),
          for (final MapEntry(key: valor, value: nome) in opcoes.entries)
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 24),
              leading: marca?.call(valor),
              title: Text(nome),
              selected: valor == atual,
              trailing: valor == atual ? const Icon(Icons.check_rounded) : null,
              onTap: () => Navigator.pop(context, valor),
            ),
        ],
      ),
    ),
  ),
);

class TituloDaFolha extends StatelessWidget {
  const TituloDaFolha(this.texto, {super.key});
  final String texto;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(24, 0, 24, 12),
    child: Text(texto, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
  );
}

Future<bool> confirmarExclusao(BuildContext context, String titulo, String texto) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(titulo),
        content: Text(texto),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(context.t('Cancelar', 'Cancel')),
          ),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: context.cores.erro),
            onPressed: () => Navigator.pop(context, true),
            child: Text(context.t('Excluir', 'Delete')),
          ),
        ],
      ),
    ) ??
    false;

/// Folha inferior com título e campos, que sobe junto com o teclado.
class FolhaFormulario extends StatelessWidget {
  const FolhaFormulario({super.key, required this.titulo, required this.filhos});
  final String titulo;
  final List<Widget> filhos;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
    child: SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(titulo, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            const SizedBox(height: 16),
            ...filhos,
          ],
        ),
      ),
    ),
  );
}

/// Aviso com um único botão.
Future<void> informar(BuildContext context, String titulo, String texto) => showDialog<void>(
  context: context,
  builder: (context) => AlertDialog(
    title: Text(titulo),
    content: Text(texto),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: Text(context.t('Entendi', 'Got it')),
      ),
    ],
  ),
);

/// Pergunta antes de algo importante.
Future<bool> confirmar(
  BuildContext context, {
  required String titulo,
  required String texto,
  required String acao,
  String? voltar,
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(titulo),
        content: Text(texto),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(voltar ?? context.t('Voltar', 'Back')),
          ),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: context.cores.erro),
            onPressed: () => Navigator.pop(context, true),
            child: Text(acao),
          ),
        ],
      ),
    ) ??
    false;
