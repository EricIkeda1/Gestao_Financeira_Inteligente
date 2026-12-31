-- Exportar a carteira inteira para Excel ou SQLite, como parte dos planos PRO.
--
-- Vale o plano do dono da carteira: em uma carteira compartilhada, os convidados
-- também exportam. Erro novo que o app traduz: GF007 precisa de um plano PRO.

begin;

-- Uma consulta só, para o arquivo ser um retrato de um único momento. Cada
-- lançamento vai como lista, sem repetir os nomes dos campos.
create function public.exportar_carteira(p_carteira uuid) returns json
language plpgsql stable security definer set search_path = ''
as $$
begin
  if interno.papel_na_carteira(p_carteira) is null then
    raise exception 'sem permissao' using errcode = 'GF005';
  end if;
  if (select interno.plano_ativo(dono_id) from public.carteiras where id = p_carteira) is null then
    raise exception 'precisa de um plano' using errcode = 'GF007';
  end if;
  return json_build_object(
    'carteira', (select nome from public.carteiras where id = p_carteira),
    'movimentos', (
      select coalesce(json_agg(json_build_array(
               m.data_hora, m.tipo, m.valor, m.descricao, g.nome, coalesce(c.nome, p.nome))
             order by m.data_hora desc, m.id desc), '[]')
      from public.movimentos m
      left join public.categorias g on g.id = m.categoria_id
      left join public.contas c on c.id = m.conta_id
      left join public.contas p on p.carteira_id = p_carteira and p.principal
      where m.carteira_id = p_carteira),
    'transferencias', (
      select coalesce(json_agg(json_build_array(t.data_hora, t.valor, o.nome, d.nome)
             order by t.data_hora desc, t.id desc), '[]')
      from public.transferencias t
      join public.contas o on o.id = t.origem_id
      join public.contas d on d.id = t.destino_id
      where t.carteira_id = p_carteira),
    'categorias', (
      select coalesce(json_agg(json_build_array(nome, tipo) order by tipo desc, lower(nome)), '[]')
      from public.categorias where carteira_id = p_carteira),
    'contas', (
      select coalesce(json_agg(json_build_array(nome, saldo) order by principal desc, criada_em), '[]')
      from public.saldos_contas where carteira_id = p_carteira));
end
$$;

revoke execute on function public.exportar_carteira(uuid) from public;
grant execute on function public.exportar_carteira(uuid) to authenticated;

commit;
