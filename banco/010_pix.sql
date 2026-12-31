-- Pagamento por Pix. Quem fala com o Mercado Pago é o serviço da pasta
-- servico/pix, que entra no banco com o papel "pagamentos": ele só consegue
-- chamar as funções daqui, sem ler nem mudar mais nada.
--
-- Não há renovação automática: cada Pix soma um mês ou um ano.
-- Erros: GF008 Pix ainda não liberado, GF009 plano permanente, GF010 muitos pedidos.

begin;

-- A senha é sorteada e trocada pelo GitHub a cada envio do serviço.
create role pagamentos nologin;

alter table public.assinaturas drop constraint assinaturas_origem_check,
  add constraint assinaturas_origem_check check (origem in ('google_play', 'teste', 'pix'));

create table interno.pix (
  id           uuid primary key default uuidv7(),
  user_id      uuid not null references neon_auth."user" (id) on delete cascade,
  plano_id     text not null references public.planos (id),
  periodo      text not null check (periodo in ('mensal', 'anual')),
  centavos     integer not null check (centavos > 0),
  situacao     text not null default 'aguardando' check (situacao in ('aguardando', 'pago', 'vencido')),
  teste        boolean not null,
  -- Número da cobrança no Mercado Pago, o código e a imagem do QR Code.
  ordem        text unique,
  copia_e_cola text,
  qr           text,
  criado_em    timestamptz not null default now(),
  vence_em     timestamptz,
  pago_em      timestamptz
);
create index pix_por_usuario on interno.pix (user_id, criado_em desc);

-- Quem pode usar o Pix de mentira do modo de teste.
create table interno.testadores (
  user_id uuid primary key references neon_auth."user" (id) on delete cascade
);

revoke all on interno.pix, interno.testadores from public, authenticated;

-- O valor sai da tabela de planos, nunca do app.
create function interno.pix_criar(p_usuario uuid, p_plano text, p_periodo text, p_teste boolean)
returns json
language plpgsql volatile security definer set search_path = ''
as $$
declare
  v_plano public.planos;
  v_centavos integer;
  v_email text;
  v_pix interno.pix;
begin
  if p_teste and not exists (select 1 from interno.testadores where user_id = p_usuario) then
    raise exception 'pix nao liberado' using errcode = 'GF008';
  end if;
  select email into v_email from neon_auth."user" where id = p_usuario;
  select * into v_plano from public.planos where id = p_plano;
  if v_email is null or v_plano.id is null or p_periodo not in ('mensal', 'anual') then
    raise exception 'pedido invalido' using errcode = '22023';
  end if;
  if exists (select 1 from public.assinaturas
             where user_id = p_usuario and valida_ate >= '2090-01-01') then
    raise exception 'plano permanente' using errcode = 'GF009';
  end if;
  v_centavos := case p_periodo when 'mensal' then v_plano.centavos_mes
    else v_plano.centavos_mes * 12 * (100 - v_plano.desconto_anual) / 100 end;

  -- Um pedido por vez: tocar duas vezes devolve o mesmo código.
  perform pg_advisory_xact_lock(hashtextextended(p_usuario::text, 2));
  select * into v_pix from interno.pix
  where user_id = p_usuario and plano_id = p_plano and periodo = p_periodo and centavos = v_centavos
    and teste = p_teste and situacao = 'aguardando' and copia_e_cola is not null
    and vence_em > now() + interval '30 minutes'
  order by criado_em desc limit 1;
  if v_pix.id is null then
    if (select count(*) from interno.pix
        where user_id = p_usuario and criado_em > now() - interval '1 hour') >= 10 then
      raise exception 'muitos pedidos' using errcode = 'GF010';
    end if;
    insert into interno.pix (user_id, plano_id, periodo, centavos, teste)
    values (p_usuario, p_plano, p_periodo, v_centavos, p_teste)
    returning * into v_pix;
  end if;
  return json_build_object('id', v_pix.id, 'centavos', v_pix.centavos, 'email', v_email,
    'descricao', v_plano.nome || case p_periodo when 'mensal' then ' (1 mês)' else ' (1 ano)' end,
    'copia_e_cola', v_pix.copia_e_cola, 'qr', v_pix.qr, 'vence_em', v_pix.vence_em);
