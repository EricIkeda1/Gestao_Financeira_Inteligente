-- Permite que a pessoa logada apague a própria conta e tudo o que lançou.
-- O Neon Auth não oferece isso para apps, então a função roda com as permissões
-- do dono do banco. Por isso ela não recebe parâmetros: só age sobre auth.uid().

begin;

create or replace function public.excluir_minha_conta()
returns void
language plpgsql volatile security definer set search_path = ''
as $$
declare
  v_usuario uuid := auth.uid();
begin
  if v_usuario is null then
    raise exception 'sem usuario' using errcode = '42501';
  end if;
  delete from public.transferencias where user_id::text = v_usuario::text;
  delete from public.movimentos where user_id::text = v_usuario::text;
  delete from public.categorias where user_id::text = v_usuario::text;
  delete from public.contas where user_id::text = v_usuario::text;
  -- Sessões e senha saem junto (on delete cascade).
  delete from neon_auth."user" where id = v_usuario;
end
$$;

revoke execute on function public.excluir_minha_conta() from public;
grant execute on function public.excluir_minha_conta() to authenticated;

commit;
