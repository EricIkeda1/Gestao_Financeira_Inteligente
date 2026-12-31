-- Importação de planilhas e extratos, com histórico e opção de desfazer.
--
-- Cada importação é uma linha em "importacoes"; os lançamentos apontam para ela.
-- Desfazer é apagar essa linha: os lançamentos vão junto.

begin;

create table public.importacoes (
  -- Vem do app: se a internet cair e ele repetir o envio, nada é importado em dobro.
  id          uuid primary key,
  carteira_id uuid not null references public.carteiras (id) on delete cascade,
  arquivo     text not null check (char_length(arquivo) between 1 and 120),
  quantidade  integer not null check (quantidade > 0),
  criada_em   timestamptz not null default now()
);
create index importacoes_por_carteira on public.importacoes (carteira_id, criada_em desc);

alter table public.movimentos
  add column importacao_id uuid references public.importacoes (id) on delete cascade;
-- Só os importados entram neste índice; os digitados não ocupam espaço nele.
create index movimentos_importados on public.movimentos (importacao_id)
  where importacao_id is not null;

alter table public.importacoes enable row level security;
create policy importacoes_ver on public.importacoes for select to authenticated
  using (carteira_id = any (array(select interno.carteiras_visiveis())));
create policy importacoes_desfazer on public.importacoes for delete to authenticated
  using (carteira_id = any (array(select interno.carteiras_editaveis())));
revoke all on public.importacoes from authenticated;
grant select, delete on public.importacoes to authenticated;

-- Posições (a partir de zero) dos itens que já existem na carteira: mesmo dia,
-- tipo, valor e descrição. Dois cafés iguais no mesmo dia só contam como
-- repetidos se os dois já estiverem lá.
create function public.conferir_importacao(p_carteira uuid, p_itens jsonb) returns jsonb
language sql stable security invoker set search_path = ''
as $$
  with itens as (
    select (i.ordem - 1)::integer as posicao, i.item ->> 'tipo' as tipo,
           (i.item ->> 'valor')::numeric(14, 2) as valor,
           (i.item ->> 'data_hora')::timestamp::date as dia,
           lower(btrim(left(i.item ->> 'descricao', 140))) as descricao
    from jsonb_array_elements(p_itens) with ordinality i (item, ordem)
  ), numerados as (
    select *, row_number() over (partition by tipo, valor, dia, descricao order by posicao) as vez
    from itens
  ), existentes as (
    select m.tipo, m.valor, m.data_hora::date as dia, lower(btrim(m.descricao)) as descricao,
           count(*) as quantos
    from public.movimentos m
    where m.carteira_id = p_carteira
      and m.data_hora >= (select min(dia) from itens)
      and m.data_hora < (select max(dia) + 1 from itens)
    group by 1, 2, 3, 4
  )
  select coalesce(jsonb_agg(n.posicao order by n.posicao), '[]')
  from numerados n join existentes e using (tipo, valor, dia, descricao)
  where n.vez <= e.quantos
$$;

-- Grava tudo ou nada. Cria as categorias que ainda não existem.
create function public.importar_movimentos(p_id uuid, p_carteira uuid, p_arquivo text, p_itens jsonb)
returns integer
language plpgsql volatile security definer set search_path = ''
as $$
declare
  v_conta uuid;
  v_quantos integer := jsonb_array_length(p_itens);
begin
  if not exists (select 1 from interno.carteiras_editaveis() c where c = p_carteira) then
    raise exception 'sem permissao' using errcode = 'GF005';
  end if;
  if v_quantos not between 1 and 5000 then
    raise exception 'quantidade invalida' using errcode = '22023';
  end if;
  insert into public.importacoes (id, carteira_id, arquivo, quantidade)
  values (p_id, p_carteira, left(coalesce(nullif(btrim(p_arquivo), ''), 'Planilha'), 120), v_quantos)
  on conflict (id) do nothing;
  if not found then
    return v_quantos;
  end if;
  select id into v_conta from public.contas where carteira_id = p_carteira and principal;

  insert into public.categorias (carteira_id, nome, tipo, icone)
  select distinct on (i.tipo, lower(btrim(i.categoria)))
         p_carteira, btrim(i.categoria), i.tipo, coalesce(i.icone, 'etiqueta')
  from jsonb_to_recordset(p_itens) i (tipo text, categoria text, icone text)
  where btrim(i.categoria) <> ''
  on conflict do nothing;

  insert into public.movimentos
    (carteira_id, conta_id, autor_id, importacao_id, tipo, valor, descricao, data_hora, categoria_id)
  select p_carteira, v_conta, interno.usuario(), p_id, i.tipo, i.valor,
         left(coalesce(i.descricao, ''), 140), i.data_hora, c.id
  from jsonb_to_recordset(p_itens)
    i (tipo text, valor numeric(14, 2), descricao text, data_hora timestamp, categoria text)
  left join public.categorias c
    on c.carteira_id = p_carteira and c.tipo = i.tipo and lower(btrim(c.nome)) = lower(btrim(i.categoria));
  return v_quantos;
end
$$;

revoke execute on function public.conferir_importacao(uuid, jsonb),
  public.importar_movimentos(uuid, uuid, text, jsonb) from public;
grant execute on function public.conferir_importacao(uuid, jsonb),
  public.importar_movimentos(uuid, uuid, text, jsonb) to authenticated;

commit;
