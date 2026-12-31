import assert from 'node:assert/strict';
import { test } from 'node:test';

import { criarServico, type Partes } from './servico.ts';

const ID = '0197f0a0-0000-7000-8000-000000000001';

/** Banco e Mercado Pago de mentira, que anotam o que receberam. */
function montar({ ordem = {}, teste = false, novo = true, mp = 200, erro = '' } = {}) {
  const chamadas: [string, unknown[]][] = [];
  const pedidos: { url: string; corpo: any; cabecalhos: any }[] = [];
  const partes: Partes = {
    async banco(funcao, argumentos) {
      chamadas.push([funcao, argumentos]);
      if (erro) throw Object.assign(new Error('x'), { code: erro });
      if (funcao === 'pix_criar') {
        return {
          id: ID, centavos: 990, email: 'e@e.co', descricao: 'PRO Individual (1 mês)',
          copia_e_cola: novo ? null : 'antigo', qr: null, vence_em: null,
        };
      }
      if (funcao === 'pix_ver') {
        return argumentos[0] === 'u1' ? { id: ID, ordem: 'ORD1', situacao: 'aguardando', centavos: 990 } : null;
      }
      return funcao === 'pix_pagar' ? 'pago' : null;
    },
    async usuarioDo(token) {
      if (!token.startsWith('u')) throw new Error('inválido');
      return token;
    },
    mercadoPago: (async (url: string, opcoes: any) => {
      pedidos.push({ url, corpo: opcoes.body && JSON.parse(opcoes.body), cabecalhos: opcoes.headers });
      return Response.json({
        id: 'ORD1', status: 'action_required', status_detail: 'waiting_transfer',
        external_reference: ID, total_amount: '9.90',
        transactions: { payments: [{ payment_method: { qr_code: '000201', qr_code_base64: 'iVBO' } }] },
        ...ordem,
      }, { status: mp });
    }) as any,
    token: 'segredo',
    teste,
  };
  const servico = criarServico(partes);
  const chamar = async (caminho: string, corpo?: unknown, login = 'u1') => {
    const r = await servico(new Request(`https://x${caminho}`, {
      method: corpo ? 'POST' : 'GET',
      headers: login ? { authorization: `Bearer ${login}` } : {},
      body: corpo ? JSON.stringify(corpo) : undefined,
    }));
    return { status: r.status, corpo: await r.json() as any };
  };
  return { chamar, chamadas, pedidos };
}

test('cria a cobrança com o valor do banco e guarda o código', async () => {
  const { chamar, chamadas, pedidos } = montar();
  const r = await chamar('/criar', { plano: 'individual', periodo: 'mensal', centavos: 1 });
  assert.equal(r.status, 200);
  assert.equal(r.corpo.copia_e_cola, '000201');
  assert.equal(r.corpo.centavos, 990);
  assert.ok(!JSON.stringify(r.corpo).includes('segredo'));
  assert.deepEqual(chamadas[0], ['pix_criar', ['u1', 'individual', 'mensal', false]]);
  assert.deepEqual(chamadas[1][1].slice(0, 4), [ID, 'ORD1', '000201', 'iVBO']);
  assert.equal(pedidos[0].corpo.total_amount, '9.90');
  assert.equal(pedidos[0].corpo.external_reference, ID);
  assert.deepEqual(pedidos[0].corpo.payer, { email: 'e@e.co' });
  assert.equal(pedidos[0].cabecalhos['X-Idempotency-Key'], ID);
  assert.equal(pedidos[0].cabecalhos.Authorization, 'Bearer segredo');
});

test('no modo de teste, avisa o banco e pede a aprovação automática', async () => {
  const { chamar, chamadas, pedidos } = montar({ teste: true });
  assert.equal((await chamar('/criar', { plano: 'familia', periodo: 'anual' })).corpo.teste, true);
  assert.equal(chamadas[0][1][3], true);
  assert.equal(pedidos[0].corpo.payer.first_name, 'APRO');
});

test('um código ainda válido é reaproveitado', async () => {
  const { chamar, pedidos } = montar({ novo: false });
  assert.equal((await chamar('/criar', { plano: 'individual', periodo: 'mensal' })).corpo.copia_e_cola, 'antigo');
  assert.equal(pedidos.length, 0);
});

test('só libera quando o Mercado Pago confirma', async () => {
  const esperando = montar();
  assert.deepEqual((await esperando.chamar(`/situacao?id=${ID}`)).corpo, { situacao: 'aguardando' });
  assert.ok(!esperando.chamadas.some(([f]) => f === 'pix_pagar'));

  const pago = montar({ ordem: { status: 'processed', status_detail: 'accredited' } });
  assert.deepEqual((await pago.chamar(`/situacao?id=${ID}`)).corpo, { situacao: 'pago' });
  assert.deepEqual(pago.chamadas.at(-1), ['pix_pagar', [ID, 'ORD1', 990]]);

  const outra = montar({
    ordem: { status: 'processed', status_detail: 'accredited', external_reference: 'outra' },
  });
  assert.equal((await outra.chamar(`/situacao?id=${ID}`)).status, 409);
  assert.ok(!outra.chamadas.some(([f]) => f === 'pix_pagar'));

  const vencido = montar({ ordem: { status: 'expired' } });
  assert.deepEqual((await vencido.chamar(`/situacao?id=${ID}`)).corpo, { situacao: 'vencido' });
});

test('recusa quem não entrou, quem pede o de outro e endereço errado', async () => {
  const { chamar, pedidos } = montar();
  assert.equal((await chamar('/criar', { plano: 'x' }, '')).status, 401);
  assert.equal((await chamar('/criar', { plano: 'x' }, 'falso')).status, 401);
  assert.equal((await chamar(`/situacao?id=${ID}`, undefined, 'u2')).status, 404);
  assert.equal((await chamar('/situacao?id=1')).status, 404);
  assert.equal((await chamar('/nada')).status, 404);
  assert.equal(pedidos.length, 0);
});

test('explica as recusas do banco e esconde os outros erros', async () => {
  assert.deepEqual(await montar({ erro: 'GF008' }).chamar('/criar', {}), { status: 400, corpo: { code: 'GF008' } });
  assert.deepEqual(await montar({ erro: '08006' }).chamar('/criar', {}), { status: 500, corpo: { code: 'ERRO' } });
  assert.deepEqual(await montar({ mp: 401 }).chamar('/criar', {}), { status: 502, corpo: { code: 'MERCADO_PAGO' } });
});
