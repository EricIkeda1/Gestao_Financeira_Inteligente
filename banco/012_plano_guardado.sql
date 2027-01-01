-- Quem apaga a conta com um plano em dia e volta com o mesmo e-mail recupera o
-- plano até a data em que já ia acabar. Os dados continuam apagados para sempre.

begin;

create table interno.planos_guardados (
  -- O e-mail não fica salvo: só um código que o mesmo e-mail gera de novo.
  email_codigo bytea primary key,
  plano_id     text not null references public.planos (id),
  periodo      text not null,
  situacao     text not null,
  origem       text not null,
  valida_ate   timestamptz not null
);
alter table interno.planos_guardados enable row level security;
revoke all on interno.planos_guardados from public, authenticated;

create function interno.codigo_do_email(p_email text) returns bytea
language sql immutable set search_path = ''
as $$
  select sha256(convert_to(lower(btrim(p_email)), 'UTF8'))
$$;

-- Igual à de antes, mas guarda o plano antes de apagar.
create or replace function public.excluir_minha_conta() returns void
language plpgsql volatile security definer set search_path = ''
as $$
declare
  v_usuario uuid := interno.usuario();
begin
  if v_usuario is null then
    raise exception 'sem usuario' using errcode = '42501';
  end if;
  delete from interno.planos_guardados where valida_ate <= now();
  insert into interno.planos_guardados (email_codigo, plano_id, periodo, situacao, origem, valida_ate)
  select interno.codigo_do_email(u.email), a.plano_id, a.periodo, a.situacao, a.origem, a.valida_ate
  from public.assinaturas a join neon_auth."user" u on u.id = a.user_id
  where a.user_id = v_usuario and a.valida_ate > now()
  on conflict (email_codigo) do update set plano_id = excluded.plano_id, periodo = excluded.periodo,
    situacao = excluded.situacao, origem = excluded.origem, valida_ate = excluded.valida_ate;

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

-- No primeiro acesso da conta nova. Cada plano guardado só volta uma vez.
create function interno.devolver_plano() returns boolean
language plpgsql volatile security definer set search_path = ''
as $$
declare
  v_guardado interno.planos_guardados;
begin
  delete from interno.planos_guardados g using neon_auth."user" u
  where u.id = interno.usuario() and g.email_codigo = interno.codigo_do_email(u.email)
  returning g.* into v_guardado;
  if v_guardado.plano_id is null or v_guardado.valida_ate <= now() then
    return false;
  end if;
  -- A data final é a mesma de antes: apagar a conta não pausa o plano.
  insert into public.assinaturas (user_id, plano_id, periodo, situacao, origem, inicio, valida_ate)
  values (interno.usuario(), v_guardado.plano_id, v_guardado.periodo, v_guardado.situacao,
          v_guardado.origem, now(), v_guardado.valida_ate)
  on conflict (user_id) do nothing;
  return found;
end
$$;

-- Igual à de antes, mais o plano_devolvido.
create or replace function public.abrir_app(p_carteira uuid default null) returns jsonb
language plpgsql volatile security invoker set search_path = ''
as $$
declare
  v_atual uuid;
  v_devolvido boolean := false;
begin
  if interno.carteira_padrao() is null then
    perform public.preparar_usuario();
    v_devolvido := interno.devolver_plano();
  end if;
  -- A carteira pedida pode ter sido apagada ou deixado de ser compartilhada.
  select id into v_atual from public.carteiras where id = p_carteira;
  v_atual := coalesce(v_atual, interno.carteira_padrao());

  return jsonb_build_object(
    'atual', v_atual,
    'plano_devolvido', v_devolvido,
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

revoke execute on function interno.codigo_do_email(text), interno.devolver_plano() from public;
grant execute on function interno.devolver_plano() to authenticated;

commit;
