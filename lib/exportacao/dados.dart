import 'dart:typed_data';

import '../dados/modelos.dart';
import 'excel.dart';
import 'sqlite.dart';

typedef LancamentoExportado = ({
  DateTime quando,
  Tipo tipo,
  int centavos,
  String descricao,
  String? categoria,
  String conta,
});

typedef TransferenciaExportada = ({DateTime quando, int centavos, String de, String para});

/// Tudo o que existe em uma carteira, com nomes no lugar dos códigos.
class DadosExportados {
  const DadosExportados({
    required this.carteira,
    required this.lancamentos,
    required this.transferencias,
    required this.categorias,
    required this.contas,
  });

  /// Cada item vem como lista, na ordem escrita em `banco/006_exportacao.sql`.
  factory DadosExportados.deJson(Map<String, dynamic> j) {
    List<List<Object?>> linhas(String campo) => [
      for (final l in j[campo] as List) (l as List).cast<Object?>(),
    ];
    return DadosExportados(
      carteira: j['carteira'] as String,
      lancamentos: [
        for (final [quando, tipo, valor, descricao, categoria, conta] in linhas('movimentos'))
          (
            quando: DateTime.parse(quando! as String),
            tipo: Tipo.de(tipo! as String),
            centavos: centavosDe(valor),
            descricao: descricao! as String,
            categoria: categoria as String?,
            conta: conta! as String,
          ),
      ],
      transferencias: [
        for (final [quando, valor, de, para] in linhas('transferencias'))
          (
            quando: DateTime.parse(quando! as String),
            centavos: centavosDe(valor),
            de: de! as String,
            para: para! as String,
          ),
      ],
      categorias: [
        for (final [nome, tipo] in linhas('categorias'))
          (nome: nome! as String, tipo: Tipo.de(tipo! as String)),
      ],
      contas: [
        for (final [nome, saldo] in linhas('contas'))
          (nome: nome! as String, saldo: centavosDe(saldo)),
      ],
    );
  }

  final String carteira;
  final List<LancamentoExportado> lancamentos;
  final List<TransferenciaExportada> transferencias;
  final List<({String nome, Tipo tipo})> categorias;
  final List<({String nome, int saldo})> contas;
}

enum Formato {
  excel('xlsx', 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet'),
  sqlite('sqlite', 'application/vnd.sqlite3');

  const Formato(this.extensao, this.mime);
  final String extensao;
  final String mime;
}

class ArquivoPronto {
  const ArquivoPronto(this.nome, this.formato, this.bytes);
  final String nome;
  final Formato formato;
  final Uint8List bytes;
}

ArquivoPronto prepararArquivo(
  DadosExportados dados,
  Formato formato, {
  required DateTime hoje,
  bool ingles = false,
}) => ArquivoPronto(
  nomeDoArquivo(dados.carteira, formato, hoje),
  formato,
  switch (formato) {
    Formato.excel => gerarExcel(dados, ingles: ingles),
    Formato.sqlite => gerarSqlite(dados),
  },
);

/// "Gestao Financeira - Pessoal - 2026-12-31.xlsx". O nome da carteira é livre,
/// então sai o que os sistemas não aceitam em nome de arquivo.
String nomeDoArquivo(String carteira, Formato formato, DateTime hoje) {
  final limpo = carteira
      .replaceAll(RegExp(r'[\\/:*?"<>|\x00-\x1F]'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  return [
    'Gestao Financeira',
    if (limpo.isNotEmpty) limpo,
    '${dataIso(hoje)}.${formato.extensao}',
  ].join(' - ');
}

Uint8List gerarSqlite(DadosExportados d) {
  String quando(DateTime q) => dataHoraIso(q).replaceFirst('T', ' ');
  return gravarSqlite([
    (
      nome: 'lancamentos',
      colunas: 'data TEXT NOT NULL, tipo TEXT NOT NULL, valor REAL NOT NULL, '
          'descricao TEXT NOT NULL, categoria TEXT, conta TEXT NOT NULL',
      linhas: [
        for (final l in d.lancamentos)
          [quando(l.quando), l.tipo.name, l.centavos / 100, l.descricao, l.categoria, l.conta],
      ],
    ),
    (
      nome: 'transferencias',
      colunas: 'data TEXT NOT NULL, valor REAL NOT NULL, origem TEXT NOT NULL, destino TEXT NOT NULL',
      linhas: [
        for (final t in d.transferencias) [quando(t.quando), t.centavos / 100, t.de, t.para],
      ],
    ),
    (
      nome: 'categorias',
      colunas: 'nome TEXT NOT NULL, tipo TEXT NOT NULL',
      linhas: [
        for (final c in d.categorias) [c.nome, c.tipo.name],
      ],
    ),
    (
      nome: 'contas',
      colunas: 'nome TEXT NOT NULL, saldo REAL NOT NULL',
      linhas: [
        for (final c in d.contas) [c.nome, c.saldo / 100],
      ],
    ),
  ]);
}
