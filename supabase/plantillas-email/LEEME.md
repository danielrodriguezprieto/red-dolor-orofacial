# Emails de acceso en español

Supabase → Authentication → Emails → Templates. Copia en cada plantilla:

| Plantilla de Supabase | Asunto | Cuerpo (Source) |
|---|---|---|
| **Confirm signup** (primera vez que entra un invitado) | `Bienvenida a la Red de Dolor Orofacial` | `confirm-signup.html` |
| **Magic Link** (siguientes accesos) | `Tu enlace de acceso · Red de Dolor Orofacial` | `magic-link.html` |

Solo se pueden editar después de configurar un SMTP propio (Brevo).
