-- =====================================================================
-- Avisos por email con Brevo (API transaccional)
--  1) A la administración, con cada solicitud nueva.
--  2) Al profesional, cuando se le añade a la lista de invitados.
--
-- Requisito: un secreto en Supabase Vault llamado "brevo_api_key" con la
-- clave API de Brevo (Brevo → SMTP & API → API Keys). Sin él, no se envía
-- nada y todo lo demás sigue funcionando.
-- Se puede ejecutar más de una vez.
-- =====================================================================
create extension if not exists pg_net;

-- Configuración de los avisos (no es secreta).
create table if not exists public.config_avisos (
  id          boolean primary key default true check (id),
  email_admin text not null,
  remitente   text not null,
  nombre_remitente text not null default 'Red de Dolor Orofacial',
  url_web     text not null
);
alter table public.config_avisos enable row level security;
revoke all on public.config_avisos from anon, authenticated;

-- Escapa texto para meterlo en HTML.
create or replace function public.html_esc(t text) returns text
language sql immutable set search_path = '' as $$
  select replace(replace(replace(replace(replace(coalesce(t, ''), '&', '&amp;'), '<', '&lt;'), '>', '&gt;'), '"', '&quot;'), '''', '&#39;');
$$;

-- Envía un email con Brevo. Nunca bloquea la operación que lo provoca.
create or replace function public.enviar_email(para text, para_nombre text, asunto text, cuerpo text) returns void
language plpgsql security definer set search_path = '' as $$
declare k text; c public.config_avisos;
begin
  select decrypted_secret into k from vault.decrypted_secrets where name = 'brevo_api_key' limit 1;
  select * into c from public.config_avisos limit 1;
  if k is null or c is null then return; end if;
  perform net.http_post(
    url := 'https://api.brevo.com/v3/smtp/email',
    headers := jsonb_build_object('api-key', k, 'content-type', 'application/json', 'accept', 'application/json'),
    body := jsonb_build_object(
      'sender', jsonb_build_object('name', c.nombre_remitente, 'email', c.remitente),
      'to', jsonb_build_array(jsonb_build_object('email', para, 'name', coalesce(nullif(para_nombre, ''), para))),
      'replyTo', jsonb_build_object('email', c.email_admin),
      'subject', asunto,
      'htmlContent', '<div style="font-family:Arial,Helvetica,sans-serif;max-width:560px;margin:0 auto;padding:24px;color:#16282c">'
        || '<h2 style="color:#144f57;font-size:20px;margin:0 0 16px">Red de Profesionales Especialistas en Dolor Orofacial</h2>'
        || cuerpo || '</div>'));
exception when others then
  raise warning 'No se pudo enviar el email: %', sqlerrm;
end $$;
revoke all on function public.enviar_email(text, text, text, text) from public, anon, authenticated;

-- 1) Aviso a la administración con cada solicitud nueva.
create or replace function public.avisar_solicitud() returns trigger
language plpgsql security definer set search_path = '' as $$
declare c public.config_avisos;
begin
  select * into c from public.config_avisos limit 1;
  if c is null then return new; end if;
  perform public.enviar_email(c.email_admin, 'Administración',
    'Nueva solicitud: ' || new.nombre || ' (' || new.ciudad || ')',
    '<p style="font-size:16px">Ha llegado una <b>nueva solicitud</b> para unirse a la red:</p>'
    || '<p style="font-size:15px;line-height:1.6"><b>' || public.html_esc(new.nombre) || '</b><br>'
    || public.html_esc(new.email) || '<br>' || public.html_esc(new.ciudad)
    || coalesce('<br>Nº colegiado: ' || public.html_esc(new.num_colegiado), '') || '</p>'
    || '<p style="font-size:15px;line-height:1.6;background:#e5f0ef;padding:12px;border-radius:8px">' || replace(public.html_esc(new.formacion), chr(10), '<br>') || '</p>'
    || '<p style="margin:24px 0"><a href="' || c.url_web || '/admin.html" style="display:inline-block;padding:12px 22px;background:#1d6b75;color:#fff;border-radius:8px;text-decoration:none;font-weight:bold">Revisar en Administración</a></p>');
  return new;
end $$;
drop trigger if exists avisar_solicitud on public.solicitudes;
create trigger avisar_solicitud after insert on public.solicitudes
  for each row execute function public.avisar_solicitud();

-- 2) Email de invitación al profesional.
create or replace function public.avisar_invitacion() returns trigger
language plpgsql security definer set search_path = '' as $$
declare c public.config_avisos; nom text := split_part(coalesce(nullif(trim(new.nombre), ''), ''), ' ', 1);
begin
  select * into c from public.config_avisos limit 1;
  if c is null then return new; end if;
  perform public.enviar_email(new.email, new.nombre,
    'Te invitamos a la Red de Dolor Orofacial',
    '<p style="font-size:16px;line-height:1.5">Hola' || case when nom <> '' then ' ' || public.html_esc(nom) else '' end || ':</p>'
    || '<p style="font-size:16px;line-height:1.5">Te invitamos a formar parte de la <b>Red de Profesionales Especialistas en Dolor Orofacial</b>, un directorio de fisioterapeutas especializados en ATM, bruxismo y dolor orofacial para que los pacientes nos encuentren y para derivarnos casos entre compañeros.</p>'
    || '<p style="font-size:16px;line-height:1.5">Es gratis y tú decides qué datos se publican.</p>'
    || '<p style="font-size:16px;line-height:1.5"><b>Cómo entrar:</b></p><ol style="font-size:16px;line-height:1.6">'
    || '<li>Pulsa el botón de abajo.</li><li>Escribe este email: <b>' || public.html_esc(new.email) || '</b> y pulsa «Enviarme el código».</li>'
    || '<li>Te llegará un email con un código de 6 cifras (mira también en spam). Escríbelo en la misma página y completa tu ficha con tu nº de colegiado.</li></ol>'
    || '<p style="margin:24px 0"><a href="' || c.url_web || '/panel.html" style="display:inline-block;padding:12px 22px;background:#1d6b75;color:#fff;border-radius:8px;text-decoration:none;font-weight:bold">Entrar en la red</a></p>'
    || '<p style="font-size:14px;color:#5d7074">Cuando completes tu ficha, verificaremos tu colegiación y aparecerás en el directorio. Si tienes cualquier duda, responde a este email.</p>');
  return new;
end $$;
drop trigger if exists avisar_invitacion on public.invitaciones;
create trigger avisar_invitacion after insert on public.invitaciones
  for each row execute function public.avisar_invitacion();
