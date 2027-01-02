-- Login com o Google pela janela do Android. O Neon Auth só aceita o Google por uma
-- página, então o serviço da pasta servico/entrar confere o comprovante assinado
-- pelo Google e pede aqui um código de uso único. O app troca o código pela sessão
-- em /sign-in/email-otp, como se ele tivesse chegado por e-mail.
--
-- Quem chama esta função consegue entrar em qualquer conta: só o papel "entradas",
-- do serviço, pode, e ele não lê nem muda mais nada.

begin;

-- A senha é sorteada e trocada pelo GitHub a cada envio do serviço.
create role entradas nologin;

create function interno.codigo_de_entrada(p_email text) returns json
language plpgsql volatile security definer set search_path = ''
as $$
declare
  v_email text := lower(btrim(p_email));
  v_codigo text := replace(gen_random_uuid()::text || gen_random_uuid()::text, '-', '');
  v_perde_senha boolean;
begin
  if v_email is null or v_email !~ '^[^[:space:]@]+@[^[:space:]@]+[.][^[:space:]@]+$' then
    raise exception 'e-mail invalido' using errcode = '22023';
  end if;
  -- Se o e-mail da conta nunca foi confirmado, o Neon Auth apaga a senha antiga ao
  -- entrar: ela pode ter sido criada por outra pessoa com este e-mail.
  select exists (
    select 1 from neon_auth."user" u join neon_auth.account a on a."userId" = u.id
    where u.email = v_email and not u."emailVerified" and a."providerId" = 'credential')
  into v_perde_senha;
  delete from neon_auth.verification where identifier = 'sign-in-otp-' || v_email;
  -- O Neon Auth guarda o SHA-256 do código e o número de tentativas.
  insert into neon_auth.verification (identifier, value, "expiresAt")
  values ('sign-in-otp-' || v_email,
          translate(encode(sha256(convert_to(v_codigo, 'UTF8')), 'base64'), '+/=', '-_') || ':0',
          now() + interval '2 minutes');
  return json_build_object('email', v_email, 'codigo', v_codigo, 'perde_senha', v_perde_senha);
end
$$;

revoke execute on function interno.codigo_de_entrada(text) from public;
grant usage on schema interno to entradas;
grant execute on function interno.codigo_de_entrada(text) to entradas;

commit;
