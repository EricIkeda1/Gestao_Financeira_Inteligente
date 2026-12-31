// Entrada no Neon Functions: liga o serviço ao banco, ao login e ao Mercado Pago.
import { neon } from '@neondatabase/serverless';
import { createRemoteJWKSet, jwtVerify } from 'jose';

import { criarServico } from './servico.ts';

const exigir = (nome: string) => {
  const valor = process.env[nome];
  if (!valor) throw new Error(`Falta a variável ${nome}`);
  return valor;
};

const login = new URL(exigir('LOGIN_URL'));
const chaves = createRemoteJWKSet(new URL(`${login.href}/.well-known/jwks.json`));
const sql = neon(exigir('BANCO'));

const servico = criarServico({
  async banco(funcao, argumentos) {
    // O nome vem do código, nunca do pedido; os valores vão separados.
    const lugares = argumentos.map((_, i) => `$${i + 1}`).join(', ');
    const [linha] = await sql.query(`select interno.${funcao}(${lugares}) as resultado`, argumentos);
    return linha?.resultado ?? null;
  },
  async usuarioDo(token) {
    const { payload } = await jwtVerify(token, chaves, { issuer: login.origin });
    if (!payload.sub) throw new Error('sem usuário');
    return payload.sub;
  },
  mercadoPago: fetch,
  token: exigir('MERCADOPAGO_TOKEN'),
  teste: exigir('MODO') !== 'real',
});

export default { fetch: servico };
