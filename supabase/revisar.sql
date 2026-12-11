-- Diagnóstico de seguridad: pega en Supabase → SQL Editor → Run
-- y comparte el resultado si quieres que lo revisemos.
select 'rls' as que, c.relname as tabla, c.relrowsecurity::text as activado, null as detalle
from pg_class c join pg_namespace n on n.oid = c.relnamespace
where n.nspname = 'public' and c.relkind = 'r'
union all
select 'politica', tablename, cmd, policyname || ' → ' || coalesce(qual, '') || ' | ' || coalesce(with_check, '')
from pg_policies where schemaname in ('public', 'storage')
union all
select 'permiso', table_name, grantee, string_agg(privilege_type, ', ')
from information_schema.role_table_grants
where table_schema = 'public' and grantee in ('anon', 'authenticated')
group by table_name, grantee
union all
select 'bucket', id, public::text, coalesce(file_size_limit::text, 'sin límite') from storage.buckets
order by 1, 2, 3;
