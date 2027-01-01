-- Notas fiscais lidas pela câmera: a despesa fica nos lançamentos, como as outras,
-- e aqui ficam a loja e os itens. Faz parte do PRO.
--
-- Os itens ficam em uma lista só, e não em uma linha cada: ocupa bem menos.
-- Apagar o lançamento apaga a nota. Erro: GF011 nota já guardada.

begin;

create table public.notas (
  id           uuid primary key default uuidv7(),
  carteira_id  uuid not null references public.carteiras (id) on delete cascade,
  movimento_id uuid not null unique references public.movimentos (id) on delete cascade,
  -- Chave de acesso. Desde 2026 pode ter letras, do CNPJ novo.
  chave        text not null check (chave ~ '^[0-9A-Z]{44}$'),
  loja         text not null check (char_length(loja) <= 80),
  desconto     numeric(14, 2) not null default 0 check (desconto >= 0),
  -- [["ARROZ 5KG", 1, "UN", 19.90, 19.90], …]: nome, quantidade, unidade, valor de
  -- uma unidade e total.
  itens        jsonb not null check (jsonb_typeof(itens) = 'array' and jsonb_array_length(itens) <= 1000),
  unique (carteira_id, chave)
);

alter table public.notas enable row level security;
create policy notas_ver on public.notas for select to authenticated
  using (carteira_id = any (array(select interno.carteiras_pro())));
revoke all on public.notas from authenticated;
grant select on public.notas to authenticated;

create view public.notas_com_movimento with (security_invoker = true) as
select n.id, n.carteira_id, n.movimento_id, n.loja, jsonb_array_length(n.itens) as quantos,
       m.valor, m.data_hora
from public.notas n join public.movimentos m on m.id = n.movimento_id;
revoke all on public.notas_com_movimento from authenticated;
grant select on public.notas_com_movimento to authenticated;

-- Grava a despesa e a nota juntas, ou nenhuma das duas. Devolve o lançamento.
create function public.guardar_nota(p_carteira uuid, p_nota jsonb) returns uuid
language plpgsql volatile security definer set search_path = ''
as $$
declare
  v_movimento uuid;
begin
  if not exists (select 1 from interno.carteiras_editaveis() c where c = p_carteira) then
    raise exception 'sem permissao' using errcode = 'GF005';
  end if;
  if not exists (select 1 from interno.carteiras_pro_editaveis() c where c = p_carteira) then
    raise exception 'precisa de um plano' using errcode = 'GF007';
  end if;
  if exists (select 1 from public.notas where carteira_id = p_carteira and chave = p_nota ->> 'chave') then
    raise exception 'nota ja guardada' using errcode = 'GF011';
  end if;
  insert into public.movimentos (carteira_id, autor_id, tipo, valor, descricao, categoria_id, data_hora)
  values (p_carteira, interno.usuario(), 'despesa', (p_nota ->> 'valor')::numeric,
          left(p_nota ->> 'descricao', 140), (p_nota ->> 'categoria_id')::uuid,
          (p_nota ->> 'data_hora')::timestamp)
  returning id into v_movimento;
  insert into public.notas (carteira_id, movimento_id, chave, loja, desconto, itens)
  values (p_carteira, v_movimento, p_nota ->> 'chave', left(p_nota ->> 'loja', 80),
          coalesce((p_nota ->> 'desconto')::numeric, 0), p_nota -> 'itens');
  return v_movimento;
exception when unique_violation then
  raise exception 'nota ja guardada' using errcode = 'GF011';
end
$$;

-- Um produto em todas as notas, do mais novo para o mais antigo, para comparar
-- preços. Procura cada palavra, sem ligar para acento.
create function public.buscar_itens(p_carteira uuid, p_busca text) returns json
language sql stable security invoker set search_path = ''
as $$
  with palavras as (
    select translate(lower(p), 'áàâãéêíóôõúüç', 'aaaaeeiooouuc') as palavra
    from regexp_split_to_table(btrim(p_busca), '\s+') p where p <> ''
  )
  select coalesce(json_agg(t), '[]') from (
    select m.data_hora, n.loja, n.movimento_id, i ->> 0 as nome, (i ->> 1)::numeric as quantidade,
           i ->> 2 as unidade, (i ->> 3)::numeric as unitario, (i ->> 4)::numeric as total
    from public.notas n
    join public.movimentos m on m.id = n.movimento_id
    cross join lateral jsonb_array_elements(n.itens) i
    where n.carteira_id = p_carteira and exists (select 1 from palavras)
      and not exists (
        select 1 from palavras
        where strpos(translate(lower(i ->> 0), 'áàâãéêíóôõúüç', 'aaaaeeiooouuc'), palavra) = 0)
    order by m.data_hora desc limit 100) t
$$;

revoke execute on function public.guardar_nota(uuid, jsonb), public.buscar_itens(uuid, text) from public;
grant execute on function public.guardar_nota(uuid, jsonb), public.buscar_itens(uuid, text) to authenticated;

commit;