end
$$;

create function interno.pix_guardar(p_id uuid, p_ordem text, p_copia_e_cola text, p_qr text, p_vence_em timestamptz)
returns void
language sql volatile security definer set search_path = ''
as $$
  update interno.pix set ordem = p_ordem, copia_e_cola = p_copia_e_cola, qr = p_qr, vence_em = p_vence_em
  where id = p_id and ordem is null
$$;

create function interno.pix_ver(p_usuario uuid, p_id uuid) returns json
language sql stable security definer set search_path = ''
as $$
  select json_build_object('id', id, 'ordem', ordem, 'situacao', situacao, 'centavos', centavos)
  from interno.pix where id = p_id and user_id = p_usuario
$$;

-- Libera o plano. Pode ser chamada várias vezes: só a primeira conta.
create function interno.pix_pagar(p_id uuid, p_ordem text, p_centavos integer) returns text
language plpgsql volatile security definer set search_path = ''
as $$
declare
  v_pix interno.pix;
  v_atual public.assinaturas;
  v_base timestamptz := now();
  v_passo interval;
begin
  select * into v_pix from interno.pix where id = p_id for update;
  if v_pix.id is null or v_pix.ordem is distinct from p_ordem or v_pix.centavos <> p_centavos then
    raise exception 'pagamento nao confere' using errcode = '22023';
  end if;
  if v_pix.situacao = 'pago' then
    return 'pago';
  end if;
  update interno.pix set situacao = 'pago', pago_em = now(), qr = null, copia_e_cola = null where id = p_id;
  insert into public.cobrancas (user_id, plano_id, centavos, situacao, referencia)
  values (v_pix.user_id, v_pix.plano_id, v_pix.centavos, 'paga', p_ordem);

  select * into v_atual from public.assinaturas where user_id = v_pix.user_id and valida_ate > now() for update;
  if v_atual.plano_id = v_pix.plano_id then
    -- Pagou antes de vencer: os dias que faltavam continuam valendo.
    v_base := v_atual.valida_ate;
  elsif v_atual.origem = 'pix' then
    -- Trocou de plano: o que faltava vira dias do novo, pelo preço de cada um.
    v_base := now() + (v_atual.valida_ate - now()) * (
      (select centavos_mes from public.planos where id = v_atual.plano_id)::float8
      / (select centavos_mes from public.planos where id = v_pix.plano_id));
  end if;
  v_passo := case v_pix.periodo when 'mensal' then interval '1 month' else interval '1 year' end;
  insert into public.assinaturas (user_id, plano_id, periodo, situacao, origem, inicio, valida_ate)
  values (v_pix.user_id, v_pix.plano_id, v_pix.periodo, 'ativa', 'pix', now(), v_base + v_passo)
  on conflict (user_id) do update set plano_id = excluded.plano_id, periodo = excluded.periodo,
    situacao = 'ativa', origem = 'pix', inicio = now(), valida_ate = excluded.valida_ate;
  return 'pago';
end
$$;

create function interno.pix_vencer(p_id uuid) returns void
language sql volatile security definer set search_path = ''
as $$
  update interno.pix set situacao = 'vencido', qr = null, copia_e_cola = null
  where id = p_id and situacao = 'aguardando'
$$;

revoke execute on function interno.pix_criar(uuid, text, text, boolean),
  interno.pix_guardar(uuid, text, text, text, timestamptz), interno.pix_ver(uuid, uuid),
  interno.pix_pagar(uuid, text, integer), interno.pix_vencer(uuid) from public;
grant usage on schema interno to pagamentos;
grant execute on function interno.pix_criar(uuid, text, text, boolean),
  interno.pix_guardar(uuid, text, text, text, timestamptz), interno.pix_ver(uuid, uuid),
  interno.pix_pagar(uuid, text, integer), interno.pix_vencer(uuid) to pagamentos;

commit;
