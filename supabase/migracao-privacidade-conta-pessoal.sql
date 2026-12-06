-- NMS · conta pessoal blindada (06/12/2026)
-- Pedido: os lançamentos da conta pessoal do Nykollas só podem ser vistos por ele.
-- O que muda:
--   • nms_config.privado_uids: lista de pessoas cuja conta pessoal ninguém mais lê,
--     nem quem for Master no futuro. A conta da empresa (NMS) continua compartilhada
--     com os Admins, como antes.
--   • O visitante sem login (anon) perde todo acesso direto às tabelas (o app não usa).
--   • Ninguém do app pode TRUNCATE/REFERENCES/TRIGGER nas tabelas.
-- Pode rodar de novo sem problema.

alter table public.nms_config add column if not exists privado_uids uuid[] not null default '{}';
update public.nms_config
   set privado_uids = (select array_agg(distinct x) from unnest(privado_uids || array[(select id from public.profiles where lower(nome) = 'nykollas' and role = 'master' order by created_at limit 1)]) x where x is not null)
 where id = 1;

create or replace function public.nms_dono_privado(o uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select coalesce((select o = any(privado_uids) from public.nms_config where id = 1), false)
$$;
revoke execute on function public.nms_dono_privado(uuid) from public, anon;
grant execute on function public.nms_dono_privado(uuid) to authenticated;

drop policy if exists "docs: ler" on public.docs;
create policy "docs: ler" on public.docs for select to authenticated using (
  owner = (select auth.uid())
  or ((select public.nms_is_master()) and not public.nms_dono_privado(owner))
  or ((select public.nms_is_admin()) and public.nms_caminho_empresa(path))
);

revoke all on public.docs, public.profiles, public.nms_config from anon;
do $$ begin
  if to_regclass('public.docs_backup_20261202') is not null then
    execute 'revoke all on public.docs_backup_20261202 from anon, authenticated';
  end if;
end $$;
revoke truncate, references, trigger on public.docs, public.profiles, public.nms_config from authenticated;
