import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../dados/modelos.dart';
import '../escopo.dart';
import '../tema.dart';
import 'transicoes.dart';

/// Rosca de receitas e despesas.
class Rosca extends StatelessWidget {
  const Rosca({super.key, required this.resumo, this.tamanho = 160});
  final ResumoMes resumo;
  final double tamanho;

  @override
  Widget build(BuildContext context) {
    final c = context.cores;
    final total = resumo.total;
    return SizedBox.square(
      dimension: tamanho,
      // A volta se completa ao abrir; depois, só a divisão entre as cores muda.
      child: NumeroSuave(
        valor: 1,
        construir: (context, volta) => NumeroSuave(
          valor: total == 0 ? 0 : resumo.despesas / total,
          construir: (context, parte) => CustomPaint(
            painter: _PintorDaRosca(
              parteDespesas: parte,
              volta: volta,
              verde: c.verde,
              rosa: c.rosa,
              vazio: total == 0 ? c.linha : null,
            ),
            child: _centro(context),
          ),
        ),
      ),
    );
  }

  Widget _centro(BuildContext context) => Padding(
    padding: const EdgeInsets.all(26),
    child: Center(
      child: FittedBox(
        child: Column(
          children: [
            DinheiroSuave(
              resumo.receitas,
              estilo: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 2),
            Text(
              context.t('Receitas', 'Income'),
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
            ),
          ],
        ),
      ),
    ),
  );
}

class _PintorDaRosca extends CustomPainter {
  const _PintorDaRosca({
    required this.parteDespesas,
    required this.volta,
    required this.verde,
    required this.rosa,
    required this.vazio,
  });

  /// De 0 a 1; o resto são receitas.
  final double parteDespesas;

  /// Quanto do círculo já foi desenhado, de 0 a 1.
  final double volta;
  final Color verde;
  final Color rosa;

  /// Cor do círculo quando não há nada no período.
  final Color? vazio;

  @override
  void paint(Canvas canvas, Size size) {
    const espessura = 18.0;
    final area = (Offset.zero & size).deflate(espessura / 2);
    final pincel = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = espessura;
    final circulo = 2 * math.pi * volta;
    if (vazio case final vazio?) {
      canvas.drawArc(area, 0, circulo, false, pincel..color = vazio);
      return;
    }
    // Despesas começam às 3 horas; receitas completam a volta.
    final despesas = circulo * parteDespesas;
    final receitas = circulo - despesas;
    final folga = despesas > .03 && receitas > .03 ? .03 : 0.0;
    void arco(double inicio, double angulo, Color cor) {
      if (angulo <= folga) return;
      canvas.drawArc(area, inicio + folga / 2, angulo - folga, false, pincel..color = cor);
    }

    arco(0, despesas, rosa);
    arco(despesas, receitas, verde);
  }

  @override
  bool shouldRepaint(_PintorDaRosca a) =>
      a.parteDespesas != parteDespesas ||
      a.volta != volta ||
      a.verde != verde ||
      a.rosa != rosa ||
      a.vazio != vazio;
}

/// Valor em dinheiro que corre até o novo número quando muda.
class DinheiroSuave extends StatelessWidget {
  const DinheiroSuave(this.centavos, {super.key, this.estilo});
  final int centavos;
  final TextStyle? estilo;

  @override
  Widget build(BuildContext context) => NumeroSuave(
    inicio: centavos.toDouble(),
    valor: centavos.toDouble(),
    construir: (context, valor) =>
        Text(context.formatos.dinheiro(valor.round()), style: estilo),
  );
}

class SerieDeBarras {
  const SerieDeBarras({required this.nome, required this.cor, required this.valor});
  final String nome;
  final Color cor;
  final int Function(ResumoMes) valor;
}

/// Colunas por mês, com uma ou duas séries. Tocar em um mês mostra os valores.
class BarrasMensais extends StatefulWidget {
  const BarrasMensais({
    super.key,
    required this.meses,
    required this.series,
    this.altura = 180,
    this.porAno = false,
    this.realcarUltimo = false,
  });

  final List<ResumoMes> meses;
  final List<SerieDeBarras> series;
  final double altura;

  /// Cada coluna é um ano, e não um mês.
  final bool porAno;

  /// Deixa mais forte a última coluna, que é o período escolhido no filtro.
  final bool realcarUltimo;

  @override
  State<BarrasMensais> createState() => _BarrasMensaisState();
}

class _BarrasMensaisState extends State<BarrasMensais> {
  int? _tocado;

