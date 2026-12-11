-- =====================================================================
-- Migración de seguridad y administración (diciembre 2026)
-- Adaptada al esquema real del proyecto (ids uuid, tabla invitaciones,
-- triggers comprobar_invitacion / crear_perfil_inicial).
-- Se puede ejecutar más de una vez.
-- =====================================================================

-- ---------- 1. Vistas públicas: SOLO lectura -------------------------
-- Antes anon/authenticated tenían INSERT/UPDATE/DELETE sobre las vistas y,
-- como v_profesionales_publico es "actualizable", cualquiera podía modificar
-- fichas publicadas sin iniciar sesión.

-- Las vistas se recrean más abajo; aquí se quitan para poder cambiar columnas.
drop view if exists public.v_centros_publico;
drop view if exists public.v_profesionales_publico;
drop view if exists public.v_miembros;
drop view if exists public.v_admin_profesionales;

-- ---------- 2. Administración ---------------------------------------
create table if not exists public.admins (
  user_id uuid primary key references auth.users(id) on delete cascade
);
alter table public.admins enable row level security;
revoke all on public.admins from anon, authenticated;

alter table public.profesionales_privados add column if not exists verificado_en timestamptz;
alter table public.profesionales_privados add column if not exists notas_admin text;

create or replace function public.es_admin() returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.admins where user_id = auth.uid());
$$;

