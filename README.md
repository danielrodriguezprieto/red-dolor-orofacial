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
| `supabase/schema.sql` | Tablas, seguridad (RLS), vistas públicas y almacenamiento de fotos |
| `supabase/revisar.sql` | Consulta para revisar la seguridad actual de la base de datos |
| `wrangler.jsonc` | Despliegue en Cloudflare (sirve la carpeta `public/`) |

## Puesta en marcha (una sola vez)

### 1. Base de datos (Supabase)
1. Haz una copia de seguridad si ya tienes datos (Database → Backups).
2. SQL Editor → pega `supabase/schema.sql` → **Run**. Puedes volver a ejecutarlo sin problema.
3. Hazte administrador. Busca tu id en Authentication → Users y ejecuta:
   ```sql
   insert into public.admins (user_id) values ('TU-UUID');
   ```

### 2. Acceso solo por invitación (Supabase → Authentication)
- **Sign In / Providers → desactiva "Allow new users to sign up"**. Imprescindible: sin esto, cualquiera podría crearse una cuenta.
- **URL Configuration**: en *Site URL* pon `https://TU-DOMINIO/panel.html` y añade la misma URL en *Redirect URLs*.
- **Emails**: traduce al español las plantillas *Invite user* y *Magic Link*. Para producción, configura tu propio SMTP: el de Supabase tiene un límite muy bajo de envíos por hora.

### 3. Web (Cloudflare)
- `wrangler.jsonc` está en la raíz del repositorio. Si tu proyecto de Cloudflare tenía como directorio raíz `public/`, cámbialo a `/`.
- Si usas un dominio propio, no hace falta cambiar nada en `_headers`.

### 4. Textos pendientes
- Datos del titular en las páginas legales (resaltados en amarillo).
- `CONTACTO` en `public/js/config.js`.
- Región de tu proyecto Supabase en `privacidad.html` (Settings → General).

## Día a día

**Invitar a alguien:** Supabase → Authentication → Users → *Add user → Send invitation*. Al aceptar la invitación, se le crea automáticamente una ficha en estado `pendiente`.

**Verificar:** entra en `admin.html`, comprueba el nº de colegiado en la ventanilla única de su colegio y pulsa *Verificar*.

**Qué es público:** una ficha solo aparece en el directorio si está **verificada** y la persona ha aceptado **la privacidad y aparecer en el directorio**. El nº de colegiado nunca se publica. Teléfono, email y web solo se muestran si la persona lo ha marcado. En la opción «zona aproximada», las coordenadas se redondean a unos 2 km.

**Si cambias la política de privacidad:** sube `VERSION` en `public/js/panel.js` y la versión al pie de `privacidad.html`.

## Seguridad: qué garantiza la base de datos
Se ha probado con PostgreSQL 16:
- Un profesional solo puede leer y modificar sus propios datos. No puede cambiar su estado de verificación.
- Los visitantes anónimos solo pueden leer las vistas públicas y los catálogos.
- La zona interna (`v_miembros`) solo devuelve datos a miembros activos.
- Los consentimientos no se pueden borrar ni «des-revocar», para que quede constancia.
- Las fotos solo se pueden subir a la propia carpeta, con un máximo de 1 MB y solo en JPG, PNG o WebP. `foto_url` solo admite fotos del propio almacenamiento.
