-- Relatórios por ano e lançamentos que ocupam menos espaço (cerca de 235 bytes
-- em vez de 285, já com os índices).

begin;

-- Espaço ------------------------------------------------------------------------
-- O que é igual em quase todos os lançamentos fica vazio, e vazio não ocupa nada:
--   conta_id nulo = conta principal da carteira
--   autor_id nulo = o dono da carteira (ou alguém que apagou a conta)
-- criado_em não é usado pelo app; deixa de ser preenchido.
alter table public.movimentos
  alter column conta_id drop not null,
  alter column criado_em drop not null,
  alter column criado_em drop default,
  -- Em ordem de criação, o índice fica mais cheio e menor.
  alter column id set default uuidv7();

create function interno.enxugar_movimento() returns trigger
language plpgsql security definer set search_path = ''
as $$
begin
  if new.autor_id = (select dono_id from public.carteiras where id = new.carteira_id) then
    new.autor_id := null;
  end if;
  if exists (select 1 from public.contas
             where id = new.conta_id and carteira_id = new.carteira_id and principal) then
    new.conta_id := null;
  end if;
  return new;
end
$$;
revoke execute on function interno.enxugar_movimento() from public;
create trigger enxugar before insert on public.movimentos
  for each row when (new.autor_id is not null or new.conta_id is not null)
  execute function interno.enxugar_movimento();

create or replace view public.saldos_contas with (security_invoker = true) as
select c.id, c.nome, c.principal, c.criada_em,
       coalesce(m.total, 0) + coalesce(e.total, 0) - coalesce(s.total, 0) as saldo,
       c.carteira_id
from public.contas c
left join lateral (
  select sum(case when tipo = 'receita' then valor else -valor end) as total
  from public.movimentos
  where carteira_id = c.carteira_id
    and (conta_id = c.id or c.principal and conta_id is null)) m on true
left join lateral (
  select sum(valor) as total from public.transferencias
  where carteira_id = c.carteira_id and destino_id = c.id) e on true
left join lateral (
  select sum(valor) as total from public.transferencias
  where carteira_id = c.carteira_id and origem_id = c.id) s on true;

-- Relatórios -----------------------------------------------------------------------

-- Agora aceita vários meses, a partir de p_mes: 12 dá o ano inteiro.
drop function public.resumo_categorias(date, text, uuid);
create function public.resumo_categorias(
  p_mes date, p_tipo text, p_carteira uuid default null, p_meses int default 1)
returns table (categoria_id uuid, nome text, icone text, total numeric)
language sql stable security invoker set search_path = ''
as $$
  select c.id, coalesce(c.nome, 'Sem categoria'), coalesce(c.icone, 'etiqueta'), sum(m.valor)
  from public.movimentos m
  left join public.categorias c on c.id = m.categoria_id
  where m.carteira_id = coalesce(p_carteira, interno.carteira_padrao())
    and m.tipo = p_tipo
    and m.data_hora >= date_trunc('month', p_mes::timestamp)
    and m.data_hora < date_trunc('month', p_mes::timestamp)
                      + make_interval(months => least(greatest(p_meses, 1), 12))
  group by c.id, c.nome, c.icone
  order by sum(m.valor) desc
$$;

-- Um total por ano, terminando em p_ate. "mes" é 1º de janeiro de cada ano.
create function public.resumo_anual(p_ate int, p_anos int default 5, p_carteira uuid default null)
returns table (mes date, receitas numeric, despesas numeric)
language sql stable security invoker set search_path = ''
as $$
  select make_date(a, 1, 1),
         coalesce(sum(m.valor) filter (where m.tipo = 'receita'), 0),
         coalesce(sum(m.valor) filter (where m.tipo = 'despesa'), 0)
  from generate_series(p_ate - least(greatest(p_anos, 1), 10) + 1, p_ate) a
  left join public.movimentos m
    on m.carteira_id = coalesce(p_carteira, interno.carteira_padrao())
   and m.data_hora >= make_date(a, 1, 1) and m.data_hora < make_date(a + 1, 1, 1)
  group by a order by a
$$;

revoke execute on function public.resumo_categorias(date, text, uuid, int),
  public.resumo_anual(int, int, uuid) from public;
grant execute on function public.resumo_categorias(date, text, uuid, int),
  public.resumo_anual(int, int, uuid) to authenticated;

commit;
