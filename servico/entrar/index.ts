// Entrada no Neon Functions: liga o serviço ao Google e ao banco.
import { neon } from '@neondatabase/serverless';
import { createRemoteJWKSet } from 'jose';

import { conferirGoogle } from './google.ts';
import { criarServico } from './servico.ts';

const exigir = (nome: string) => {
  const valor = process.env[nome];
  if (!valor) throw new Error(`Falta a variável ${nome}`);
  return valor;
};

const app = exigir('GOOGLE_CLIENT_ID');
const chaves = createRemoteJWKSet(new URL('https://www.googleapis.com/oauth2/v3/certs'));
const sql = neon(exigir('BANCO'));

const servico = criarServico({
  conferir: (comprovante) => conferirGoogle(comprovante, chaves, app),
  async codigoPara(email) {
    const [linha] = await sql.query('select interno.codigo_de_entrada($1) as resultado', [email]);
    return linha!.resultado;
  },
});

export default { fetch: servico };
