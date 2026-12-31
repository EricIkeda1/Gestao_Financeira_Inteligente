import 'package:flutter_test/flutter_test.dart';
import 'package:gestao_financeira_inteligente/avisos.dart';
import 'package:gestao_financeira_inteligente/dados/modelos.dart';
import 'package:gestao_financeira_inteligente/formatos.dart';
import 'package:gestao_financeira_inteligente/preferencias.dart';
import 'package:gestao_financeira_inteligente/widgets/campo_valor.dart';
import 'package:gestao_financeira_inteligente/widgets/graficos.dart';
import 'package:intl/date_symbol_data_local.dart';

const _pt = Formatos(
  idioma: Idioma.portugues,
  moeda: Moeda.real,
  data: FormatoData.mesPorExtenso,
  relogio24h: true,
);
const _en = Formatos(
  idioma: Idioma.ingles,
  moeda: Moeda.dolar,
  data: FormatoData.mesDiaAno,
  relogio24h: false,
);

void main() {
  setUpAll(initializeDateFormatting);
  final dia = DateTime(2025, 11, 23, 19, 6);

  test('dinheiro', () {
    expect(_pt.dinheiro(186300), 'R\$\u00A01.863,00');
    expect(_pt.dinheiro(-5), '- R\$\u00A00,05');
    expect(_pt.comSinal(18000), '+\u00A0R\$\u00A0180,00');
    expect(_pt.numero(99999999999), '999.999.999,99');
    expect(_en.dinheiro(123456789), 'US\$\u00A01,234,567.89');
  });

  test('datas em português e inglês', () {
    expect(_pt.dataCompleta(dia), '23/Nov/2025');
    expect(_pt.mesAno(dia), 'Novembro 2025');
    expect(_pt.diaEHora(dia), '23 nov, 19:06');
    expect(_en.dataCompleta(dia), '11/23/2025');
    expect(_en.diaEHora(dia), 'Nov 23, 7:06 PM');
  });

  test('título do dia: hoje, ontem e outros', () {
    expect(_pt.tituloDoDia(dia, dia), 'Hoje • 23 de novembro');
    expect(_pt.tituloDoDia(DateTime(2025, 11, 22, 23), dia), 'Ontem • 22 de novembro');
    expect(_pt.tituloDoDia(DateTime(2025, 11, 20), dia), '20 de novembro');
    expect(_pt.tituloDoDia(DateTime(2024, 11, 20), dia), '20 de novembro de 2024');
  });

  test('porcentagem', () {
    expect(_pt.porcentagem(749500, 857500), '87,4%');
    expect(_pt.porcentagem(0, 0), '0,0%');
  });

  test('variação entre meses', () {
    expect(_pt.variacao(570730, 641500), '+12,4%');
    expect(_pt.variacao(100000, 50000), '-50,0%');
    expect(_pt.variacao(-50000, 50000), '+200%', reason: 'saiu do negativo: melhorou');
    expect(_pt.variacao(0, 50000), isNull);
  });

  test('centavos vão e voltam sem erro de arredondamento', () {
    for (final (texto, centavos) in [
      ('0.29', 29),
      ('1.15', 115),
      ('8.03', 803),
      ('1080.00', 108000),
    ]) {
      expect(centavosDe(num.parse(texto)), centavos);
      expect(centavosDe(texto), centavos);
    }
    expect(decimalDe(5), '0.05');
    expect(decimalDe(186300), '1863.00');
    expect(dataHoraIso(DateTime(2025, 1, 2, 3, 4)), '2025-01-02T03:04:00');
  });

  test('digitação do valor entra pela direita', () {
    const formatador = FormatadorDeCentavos(_pt);
    String digitar(String texto) =>
        formatador.formatEditUpdate(TextEditingValue.empty, TextEditingValue(text: texto)).text;
    expect(digitar('1'), '0,01');
    expect(digitar('0,012'), '0,12');
    expect(digitar('123456'), '1.234,56');
    expect(digitar('0,00'), '');
    expect(centavosDoTexto('1.234,56'), 123456);
  });

  test('eixo do gráfico usa números redondos', () {
    expect(passoDoEixo(749500), 200000);
    expect(rotuloDoEixo(800000, ','), '8K');
    expect(rotuloDoEixo(250000, ','), '2,5K');
    expect(rotuloDoEixo(30000, ','), '300');
    for (final maior in [0, 1, 40000, 99999, 1234567, 99999999999]) {
      expect(passoDoEixo(maior) * 4, greaterThanOrEqualTo(maior - 4));
    }
  });

  test('avisos', () {
    List<Aviso> avisos(int receitas, int despesas, {int dias = 0, bool gastos = true}) =>
        calcularAvisos(
          mesAtual: ResumoMes(mes: DateTime(2025, 11), receitas: receitas, despesas: despesas),
          ultimoLancamento: dia.subtract(Duration(days: dias)),
          agora: dia,
          avisarGastos: gastos,
          avisarSemLancamentos: true,
        );
    expect(avisos(1000, 799), isEmpty);
    expect(avisos(1000, 800), [Aviso.gastosAltos]);
    expect(avisos(1000, 1001), [Aviso.gastosAcimaDasReceitas]);
    expect(avisos(1000, 1001, gastos: false), isEmpty);
    expect(avisos(0, 0, dias: 3), [Aviso.semLancamentos]);
  });
}
