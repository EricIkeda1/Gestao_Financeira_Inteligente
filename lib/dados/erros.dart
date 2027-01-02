/// Motivos de falha que as telas sabem explicar ao usuário.
enum Falha {
  semConexao,
  credenciais,
  senhaAtual,
  emailEmUso,
  emailInvalido,
  senhaCurta,
  codigoInvalido,
  googleIndisponivel,
  googleNaoLigado,
  muitasTentativas,
  sessaoExpirada,
  emUso,
  nomeRepetido,
  limiteCarteiras,
  precisaFamilia,
  precisaPro,
  pixIndisponivel,
  planoPermanente,
  carteiraCheia,
  conviteInvalido,
  jaParticipa,
  semPermissao,
  lancamentoApagado,
  desconhecida,
}

class ErroApp implements Exception {
  const ErroApp(this.falha, [this.detalhe = '']);

  final Falha falha;

  /// Para diagnóstico. Só a tela de login mostra, quando não sabe explicar o erro.
  final String detalhe;

  @override
  String toString() => 'ErroApp(${falha.name}) $detalhe';
}
