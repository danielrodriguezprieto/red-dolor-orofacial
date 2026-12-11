-- =====================================================================
-- Red de Profesionales Especialistas en Dolor Orofacial
-- Esquema, seguridad (RLS) y vistas públicas para Supabase.
--
-- Cómo usarlo: Supabase → SQL Editor → pega este archivo → Run.
-- Se puede ejecutar más de una vez: crea lo que falte, BORRA Y VUELVE A
-- CREAR todas las políticas de estas tablas y rehace las vistas.
-- Haz antes una copia (Database → Backups) si ya tienes datos reales.
-- =====================================================================

-- ---------- 1. Tablas ----------------------------------------------------

create table if not exists public.profesionales (
  id                uuid primary key references auth.users(id) on delete cascade,
  nombre            text not null default '',
  apellidos         text not null default '',
  presentacion      text,
  otras_formaciones text,
  foto_url          text,
  modalidades       text[] not null default '{}',
  poblaciones       text[] not null default '{}',
  idiomas           text[] not null default '{}',
  creado_en         timestamptz not null default now(),
  actualizado_en    timestamptz not null default now()
);

-- Datos que solo ven el propio profesional y la administración.
create table if not exists public.profesionales_privados (
  profesional_id uuid primary key references public.profesionales(id) on delete cascade,
  num_colegiado  text not null default '',
  colegio        text not null default '',
  estado         text not null default 'pendiente',
  verificado_en  timestamptz,
  notas_admin    text
);

-- Datos de la zona interna (solo los ven otros miembros activos).
create table if not exists public.profesionales_internos (
  profesional_id      uuid primary key references public.profesionales(id) on delete cascade,
  acepta_derivaciones boolean not null default false,
  contacto_directo    text
);

create table if not exists public.patologias     (id serial primary key, nombre text not null unique);
create table if not exists public.herramientas   (id serial primary key, nombre text not null unique);
create table if not exists public.especialidades (id serial primary key, nombre text not null unique);

create table if not exists public.profesional_patologia (
  profesional_id uuid references public.profesionales(id) on delete cascade,
  patologia_id   int  references public.patologias(id) on delete cascade,
  primary key (profesional_id, patologia_id)
);
create table if not exists public.profesional_herramienta (
  profesional_id uuid references public.profesionales(id) on delete cascade,
  herramienta_id int  references public.herramientas(id) on delete cascade,
  nivel          text not null default 'habitual',
  primary key (profesional_id, herramienta_id)
);
create table if not exists public.profesional_deriva_de (
  profesional_id  uuid references public.profesionales(id) on delete cascade,
  especialidad_id int  references public.especialidades(id) on delete cascade,
  primary key (profesional_id, especialidad_id)
);
create table if not exists public.profesional_equipo (
  profesional_id  uuid references public.profesionales(id) on delete cascade,
  especialidad_id int  references public.especialidades(id) on delete cascade,
  primary key (profesional_id, especialidad_id)
);

create table if not exists public.centros (
  id                    bigserial primary key,
  profesional_id        uuid not null references public.profesionales(id) on delete cascade,
  nombre                text,
  direccion             text,
  codigo_postal         text,
  ciudad                text not null,
  provincia             text not null,
  visibilidad_direccion text not null default 'ciudad',
  telefono              text,
  email                 text,
  web                   text,
  mostrar_telefono      boolean not null default false,
  mostrar_email         boolean not null default false,
  mostrar_web           boolean not null default false,
  es_principal          boolean not null default false,
  latitud               double precision,
  longitud              double precision
);
create index if not exists centros_profesional_idx on public.centros(profesional_id);

-- Registro de consentimientos: nunca se borra, solo se revoca.
create table if not exists public.consentimientos (
  id             bigserial primary key,
  profesional_id uuid not null references public.profesionales(id) on delete cascade,
  tipo           text not null,
  version_texto  text not null,
  otorgado_en    timestamptz not null default now(),
  revocado       boolean not null default false,
  revocado_en    timestamptz
);
create index if not exists consentimientos_profesional_idx on public.consentimientos(profesional_id);

