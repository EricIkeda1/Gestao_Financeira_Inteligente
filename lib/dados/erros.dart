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
  googleOutraConta,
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
  desconhecida,
}

class ErroApp implements Exception {
  const ErroApp(this.falha, [this.detalhe = '']);

  final Falha falha;

  /// Só para diagnóstico; não é mostrado na tela.
  final String detalhe;

  @override
  String toString() => 'ErroApp(${falha.name}) $detalhe';
}
