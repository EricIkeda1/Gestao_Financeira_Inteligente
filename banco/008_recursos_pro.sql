-- O restante do PRO: relatórios avançados, operações automáticas e metas.
--
-- Vale o plano do dono da carteira. Sem plano, nada é apagado: as linhas deixam
-- de aparecer e voltam quando a pessoa assina de novo.

begin;

create function interno.carteiras_pro() returns setof uuid
language sql stable security definer set search_path = ''
as $$
  select c.id from public.carteiras c
  where c.id in (select interno.carteiras_visiveis()) and interno.plano_ativo(c.dono_id) is not null
$$;

create function interno.carteiras_pro_editaveis() returns setof uuid
language sql stable security definer set search_path = ''
as $$
  select c.id from public.carteiras c
  where c.id in (select interno.carteiras_editaveis()) and interno.plano_ativo(c.dono_id) is not null
$$;

-- Operações automáticas --------------------------------------------------------------

create table public.automaticas (
  id           uuid primary key default uuidv7(),
  carteira_id  uuid not null references public.carteiras (id) on delete cascade,
  tipo         text not null check (tipo in ('receita', 'despesa')),
  valor        numeric(14, 2) not null check (valor > 0),
  descricao    text not null default '' check (char_length(descricao) <= 140),
  categoria_id uuid,
  frequencia   text not null check (frequencia in ('semanal', 'quinzenal', 'mensal', 'anual')),
  inicio       date not null,
  -- Nulo repete para sempre.
  vezes        integer check (vezes between 1 and 5000),
  -- Quantas já viraram lançamento. É o que impede lançar duas vezes.
  feitas       integer not null default 0 check (feitas >= 0),
  pausada      boolean not null default false,
  foreign key (categoria_id, carteira_id, tipo)
    references public.categorias (id, carteira_id, tipo) on delete set null (categoria_id)
);
create index automaticas_por_carteira on public.automaticas (carteira_id);

-- Conta sempre a partir do início: quem começa no dia 31 cai no dia 28 em
-- fevereiro e volta para o 31 em março.
create function interno.data_da_vez(p_inicio date, p_frequencia text, p_vez integer) returns date
language sql immutable set search_path = ''
as $$
  select (p_inicio + case p_frequencia
    when 'semanal' then make_interval(days => 7 * p_vez)
    when 'quinzenal' then make_interval(days => 14 * p_vez)
    when 'mensal' then make_interval(months => p_vez)
    else make_interval(years => p_vez)
  end)::date
$$;

create view public.automaticas_com_data with (security_invoker = true) as
select id, carteira_id, tipo, valor, descricao, categoria_id, frequencia, inicio, vezes, feitas, pausada,
       case when vezes is null or feitas < vezes
         then interno.data_da_vez(inicio, frequencia, feitas) end as proxima
from public.automaticas;

create function interno.ajustar_automatica() returns trigger
language plpgsql set search_path = ''
as $$
declare
  v_hoje date := (now() at time zone 'America/Sao_Paulo')::date;
  v_puladas integer := 0;
begin
  if (new.inicio, new.frequencia) is distinct from (old.inicio, old.frequencia) then
    new.feitas := 0;
  elsif old.pausada and not new.pausada then
    -- O que venceu durante a pausa não é lançado, nem conta como feito.
    while interno.data_da_vez(new.inicio, new.frequencia, new.feitas + v_puladas) < v_hoje loop
      v_puladas := v_puladas + 1;
    end loop;
    new.vezes := new.vezes + v_puladas;
    new.feitas := new.feitas + v_puladas;
  end if;
  return new;
end
$$;
create trigger ajustar before update on public.automaticas
  for each row execute function interno.ajustar_automatica();

-- Transforma em lançamento tudo o que já venceu, inclusive o que venceu enquanto
-- ninguém abria o app. O app chama ao abrir; duas pessoas ao mesmo tempo não
-- duplicam, porque a segunda espera a primeira terminar.
create function public.lancar_automaticas(p_carteira uuid, p_hoje date) returns integer
language plpgsql volatile security definer set search_path = ''
as $$
declare
  -- O dia vem do celular; no máximo, o de quem já virou a data no mundo.
  v_hoje date := least(p_hoje, (now() at time zone 'UTC')::date + 1);
  v_total integer := 0;
  v_novas integer;
  a public.automaticas;
begin
  if not exists (select 1 from interno.carteiras_pro() c where c = p_carteira) then
    raise exception 'precisa de um plano' using errcode = 'GF007';
  end if;
  for a in select * from public.automaticas
           where carteira_id = p_carteira and not pausada order by id for update loop
    insert into public.movimentos (carteira_id, autor_id, tipo, valor, descricao, categoria_id, data_hora)
    select a.carteira_id, null, a.tipo, a.valor, a.descricao, a.categoria_id,
           interno.data_da_vez(a.inicio, a.frequencia, n)
    from generate_series(a.feitas, least(coalesce(a.vezes, a.feitas + 500), a.feitas + 500) - 1) n
    where interno.data_da_vez(a.inicio, a.frequencia, n) <= v_hoje;
    get diagnostics v_novas = row_count;
    if v_novas > 0 then
      update public.automaticas set feitas = feitas + v_novas where id = a.id;
      v_total := v_total + v_novas;
    end if;
  end loop;
  return v_total;
