import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../dados/modelos.dart';
import '../escopo.dart';
import '../tema.dart';
import 'comuns.dart';
import 'transicoes.dart';

/// Abas leves, só com texto. O traço desliza até a escolhida.
class AbasDeTexto<T> extends StatelessWidget {
  const AbasDeTexto({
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
    final duracao = duracaoPara(context);
    return Stack(
      alignment: Alignment.bottomCenter,
      children: [
        const Divider(),
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          height: 3,
          child: AnimatedAlign(
            duration: duracao,
            curve: Curves.easeInOutCubic,
            alignment: _posicao(opcoes.keys.toList().indexOf(escolhida), opcoes.length),
            child: FractionallySizedBox(
              widthFactor: 1 / opcoes.length,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: c.destaque,
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(3)),
                ),
              ),
            ),
          ),
        ),
        Row(
          children: [
            for (final MapEntry(key: valor, value: nome) in opcoes.entries)
              Expanded(
                child: _Toque(
                  nome: nome,
                  ativo: valor == escolhida,
                  corAtiva: c.textoDestaque,
                  aoTocar: () => aoEscolher(valor),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

/// Duas ou três escolhas curtas em uma peça só, com a cápsula deslizando.
class Segmentado<T> extends StatelessWidget {
  const Segmentado({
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
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: ShapeDecoration(color: c.campo, shape: const StadiumBorder()),
      child: Stack(
        children: [
          Positioned.fill(
            child: AnimatedAlign(
              duration: duracaoPara(context),
              curve: Curves.easeInOutCubic,
              alignment: _posicao(opcoes.keys.toList().indexOf(escolhida), opcoes.length),
              child: FractionallySizedBox(
                widthFactor: 1 / opcoes.length,
                heightFactor: 1,
                child: DecoratedBox(
                  decoration: ShapeDecoration(
                    color: c.escuro ? c.destaqueSuave : Colors.white,
                    shape: const StadiumBorder(),
                    shadows: [
                      if (!c.escuro)
                        BoxShadow(
                          color: c.texto.withValues(alpha: .12),
                          blurRadius: 4,
                          offset: const Offset(0, 1),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Row(
            children: [
              for (final MapEntry(key: valor, value: nome) in opcoes.entries)
                Expanded(
                  child: _Toque(
                    nome: nome,
                    ativo: valor == escolhida,
                    corAtiva: c.escuro ? c.texto : c.textoDestaque,
                    altura: 38,
                    aoTocar: () => aoEscolher(valor),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

Alignment _posicao(int indice, int quantas) =>
    Alignment(quantas < 2 ? 0 : 2 * indice / (quantas - 1) - 1, 0);

class _Toque extends StatelessWidget {
  const _Toque({
    required this.nome,
    required this.ativo,
    required this.corAtiva,
    required this.aoTocar,
    this.altura = 46,
  });

  final String nome;
  final bool ativo;
  final Color corAtiva;
  final VoidCallback aoTocar;
  final double altura;

  @override
  Widget build(BuildContext context) {
    final c = context.cores;
    return Semantics(
      button: true,
      selected: ativo,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(altura / 2),
          onTap: aoTocar,
          child: Container(
            constraints: BoxConstraints(minHeight: altura),
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: AnimatedDefaultTextStyle(
                duration: duracaoPara(context),
                style: DefaultTextStyle.of(context).style.copyWith(
                  fontSize: 15,
                  fontWeight: ativo ? FontWeight.w700 : FontWeight.w500,
                  color: ativo ? corAtiva : c.textoSuave,
                ),
                child: Text(nome),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Um mês ou um ano inteiro, conforme [anual].
typedef Periodo = ({DateTime mes, bool anual});

/// "‹ Dezembro 2026 ›" ou "‹ 2026 ›". Tocar no nome abre meses e anos.
class SeletorDePeriodo extends StatelessWidget {
  const SeletorDePeriodo({super.key, required this.periodo, required this.aoMudar});
  final Periodo periodo;
  final ValueChanged<Periodo> aoMudar;

  @override
  Widget build(BuildContext context) {
    final (:mes, :anual) = periodo;
    void andar(int passo) =>
        aoMudar((mes: somarMeses(mes, anual ? 12 * passo : passo), anual: anual));
    return SeletorComSetas(
      texto: anual ? '${mes.year}' : context.formatos.mesAno(mes),
      dicaVoltar: anual
          ? context.t('Ano anterior', 'Previous year')
          : context.t('Mês anterior', 'Previous month'),
      dicaAvancar: anual
          ? context.t('Próximo ano', 'Next year')
          : context.t('Próximo mês', 'Next month'),
      aoVoltar: () => andar(-1),
      aoAvancar: () => andar(1),
      aoTocar: () async {
        final novo = await showModalBottomSheet<Periodo>(
          context: context,
          isScrollControlled: true,
          useSafeArea: true,
          builder: (_) => _FolhaDePeriodo(atual: periodo),
        );
        if (novo != null) aoMudar(novo);
      },
    );
  }
}

class _FolhaDePeriodo extends StatefulWidget {
  const _FolhaDePeriodo({required this.atual});
  final Periodo atual;

  @override
  State<_FolhaDePeriodo> createState() => _FolhaDePeriodoState();
}

class _FolhaDePeriodoState extends State<_FolhaDePeriodo> {
  late bool _anual = widget.atual.anual;

  /// Último dos 12 anos mostrados.
  late int _ate = math.max(context.agora.year, widget.atual.mes.year);

  @override
  Widget build(BuildContext context) => SafeArea(
    child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Segmentado<bool>(
              opcoes: {
                false: context.t('Por mês', 'By month'),
                true: context.t('Por ano', 'By year'),
              },
              escolhida: _anual,
              aoEscolher: (v) => setState(() => _anual = v),
            ),
          ),
          const SizedBox(height: 12),
          TrocaSuave(
            child: _anual
                ? KeyedSubtree(key: const ValueKey('anos'), child: _anos(context))
                : GradeDeMeses(
                    key: const ValueKey('meses'),
                    atual: widget.atual.mes,
                    // Vindo do ano inteiro, nenhum mês está escolhido ainda.
                    marcar: !widget.atual.anual,
                    aoEscolher: (mes) => Navigator.pop(context, (mes: mes, anual: false)),
                  ),
          ),
        ],
      ),
    ),
  );

  Widget _anos(BuildContext context) {
    final mes = widget.atual.mes;
    return GradeComSetas(
      titulo: '${_ate - 11} – $_ate',
      dicaVoltar: context.t('Anos anteriores', 'Earlier years'),
      dicaAvancar: context.t('Próximos anos', 'Later years'),
      aoVoltar: _ate - 12 >= 2011 ? () => setState(() => _ate -= 12) : null,
      aoAvancar: _ate + 12 <= 2099 ? () => setState(() => _ate += 12) : null,
      itens: [
        for (var ano = _ate - 11; ano <= _ate; ano++)
          ItemDaGrade(
            texto: '$ano',
            escolhido: widget.atual.anual && ano == mes.year,
            aoTocar: () => Navigator.pop(context, (mes: DateTime(ano, mes.month), anual: true)),
          ),
      ],
    );
  }
}
