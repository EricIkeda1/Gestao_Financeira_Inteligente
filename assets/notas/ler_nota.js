// Roda dentro da página da Secretaria da Fazenda aberta pelo QR Code da nota.
// Devolve os textos da compra, ou null enquanto os itens não aparecem. Não leva o
// CPF de quem comprou nem nada além do que está aqui embaixo.
(function () {
  function texto(no) {
    return no ? no.textContent.replace(/\s+/g, ' ').trim() : '';
  }
  // "Qtde.:0,79" → "0,79"
  function depoisDosDoisPontos(no) {
    var t = texto(no);
    return t.slice(t.lastIndexOf(':') + 1).trim();
  }
  var paginas = [document];
  // Alguns estados mostram a nota dentro de um quadro.
  Array.prototype.forEach.call(document.querySelectorAll('iframe'), function (quadro) {
    try {
      if (quadro.contentDocument) paginas.push(quadro.contentDocument);
    } catch (e) {}
  });
  for (var p = 0; p < paginas.length; p++) {
    var d = paginas[p];
    var itens = [];
    Array.prototype.forEach.call(d.querySelectorAll('#tabResult tr'), function (linha) {
      var nome = texto(linha.querySelector('span[class^="txtTit"]'));
      var total = texto(linha.querySelector('.valor'));
      if (!nome || !total) return;
      itens.push({
        nome: nome,
        quantidade: depoisDosDoisPontos(linha.querySelector('.Rqtd')),
        unidade: depoisDosDoisPontos(linha.querySelector('.RUN')),
        unitario: depoisDosDoisPontos(linha.querySelector('.RvlUnit')),
        total: total
      });
    });
    // Espera o total também: a lista pode aparecer antes dele.
    var aPagar = texto(d.querySelector('#totalNota .totalNumb.txtMax'));
    if (!itens.length || !aPagar) continue;
    var desconto = '';
    Array.prototype.forEach.call(d.querySelectorAll('#totalNota label'), function (rotulo) {
      if (/^descontos?\b/i.test(texto(rotulo))) {
        desconto = texto(rotulo.parentNode.querySelector('.totalNumb'));
      }
    });
    var tudo = texto(d.body);
    var emissao = /Emiss[ãa]o:\s*(\d{2}\/\d{2}\/\d{4})\s+(\d{2}:\d{2})/i.exec(tudo) || [];
    return JSON.stringify({
      loja: texto(d.querySelector('.txtTopo')),
      dia: emissao[1] || '',
      hora: emissao[2] || '',
      total: aPagar,
      desconto: desconto,
      itens: itens
    });
  }
  return null;
})();