end
$$;

-- Metas ------------------------------------------------------------------------------

create table public.metas (
  id          uuid primary key default uuidv7(),
  carteira_id uuid not null references public.carteiras (id) on delete cascade,
  nome        text not null check (char_length(btrim(nome)) between 1 and 40),
  icone       text not null default 'dinheiro',
  alvo        numeric(14, 2) not null check (alvo > 0),
  prazo       date,
  criada_em   date not null default current_date,
  unique (id, carteira_id)
);
create index metas_por_carteira on public.metas (carteira_id);

-- Cada valor guardado (positivo) ou retirado (negativo). Não mexe no saldo da carteira.
create table public.metas_valores (
  id          uuid primary key default uuidv7(),
  meta_id     uuid not null,
  carteira_id uuid not null,
  valor       numeric(14, 2) not null check (valor <> 0),
  data        date not null,
  foreign key (meta_id, carteira_id) references public.metas (id, carteira_id) on delete cascade
);
create index metas_valores_por_meta on public.metas_valores (meta_id);

create view public.metas_com_total with (security_invoker = true) as
select m.id, m.carteira_id, m.nome, m.icone, m.alvo, m.prazo, m.criada_em,
       coalesce((select sum(v.valor) from public.metas_valores v where v.meta_id = m.id), 0) as guardado
from public.metas m;

-- Segurança por linha --------------------------------------------------------------------

alter table public.automaticas   enable row level security;
alter table public.metas         enable row level security;
alter table public.metas_valores enable row level security;

create policy automaticas_ver on public.automaticas for select to authenticated
  using (carteira_id = any (array(select interno.carteiras_pro())));
create policy automaticas_criar on public.automaticas for insert to authenticated
  with check (carteira_id = any (array(select interno.carteiras_pro_editaveis())));
create policy automaticas_mudar on public.automaticas for update to authenticated
  using (carteira_id = any (array(select interno.carteiras_pro_editaveis())));
create policy automaticas_apagar on public.automaticas for delete to authenticated
  using (carteira_id = any (array(select interno.carteiras_pro_editaveis())));

create policy metas_ver on public.metas for select to authenticated
  using (carteira_id = any (array(select interno.carteiras_pro())));
create policy metas_criar on public.metas for insert to authenticated
  with check (carteira_id = any (array(select interno.carteiras_pro_editaveis())));
create policy metas_mudar on public.metas for update to authenticated
  using (carteira_id = any (array(select interno.carteiras_pro_editaveis())));
create policy metas_apagar on public.metas for delete to authenticated
  using (carteira_id = any (array(select interno.carteiras_pro_editaveis())));

create policy metas_valores_ver on public.metas_valores for select to authenticated
  using (carteira_id = any (array(select interno.carteiras_pro())));
create policy metas_valores_criar on public.metas_valores for insert to authenticated
  with check (carteira_id = any (array(select interno.carteiras_pro_editaveis())));
create policy metas_valores_apagar on public.metas_valores for delete to authenticated
  using (carteira_id = any (array(select interno.carteiras_pro_editaveis())));

revoke all on public.automaticas, public.metas, public.metas_valores,
  public.automaticas_com_data, public.metas_com_total from authenticated;
grant select on public.automaticas, public.metas, public.metas_valores,
  public.automaticas_com_data, public.metas_com_total to authenticated;
grant delete on public.automaticas, public.metas, public.metas_valores to authenticated;
grant insert (carteira_id, tipo, valor, descricao, categoria_id, frequencia, inicio, vezes),
  update (valor, descricao, categoria_id, frequencia, inicio, vezes, pausada)
  on public.automaticas to authenticated;
grant insert (carteira_id, nome, icone, alvo, prazo), update (nome, icone, alvo, prazo)
  on public.metas to authenticated;
grant insert (carteira_id, meta_id, valor, data) on public.metas_valores to authenticated;

-- Relatórios avançados ----------------------------------------------------------------------

-- Cada categoria no período de p_meses que começa em p_mes, comparada com o
-- período anterior. No mês (ou ano) em andamento, a comparação vai só até o
-- mesmo dia: dez dias contra trinta sempre pareceriam uma queda.
create function public.analise_categorias(
  p_carteira uuid, p_tipo text, p_mes date, p_meses integer, p_hoje date) returns json
language plpgsql stable security invoker set search_path = ''
as $$
declare
  v_inicio date := date_trunc('month', p_mes::timestamp)::date;
  v_fim date := v_inicio + make_interval(months => least(greatest(p_meses, 1), 12));
  v_antes date := v_inicio - make_interval(months => least(greatest(p_meses, 1), 12));
  v_parcial boolean := p_hoje >= v_inicio and p_hoje < v_fim - 1;
  v_ate date := case when v_parcial then p_hoje + 1 else v_fim end;
  v_corte date := case when v_parcial then least(v_antes + (p_hoje - v_inicio + 1), v_inicio) else v_inicio end;