-- Quién administra la red (añádete tú: ver README).
create table if not exists public.admins (
  user_id uuid primary key references auth.users(id) on delete cascade
);

-- ---------- 2. Restricciones (NOT VALID: no bloquean datos ya existentes) --

do $$
declare c record;
begin
  for c in select * from (values
    ('profesionales','prof_presentacion_len', 'check (presentacion is null or char_length(presentacion) <= 500)'),
    ('profesionales','prof_otras_len',        'check (otras_formaciones is null or char_length(otras_formaciones) <= 2000)'),
    ('profesionales','prof_nombre_len',       'check (char_length(nombre) <= 80 and char_length(apellidos) <= 120)'),
    -- La foto solo puede venir de nuestro propio almacenamiento (evita enlazar imágenes de terceros).
    ('profesionales','prof_foto_origen',      'check (foto_url is null or foto_url like ''https://axsfjjhszjgjzlhesdti.supabase.co/storage/v1/object/public/fotos/%'')'),
    ('profesionales','prof_modalidades',      'check (modalidades <@ array[''presencial'',''online'',''domicilio'']::text[])'),
    ('profesionales','prof_poblaciones',      'check (poblaciones <@ array[''adultos'',''pediatria'',''geriatria'']::text[])'),
    ('profesionales','prof_idiomas_n',        'check (cardinality(idiomas) <= 15)'),
    ('profesionales_privados','priv_estado',  'check (estado in (''pendiente'',''verificado'',''rechazado'',''baja''))'),
    ('profesionales_privados','priv_len',     'check (char_length(num_colegiado) <= 40 and char_length(colegio) <= 120)'),
    ('profesionales_internos','int_len',      'check (contacto_directo is null or char_length(contacto_directo) <= 120)'),
    ('profesional_herramienta','her_nivel',   'check (nivel in (''habitual'',''poco''))'),
    ('centros','cen_visibilidad',             'check (visibilidad_direccion in (''ciudad'',''exacta'',''zona''))'),
    ('centros','cen_len',                     'check (char_length(coalesce(nombre,'''')) <= 120 and char_length(coalesce(direccion,'''')) <= 200 and char_length(ciudad) <= 80 and char_length(coalesce(web,'''')) <= 200 and char_length(coalesce(email,'''')) <= 120 and char_length(coalesce(telefono,'''')) <= 30)'),
    ('centros','cen_coords',                  'check ((latitud is null or latitud between 27 and 44.5) and (longitud is null or longitud between -18.5 and 4.5))'),
    ('consentimientos','con_tipo',            'check (tipo in (''directorio_publico'',''herramienta_interna'',''politica_privacidad''))')
  ) as t(tabla, nombre, def)
  loop
    execute format('alter table public.%I drop constraint if exists %I', c.tabla, c.nombre);
    execute format('alter table public.%I add constraint %I %s not valid', c.tabla, c.nombre, c.def);
  end loop;
end $$;

-- Máximo 5 centros por profesional.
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

create or replace function public.tocar_actualizado() returns trigger
language plpgsql set search_path = '' as $$
begin new.actualizado_en := now(); return new; end $$;
drop trigger if exists tocar_actualizado on public.profesionales;
create trigger tocar_actualizado before update on public.profesionales
  for each row execute function public.tocar_actualizado();

-- ---------- 3. Funciones auxiliares ------------------------------------

create or replace function public.es_admin() returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.admins where user_id = auth.uid());
$$;

create or replace function public.consiente(p uuid, t text) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.consentimientos
                 where profesional_id = p and tipo = t and not revocado);
$$;

create or replace function public.esta_verificado(p uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.profesionales_privados
                 where profesional_id = p and estado = 'verificado');
$$;

-- Miembro activo de la zona interna: verificado + acepta privacidad + participa.
create or replace function public.es_miembro_activo(p uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select public.esta_verificado(p)
     and public.consiente(p, 'politica_privacidad')
     and public.consiente(p, 'herramienta_interna');
$$;

-- Alta automática de la ficha cuando la administración invita a alguien.
create or replace function public.crear_ficha_profesional() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  insert into public.profesionales (id) values (new.id) on conflict do nothing;
  insert into public.profesionales_privados (profesional_id) values (new.id) on conflict do nothing;
  insert into public.profesionales_internos (profesional_id) values (new.id) on conflict do nothing;
  return new;
end $$;
drop trigger if exists crear_ficha_profesional on auth.users;
create trigger crear_ficha_profesional after insert on auth.users
  for each row execute function public.crear_ficha_profesional();

-- Cambiar el estado de un profesional (solo administración).
create or replace function public.cambiar_estado(p uuid, nuevo text, nota text default null) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if not public.es_admin() then raise exception 'No autorizado'; end if;
  update public.profesionales_privados
     set estado = nuevo,
         verificado_en = case when nuevo = 'verificado' then now() else verificado_en end,
         notas_admin = coalesce(nota, notas_admin)
   where profesional_id = p;
end $$;

-- ---------- 4. Seguridad: RLS y permisos --------------------------------

do $$
declare t text; p record;
begin
  foreach t in array array['profesionales','profesionales_privados','profesionales_internos',
    'patologias','herramientas','especialidades','profesional_patologia','profesional_herramienta',
    'profesional_deriva_de','profesional_equipo','centros','consentimientos','admins']
  loop
    execute format('alter table public.%I enable row level security', t);
    for p in select policyname from pg_policies where schemaname = 'public' and tablename = t loop
      execute format('drop policy %I on public.%I', p.policyname, t);
    end loop;
    execute format('revoke all on public.%I from anon, authenticated', t);
  end loop;
end $$;

-- Catálogos: lectura pública.
grant select on public.patologias, public.herramientas, public.especialidades to anon, authenticated;
create policy catalogo_lectura on public.patologias     for select using (true);
create policy catalogo_lectura on public.herramientas   for select using (true);
create policy catalogo_lectura on public.especialidades for select using (true);

-- Profesionales: cada uno ve y edita solo su ficha (sin poder tocar el id).
grant select on public.profesionales to authenticated;
grant update (nombre, apellidos, presentacion, otras_formaciones, foto_url, modalidades, poblaciones, idiomas)
  on public.profesionales to authenticated;
create policy propio_leer on public.profesionales for select to authenticated
  using (id = (select auth.uid()) or (select public.es_admin()));
create policy propio_editar on public.profesionales for update to authenticated
  using (id = (select auth.uid())) with check (id = (select auth.uid()));

-- Privados: el profesional NO puede cambiar su estado de verificación.
grant select on public.profesionales_privados to authenticated;
grant update (num_colegiado, colegio) on public.profesionales_privados to authenticated;
create policy propio_leer on public.profesionales_privados for select to authenticated
  using (profesional_id = (select auth.uid()) or (select public.es_admin()));
create policy propio_editar on public.profesionales_privados for update to authenticated
  using (profesional_id = (select auth.uid())) with check (profesional_id = (select auth.uid()));

-- Internos.
grant select, insert on public.profesionales_internos to authenticated;
-- profesional_id incluido porque el "upsert" lo reescribe; la política impide cambiarlo.
grant update (profesional_id, acepta_derivaciones, contacto_directo) on public.profesionales_internos to authenticated;
create policy propio_leer on public.profesionales_internos for select to authenticated
  using (profesional_id = (select auth.uid()));
create policy propio_crear on public.profesionales_internos for insert to authenticated
  with check (profesional_id = (select auth.uid()));
create policy propio_editar on public.profesionales_internos for update to authenticated
  using (profesional_id = (select auth.uid())) with check (profesional_id = (select auth.uid()));

-- Tablas de relación y centros: el profesional gestiona solo las suyas.
do $$
declare t text;
begin
  foreach t in array array['profesional_patologia','profesional_herramienta','profesional_deriva_de',
                           'profesional_equipo','centros']
  loop
    execute format('grant select, insert, update, delete on public.%I to authenticated', t);
    execute format('create policy propio_leer on public.%I for select to authenticated
      using (profesional_id = (select auth.uid()) or (select public.es_admin()))', t);
    execute format('create policy propio_crear on public.%I for insert to authenticated
      with check (profesional_id = (select auth.uid()))', t);
    execute format('create policy propio_editar on public.%I for update to authenticated
      using (profesional_id = (select auth.uid())) with check (profesional_id = (select auth.uid()))', t);
    execute format('create policy propio_borrar on public.%I for delete to authenticated
      using (profesional_id = (select auth.uid()))', t);
  end loop;
end $$;
grant usage on sequence public.centros_id_seq to authenticated;

-- Consentimientos: se pueden dar y revocar, pero no borrar ni "des-revocar".
grant select, insert (profesional_id, tipo, version_texto) on public.consentimientos to authenticated;
grant update (revocado, revocado_en) on public.consentimientos to authenticated;
grant usage on sequence public.consentimientos_id_seq to authenticated;
create policy propio_leer on public.consentimientos for select to authenticated
  using (profesional_id = (select auth.uid()) or (select public.es_admin()));
create policy propio_dar on public.consentimientos for insert to authenticated
  with check (profesional_id = (select auth.uid()));
create policy propio_revocar on public.consentimientos for update to authenticated
  using (profesional_id = (select auth.uid()) and not revocado)
  with check (profesional_id = (select auth.uid()) and revocado);

-- admins: nadie la lee desde la web (se usa a través de es_admin()).

revoke all on function public.cambiar_estado(uuid, text, text) from public, anon;
grant execute on function public.cambiar_estado(uuid, text, text) to authenticated;
revoke all on function public.crear_ficha_profesional() from public, anon, authenticated;

-- ---------- 5. Vistas (lo único que ve el público) ----------------------
-- Las vistas filtran filas y columnas: solo verificados con consentimiento,
-- y solo los datos de contacto que cada profesional ha marcado como visibles.

drop view if exists public.v_centros_publico;
drop view if exists public.v_profesionales_publico;
create view public.v_profesionales_publico as
select p.id, p.nombre, p.apellidos, p.presentacion, p.otras_formaciones, p.foto_url,
       p.modalidades, p.poblaciones, p.idiomas,
       coalesce((select array_agg(pa.nombre order by pa.nombre) from public.profesional_patologia pp
                 join public.patologias pa on pa.id = pp.patologia_id where pp.profesional_id = p.id), '{}') as patologias,
       coalesce((select array_agg(h.nombre order by h.nombre) from public.profesional_herramienta ph
                 join public.herramientas h on h.id = ph.herramienta_id where ph.profesional_id = p.id), '{}') as herramientas
from public.profesionales p
where public.esta_verificado(p.id)
  and public.consiente(p.id, 'directorio_publico')
  and public.consiente(p.id, 'politica_privacidad');

create view public.v_centros_publico as
select c.id, c.profesional_id, c.nombre, c.ciudad, c.provincia, c.visibilidad_direccion, c.es_principal,
       case when c.visibilidad_direccion = 'exacta' then c.direccion end     as direccion,
       case when c.visibilidad_direccion = 'exacta' then c.codigo_postal end as codigo_postal,
       case when c.mostrar_telefono then c.telefono end as telefono,
       case when c.mostrar_email    then c.email    end as email,
       case when c.mostrar_web      then c.web      end as web,
       -- "zona": coordenadas redondeadas a una rejilla de ~2 km para no revelar el domicilio.
       case when c.visibilidad_direccion = 'zona' then (round(c.latitud::numeric * 50) / 50)::double precision  else c.latitud  end as latitud,
       case when c.visibilidad_direccion = 'zona' then (round(c.longitud::numeric * 50) / 50)::double precision else c.longitud end as longitud
from public.centros c
where c.profesional_id in (select id from public.v_profesionales_publico);

-- Zona interna: solo miembros activos ven a otros miembros activos.
drop view if exists public.v_miembros;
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
where public.es_miembro_activo(p.id)
  and public.es_miembro_activo((select auth.uid()));

-- Administración: listado completo (devuelve 0 filas si no eres admin).
drop view if exists public.v_admin_profesionales;
create view public.v_admin_profesionales as
select p.id, p.nombre, p.apellidos, u.email, s.num_colegiado, s.colegio, s.estado, s.verificado_en, s.notas_admin,
       p.creado_en, p.actualizado_en,
       public.consiente(p.id, 'directorio_publico')  as en_directorio,
       public.consiente(p.id, 'herramienta_interna') as en_zona_interna,
       public.consiente(p.id, 'politica_privacidad') as acepta_privacidad,
       (select string_agg(distinct c.ciudad, ', ') from public.centros c where c.profesional_id = p.id) as ciudades
from public.profesionales p
join public.profesionales_privados s on s.profesional_id = p.id
join auth.users u on u.id = p.id
where public.es_admin();

revoke all on public.v_profesionales_publico, public.v_centros_publico, public.v_miembros, public.v_admin_profesionales
  from public, anon, authenticated;
grant select on public.v_profesionales_publico, public.v_centros_publico to anon, authenticated;
grant select on public.v_miembros, public.v_admin_profesionales to authenticated;

-- ---------- 6. Fotos (Storage) ------------------------------------------

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('fotos', 'fotos', true, 1048576, array['image/jpeg','image/png','image/webp'])
on conflict (id) do update set public = true, file_size_limit = 1048576,
  allowed_mime_types = array['image/jpeg','image/png','image/webp'];

drop policy if exists fotos_leer   on storage.objects;
drop policy if exists fotos_subir  on storage.objects;
drop policy if exists fotos_editar on storage.objects;
drop policy if exists fotos_borrar on storage.objects;
-- Ver solo tu carpeta (Storage lo necesita para reemplazar la foto con upsert).
create policy fotos_leer on storage.objects for select to authenticated
  using (bucket_id = 'fotos' and (storage.foldername(name))[1] = (select auth.uid())::text);
create policy fotos_subir on storage.objects for insert to authenticated
  with check (bucket_id = 'fotos' and (storage.foldername(name))[1] = (select auth.uid())::text);
create policy fotos_editar on storage.objects for update to authenticated
  using (bucket_id = 'fotos' and (storage.foldername(name))[1] = (select auth.uid())::text)
  with check (bucket_id = 'fotos' and (storage.foldername(name))[1] = (select auth.uid())::text);
create policy fotos_borrar on storage.objects for delete to authenticated
  using (bucket_id = 'fotos' and (storage.foldername(name))[1] = (select auth.uid())::text);
-- El bucket es público: las fotos se sirven por su URL, pero nadie puede listar las de otros.

-- ---------- 7. Catálogos iniciales (solo si están vacíos) ---------------

insert into public.patologias (nombre)
select x from unnest(array[
  'Trastornos temporomandibulares (TTM)','Dolor miofascial masticatorio','Artralgia de la ATM',
  'Desplazamiento discal','Bloqueo mandibular','Bruxismo','Cefalea atribuida a TTM','Cefalea tensional',
  'Migraña (abordaje complementario)','Dolor cervical asociado','Hipermovilidad / luxación de la ATM',
  'Postoperatorio de cirugía maxilofacial','Postoperatorio de cirugía ortognática','Neuralgia del trigémino (abordaje complementario)',
  'Acúfenos de origen somatosensorial','Dolor orofacial en el niño','Trastornos de la deglución y respiración oral'
]) x where not exists (select 1 from public.patologias);

insert into public.herramientas (nombre)
select x from unnest(array[
  'Ejercicio terapéutico','Terapia manual','Educación en dolor','Punción seca','Técnicas neuromodulatorias',
  'Control motor cervical','Imaginería motora / exposición gradual','Biofeedback','Telerrehabilitación'
]) x where not exists (select 1 from public.herramientas);

insert into public.especialidades (nombre)
select x from unnest(array[
  'Odontología','Cirugía maxilofacial','Ortodoncia','Neurología','Otorrinolaringología',
  'Medicina de familia','Unidad del dolor','Psicología','Logopedia','Fisioterapia'
]) x where not exists (select 1 from public.especialidades);
