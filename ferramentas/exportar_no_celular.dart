// Um app só de teste: gera os dois arquivos e pede para salvar e enviar, como a
// tela Exportar dados. `testar_no_celular.sh` toca nos botões e confere.
import 'package:flutter/widgets.dart';
import 'package:gestao_financeira_inteligente/dados/modelos.dart';
import 'package:gestao_financeira_inteligente/exportacao/dados.dart';
import 'package:gestao_financeira_inteligente/exportacao/entrega.dart';
import 'package:gestao_financeira_inteligente/notas/leitor.dart';
import 'package:gestao_financeira_inteligente/notas/nota.dart';

Future<void> main() async {
  runApp(const ColoredBox(color: Color(0xFF5B3FA8)));
  await Future<void>.delayed(const Duration(seconds: 3));

  final dados = DadosExportados(
    carteira: 'Teste',
    lancamentos: [
      for (var i = 0; i < 2000; i++)
        (
          quando: DateTime(2026, 1, 1, 8).add(Duration(hours: i)),
          tipo: i.isEven ? Tipo.despesa : Tipo.receita,
          centavos: 100 + i,
          descricao: i == 0 ? 'Pão & café <"1">' : 'Lançamento $i',
          categoria: i % 3 == 0 ? null : 'Mercado',
          conta: 'Carteira',
        ),
    ],
    transferencias: [
      (quando: DateTime(2026, 1, 2, 9), centavos: 5000, de: 'Carteira', para: 'Banco'),
    ],
    categorias: [(nome: 'Mercado', tipo: Tipo.despesa)],
    contas: [(nome: 'Carteira', saldo: -12345), (nome: 'Banco', saldo: 5000)],
  );
  // Nota fiscal: uma página igual às do Paraná, com uma compra inventada.
  const leitor = LeitorDeNota();
  final lido = await leitor.pagina(
    Uri.parse('https://teste.gov.br/nfce'),
    buscando: 'Buscando',
    demorando: 'Demorando',
    html: _paginaDeNota,
  );
  final nota = NotaFiscal.daPagina('4' * 44, lido!);
  debugPrint(
    'NOTA ${nota.loja} ${nota.centavos} ${nota.desconto} ${nota.quando} '
    '${nota.itens.map((i) => '${i.nome}=${i.quantidade}${i.unidade}x${i.unitario}=${i.centavos}').join(';')}',
  );
  try {
    debugPrint('CAMERA abrindo');
    await leitor.camera().timeout(const Duration(seconds: 40));
    debugPrint('CAMERA fechou');
  } catch (falha) {
    debugPrint('CAMERA fim: $falha');
  }

  ArquivoPronto arquivo(Formato f) => prepararArquivo(dados, f, hoje: DateTime(2026, 1, 31));

  const entrega = Entrega();
  final destinos = await entrega.destinos();
  debugPrint('EXPORTAR destinos ${destinos.map((d) => d.name).join(' ')}');
  for (final formato in Formato.values) {
    debugPrint('EXPORTAR salvando ${formato.name}');
    final salvou = await entrega.entregar(arquivo(formato), Destino.salvar);
    debugPrint('EXPORTAR salvo ${formato.name} $salvou');
  }
  await entrega.entregar(arquivo(Formato.sqlite), Destino.outros);
  debugPrint('EXPORTAR outros');
  for (final destino in destinos.where((d) => d != Destino.outros && d != Destino.salvar)) {
    await Future<void>.delayed(const Duration(seconds: 15));
    await entrega.entregar(arquivo(Formato.sqlite), destino);
    debugPrint('EXPORTAR direto ${destino.name}');
  }
  debugPrint('EXPORTAR fim');
}

const _paginaDeNota = '''
<html><body><div id="conteudo"><div class="txtCenter">
<div id="u20" class="txtTopo">MERCADO DO TESTE LTDA</div><div class="text">CNPJ: 00.000.000/0000-00</div></div>
<table id="tabResult">
<tr id="Item + 1"><td><span class="txtTit2">CAFÉ 500G</span> <span class="RCod">(Código: 1)</span><br>
<span class="Rqtd"><strong>Qtde.:</strong>2 </span><span class="RUN"><strong>UN: </strong>UN </span>
<span class="RvlUnit"><strong>Vl. Unit.:</strong> 18,9 </span></td>
<td class="txtTit3 noWrap">Vl. Total <br><span class="valor">37,80</span></td></tr>
<tr id="Item + 2"><td><span class="txtTit2">CEBOLA KG</span> <span class="RCod">(Código: 2)</span><br>
<span class="Rqtd"><strong>Qtde.:</strong>0,79 </span><span class="RUN"><strong>UN: </strong>KG </span>
<span class="RvlUnit"><strong>Vl. Unit.:</strong> 2,98 </span></td>
<td class="txtTit3 noWrap">Vl. Total <br><span class="valor">2,35</span></td></tr></table>
<div id="totalNota"><div id="linhaTotal"><label>Qtd. total de itens:</label><span class="totalNumb">2</span></div>
<div id="linhaTotal"><label>Valor total R\$:</label><span class="totalNumb">40,15</span></div>
<div id="linhaTotal"><label>Descontos R\$:</label><span class="totalNumb">1,15</span></div>
<div id="linhaTotal"><label>Valor a pagar R\$:</label><span class="totalNumb txtMax">39,00</span></div></div>
<div id="infos"><strong>EMISSÃO NORMAL</strong> <strong> Emissão: </strong>30/12/2026 18:42:10 - Via Consumidor
<strong>CPF: </strong>000.000.000-00</div></div></body></html>
''';
