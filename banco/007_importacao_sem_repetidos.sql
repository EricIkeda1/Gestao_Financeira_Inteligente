-- A importação nunca grava o que já está na carteira, mesmo que o app peça.
--
-- O app manda o arquivo inteiro e diz, em "importar", o que a pessoa deixou
-- marcado: só com tudo junto dá para saber que, de três cafés iguais, dois já
-- estavam lá. Versões antigas do app não mandam "importar"; para elas nada muda.

begin;

create or replace function public.importar_movimentos(p_id uuid, p_carteira uuid, p_arquivo text, p_itens jsonb)
returns integer
language plpgsql volatile security definer set search_path = ''
as $$
declare
  v_conta uuid;
  v_quantos integer;
  v_repetidos jsonb := '[]';
  v_novos jsonb;
begin
  if not exists (select 1 from interno.carteiras_editaveis() c where c = p_carteira) then
    raise exception 'sem permissao' using errcode = 'GF005';
  end if;
  if jsonb_array_length(p_itens) not between 1 and 5000 then
    raise exception 'quantidade invalida' using errcode = '22023';
  end if;
  -- Uma importação por vez em cada carteira: duas pessoas com o mesmo arquivo não duplicam.
  perform pg_advisory_xact_lock(hashtextextended(p_carteira::text, 1));
  -- O app repetiu o envio porque a internet caiu.
  select quantidade into v_quantos from public.importacoes where id = p_id;
  if found then
    return v_quantos;
  end if;

  if p_itens -> 0 ->> 'importar' is not null then
    v_repetidos := public.conferir_importacao(p_carteira, p_itens);
  end if;
  select jsonb_agg(i.item order by i.ordem), count(*) into v_novos, v_quantos
  from jsonb_array_elements(p_itens) with ordinality i (item, ordem)
  where coalesce((i.item ->> 'importar')::boolean, true)
    and i.ordem - 1 not in (select r::bigint from jsonb_array_elements_text(v_repetidos) r);
  if v_quantos = 0 then
    return 0;
  end if;

  insert into public.importacoes (id, carteira_id, arquivo, quantidade)
  values (p_id, p_carteira, left(coalesce(nullif(btrim(p_arquivo), ''), 'Planilha'), 120), v_quantos);
  select id into v_conta from public.contas where carteira_id = p_carteira and principal;

  insert into public.categorias (carteira_id, nome, tipo, icone)
  select distinct on (i.tipo, lower(btrim(i.categoria)))
         p_carteira, btrim(i.categoria), i.tipo, coalesce(i.icone, 'etiqueta')
  from jsonb_to_recordset(v_novos) i (tipo text, categoria text, icone text)
  where btrim(i.categoria) <> ''
  on conflict do nothing;

  insert into public.movimentos
    (carteira_id, conta_id, autor_id, importacao_id, tipo, valor, descricao, data_hora, categoria_id)
  select p_carteira, v_conta, interno.usuario(), p_id, i.tipo, i.valor,
         left(coalesce(i.descricao, ''), 140), i.data_hora, c.id
  from jsonb_to_recordset(v_novos)
    i (tipo text, valor numeric(14, 2), descricao text, data_hora timestamp, categoria text)
  left join public.categorias c
    on c.carteira_id = p_carteira and c.tipo = i.tipo and lower(btrim(c.nome)) = lower(btrim(i.categoria));
  return v_quantos;
end
$$;

revoke execute on function public.importar_movimentos(uuid, uuid, text, jsonb) from public;
grant execute on function public.importar_movimentos(uuid, uuid, text, jsonb) to authenticated;

commit;
