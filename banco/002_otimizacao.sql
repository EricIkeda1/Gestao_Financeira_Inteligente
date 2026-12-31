-- Reduz o espaço de cada lançamento em cerca de 30%.
-- 1. user_id passa de texto (37 bytes) para uuid (16 bytes).
-- 2. Saem índices repetidos: os que começam por user_id já atendem as consultas
--    e as chaves estrangeiras, que também incluem user_id.
-- O app não envia user_id, então nada muda para quem já o tem instalado.

begin;

drop policy contas_do_usuario on public.contas;
drop policy categorias_do_usuario on public.categorias;
drop policy movimentos_do_usuario on public.movimentos;
drop policy transferencias_do_usuario on public.transferencias;

alter table public.movimentos
  drop constraint movimentos_categoria_id_user_id_tipo_fkey,
  drop constraint movimentos_conta_id_user_id_fkey;
alter table public.transferencias
  drop constraint transferencias_origem_id_user_id_fkey,
  drop constraint transferencias_destino_id_user_id_fkey;

drop index public.movimentos_por_categoria;
drop index public.movimentos_por_conta;
drop index public.movimentos_por_data;
drop index public.transferencias_por_origem;
drop index public.transferencias_por_destino;

alter table public.contas
  alter column user_id drop default,
  alter column user_id type uuid using user_id::uuid,
  alter column user_id set default auth.uid();
alter table public.categorias
  alter column user_id drop default,
  alter column user_id type uuid using user_id::uuid,
  alter column user_id set default auth.uid();
alter table public.movimentos
  alter column user_id drop default,
  alter column user_id type uuid using user_id::uuid,
  alter column user_id set default auth.uid();
alter table public.transferencias
  alter column user_id drop default,
  alter column user_id type uuid using user_id::uuid,
  alter column user_id set default auth.uid();

create index movimentos_por_data on public.movimentos (user_id, data_hora desc);

alter table public.movimentos
  add constraint movimentos_categoria_id_user_id_tipo_fkey
    foreign key (categoria_id, user_id, tipo)
    references public.categorias (id, user_id, tipo) on delete set null (categoria_id),
  add constraint movimentos_conta_id_user_id_fkey
    foreign key (conta_id, user_id) references public.contas (id, user_id);
alter table public.transferencias
  add constraint transferencias_origem_id_user_id_fkey
    foreign key (origem_id, user_id) references public.contas (id, user_id),
  add constraint transferencias_destino_id_user_id_fkey
    foreign key (destino_id, user_id) references public.contas (id, user_id);

create policy contas_do_usuario on public.contas for all to authenticated
  using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));
create policy categorias_do_usuario on public.categorias for all to authenticated
  using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));
create policy movimentos_do_usuario on public.movimentos for all to authenticated
  using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));
create policy transferencias_do_usuario on public.transferencias for all to authenticated
  using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));

commit;
