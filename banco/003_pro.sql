-- Planos, assinaturas, várias carteiras e carteira compartilhada.
--
-- Tudo passa a pertencer a uma carteira, e não mais direto a um usuário. Quem
-- acessa: o dono, sempre; e os convidados, enquanto o dono tiver o PRO Família.
-- O app lê a própria assinatura, mas não consegue criar nem mudar uma.
--
-- Erros que o app traduz: GF001 limite de carteiras, GF002 precisa do PRO
-- Família, GF003 carteira cheia, GF004 convite inválido, GF005 sem permissão,
-- GF006 já participa.

begin;

-- Funções de apoio ficam fora do schema público, então a API não as expõe.
create schema interno;
grant usage on schema interno to authenticated;

-- Quem está logado. auth.uid() vem de uma biblioteca que, se for carregada pela
-- primeira vez dentro de uma função com SET, faz a conexão perder a identidade até o
-- fim da transação. Por isso o token, já validado pela API, é lido direto; e esta
-- função não pode ter SET.
create function interno.usuario() returns uuid
language plpgsql stable security definer
as $$
declare
  v_dados text := current_setting('request.jwt.claims', true);
begin
  if v_dados <> '' then
    return (v_dados::jsonb ->> 'sub')::uuid;
  end if;
  return auth.uid();
end
$$;

-- Planos e assinaturas ----------------------------------------------------------

create table public.planos (
  id             text primary key,
  nome           text not null,
  centavos_mes   integer not null check (centavos_mes > 0),
  desconto_anual integer not null default 20 check (desconto_anual between 0 and 90),
  max_pessoas    integer not null check (max_pessoas >= 1),
  max_carteiras  integer not null check (max_carteiras >= 1),
  ordem          integer not null
);
insert into public.planos (id, nome, centavos_mes, max_pessoas, max_carteiras, ordem) values
  ('individual', 'PRO Individual', 990, 1, 10, 1),
  ('familia', 'PRO Família', 1490, 5, 10, 2);

create table public.assinaturas (
  user_id    uuid primary key,
  plano_id   text not null references public.planos (id),
  periodo    text not null check (periodo in ('mensal', 'anual')),
  -- "cancelada" continua valendo até valida_ate.
  situacao   text not null default 'ativa' check (situacao in ('ativa', 'cancelada')),
  origem     text not null check (origem in ('google_play', 'teste')),
  inicio     timestamptz not null default now(),
  valida_ate timestamptz not null
);

create table public.cobrancas (
  id         uuid primary key default gen_random_uuid(),
  user_id    uuid not null,
  plano_id   text not null references public.planos (id),
  centavos   integer not null check (centavos >= 0),
  situacao   text not null check (situacao in ('paga', 'estornada', 'falhou')),
  referencia text unique,
  cobrada_em timestamptz not null default now()
);
create index cobrancas_por_usuario on public.cobrancas (user_id, cobrada_em desc);

-- Carteiras ------------------------------------------------------------------------

create table public.carteiras (
  id        uuid primary key default gen_random_uuid(),
  dono_id   uuid not null,
  nome      text not null check (char_length(btrim(nome)) between 1 and 40),
  icone     text not null default 'carteira',
  principal boolean not null default false,
  criada_em timestamptz not null default now()
);
create unique index carteiras_principal_unica on public.carteiras (dono_id) where principal;
create unique index carteiras_nome_unico on public.carteiras (dono_id, lower(btrim(nome)));

-- Só convidados; o dono é sempre administrador e não aparece aqui.
create table public.carteira_membros (
  carteira_id uuid not null references public.carteiras (id) on delete cascade,
  user_id     uuid not null,
  papel       text not null check (papel in ('admin', 'editor', 'leitura')),
  entrou_em   timestamptz not null default now(),
  primary key (carteira_id, user_id)
);
create index carteira_membros_por_usuario on public.carteira_membros (user_id);

create table public.convites (
  id          uuid primary key default gen_random_uuid(),
  carteira_id uuid not null references public.carteiras (id) on delete cascade,
  papel       text not null check (papel in ('admin', 'editor', 'leitura')),
  -- Só o hash é guardado; o código aparece uma única vez, para quem convida.
  codigo_hash bytea not null unique,
  criado_por  uuid not null,
  expira_em   timestamptz not null default now() + interval '7 days',
  usado_em    timestamptz
);
create index convites_por_carteira on public.convites (carteira_id);

