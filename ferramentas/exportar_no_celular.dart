// Um app só de teste: gera os dois arquivos e pede para salvar e enviar, como a
// tela Exportar dados. `testar_no_celular.sh` toca nos botões e confere.
import 'package:flutter/widgets.dart';
import 'package:gestao_financeira_inteligente/dados/google.dart';
import 'package:gestao_financeira_inteligente/dados/modelos.dart';
import 'package:gestao_financeira_inteligente/dados/sem_internet.dart';
import 'package:gestao_financeira_inteligente/exportacao/dados.dart';
import 'package:gestao_financeira_inteligente/exportacao/entrega.dart';

/// O Android chama quando a internet volta, com o app fechado. Aqui só confere se o
/// que foi guardado chega até esta parte.
@pragma('vm:entry-point')
Future<void> enviarPendentes() async {
  WidgetsFlutterBinding.ensureInitialized();
  final texto = await GuardaNoAparelho().ler('fila_teste');
  debugPrint('ENVIO sem tela $texto');
  await terminarEnvio(falta: false);
}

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
  // A volta do login com o Google: o script abre o endereço como o navegador faria.
  debugPrint('GOOGLE esperando');
  var voltas = 0;
  for (var i = 0; i < 90 && voltas < 2; i++) {
    final volta = await const GoogleDoAparelho().retorno();
    if (volta != null) {
      voltas++;
      debugPrint('GOOGLE voltou $volta');
    }
    await Future<void>.delayed(const Duration(seconds: 1));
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
  // O script fecha o app, liga a internet e espera `enviarPendentes` rodar.
  final guarda = GuardaNoAparelho();
  await guarda.gravar('fila_teste', 'pão');
  await guarda.gravar('copia_teste', 'some');
  await guarda.limpar('copia_');
  debugPrint('ENVIO guardado ${await guarda.ler('fila_teste')} ${await guarda.ler('copia_teste')}');
  // Sem conta Google no celular virtual: só não pode faltar nenhuma peça da janela.
  try {
    await const GoogleDoAparelho().escolherConta().timeout(const Duration(seconds: 25));
    debugPrint('JANELA fechada');
  } catch (erro) {
    debugPrint('JANELA $erro');
  }
  await agendarEnvio();
  debugPrint('ENVIO agendado');
}
