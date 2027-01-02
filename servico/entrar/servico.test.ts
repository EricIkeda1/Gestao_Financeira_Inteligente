import assert from 'node:assert/strict';
import { test } from 'node:test';

import { createLocalJWKSet, exportJWK, generateKeyPair, SignJWT } from 'jose';

import { conferirGoogle } from './google.ts';
import { criarServico } from './servico.ts';

const APP = 'app.apps.googleusercontent.com';
const google = await generateKeyPair('RS256');
const falso = await generateKeyPair('RS256');
const chaves = createLocalJWKSet({
  keys: [{ ...(await exportJWK(google.publicKey)), kid: 'k1', alg: 'RS256' }],
});

/** Um comprovante como o do Google; cada teste estraga uma parte. */
function comprovante({ dados = {}, destino = APP, emissor = 'https://accounts.google.com', vence = '1h', chave = google.privateKey } = {}) {
  return new SignJWT({ email: 'Eric@gmail.com', email_verified: true, name: 'Eric', picture: 'https://f/x', ...dados })
    .setProtectedHeader({ alg: 'RS256', kid: 'k1' })
    .setSubject('123').setIssuer(emissor).setAudience(destino).setIssuedAt().setExpirationTime(vence)
    .sign(chave);
}

const pedidos: string[] = [];
const servico = criarServico({
  conferir: (c) => conferirGoogle(c, chaves, APP),
  async codigoPara(email) {
    pedidos.push(email);
    if (email === 'quebra@gmail.com') throw new Error('x');
    return { email: email.toLowerCase(), codigo: 'abc', perde_senha: false };
  },
});

async function entrar(corpo: unknown, caminho = '/google', method = 'POST') {
  pedidos.length = 0;
  const r = await servico(new Request(`https://x${caminho}`, {
    method, body: method === 'POST' ? JSON.stringify(corpo) : undefined,
  }));
  return { status: r.status, corpo: await r.json() as any, guardar: r.headers.get('cache-control') };
}

test('comprovante verdadeiro recebe o código', async () => {
  const r = await entrar({ comprovante: await comprovante() });
  assert.deepEqual(r, {
    status: 200,
    guardar: 'no-store',
    corpo: { email: 'eric@gmail.com', codigo: 'abc', perde_senha: false, nome: 'Eric', foto: 'https://f/x' },
  });
});

test('recusa comprovante falso, de outro app, vencido ou de outro emissor', async () => {
  for (const c of [
    await comprovante({ chave: falso.privateKey }),
    await comprovante({ destino: 'outro.apps.googleusercontent.com' }),
    await comprovante({ vence: '-1m' }),
    await comprovante({ emissor: 'https://golpe.com' }),
    await comprovante({ dados: { email: undefined } }),
    `${btoa('{"alg":"none"}').replaceAll('=', '')}.${btoa('{"email":"e@gmail.com","email_verified":true}').replaceAll('=', '')}.`,
    'falso', '', 5, null, 'x'.repeat(9000),
  ]) {
    const r = await entrar({ comprovante: c });
    assert.equal(r.status, 401);
    assert.deepEqual(r.corpo, { code: 'COMPROVANTE' });
    assert.deepEqual(pedidos, []);
  }
});

test('recusa e-mail que o Google não confirmou', async () => {
  for (const email_verified of [false, undefined, 'true']) {
    const r = await entrar({ comprovante: await comprovante({ dados: { email_verified } }) });
    assert.equal(r.status, 403);
    assert.deepEqual(pedidos, []);
  }
});

test('não conta detalhes do banco e só atende /google', async () => {
  const r = await entrar({ comprovante: await comprovante({ dados: { email: 'quebra@gmail.com' } }) });
  assert.deepEqual([r.status, r.corpo], [500, { code: 'BANCO' }]);
  assert.equal((await entrar({}, '/outro')).status, 404);
  assert.equal((await entrar({}, '/google', 'GET')).status, 404);
});
