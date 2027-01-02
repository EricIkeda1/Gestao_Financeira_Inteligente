-- Lançar sem internet. O celular guarda uma cópia da carteira e uma fila do que foi
-- lançado; quando a conexão volta, a fila vem para cá.
--
-- O número do lançamento nasce no celular. Assim, enviar de novo o que já tinha
-- chegado (a resposta se perdeu no caminho) não duplica.

begin;

grant insert (id) on public.movimentos to authenticated;

-- Grava a fila na ordem. Devolve um texto por item: vazio se deu certo, ou o código
-- do erro. Um item recusado não atrapalha os outros.
create function public.enviar_lancamentos(p_itens jsonb) returns jsonb
language plpgsql volatile security invoker set search_path = ''
as $$
declare
  v_item jsonb;
  v_id uuid;
  v_carteira uuid;
  v_tipo text;
  v_categoria uuid;
  v_erro text;
  v_erros jsonb := '[]';
begin
  if jsonb_typeof(p_itens) <> 'array' or jsonb_array_length(p_itens) > 500 then
    raise exception 'lista invalida' using errcode = '22023';
  end if;
  for v_item in select value from jsonb_array_elements(p_itens) loop
    v_erro := '';
    begin
      v_id := (v_item ->> 'id')::uuid;
      v_carteira := (v_item ->> 'carteira_id')::uuid;
      if v_item ->> 'acao' = 'apagar' then
        delete from public.movimentos where id = v_id;
        -- Continua lá: a pessoa vê a carteira, mas não pode mudar.
        if not found and exists (select 1 from public.movimentos where id = v_id) then
          v_erro := 'GF005';
        end if;
      else
        v_tipo := v_item ->> 'tipo';
        -- A categoria pode ter sido apagada enquanto o celular estava sem internet:
        -- o lançamento entra mesmo assim, sem categoria.
        select id into v_categoria from public.categorias
        where id = (v_item ->> 'categoria_id')::uuid
          and carteira_id = v_carteira and tipo = v_tipo;
        if v_item ->> 'acao' = 'criar' then
          insert into public.movimentos
            (id, carteira_id, tipo, valor, descricao, categoria_id, data_hora)
          values (v_id, v_carteira, v_tipo, (v_item ->> 'valor')::numeric,
                  v_item ->> 'descricao', v_categoria, (v_item ->> 'data_hora')::timestamp)
          on conflict (id) do update
            set tipo = excluded.tipo, valor = excluded.valor, descricao = excluded.descricao,
                categoria_id = excluded.categoria_id, data_hora = excluded.data_hora;
        else
          update public.movimentos
          set tipo = v_tipo, valor = (v_item ->> 'valor')::numeric,
              descricao = v_item ->> 'descricao', categoria_id = v_categoria,
              data_hora = (v_item ->> 'data_hora')::timestamp
          where id = v_id;
          if not found then
            v_erro := case
              when exists (select 1 from public.movimentos where id = v_id) then 'GF005'
              else 'GF011' end;
          end if;
        end if;
      end if;
    exception when others then
      -- Banco cheio, conexão caindo etc.: o celular tenta tudo de novo mais tarde.
      if left(sqlstate, 2) not in ('22', '23', '42') then raise; end if;
      v_erro := sqlstate;
    end;
    v_erros := v_erros || to_jsonb(v_erro);
  end loop;
  return v_erros;
end
$$;

-- A cópia da carteira que fica no celular. Cada mês tem um sinal, que muda quando um
-- lançamento dele muda; só voltam os meses com sinal diferente do que o celular tem.
-- Carteiras grandes vêm em partes: "falta" avisa que é preciso pedir de novo.
create function public.copia_da_carteira(p_carteira uuid, p_sinais jsonb) returns jsonb
language sql stable security invoker set search_path = ''
as $$
  with linhas as (
    select to_char(data_hora, 'YYYY-MM') as mes, id,
           jsonb_build_array(id, tipo, valor, descricao, categoria_id,
                             to_char(data_hora, 'YYYY-MM-DD"T"HH24:MI:SS')) as linha
    from public.movimentos
    where carteira_id = p_carteira
  ), meses as (
    select mes, count(*) as quantos, md5(string_agg(linha::text, '' order by id)) as sinal
    from linhas group by mes
  ), mudaram as (
    select mes, sinal, coalesce(sum(quantos) over (
             order by mes desc rows between unbounded preceding and 1 preceding), 0) as antes
    from meses where sinal is distinct from p_sinais ->> mes
  )
  select jsonb_build_object(
    'meses', (select coalesce(jsonb_agg(mes), '[]') from meses),
    'mudaram', (
      select coalesce(jsonb_object_agg(mes, jsonb_build_object('sinal', sinal, 'linhas', (
               select jsonb_agg(linha) from linhas l where l.mes = m.mes))), '{}')
      from mudaram m where antes < 5000),
    'falta', exists (select 1 from mudaram where antes >= 5000))
$$;

revoke execute on function public.enviar_lancamentos(jsonb),
  public.copia_da_carteira(uuid, jsonb) from public;
grant execute on function public.enviar_lancamentos(jsonb),
  public.copia_da_carteira(uuid, jsonb) to authenticated;

commit;
