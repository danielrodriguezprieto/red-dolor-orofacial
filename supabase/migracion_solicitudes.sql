-- =====================================================================
-- Solicitudes para unirse a la red (formulario de profesionales.html)
-- Cualquiera puede ENVIAR una solicitud; solo la administración puede verlas.
-- Se puede ejecutar más de una vez.
-- =====================================================================
create table if not exists public.solicitudes (
  id            uuid primary key default gen_random_uuid(),
  nombre        text not null,
  email         text not null,
  ciudad        text not null,
  provincia     text,
  num_colegiado text,
  formacion     text not null,
  acepta_privacidad boolean not null,
  estado        text not null default 'nueva',
  creada_en     timestamptz not null default now()
);

alter table public.solicitudes drop constraint if exists sol_check;
alter table public.solicitudes add constraint sol_check check (
  acepta_privacidad
  and estado in ('nueva','invitada','descartada')
  and char_length(nombre) between 2 and 120
  and email ~* '^[^@\s]+@[^@\s]+\.[^@\s]+$' and char_length(email) <= 120
  and char_length(ciudad) between 2 and 80
  and char_length(coalesce(provincia,'')) <= 40
  and char_length(coalesce(num_colegiado,'')) <= 40
  and char_length(formacion) between 10 and 1500
);
-- Una solicitud abierta por email (evita duplicados y abusos).
create unique index if not exists solicitudes_email_abierta on public.solicitudes (lower(email)) where estado = 'nueva';

-- Normaliza el email y obliga a que las nuevas entren como "nueva".
create or replace function public.normalizar_solicitud() returns trigger
language plpgsql set search_path = '' as $$
begin
  new.email := lower(trim(new.email));
  if tg_op = 'INSERT' then new.estado := 'nueva'; new.creada_en := now(); end if;
  return new;
end $$;
drop trigger if exists normalizar_solicitud on public.solicitudes;
create trigger normalizar_solicitud before insert or update on public.solicitudes
  for each row execute function public.normalizar_solicitud();

-- Freno anti-spam: como máximo 30 solicitudes nuevas por hora en total.
create or replace function public.limitar_solicitudes() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if (select count(*) from public.solicitudes where creada_en > now() - interval '1 hour') >= 30 then
    raise exception 'Demasiadas solicitudes. Inténtalo más tarde.';
  end if;
  return new;
end $$;
drop trigger if exists limitar_solicitudes on public.solicitudes;
create trigger limitar_solicitudes before insert on public.solicitudes
  for each row execute function public.limitar_solicitudes();

alter table public.solicitudes enable row level security;
revoke all on public.solicitudes from anon, authenticated;
grant insert (nombre, email, ciudad, provincia, num_colegiado, formacion, acepta_privacidad) on public.solicitudes to anon, authenticated;
grant select, delete, update (estado) on public.solicitudes to authenticated;

drop policy if exists enviar on public.solicitudes;
create policy enviar on public.solicitudes for insert to anon, authenticated with check (acepta_privacidad);
drop policy if exists admin_gestiona on public.solicitudes;
create policy admin_gestiona on public.solicitudes for all to authenticated
  using ((select public.es_admin())) with check ((select public.es_admin()));
