// Pix do app: cria a cobrança no Mercado Pago e, quando ela é paga, libera o
// plano no banco. O app nunca vê o token nem diz o valor ou se foi pago.

/** O que o serviço usa de fora; os testes trocam tudo. */
export interface Partes {
  /** Chama uma função `interno.pix_*` do banco e devolve o resultado. */
  banco(funcao: string, argumentos: unknown[]): Promise<any>;
  /** Devolve o usuário do token de login, ou falha. */
  usuarioDo(token: string): Promise<string>;
  mercadoPago: typeof fetch;
  token: string;
  /** Com o token de teste, o Pix é de mentira e só vale para os testadores. */
  teste: boolean;
}

const API = 'https://api.mercadopago.com/v1/orders';
const UM_DIA = 24 * 60 * 60 * 1000;
const UUID = /^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$/;

/** Vai para o app no mesmo formato dos erros da Data API. */
class Recusa extends Error {
  readonly codigo: string;
  readonly status: number;
  constructor(codigo: string, status = 400) {
    super(codigo);
    this.codigo = codigo;
    this.status = status;
  }
}

const cabecalhos = {
  // Só aceita quem manda o próprio token no cabeçalho; não há cookie a proteger.
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, content-type',
  'Access-Control-Allow-Methods': 'GET, POST, OPTIONS',
  'Cache-Control': 'no-store',
};

export function criarServico(p: Partes) {
  async function chamarMercadoPago(url: string, opcoes: RequestInit = {}): Promise<any> {
    const resposta = await p.mercadoPago(url, {
      ...opcoes,
      headers: { ...opcoes.headers, Authorization: `Bearer ${p.token}`, 'Content-Type': 'application/json' },
      signal: AbortSignal.timeout(15_000),
    });
    if (!resposta.ok) {
      // O corpo explica a recusa e não traz o token.
      console.error('Mercado Pago', resposta.status, (await resposta.text()).slice(0, 1000));
      throw new Recusa('MERCADO_PAGO', 502);
    }
    return resposta.json();
  }

  async function criar(usuario: string, pedido: any) {
    const pix = await p.banco('pix_criar', [usuario, `${pedido?.plano}`, `${pedido?.periodo}`, p.teste]);
    if (!pix.copia_e_cola) {
      const valor = (pix.centavos / 100).toFixed(2);
      const ordem = await chamarMercadoPago(API, {
        method: 'POST',
        headers: { 'X-Idempotency-Key': pix.id },
        body: JSON.stringify({
          type: 'online',
          processing_mode: 'automatic',
          external_reference: pix.id,
          description: pix.descricao,
          total_amount: valor,
          // "APRO" faz o Mercado Pago aprovar sozinho o Pix de teste.
          payer: p.teste ? { email: 'test@testuser.com', first_name: 'APRO' } : { email: pix.email },
          transactions: {
            payments: [{ amount: valor, payment_method: { id: 'pix', type: 'bank_transfer' } }],
          },
        }),
      });
      const meio = ordem.transactions?.payments?.[0]?.payment_method;
      if (!ordem.id || !meio?.qr_code) throw new Recusa('MERCADO_PAGO', 502);
      pix.copia_e_cola = meio.qr_code;
      pix.qr = meio.qr_code_base64 ?? null;
      // Sem prazo no pedido, o Mercado Pago dá 24 horas.
      pix.vence_em = new Date(Date.now() + UM_DIA).toISOString();
      await p.banco('pix_guardar', [pix.id, ordem.id, pix.copia_e_cola, pix.qr, pix.vence_em]);
    }
    return {
      id: pix.id,
      centavos: pix.centavos,
      copia_e_cola: pix.copia_e_cola,
      qr: pix.qr,
      vence_em: pix.vence_em,
      teste: p.teste,
    };
  }

  async function ver(usuario: string, id: string) {
    if (!UUID.test(id)) throw new Recusa('NAO_ENCONTRADO', 404);
    const pix = await p.banco('pix_ver', [usuario, id]);
    if (!pix) throw new Recusa('NAO_ENCONTRADO', 404);
    if (pix.situacao === 'pago' || !pix.ordem) return { situacao: pix.situacao };

    const ordem = await chamarMercadoPago(`${API}/${encodeURIComponent(pix.ordem)}`);
    const centavos = Math.round(Number(ordem.total_amount) * 100);
    if (ordem.status === 'processed' && ordem.status_detail === 'accredited') {
      if (ordem.external_reference !== pix.id) throw new Recusa('NAO_CONFERE', 409);
      return { situacao: await p.banco('pix_pagar', [pix.id, pix.ordem, centavos]) };
    }
    if (['canceled', 'cancelled', 'expired', 'failed'].includes(ordem.status)) {
      await p.banco('pix_vencer', [pix.id]);
      return { situacao: 'vencido' };
    }
    return { situacao: pix.situacao };
  }

  async function atender(pedido: Request): Promise<unknown> {
    const url = new URL(pedido.url);
    const token = /^Bearer (.+)$/i.exec(pedido.headers.get('authorization') ?? '')?.[1];
    const usuario = token && (await p.usuarioDo(token).catch(() => null));
    if (!usuario) throw new Recusa('SEM_LOGIN', 401);
    if (pedido.method === 'POST' && url.pathname === '/criar') {
      return criar(usuario, await pedido.json().catch(() => null));
    }
    if (pedido.method === 'GET' && url.pathname === '/situacao') {
      return ver(usuario, url.searchParams.get('id') ?? '');
    }
    throw new Recusa('NAO_ENCONTRADO', 404);
  }

  return async (pedido: Request): Promise<Response> => {
    if (pedido.method === 'OPTIONS') return new Response(null, { status: 204, headers: cabecalhos });
    try {
      return Response.json(await atender(pedido), { headers: cabecalhos });
    } catch (erro: any) {
      // GF0xx são as recusas do próprio banco, que o app já sabe explicar.
      const codigo = erro instanceof Recusa ? erro.codigo : /^GF\d{3}$/.test(erro?.code) ? erro.code : 'ERRO';
      const status = erro instanceof Recusa ? erro.status : codigo === 'ERRO' ? 500 : 400;
      if (codigo === 'ERRO') console.error(erro);
      return Response.json({ code: codigo }, { status, headers: cabecalhos });
    }
  };
}