insert into public.carteiras (dono_id, nome, principal)
select distinct user_id::uuid, 'Pessoal', true from public.contas;

-- Quem pode o quê --------------------------------------------------------------------

create function interno.plano_ativo(p_usuario uuid) returns text
language sql stable security definer set search_path = ''
as $$
  select plano_id from public.assinaturas
  where user_id = p_usuario and valida_ate > now()
$$;

create function interno.papel_na_carteira(p_carteira uuid) returns text
language sql stable security definer set search_path = ''
as $$
  select case
    when c.dono_id = interno.usuario() then 'admin'
    when interno.plano_ativo(c.dono_id) = 'familia' then m.papel
  end
  from public.carteiras c
  left join public.carteira_membros m on m.carteira_id = c.id and m.user_id = interno.usuario()
  where c.id = p_carteira
$$;

create function interno.carteiras_visiveis() returns setof uuid
language sql stable security definer set search_path = ''
as $$
  select id from public.carteiras where dono_id = interno.usuario()
  union all
  select m.carteira_id from public.carteira_membros m
  join public.carteiras c on c.id = m.carteira_id
  where m.user_id = interno.usuario() and interno.plano_ativo(c.dono_id) = 'familia'
$$;

create function interno.carteiras_editaveis() returns setof uuid
language sql stable security definer set search_path = ''
as $$
  select id from public.carteiras where dono_id = interno.usuario()
  union all
  select m.carteira_id from public.carteira_membros m
  join public.carteiras c on c.id = m.carteira_id
  where m.user_id = interno.usuario() and m.papel in ('admin', 'editor')
    and interno.plano_ativo(c.dono_id) = 'familia'
$$;

create function interno.carteira_padrao() returns uuid
language sql stable security definer set search_path = ''
as $$
  select id from public.carteiras where dono_id = interno.usuario() and principal
$$;

create function interno.pessoas_na_carteira(p_carteira uuid) returns integer
language sql stable security definer set search_path = ''
as $$
  select 1 + count(*)::integer from public.carteira_membros where carteira_id = p_carteira
$$;

-- Os dados passam a ser da carteira ------------------------------------------------------

drop policy contas_do_usuario on public.contas;
drop policy categorias_do_usuario on public.categorias;
drop policy movimentos_do_usuario on public.movimentos;
drop policy transferencias_do_usuario on public.transferencias;

alter table public.movimentos
  drop constraint movimentos_categoria_id_user_id_tipo_fkey,
  drop constraint movimentos_conta_id_user_id_fkey;
alter table public.transferencias
  drop constraint transferencias_origem_id_user_id_fkey,
  drop constraint transferencias_destino_id_user_id_fkey;
alter table public.contas drop constraint contas_id_user_id_key;
alter table public.categorias drop constraint categorias_id_user_id_tipo_key;
drop index public.contas_principal_unica, public.contas_nome_unico, public.categorias_nome_unico,
  public.movimentos_por_data, public.movimentos_por_categoria, public.movimentos_por_conta,
  public.transferencias_por_data, public.transferencias_por_origem,
  public.transferencias_por_destino;

alter table public.contas add column carteira_id uuid references public.carteiras (id) on delete cascade;
alter table public.categorias add column carteira_id uuid references public.carteiras (id) on delete cascade;
alter table public.movimentos add column carteira_id uuid references public.carteiras (id) on delete cascade;
alter table public.transferencias add column carteira_id uuid references public.carteiras (id) on delete cascade;

update public.contas t set carteira_id = c.id from public.carteiras c where c.dono_id = t.user_id::uuid;
update public.categorias t set carteira_id = c.id from public.carteiras c where c.dono_id = t.user_id::uuid;
update public.movimentos t set carteira_id = c.id from public.carteiras c where c.dono_id = t.user_id::uuid;
update public.transferencias t set carteira_id = c.id from public.carteiras c where c.dono_id = t.user_id::uuid;

