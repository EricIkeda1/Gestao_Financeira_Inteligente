import { jwtVerify, type JWTVerifyGetKey } from 'jose';

import type { Conta } from './servico.ts';

/** Só vale o comprovante assinado pelo Google, feito para este app e no prazo. */
export async function conferirGoogle(
  comprovante: string,
  chaves: JWTVerifyGetKey,
  app: string,
): Promise<Conta> {
  const { payload } = await jwtVerify(comprovante, chaves, {
    issuer: ['https://accounts.google.com', 'accounts.google.com'],
    audience: app,
    algorithms: ['RS256'],
    requiredClaims: ['exp', 'sub', 'email'],
  });
  return payload as Conta;
}