  @override
  void didUpdateWidget(BarrasMensais antigo) {
    super.didUpdateWidget(antigo);
    if (antigo.meses != widget.meses) _tocado = null;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.cores;
    final f = context.formatos;
    final maior = [
      for (final m in widget.meses)
        for (final s in widget.series) s.valor(m),
    ].fold(0, math.max);
    final passo = passoDoEixo(maior);
    final divisoes = math.max((maior / passo).ceil(), 2);
    final topo = passo * divisoes;
    const larguraEixo = 40.0;
    const alturaMeses = 28.0;
    final alturaBarras = widget.altura - alturaMeses;
    final tocado = _tocado;
    String periodo(ResumoMes m) => widget.porAno ? '${m.mes.year}' : f.mesAno(m.mes);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: widget.altura + 8,
          child: Stack(
            children: [
              for (var i = 0; i <= divisoes; i++) ...[
                Positioned(
                  left: larguraEixo,
                  right: 0,
                  bottom: alturaMeses + alturaBarras * i / divisoes,
                  child: Container(height: 1, color: c.linha),
                ),
                Positioned(
                  left: 0,
                  width: larguraEixo - 8,
                  bottom: alturaMeses + alturaBarras * i / divisoes - 7,
                  child: Text(
                    rotuloDoEixo(passo * i, f.moeda.decimal),
                    textAlign: TextAlign.right,
                    textScaler: TextScaler.noScaling,
                    style: TextStyle(fontSize: 11, height: 1.27, color: c.textoSuave),
                  ),
                ),
              ],
              Positioned.fill(
                left: larguraEixo,
                child: Row(
                  children: [
                    for (final (i, m) in widget.meses.indexed)
                      Expanded(
                        child: Semantics(
                          button: true,
                          label: [
                            periodo(m),
                            for (final s in widget.series) '${s.nome} ${f.dinheiro(s.valor(m))}',
                          ].join(', '),
                          excludeSemantics: true,
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () => setState(() => _tocado = tocado == i ? null : i),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.end,
                              children: [
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    for (final s in widget.series)
                                      // Com 12 meses, as barras afinam para caber.
                                      Flexible(
                                        child: NumeroSuave(
                                          valor: s.valor(m) / topo,
                                          construir: (context, parte) => Container(
                                            constraints: BoxConstraints(
                                              maxWidth: widget.series.length == 1 ? 26 : 13,
                                            ),
                                            height: alturaBarras * parte,
                                            margin: const EdgeInsets.symmetric(horizontal: 1),
                                            decoration: BoxDecoration(
                                              color:
                                                  (tocado ??
                                                          (widget.realcarUltimo
                                                              ? widget.meses.length - 1
                                                              : i)) ==
                                                      i
                                                  ? s.cor
                                                  : s.cor.withValues(alpha: .4),
                                              borderRadius: const BorderRadius.vertical(
                                                top: Radius.circular(3),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                                SizedBox(
                                  height: alturaMeses,
                                  child: Center(
                                    child: FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: Text(
                                        widget.porAno
                                            ? '${m.mes.year}'
                                            : f.mesCurtoMaiusculo(m.mes),
                                        textScaler: TextScaler.noScaling,
                                        style: const TextStyle(fontSize: 12),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
        if (tocado != null)
          Padding(
            padding: const EdgeInsets.only(top: 4, left: larguraEixo),
            child: Text(
              [
                periodo(widget.meses[tocado]),
                for (final s in widget.series)
                  '${s.nome} ${f.dinheiro(s.valor(widget.meses[tocado]))}',
              ].join('  •  '),
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
            ),
          ),
      ],
    );
  }
}

/// Passo "redondo" (1, 2, 2,5 ou 5 vezes 10ⁿ), em centavos, para até 4 divisões.
@visibleForTesting
int passoDoEixo(int maiorCentavos) {
  final alvo = math.max(maiorCentavos, 40000) / 4;
  final base = math.pow(10, (math.log(alvo) / math.ln10).floor()).toDouble();
  for (final m in const [1.0, 2.0, 2.5, 5.0, 10.0]) {
    if (m * base >= alvo - .5) return (m * base).round();
  }
  return (10 * base).round();
}

/// "8K", "2,5K", "300", "1M"
@visibleForTesting
String rotuloDoEixo(int centavos, String decimal) {
  final valor = centavos / 100;
  String curto(double v) =>
      (v == v.roundToDouble() ? v.toStringAsFixed(0) : '$v').replaceAll('.', decimal);
  if (valor >= 1000000) return '${curto(valor / 1000000)}M';
  if (valor >= 1000) return '${curto(valor / 1000)}K';
  return curto(valor);
}