create or replace function public.es_miembro_de(pid uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select public.esta_verificado(pid)
     and public.tiene_consentimiento(pid, 'politica_privacidad')
     and public.tiene_consentimiento(pid, 'herramienta_interna');
$$;

create or replace function public.cambiar_estado(p uuid, nuevo text, nota text default null) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if not public.es_admin() then raise exception 'No autorizado'; end if;
  if nuevo not in ('pendiente','verificado','rechazado','baja') then raise exception 'Estado no válido'; end if;
  update public.profesionales_privados
     set estado = nuevo,
         verificado_en = case when nuevo = 'verificado' then now() else verificado_en end,
         notas_admin = coalesce(nota, notas_admin)
   where profesional_id = p;
end $$;
revoke all on function public.cambiar_estado(uuid, text, text) from public, anon;
grant execute on function public.cambiar_estado(uuid, text, text) to authenticated;

-- Invitaciones: solo la administración las ve y las gestiona.
drop policy if exists admin_invitaciones on public.invitaciones;
create policy admin_invitaciones on public.invitaciones for all to authenticated
  using ((select public.es_admin())) with check ((select public.es_admin()));
revoke all on public.invitaciones from anon, authenticated;
grant select, insert, delete on public.invitaciones to authenticated;

-- La administración puede leer fichas (para revisarlas), no modificarlas.
drop policy if exists admin_leer on public.profesionales;
create policy admin_leer on public.profesionales for select to authenticated using ((select public.es_admin()));
drop policy if exists admin_leer on public.profesionales_privados;
create policy admin_leer on public.profesionales_privados for select to authenticated using ((select public.es_admin()));
drop policy if exists admin_leer on public.centros;
create policy admin_leer on public.centros for select to authenticated using ((select public.es_admin()));
drop policy if exists admin_leer on public.consentimientos;
create policy admin_leer on public.consentimientos for select to authenticated using ((select public.es_admin()));

-- ---------- 3. Permisos mínimos -------------------------------------
-- Catálogos: solo lectura.
revoke insert, update, delete, truncate, trigger, references on public.patologias, public.herramientas, public.especialidades from anon, authenticated;
-- Nadie borra tablas enteras ni crea triggers desde la web.
revoke truncate, trigger, references on public.profesionales, public.profesionales_privados, public.profesionales_internos,
  public.centros, public.consentimientos, public.profesional_patologia, public.profesional_herramienta,
  public.profesional_deriva_de, public.profesional_equipo from anon, authenticated;

-- profesionales: la ficha la crea el trigger de invitación; no se crea ni se borra desde la web,
-- y no se pueden tocar id ni fechas.
revoke insert, delete, update on public.profesionales from authenticated;
grant update (nombre, apellidos, presentacion, otras_formaciones, foto_url, modalidades, poblaciones, idiomas) on public.profesionales to authenticated;
drop policy if exists "propio delete" on public.profesionales;

-- profesionales_privados: solo nº de colegiado y colegio (nunca el estado).
revoke insert, delete, update on public.profesionales_privados from authenticated;
grant update (num_colegiado, colegio) on public.profesionales_privados to authenticated;

-- consentimientos: se dan y se revocan, pero no se borran ni se "des-revocan".
revoke delete, update on public.consentimientos from authenticated;
grant update (revocado, revocado_en) on public.consentimientos to authenticated;
drop policy if exists "propio update" on public.consentimientos;
drop policy if exists propio_revocar on public.consentimientos;
create policy propio_revocar on public.consentimientos for update to authenticated
  using (profesional_id = (select auth.uid()) and not revocado)
  with check (profesional_id = (select auth.uid()) and revocado);

-- ---------- 4. Restricciones de datos (NOT VALID: no afectan a lo ya guardado) --
do $$
declare c record;
begin
  for c in select * from (values
    ('profesionales','prof_presentacion_len', 'check (presentacion is null or char_length(presentacion) <= 500)'),
    ('profesionales','prof_otras_len',        'check (otras_formaciones is null or char_length(otras_formaciones) <= 2000)'),
    ('profesionales','prof_nombre_len',       'check (char_length(coalesce(nombre,'''')) <= 80 and char_length(coalesce(apellidos,'''')) <= 120)'),
    ('profesionales','prof_foto_origen',      'check (foto_url is null or foto_url like ''https://axsfjjhszjgjzlhesdti.supabase.co/storage/v1/object/public/fotos/%'')'),
    ('profesionales','prof_modalidades',      'check (modalidades <@ array[''presencial'',''online'',''domicilio'']::text[])'),
    ('profesionales','prof_poblaciones',      'check (poblaciones <@ array[''adultos'',''pediatria'',''geriatria'']::text[])'),
    ('profesionales','prof_idiomas_n',        'check (cardinality(idiomas) <= 15)'),
    ('profesionales_privados','priv_len',     'check (char_length(coalesce(num_colegiado,'''')) <= 40 and char_length(coalesce(colegio,'''')) <= 120)'),
    ('profesionales_internos','int_len',      'check (contacto_directo is null or char_length(contacto_directo) <= 120)'),
    ('centros','cen_visibilidad',             'check (visibilidad_direccion in (''ciudad'',''exacta'',''zona''))'),
    ('centros','cen_len',                     'check (char_length(coalesce(nombre,'''')) <= 120 and char_length(coalesce(direccion,'''')) <= 200 and char_length(coalesce(ciudad,'''')) <= 80 and char_length(coalesce(web,'''')) <= 200 and char_length(coalesce(email,'''')) <= 120 and char_length(coalesce(telefono,'''')) <= 30)'),
    ('centros','cen_coords',                  'check ((latitud is null or latitud between 27 and 44.5) and (longitud is null or longitud between -18.5 and 4.5))'),
    ('consentimientos','con_tipo',            'check (tipo in (''directorio_publico'',''herramienta_interna'',''politica_privacidad''))')
  ) as t(tabla, nombre, def)
  loop
    execute format('alter table public.%I drop constraint if exists %I', c.tabla, c.nombre);
    execute format('alter table public.%I add constraint %I %s not valid', c.tabla, c.nombre, c.def);
  end loop;
end $$;

create or replace function public.limitar_centros() returns trigger
language plpgsql set search_path = '' as $$
begin
  if (select count(*) from public.centros where profesional_id = new.profesional_id) >= 5 then
    raise exception 'Máximo 5 centros por profesional';
  end if;
  return new;
end $$;
drop trigger if exists limitar_centros on public.centros;
create trigger limitar_centros before insert on public.centros
  for each row execute function public.limitar_centros();

-- ---------- 5. Vistas ------------------------------------------------
-- Directorio: verificado + consentimiento público + política de privacidad aceptada.
create view public.v_profesionales_publico as
select p.id, p.nombre, p.apellidos, p.foto_url, p.presentacion, p.otras_formaciones,
       p.modalidades, p.idiomas, p.poblaciones,
       coalesce((select array_agg(pa.nombre order by pa.nombre) from public.profesional_patologia pp
                 join public.patologias pa on pa.id = pp.patologia_id where pp.profesional_id = p.id), '{}') as patologias,
       coalesce((select array_agg(h.nombre order by h.nombre) from public.profesional_herramienta ph
                 join public.herramientas h on h.id = ph.herramienta_id where ph.profesional_id = p.id), '{}') as herramientas
from public.profesionales p
-- (Sin llamar a funciones: así anon no necesita permiso de ejecución sobre ellas.)
where exists (select 1 from public.profesionales_privados s where s.profesional_id = p.id and s.estado = 'verificado')
  and exists (select 1 from public.consentimientos k where k.profesional_id = p.id and k.tipo = 'directorio_publico' and not k.revocado)
  and exists (select 1 from public.consentimientos k where k.profesional_id = p.id and k.tipo = 'politica_privacidad' and not k.revocado);

create view public.v_centros_publico as
select c.id, c.profesional_id, c.nombre, c.ciudad, c.provincia, c.visibilidad_direccion, c.es_principal,
       case when c.visibilidad_direccion = 'exacta' then c.direccion end     as direccion,
       case when c.visibilidad_direccion = 'exacta' then c.codigo_postal end as codigo_postal,
       -- "zona" y "ciudad": coordenadas en una rejilla de ~2 km para no revelar el domicilio.
       case when c.visibilidad_direccion = 'exacta' then c.latitud  else (round(c.latitud::numeric * 50) / 50)::double precision  end as latitud,
       case when c.visibilidad_direccion = 'exacta' then c.longitud else (round(c.longitud::numeric * 50) / 50)::double precision end as longitud,
       case when c.mostrar_telefono then c.telefono end as telefono,
       case when c.mostrar_email    then c.email    end as email,
       case when c.mostrar_web      then c.web      end as web
from public.centros c
where c.profesional_id in (select id from public.v_profesionales_publico);

-- Zona interna: solo miembros activos ven a otros miembros activos.
create view public.v_miembros as
select p.id, p.nombre, p.apellidos, p.foto_url,
       i.acepta_derivaciones, i.contacto_directo,
       (select string_agg(distinct c.ciudad || ' (' || c.provincia || ')', ', ')
          from public.centros c where c.profesional_id = p.id) as ciudades,
       coalesce((select array_agg(pa.nombre order by pa.nombre) from public.profesional_patologia pp
                 join public.patologias pa on pa.id = pp.patologia_id where pp.profesional_id = p.id), '{}') as patologias,
       coalesce((select array_agg(e.nombre order by e.nombre) from public.profesional_deriva_de d
                 join public.especialidades e on e.id = d.especialidad_id where d.profesional_id = p.id), '{}') as deriva_de,
       coalesce((select array_agg(e.nombre order by e.nombre) from public.profesional_equipo q
                 join public.especialidades e on e.id = q.especialidad_id where q.profesional_id = p.id), '{}') as equipo
from public.profesionales p
join public.profesionales_internos i on i.profesional_id = p.id
where public.es_miembro_de(p.id)
  and public.es_miembro_de((select auth.uid()));

-- Administración (0 filas si no eres admin).
create view public.v_admin_profesionales as
select p.id, p.nombre, p.apellidos, s.email, s.num_colegiado, s.colegio, s.estado, s.verificado_en, s.notas_admin,
       p.creado_en, p.actualizado_en,
       public.tiene_consentimiento(p.id, 'directorio_publico')  as en_directorio,
       public.tiene_consentimiento(p.id, 'herramienta_interna') as en_zona_interna,
       public.tiene_consentimiento(p.id, 'politica_privacidad') as acepta_privacidad,
       (select string_agg(distinct c.ciudad, ', ') from public.centros c where c.profesional_id = p.id) as ciudades
from public.profesionales p
join public.profesionales_privados s on s.profesional_id = p.id
where public.es_admin();

revoke all on public.v_profesionales_publico, public.v_centros_publico, public.v_miembros, public.v_admin_profesionales
  from public, anon, authenticated;
grant select on public.v_profesionales_publico, public.v_centros_publico to anon, authenticated;
grant select on public.v_miembros, public.v_admin_profesionales to authenticated;
-- Las funciones usadas por las vistas internas se ejecutan con permisos de quien consulta.
grant execute on function public.esta_verificado(uuid), public.tiene_consentimiento(uuid, text),
  public.es_miembro_de(uuid), public.es_admin() to authenticated;
revoke execute on function public.es_miembro_de(uuid) from public, anon;

-- ---------- 6. Fotos ---------------------------------------------------
update storage.buckets set public = true, file_size_limit = 1048576,
  allowed_mime_types = array['image/jpeg','image/png','image/webp'] where id = 'fotos';
-- El bucket es público: las fotos se ven por su URL sin necesidad de política.
-- Se sustituye la lectura abierta (permitía listar todas las fotos) por "solo tu carpeta".
drop policy if exists "fotos lectura" on storage.objects;
drop policy if exists fotos_leer_propia on storage.objects;
create policy fotos_leer_propia on storage.objects for select to authenticated
  using (bucket_id = 'fotos' and (storage.foldername(name))[1] = (select auth.uid())::text);
drop policy if exists "fotos actualizar propia" on storage.objects;
create policy "fotos actualizar propia" on storage.objects for update to authenticated
  using (bucket_id = 'fotos' and (storage.foldername(name))[1] = (select auth.uid())::text)
  with check (bucket_id = 'fotos' and (storage.foldername(name))[1] = (select auth.uid())::text);