alter table public.contas drop column user_id,
  alter column carteira_id set not null, alter column carteira_id set default interno.carteira_padrao();
alter table public.categorias drop column user_id,
  alter column carteira_id set not null, alter column carteira_id set default interno.carteira_padrao();
alter table public.transferencias drop column user_id,
  alter column carteira_id set not null, alter column carteira_id set default interno.carteira_padrao();
-- Nos lançamentos fica registrado quem lançou; vira nulo se a pessoa sair do app.
alter table public.movimentos
  alter column user_id drop default, alter column user_id drop not null,
  alter column user_id type uuid using user_id::uuid,
  alter column carteira_id set not null, alter column carteira_id set default interno.carteira_padrao();
alter table public.movimentos rename column user_id to autor_id;
alter table public.movimentos alter column autor_id set default interno.usuario();

alter table public.contas add unique (id, carteira_id);
alter table public.categorias add unique (id, carteira_id, tipo);
create unique index contas_principal_unica on public.contas (carteira_id) where principal;
create unique index contas_nome_unico on public.contas (carteira_id, lower(btrim(nome)));
create unique index categorias_nome_unico on public.categorias (carteira_id, tipo, lower(btrim(nome)));
create index movimentos_por_data on public.movimentos (carteira_id, data_hora desc);
create index transferencias_por_data on public.transferencias (carteira_id, data_hora desc);

-- Categoria e conta precisam ser da mesma carteira do lançamento.
alter table public.movimentos
  add foreign key (categoria_id, carteira_id, tipo)
    references public.categorias (id, carteira_id, tipo) on delete set null (categoria_id),
  add foreign key (conta_id, carteira_id) references public.contas (id, carteira_id);
alter table public.transferencias
  add foreign key (origem_id, carteira_id) references public.contas (id, carteira_id),
  add foreign key (destino_id, carteira_id) references public.contas (id, carteira_id);

-- Segurança por linha -----------------------------------------------------------------------

alter table public.planos           enable row level security;
alter table public.assinaturas      enable row level security;
alter table public.cobrancas        enable row level security;
alter table public.carteiras        enable row level security;
alter table public.carteira_membros enable row level security;
alter table public.convites         enable row level security;

create policy planos_para_todos on public.planos for select to authenticated using (true);
create policy assinatura_propria on public.assinaturas for select to authenticated
  using (user_id = (select interno.usuario()));
create policy cobrancas_proprias on public.cobrancas for select to authenticated
  using (user_id = (select interno.usuario()));
create policy carteiras_ver on public.carteiras for select to authenticated
  using (id = any (array(select interno.carteiras_visiveis())));
create policy carteiras_renomear on public.carteiras for update to authenticated
  using (interno.papel_na_carteira(id) = 'admin')
  with check (interno.papel_na_carteira(id) = 'admin');

create policy contas_ver on public.contas for select to authenticated
  using (carteira_id = any (array(select interno.carteiras_visiveis())));
create policy contas_criar on public.contas for insert to authenticated
  with check (carteira_id = any (array(select interno.carteiras_editaveis())));
create policy contas_mudar on public.contas for update to authenticated
  using (carteira_id = any (array(select interno.carteiras_editaveis())));
create policy contas_apagar on public.contas for delete to authenticated
  using (not principal and carteira_id = any (array(select interno.carteiras_editaveis())));

create policy categorias_ver on public.categorias for select to authenticated
  using (carteira_id = any (array(select interno.carteiras_visiveis())));
create policy categorias_criar on public.categorias for insert to authenticated
  with check (carteira_id = any (array(select interno.carteiras_editaveis())));
create policy categorias_mudar on public.categorias for update to authenticated
  using (carteira_id = any (array(select interno.carteiras_editaveis())));
create policy categorias_apagar on public.categorias for delete to authenticated
  using (carteira_id = any (array(select interno.carteiras_editaveis())));

create policy movimentos_ver on public.movimentos for select to authenticated
  using (carteira_id = any (array(select interno.carteiras_visiveis())));
create policy movimentos_criar on public.movimentos for insert to authenticated
  with check (carteira_id = any (array(select interno.carteiras_editaveis())));
