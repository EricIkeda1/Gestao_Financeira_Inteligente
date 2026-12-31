import '../dados/modelos.dart';
import 'detector.dart';
import 'textos.dart';

/// Palavras comuns em extratos e a categoria a que costumam pertencer. A de
/// despesa e a de receita são as que o app cria no primeiro acesso.
const _palavras = <(Tipo, String, String, String)>[
  (
    Tipo.despesa,
    'Mercado',
    'carrinho',
    r'mercado|supermerc\w*|atacad\w*|assai|carrefour|hortifruti|padaria|acougue|mercearia|feira|sacolao',
  ),
  (
    Tipo.despesa,
    'Transporte',
    'carro',
    r'uber\w*|99|99app|99pop|taxi|posto|combust\w*|gasolina|etanol|ipiranga|shell|estacionament\w*|pedagio|metro|onibus|passagem|oficina|ipva',
  ),
  (
    Tipo.despesa,
    'Alimentação',
    'comida',
    r'ifood|restaurante|lanch\w*|pizza\w*|burg\w*|hamburg\w*|mcdonald\w*|mc donald\w*|rappi|cafe\w*|sorvete\w*|almoco|jantar|acai|churrasc\w*',
  ),
  (
    Tipo.despesa,
    'Moradia',
    'casa',
    r'aluguel|condominio|energia|luz|agua|enel|cpfl|cemig|copel|light|sabesp|sanepar|internet|vivo|claro|tim|iptu|gas|faxina',
  ),
  (
    Tipo.despesa,
    'Saúde',
    'saude',
    r'farmacia\w*|drogaria\w*|droga\w*|hospital|clinica|medic\w*|dentista|odonto\w*|unimed|exame\w*|academia|psicolog\w*',
  ),
  (
    Tipo.despesa,
    'Lazer',
    'lazer',
    r'netflix|spotify|cinema|steam|disney\w*|hbo\w*|prime video|youtube|playstation|xbox|show|ingresso\w*|jogo\w*',
  ),
  (Tipo.receita, 'Salário', 'dinheiro', r'salarios?|folha|proventos|pro labore|decimo'),
  (Tipo.receita, 'Vendas', 'vendas', r'vendas?|vendido|vendida'),
];

final _regras = [
  for (final (tipo, nome, icone, palavras) in _palavras)
    (tipo: tipo, nome: nome, icone: icone, regra: RegExp('\\b($palavras)\\b')),
];

/// Escolhe a categoria de cada lançamento: a da planilha, a que a pessoa já usou
/// para a mesma descrição ou uma pelas palavras.
class SugestaoDeCategoria {
  SugestaoDeCategoria(List<Categoria> categorias, List<Movimento> historico)
    : _porNome = {for (final c in categorias) (c.tipo, normalizar(c.nome)): c} {
    final porId = {for (final c in categorias) c.id: c};
    // Do mais antigo para o mais novo: vale a escolha mais recente.
    for (final m in historico.reversed) {
      final categoria = porId[m.categoriaId];
      final descricao = normalizar(m.descricao);
      if (categoria != null && descricao.isNotEmpty) _usadas[(m.tipo, descricao)] = categoria;
    }
  }

  final Map<(Tipo, String), Categoria> _porNome;
  final _usadas = <(Tipo, String), Categoria>{};

  ItemImportado aplicar(Lancamento l) {
    final (nome, icone) = _escolher(l) ?? (null, null);
    return ItemImportado(
      tipo: l.tipo,
      centavos: l.centavos,
      descricao: l.descricao,
      quando: l.quando,
      categoria: nome,
      icone: icone,
    );
  }

  (String, String)? _escolher(Lancamento l) {
    final daPlanilha = l.categoria;
    if (daPlanilha != null) {
      final conhecida = _porNome[(l.tipo, normalizar(daPlanilha))];
      if (conhecida != null) return (conhecida.nome, conhecida.icone);
      return (daPlanilha, _pelasPalavras(l.tipo, daPlanilha)?.icone ?? 'etiqueta');
    }
    final usada = _usadas[(l.tipo, normalizar(l.descricao))];
    if (usada != null) return (usada.nome, usada.icone);
    // Só sugere o que já existe: não cria categoria que a pessoa não pediu.
    final regra = _pelasPalavras(l.tipo, l.descricao);
    final existente = regra == null ? null : _porNome[(l.tipo, normalizar(regra.nome))];
    return existente == null ? null : (existente.nome, existente.icone);
  }

  static ({Tipo tipo, String nome, String icone, RegExp regra})? _pelasPalavras(
    Tipo tipo,
    String texto,
  ) {
    final limpo = normalizar(texto);
    for (final r in _regras) {
      if (r.tipo == tipo && r.regra.hasMatch(limpo)) return r;
    }
    return null;
  }
}
