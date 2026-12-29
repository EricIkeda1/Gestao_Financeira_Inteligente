-- Gestão Financeira Inteligente: estrutura do banco (Neon / Postgres 18)
-- Pré-requisitos: Neon Auth e Data API ativos no branch.
-- Cada usuário só enxerga as próprias linhas (RLS com auth.user_id()).

begin;

grant usage on schema auth, public to authenticated;

-- Tabelas -------------------------------------------------------------------

create table public.contas (
  id        uuid primary key default gen_random_uuid(),
  user_id   text not null default auth.user_id(),
  nome      text not null check (char_length(btrim(nome)) between 1 and 40),
  principal boolean not null default false,
  criada_em timestamptz not null default now(),
  unique (id, user_id)
);
-- No máximo uma conta principal por usuário.
create unique index contas_principal_unica on public.contas (user_id) where principal;
create unique index contas_nome_unico on public.contas (user_id, lower(btrim(nome)));

create table public.categorias (
  id        uuid primary key default gen_random_uuid(),
  user_id   text not null default auth.user_id(),
  nome      text not null check (char_length(btrim(nome)) between 1 and 40),
  tipo      text not null check (tipo in ('receita', 'despesa')),
  icone     text not null default 'etiqueta',
  criada_em timestamptz not null default now(),
  unique (id, user_id, tipo)
);
create unique index categorias_nome_unico
  on public.categorias (user_id, tipo, lower(btrim(nome)));

create table public.movimentos (
  id           uuid primary key default gen_random_uuid(),
  user_id      text not null default auth.user_id(),
  tipo         text not null check (tipo in ('receita', 'despesa')),
  valor        numeric(14, 2) not null check (valor > 0),
  descricao    text not null default '' check (char_length(descricao) <= 140),
  categoria_id uuid,
  conta_id     uuid not null,
  -- Data e hora como o usuário digitou, sem fuso.
  data_hora    timestamp not null,
  criado_em    timestamptz not null default now(),
  -- A categoria precisa ser do mesmo usuário e do mesmo tipo.
  foreign key (categoria_id, user_id, tipo)
    references public.categorias (id, user_id, tipo) on delete set null (categoria_id),
  foreign key (conta_id, user_id) references public.contas (id, user_id)
);
create index movimentos_por_data on public.movimentos (user_id, data_hora desc, id);
create index movimentos_por_categoria on public.movimentos (categoria_id);
create index movimentos_por_conta on public.movimentos (conta_id);

create table public.transferencias (
  id        uuid primary key default gen_random_uuid(),
  user_id   text not null default auth.user_id(),
  origem_id uuid not null,
  destino_id uuid not null,
  valor     numeric(14, 2) not null check (valor > 0),
  data_hora timestamp not null,
  criada_em timestamptz not null default now(),
  check (origem_id <> destino_id),
  foreign key (origem_id, user_id) references public.contas (id, user_id),
  foreign key (destino_id, user_id) references public.contas (id, user_id)
);
create index transferencias_por_data on public.transferencias (user_id, data_hora desc);
create index transferencias_por_origem on public.transferencias (origem_id);
create index transferencias_por_destino on public.transferencias (destino_id);

-- Segurança por linha ---------------------------------------------------------

alter table public.contas         enable row level security;
alter table public.categorias     enable row level security;
alter table public.movimentos     enable row level security;
alter table public.transferencias enable row level security;

create policy contas_do_usuario on public.contas for all to authenticated
  using (user_id = (select auth.user_id())) with check (user_id = (select auth.user_id()));
create policy categorias_do_usuario on public.categorias for all to authenticated
  using (user_id = (select auth.user_id())) with check (user_id = (select auth.user_id()));
create policy movimentos_do_usuario on public.movimentos for all to authenticated
  using (user_id = (select auth.user_id())) with check (user_id = (select auth.user_id()));
create policy transferencias_do_usuario on public.transferencias for all to authenticated
  using (user_id = (select auth.user_id())) with check (user_id = (select auth.user_id()));

grant select, insert, update, delete
  on public.contas, public.categorias, public.movimentos, public.transferencias
  to authenticated;

-- Consultas usadas pelo app -----------------------------------------------------

-- Saldo de cada conta (security_invoker: respeita o RLS de quem consulta).
create view public.saldos_contas with (security_invoker = true) as
select c.id, c.nome, c.principal, c.criada_em,
       coalesce(m.total, 0) + coalesce(e.total, 0) - coalesce(s.total, 0) as saldo
from public.contas c
left join lateral (
  select sum(case when tipo = 'receita' then valor else -valor end) as total
  from public.movimentos where conta_id = c.id) m on true
left join lateral (
  select sum(valor) as total from public.transferencias where destino_id = c.id) e on true
left join lateral (
  select sum(valor) as total from public.transferencias where origem_id = c.id) s on true;
grant select on public.saldos_contas to authenticated;

-- Receitas e despesas dos últimos p_meses meses até p_ate, com zeros nos meses vazios.
create function public.resumo_mensal(p_ate date, p_meses int default 5)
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
    on m.data_hora >= g and m.data_hora < g + interval '1 month'
  group by g order by g
$$;

-- Total por categoria em um mês.
create function public.resumo_categorias(p_mes date, p_tipo text)
returns table (categoria_id uuid, nome text, icone text, total numeric)
language sql stable security invoker set search_path = ''
as $$
  select c.id, coalesce(c.nome, 'Sem categoria'), coalesce(c.icone, 'etiqueta'), sum(m.valor)
  from public.movimentos m
  left join public.categorias c on c.id = m.categoria_id
  where m.tipo = p_tipo
    and m.data_hora >= date_trunc('month', p_mes::timestamp)
    and m.data_hora < date_trunc('month', p_mes::timestamp) + interval '1 month'
  group by c.id, c.nome, c.icone
  order by sum(m.valor) desc
$$;

-- Cria a conta principal e as categorias iniciais. Pode ser chamada em todo login.
create function public.preparar_usuario()
returns void
language plpgsql volatile security invoker set search_path = ''
as $$
begin
  insert into public.contas (nome, principal) values ('Carteira', true)
  on conflict do nothing;
  if not found then
    return;
  end if;
  insert into public.categorias (nome, tipo, icone) values
    ('Vendas', 'receita', 'vendas'),
    ('Salário', 'receita', 'dinheiro'),
    ('Formatação', 'receita', 'notebook'),
    ('Mão de obra', 'receita', 'servico'),
    ('Outras receitas', 'receita', 'etiqueta'),
    ('Mercado', 'despesa', 'carrinho'),
    ('Transporte', 'despesa', 'carro'),
    ('Moradia', 'despesa', 'casa'),
    ('Alimentação', 'despesa', 'comida'),
    ('Saúde', 'despesa', 'saude'),
    ('Lazer', 'despesa', 'lazer'),
    ('Outras despesas', 'despesa', 'etiqueta')
  on conflict do nothing;
end
$$;

revoke execute on function public.resumo_mensal(date, int),
  public.resumo_categorias(date, text), public.preparar_usuario() from public;
grant execute on function public.resumo_mensal(date, int),
  public.resumo_categorias(date, text), public.preparar_usuario() to authenticated;

commit;