create policy movimentos_mudar on public.movimentos for update to authenticated
  using (carteira_id = any (array(select interno.carteiras_editaveis())));
create policy movimentos_apagar on public.movimentos for delete to authenticated
  using (carteira_id = any (array(select interno.carteiras_editaveis())));

create policy transferencias_ver on public.transferencias for select to authenticated
  using (carteira_id = any (array(select interno.carteiras_visiveis())));
create policy transferencias_criar on public.transferencias for insert to authenticated
  with check (carteira_id = any (array(select interno.carteiras_editaveis())));
create policy transferencias_apagar on public.transferencias for delete to authenticated
  using (carteira_id = any (array(select interno.carteiras_editaveis())));

-- O app só escreve nas colunas que precisa: não troca autor, carteira nem conta principal.
revoke insert, update on public.contas, public.categorias, public.movimentos, public.transferencias
  from authenticated;
grant select on public.planos, public.assinaturas, public.cobrancas, public.carteiras to authenticated;
grant update (nome, icone) on public.carteiras to authenticated;
grant insert (nome, carteira_id), update (nome) on public.contas to authenticated;
grant insert (nome, tipo, icone, carteira_id), update (nome, icone) on public.categorias to authenticated;
grant insert (tipo, valor, descricao, categoria_id, conta_id, data_hora, carteira_id),
  update (tipo, valor, descricao, categoria_id, data_hora) on public.movimentos to authenticated;
grant insert (origem_id, destino_id, valor, data_hora, carteira_id) on public.transferencias to authenticated;

-- Consultas ------------------------------------------------------------------------------------

create or replace view public.saldos_contas with (security_invoker = true) as
select c.id, c.nome, c.principal, c.criada_em,
       coalesce(m.total, 0) + coalesce(e.total, 0) - coalesce(s.total, 0) as saldo,
       c.carteira_id
from public.contas c
left join lateral (
  select sum(case when tipo = 'receita' then valor else -valor end) as total
  from public.movimentos where carteira_id = c.carteira_id and conta_id = c.id) m on true
left join lateral (
  select sum(valor) as total from public.transferencias
  where carteira_id = c.carteira_id and destino_id = c.id) e on true
left join lateral (
  select sum(valor) as total from public.transferencias
  where carteira_id = c.carteira_id and origem_id = c.id) s on true;

drop function public.resumo_mensal(date, int);
create function public.resumo_mensal(p_ate date, p_meses int default 5, p_carteira uuid default null)
returns table (mes date, receitas numeric, despesas numeric)
language sql stable security invoker set search_path = ''
as $$
  select g::date,
         coalesce(sum(m.valor) filter (where m.tipo = 'receita'), 0),
         coalesce(sum(m.valor) filter (where m.tipo = 'despesa'), 0)
  from generate_series(
         date_trunc('month', p_ate::timestamp) - make_interval(months => least(greatest(p_meses, 1), 36) - 1),
         date_trunc('month', p_ate::timestamp),
         interval '1 month') g
  left join public.movimentos m
    on m.carteira_id = coalesce(p_carteira, interno.carteira_padrao())
   and m.data_hora >= g and m.data_hora < g + interval '1 month'
  group by g order by g
$$;

drop function public.resumo_categorias(date, text);
create function public.resumo_categorias(p_mes date, p_tipo text, p_carteira uuid default null)
returns table (categoria_id uuid, nome text, icone text, total numeric)
language sql stable security invoker set search_path = ''
as $$
  select c.id, coalesce(c.nome, 'Sem categoria'), coalesce(c.icone, 'etiqueta'), sum(m.valor)
  from public.movimentos m
  left join public.categorias c on c.id = m.categoria_id
  where m.carteira_id = coalesce(p_carteira, interno.carteira_padrao())
    and m.tipo = p_tipo
    and m.data_hora >= date_trunc('month', p_mes::timestamp)
    and m.data_hora < date_trunc('month', p_mes::timestamp) + interval '1 month'
  group by c.id, c.nome, c.icone
  order by sum(m.valor) desc
$$;

-- Ações ------------------------------------------------------------------------------------------

