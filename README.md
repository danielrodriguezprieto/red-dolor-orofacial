# Red de Profesionales Especialistas en Dolor Orofacial

Directorio público de fisioterapeutas especializados en dolor orofacial en España, con área privada para los profesionales. La red funciona **solo por invitación**.

## Estructura

| Ruta | Qué es |
|---|---|
| `public/index.html` | Directorio público con buscador, filtros y mapa |
| `public/pacientes.html` | Información para pacientes, basada en la evidencia |
| `public/panel.html` | Área de profesionales: ficha, centros, consentimientos y compañeros de la red |
| `public/admin.html` | Administración: verificar, rechazar o dar de baja a profesionales |
| `public/aviso-legal.html`, `privacidad.html`, `cookies.html` | Páginas legales (**hay que rellenar los datos marcados en amarillo**) |
| `public/js/` | JavaScript de cada página (`config.js` es común) |
| `public/vendor/`, `public/fonts/` | Leaflet, supabase-js y fuentes alojadas en la propia web (sin CDN ni Google Fonts) |
| `public/_headers` | Cabeceras de seguridad (CSP, etc.) para Cloudflare |
| `supabase/migracion_avisos_email.sql` | Emails automáticos con Brevo: aviso de cada solicitud y email de invitación. Necesita el secreto `brevo_api_key` en Supabase Vault. **Ya aplicada** |
| `supabase/migracion_solicitudes.sql` | Formulario «Solicitar invitación»: cualquiera envía, solo la administración lee. **Ya aplicada** |
| `supabase/migracion_seguridad.sql` | Seguridad (permisos, RLS), vistas públicas, zona interna y administración. **Ya aplicada** en el proyecto (dic. 2026) |
| `supabase/revisar.sql` | Consulta para revisar la seguridad actual de la base de datos |
| `wrangler.jsonc` | Despliegue en Cloudflare (sirve la carpeta `public/`) |

## Estado de Supabase (aplicado en diciembre de 2026)
- Migración `supabase/migracion_seguridad.sql` aplicada. Se puede volver a ejecutar sin problema (SQL Editor → Run).
- Administración: la cuenta de Daniel está en la tabla `admins`. Para añadir a otra persona: `insert into public.admins (user_id) select id from auth.users where email = 'EMAIL';`
- **Acceso solo por invitación**: lo garantiza el trigger `comprobar_invitacion`, que rechaza cualquier email que no esté en la tabla `invitaciones`. Por eso el registro de Supabase debe seguir **activado**: así es como entra un invitado la primera vez.
- Emails: SMTP de Brevo (`smtp-relay.brevo.com`, puerto 587). Plantillas en español en `supabase/plantillas-email/`.
- En el plan gratuito, el proyecto **se pausa tras 7 días sin actividad**. Si la web deja de mostrar profesionales, entra en Supabase y pulsa *Restore project*.

## Web (Cloudflare)
- `wrangler.jsonc` está en la raíz del repositorio. Si tu proyecto de Cloudflare tenía como directorio raíz `public/`, cámbialo a `/`.
- Si usas un dominio propio, no hace falta cambiar nada en `_headers`.

## Páginas legales
- Sin NIF ni domicilio por decisión del titular. Si la red empieza a cobrar cuotas o a tener actividad económica, la LSSI (art. 10) obliga a añadirlos en `aviso-legal.html`.

## Día a día

**Invitar a alguien:** en `admin.html`, añade su nombre y email. Después, envíale la dirección de `panel.html`: entra con ese email, recibe un código de 6 cifras por email (o un enlace) y se le crea automáticamente una ficha en estado `pendiente`.

**Verificar:** entra en `admin.html`, comprueba el nº de colegiado en la ventanilla única de su colegio y pulsa *Verificar*.

**Qué es público:** una ficha solo aparece en el directorio si está **verificada** y la persona ha aceptado **la privacidad y aparecer en el directorio**. El nº de colegiado nunca se publica. Teléfono, email y web solo se muestran si la persona lo ha marcado. En la opción «zona aproximada», las coordenadas se redondean a unos 2 km.

**Si cambias la política de privacidad:** sube `VERSION` en `public/js/panel.js` y la versión al pie de `privacidad.html`.

## Seguridad: qué garantiza la base de datos
Se ha probado con PostgreSQL 16 en una réplica y después se ha comprobado en el proyecto real:
- Un profesional solo puede leer y modificar sus propios datos. No puede cambiar su estado de verificación.
- Los visitantes anónimos solo pueden **leer** las vistas públicas y los catálogos. Antes podían modificar fichas publicadas a través de la vista: ya está corregido.
- Solo la administración ve y gestiona las invitaciones.
- La zona interna (`v_miembros`) solo devuelve datos a miembros activos.
- Los consentimientos no se pueden borrar ni «des-revocar», para que quede constancia.
- Las fotos solo se pueden subir a la propia carpeta, con un máximo de 1 MB y solo en JPG, PNG o WebP. Ya no se puede listar las fotos de otros. `foto_url` solo admite fotos del propio almacenamiento.