begin
  if not exists (select 1 from interno.carteiras_pro() c where c = p_carteira) then
    raise exception 'precisa de um plano' using errcode = 'GF007';
  end if;
  return json_build_object('parcial', v_parcial, 'categorias', (
    select coalesce(json_agg(t order by t.total desc, t.anterior desc), '[]')
    from (
      select c.id, coalesce(c.nome, 'Sem categoria') as nome, coalesce(c.icone, 'etiqueta') as icone,
             coalesce(sum(m.valor) filter (where m.data_hora >= v_inicio), 0) as total,
             coalesce(sum(m.valor) filter (where m.data_hora >= v_inicio and m.data_hora < v_ate), 0) as ate_hoje,
             coalesce(sum(m.valor) filter (where m.data_hora < v_corte), 0) as anterior,
             count(*) filter (where m.data_hora >= v_inicio) as quantidade
      from public.movimentos m
      left join public.categorias c on c.id = m.categoria_id
      where m.carteira_id = p_carteira and m.tipo = p_tipo
        and m.data_hora >= v_antes and m.data_hora < v_fim
      group by c.id, c.nome, c.icone
      having count(*) filter (where m.data_hora >= v_inicio or m.data_hora < v_corte) > 0) t));
end
$$;

-- Uma categoria por dentro. O histórico tem 12 meses ou, por ano, 6 anos.
create function public.analise_categoria(
  p_carteira uuid, p_categoria uuid, p_tipo text, p_mes date, p_meses integer) returns json
language plpgsql stable security invoker set search_path = ''
as $$
declare
  v_anual boolean := p_meses > 1;
  v_passo interval := case when v_anual then interval '1 year' else interval '1 month' end;
  v_inicio timestamp := date_trunc(case when v_anual then 'year' else 'month' end, p_mes::timestamp);
  v_fim timestamp := v_inicio + v_passo;
  v_desde timestamp := v_inicio - case when v_anual then 5 else 11 end * v_passo;
begin
  if not exists (select 1 from interno.carteiras_pro() c where c = p_carteira) then
    raise exception 'precisa de um plano' using errcode = 'GF007';
  end if;
  return (
    with dela as materialized (
      select m.id, m.data_hora, m.descricao, m.valor
      from public.movimentos m
      where m.carteira_id = p_carteira and m.tipo = p_tipo
        and m.categoria_id is not distinct from p_categoria
        and m.data_hora >= v_desde and m.data_hora < v_fim
    ), agora as (
      select * from dela where data_hora >= v_inicio
    )
    select json_build_object(
      'historico', (
        select json_agg(json_build_object('mes', g::date, 'total', (
                 select coalesce(sum(d.valor), 0) from dela d
                 where d.data_hora >= g and d.data_hora < g + v_passo)) order by g)
        from generate_series(v_desde, v_inicio, v_passo) g),
      'quantidade', (select count(*) from agora),
      'maiores', (
        select coalesce(json_agg(t), '[]') from (
          select data_hora, descricao, valor from agora order by valor desc, data_hora desc, id limit 5) t),
      'descricoes', (
        select coalesce(json_agg(t), '[]') from (
          select min(btrim(descricao)) as descricao, sum(valor) as total, count(*) as vezes
          from agora where btrim(descricao) <> ''
          group by lower(btrim(descricao)) order by sum(valor) desc, 1 limit 5) t)));
end
$$;

-- O app abre sabendo se há algo automático vencido, sem uma consulta a mais.
create or replace function public.abrir_app(p_carteira uuid default null) returns jsonb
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
    'proxima_automatica', (
      select min(proxima) from public.automaticas_com_data where carteira_id = v_atual and not pausada),
    'assinatura', (
      select jsonb_build_object('plano_id', plano_id, 'periodo', periodo, 'situacao', situacao,
        'origem', origem, 'inicio', inicio, 'valida_ate', valida_ate)
      -- O RLS já devolve só a assinatura de quem está logado.
      from public.assinaturas where valida_ate > now()));
end
$$;

revoke execute on function interno.carteiras_pro(), interno.carteiras_pro_editaveis(),
  interno.data_da_vez(date, text, integer), interno.ajustar_automatica(),
  public.lancar_automaticas(uuid, date),
  public.analise_categorias(uuid, text, date, integer, date),
  public.analise_categoria(uuid, uuid, text, date, integer) from public;
grant execute on function interno.carteiras_pro(), interno.carteiras_pro_editaveis(),
  interno.data_da_vez(date, text, integer), public.lancar_automaticas(uuid, date),
  public.analise_categorias(uuid, text, date, integer, date),
  public.analise_categoria(uuid, uuid, text, date, integer) to authenticated;

commit;