create function interno.preencher_carteira(p_carteira uuid) returns void
language sql volatile security definer set search_path = ''
as $$
  insert into public.contas (carteira_id, nome, principal) values (p_carteira, 'Carteira', true);
  insert into public.categorias (carteira_id, nome, tipo, icone) values
    (p_carteira, 'Vendas', 'receita', 'vendas'),
    (p_carteira, 'Salário', 'receita', 'dinheiro'),
    (p_carteira, 'Formatação', 'receita', 'notebook'),
    (p_carteira, 'Mão de obra', 'receita', 'servico'),
    (p_carteira, 'Outras receitas', 'receita', 'etiqueta'),
    (p_carteira, 'Mercado', 'despesa', 'carrinho'),
    (p_carteira, 'Transporte', 'despesa', 'carro'),
    (p_carteira, 'Moradia', 'despesa', 'casa'),
    (p_carteira, 'Alimentação', 'despesa', 'comida'),
    (p_carteira, 'Saúde', 'despesa', 'saude'),
    (p_carteira, 'Lazer', 'despesa', 'lazer'),
    (p_carteira, 'Outras despesas', 'despesa', 'etiqueta');
$$;

-- Cria a carteira principal no primeiro acesso.
create or replace function public.preparar_usuario() returns void
language plpgsql volatile security definer set search_path = ''
as $$
declare
  v_carteira uuid;
begin
  if interno.usuario() is null then
    raise exception 'sem usuario' using errcode = '42501';
  end if;
  insert into public.carteiras (dono_id, nome, principal) values (interno.usuario(), 'Pessoal', true)
  on conflict do nothing
  returning id into v_carteira;
  if v_carteira is not null then
    perform interno.preencher_carteira(v_carteira);
  end if;
end
$$;

create function interno.minhas_carteiras()
returns table (id uuid, nome text, icone text, principal boolean, dono boolean, papel text, pessoas integer)
language sql stable security definer set search_path = ''
as $$
  select c.id, c.nome, c.icone, c.principal and c.dono_id = interno.usuario(), c.dono_id = interno.usuario(),
         interno.papel_na_carteira(c.id), interno.pessoas_na_carteira(c.id)
  from public.carteiras c
  where c.id in (select interno.carteiras_visiveis())
$$;

-- Tudo o que o app precisa para abrir, em uma única consulta.
create function public.abrir_app(p_carteira uuid default null) returns jsonb
language plpgsql volatile security invoker set search_path = ''
as $$
declare
  v_atual uuid;
begin
  if interno.carteira_padrao() is null then
    perform public.preparar_usuario();
  end if;
  -- A carteira pedida pode ter sido apagada ou deixado de ser compartilhada.
  select id into v_atual from public.carteiras where id = p_carteira;
  v_atual := coalesce(v_atual, interno.carteira_padrao());

  return jsonb_build_object(
    'atual', v_atual,
    'conta_principal', (select id from public.contas where carteira_id = v_atual and principal),
    'carteiras', (
      select jsonb_agg(to_jsonb(c) order by c.principal desc, c.dono desc, lower(c.nome))
      from interno.minhas_carteiras() c),
    'categorias', (
      select coalesce(jsonb_agg(jsonb_build_object(
        'id', id, 'nome', nome, 'tipo', tipo, 'icone', icone) order by lower(nome)), '[]')
      from public.categorias where carteira_id = v_atual),
    'planos', (select jsonb_agg(to_jsonb(p) order by p.ordem) from public.planos p),
    'assinatura', (
      select jsonb_build_object('plano_id', plano_id, 'periodo', periodo, 'situacao', situacao,
        'origem', origem, 'inicio', inicio, 'valida_ate', valida_ate)
      -- O RLS já devolve só a assinatura de quem está logado.
      from public.assinaturas where valida_ate > now()));
end
$$;

create function public.criar_carteira(p_nome text, p_icone text default 'carteira') returns uuid
language plpgsql volatile security definer set search_path = ''
as $$
declare
  v_limite integer;
  v_id uuid;
