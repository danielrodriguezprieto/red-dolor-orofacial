// Formulario "Solicitar invitación": guarda la solicitud en Supabase (tabla solicitudes).
// Solo la administración puede leerlas.
const form = $('#sol');
form?.addEventListener('submit', async e => {
  e.preventDefault();
  const m = $('#solmsg'), btn = $('#solbtn'), f = form.elements;
  const say = (t, err) => { m.textContent = t; m.className = err ? 'err' : 'ok'; };
  if (f.web.value) return say('Solicitud enviada. ¡Gracias!'); // bot
  if (!form.checkValidity()) { form.reportValidity(); return; }
  btn.disabled = true; say('Enviando…');
  const {error} = await db.from('solicitudes').insert({
    nombre: f.nombre.value.trim(), email: f.email.value.trim(), ciudad: f.ciudad.value.trim(),
    num_colegiado: f.num_colegiado.value.trim() || null, formacion: f.formacion.value.trim(), acepta_privacidad: f.acepta.checked
  });
  btn.disabled = false;
  if (!error) { form.reset(); return say('¡Solicitud enviada! La revisaremos y te escribiremos a tu email.'); }
  if (error.code === '23505') return say('Ya tenemos una solicitud tuya pendiente con ese email. Te escribiremos pronto.', true);
  if (/Demasiadas/.test(error.message)) return say('Ahora mismo recibimos demasiadas solicitudes. Inténtalo en una hora.', true);
  say('No se ha podido enviar. Revisa los datos o inténtalo más tarde.', true);
});
