// Login com o Google: confere o comprovante que o Google deu ao app e devolve um
// código de uso único, que o app troca pela sessão no Neon Auth.

/** O que o Google diz de quem escolheu a conta. */
export interface Conta {
  email?: unknown;
  email_verified?: unknown;
  name?: unknown;
  picture?: unknown;
}

/** O que o serviço usa de fora; os testes trocam tudo. */
export interface Partes {
  /** Confere assinatura, destino e validade do comprovante, ou falha. */
  conferir(comprovante: string): Promise<Conta>;
  codigoPara(email: string): Promise<{ email: string; codigo: string; perde_senha: boolean }>;
}

const cabecalhos = { 'Cache-Control': 'no-store' };
const responder = (corpo: unknown, status = 200) => Response.json(corpo, { status, headers: cabecalhos });

export function criarServico(p: Partes) {
  return async (pedido: Request): Promise<Response> => {
    if (pedido.method !== 'POST' || new URL(pedido.url).pathname !== '/google') {
      return responder({ code: 'NAO_ENCONTRADO' }, 404);
    }
    const corpo: any = await pedido.json().catch(() => null);
    const comprovante = corpo?.comprovante;
    if (typeof comprovante !== 'string' || comprovante.length > 8000) {
      return responder({ code: 'COMPROVANTE' }, 401);
    }
    let conta: Conta;
    try {
      conta = await p.conferir(comprovante);
    } catch (erro: any) {
      // O código diz o motivo (vencido, outro app, assinatura) sem mostrar o comprovante.
      console.error('Comprovante recusado', erro?.code);
      return responder({ code: 'COMPROVANTE' }, 401);
    }
    if (typeof conta.email !== 'string' || conta.email_verified !== true) {
      return responder({ code: 'EMAIL_NAO_CONFIRMADO' }, 403);
    }
    try {
      const entrada = await p.codigoPara(conta.email);
      return responder({
        ...entrada,
        nome: typeof conta.name === 'string' ? conta.name : '',
        foto: typeof conta.picture === 'string' ? conta.picture : null,
      });
    } catch (erro: any) {
      console.error('Banco', erro?.code, erro?.message);
      return responder({ code: 'BANCO' }, 500);
    }
  };
}