begin
  if interno.usuario() is null then
    raise exception 'sem usuario' using errcode = '42501';
  end if;
  -- Uma criação por vez, para duas ao mesmo tempo não passarem do limite.
  perform pg_advisory_xact_lock(hashtextextended(interno.usuario()::text, 0));
  select coalesce(max(max_carteiras), 1) into v_limite
  from public.planos where id = interno.plano_ativo(interno.usuario());
  if (select count(*) from public.carteiras where dono_id = interno.usuario()) >= v_limite then
    raise exception 'limite de carteiras' using errcode = 'GF001';
  end if;
  insert into public.carteiras (dono_id, nome, icone) values (interno.usuario(), btrim(p_nome), p_icone)
  returning id into v_id;
  perform interno.preencher_carteira(v_id);
  return v_id;
end
$$;

create function public.excluir_carteira(p_carteira uuid) returns void
language plpgsql volatile security definer set search_path = ''
as $$
begin
  if not exists (select 1 from public.carteiras
                 where id = p_carteira and dono_id = interno.usuario() and not principal) then
    raise exception 'sem permissao' using errcode = 'GF005';
  end if;
  delete from public.transferencias where carteira_id = p_carteira;
  delete from public.movimentos where carteira_id = p_carteira;
  delete from public.carteiras where id = p_carteira;
end
$$;

create function public.pessoas_da_carteira(p_carteira uuid)
returns table (user_id uuid, nome text, papel text, dono boolean, voce boolean)
language plpgsql stable security definer set search_path = ''
as $$
begin
  if interno.papel_na_carteira(p_carteira) is null then
    raise exception 'sem permissao' using errcode = 'GF005';
  end if;
  return query
    select u.id, u.name, 'admin'::text, true, u.id = interno.usuario()
    from public.carteiras c join neon_auth."user" u on u.id = c.dono_id
    where c.id = p_carteira
    union all
    (select u.id, u.name, m.papel, false, u.id = interno.usuario()
     from public.carteira_membros m join neon_auth."user" u on u.id = m.user_id
     where m.carteira_id = p_carteira order by m.entrou_em);
end
$$;

-- Devolve o código uma única vez. Vale por 7 dias e para uma pessoa.
create function public.criar_convite(p_carteira uuid, p_papel text) returns text
language plpgsql volatile security definer set search_path = ''
as $$
declare
  v_dono uuid;
  v_plano text;
  v_codigo text := upper(substr(
    replace(gen_random_uuid()::text || gen_random_uuid()::text, '-', ''), 1, 12));
begin
  if interno.papel_na_carteira(p_carteira) is distinct from 'admin' then
    raise exception 'sem permissao' using errcode = 'GF005';
  end if;
  select dono_id into v_dono from public.carteiras where id = p_carteira;
  v_plano := interno.plano_ativo(v_dono);
  if v_plano is distinct from 'familia' then
    raise exception 'precisa do PRO Familia' using errcode = 'GF002';
  end if;
  if interno.pessoas_na_carteira(p_carteira)
     >= (select max_pessoas from public.planos where id = v_plano) then
    raise exception 'carteira cheia' using errcode = 'GF003';
  end if;
  delete from public.convites where carteira_id = p_carteira and (expira_em < now() or usado_em is not null);
  insert into public.convites (carteira_id, papel, codigo_hash, criado_por)
  values (p_carteira, p_papel, sha256(convert_to(v_codigo, 'UTF8')), interno.usuario());
  return substr(v_codigo, 1, 4) || '-' || substr(v_codigo, 5, 4) || '-' || substr(v_codigo, 9, 4);
end
$$;

create function public.aceitar_convite(p_codigo text) returns uuid
language plpgsql volatile security definer set search_path = ''
as $$
declare
  v_convite public.convites;
  v_dono uuid;
  v_plano text;
begin
  if interno.usuario() is null then
    raise exception 'sem usuario' using errcode = '42501';
  end if;
  select * into v_convite from public.convites
  where codigo_hash = sha256(convert_to(
      upper(regexp_replace(p_codigo, '[^0-9A-Za-z]', '', 'g')), 'UTF8'))
    and usado_em is null and expira_em > now()
  for update;
  if not found then
    raise exception 'convite invalido' using errcode = 'GF004';
  end if;
  -- Trava a carteira: duas pessoas aceitando juntas não passam do limite.
  select dono_id into v_dono from public.carteiras where id = v_convite.carteira_id for update;
  if v_dono = interno.usuario() or exists (
      select 1 from public.carteira_membros
      where carteira_id = v_convite.carteira_id and user_id = interno.usuario()) then
    raise exception 'ja participa' using errcode = 'GF006';
  end if;
  v_plano := interno.plano_ativo(v_dono);
  if v_plano is distinct from 'familia' then
    raise exception 'precisa do PRO Familia' using errcode = 'GF002';
  end if;
  if interno.pessoas_na_carteira(v_convite.carteira_id)
     >= (select max_pessoas from public.planos where id = v_plano) then
    raise exception 'carteira cheia' using errcode = 'GF003';
  end if;
  insert into public.carteira_membros (carteira_id, user_id, papel)
  values (v_convite.carteira_id, interno.usuario(), v_convite.papel);
  update public.convites set usado_em = now() where id = v_convite.id;
  return v_convite.carteira_id;
end
$$;

create function public.mudar_papel(p_carteira uuid, p_usuario uuid, p_papel text) returns void
language plpgsql volatile security definer set search_path = ''
as $$
begin
  if interno.papel_na_carteira(p_carteira) is distinct from 'admin' then
    raise exception 'sem permissao' using errcode = 'GF005';
  end if;
  update public.carteira_membros set papel = p_papel
  where carteira_id = p_carteira and user_id = p_usuario;
end
$$;

-- O administrador remove qualquer convidado; cada um pode sair por conta própria.
create function public.remover_pessoa(p_carteira uuid, p_usuario uuid) returns void
language plpgsql volatile security definer set search_path = ''
as $$
begin
  if p_usuario is distinct from interno.usuario()
     and interno.papel_na_carteira(p_carteira) is distinct from 'admin' then
    raise exception 'sem permissao' using errcode = 'GF005';
  end if;
  delete from public.carteira_membros where carteira_id = p_carteira and user_id = p_usuario;
end
$$;

-- Só para assinaturas de teste. As do Google Play são canceladas no Google Play.
create function public.cancelar_assinatura() returns void
language sql volatile security definer set search_path = ''
as $$
  update public.assinaturas set situacao = 'cancelada'
  where user_id = interno.usuario() and origem = 'teste'
$$;

create or replace function public.excluir_minha_conta() returns void
language plpgsql volatile security definer set search_path = ''
as $$
declare
  v_usuario uuid := interno.usuario();
begin
  if v_usuario is null then
    raise exception 'sem usuario' using errcode = '42501';
  end if;
  delete from public.transferencias t using public.carteiras c
    where c.id = t.carteira_id and c.dono_id = v_usuario;
  delete from public.movimentos m using public.carteiras c
    where c.id = m.carteira_id and c.dono_id = v_usuario;
  delete from public.carteiras where dono_id = v_usuario;
  delete from public.carteira_membros where user_id = v_usuario;
  -- O que a pessoa lançou em carteiras de outros continua lá, sem o autor.
  update public.movimentos set autor_id = null where autor_id = v_usuario;
  delete from public.cobrancas where user_id = v_usuario;
  delete from public.assinaturas where user_id = v_usuario;
  delete from neon_auth."user" where id = v_usuario;
end
$$;

revoke execute on all functions in schema interno from public;
revoke execute on all functions in schema public from public;
grant execute on function interno.usuario(), interno.papel_na_carteira(uuid), interno.carteiras_visiveis(),
  interno.carteiras_editaveis(), interno.carteira_padrao(), interno.minhas_carteiras()
  to authenticated;
grant execute on function public.resumo_mensal(date, int, uuid),
  public.resumo_categorias(date, text, uuid), public.preparar_usuario(), public.abrir_app(uuid),
  public.criar_carteira(text, text), public.excluir_carteira(uuid),
  public.pessoas_da_carteira(uuid), public.criar_convite(uuid, text),
  public.aceitar_convite(text), public.mudar_papel(uuid, uuid, text),
  public.remover_pessoa(uuid, uuid), public.cancelar_assinatura(), public.excluir_minha_conta()
  to authenticated;

commit;
