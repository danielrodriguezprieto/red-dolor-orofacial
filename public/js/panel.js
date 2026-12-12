// Área de profesionales. Toda la seguridad la imponen las políticas RLS de Supabase;
// este código solo puede leer y modificar los datos del profesional que ha iniciado sesión.
const VERSION = 'v2-2026-12';
const PROV = ['Álava','Albacete','Alicante','Almería','Asturias','Ávila','Badajoz','Baleares','Barcelona','Burgos','Cáceres','Cádiz','Cantabria','Castellón','Ceuta','Ciudad Real','Córdoba','A Coruña','Cuenca','Girona','Granada','Guadalajara','Guipúzcoa','Huelva','Huesca','Jaén','León','Lleida','Lugo','Madrid','Málaga','Melilla','Murcia','Navarra','Ourense','Palencia','Las Palmas','Pontevedra','La Rioja','Salamanca','Santa Cruz de Tenerife','Segovia','Sevilla','Soria','Tarragona','Teruel','Toledo','Valencia','Valladolid','Vizcaya','Zamora','Zaragoza'];
const COLEGIOS = ['Andalucía','Aragón','Asturias','Illes Balears','Canarias','Cantabria','Castilla-La Mancha','Castilla y León','Catalunya','Comunidad Valenciana','Extremadura','Galicia','La Rioja','Comunidad de Madrid','Región de Murcia','Navarra','País Vasco'].map(x => 'Colegio de Fisioterapeutas de ' + x);
const IDI = ['Español','Inglés','Francés','Alemán','Italiano','Portugués','Catalán','Euskera','Gallego'];
const POB = [['adultos','Adultos'],['pediatria','Pediatría'],['geriatria','Geriatría']];
const MOD = [['presencial','Presencial'],['online','Online'],['domicilio','A domicilio']];
const VIS = [['ciudad','Solo ciudad y provincia'],['exacta','Dirección exacta'],['zona','Solo zona aproximada (atiendo a domicilio)']];
const MAX_CENTROS = 5;
let uid = null, cat = {}, estado = 'pendiente', started = false;

const ok = async q => { const {data, error} = await q; if (error) throw error; return data; };
const ck = (n, o) => o.map(([v, l]) => `<label class="ck"><input type="checkbox" name="${n}" value="${esc(v)}"> ${esc(l)}</label>`).join('');
const getC = n => [...document.querySelectorAll(`input[name="${n}"]:checked`)].map(x => x.value);
const setC = (n, a) => document.querySelectorAll(`input[name="${n}"]`).forEach(x => x.checked = (a || []).map(String).includes(x.value));
function msg(t, err) { const m = $('#msg'); m.textContent = t; m.className = err ? 'err' : ''; m.style.display = 'block'; }
// Traduce los errores técnicos más habituales a algo comprensible.
function human(err) {
  const m = String(err?.message || err);
  if (/JWT|session|token/i.test(m)) return 'Tu sesión ha caducado. Vuelve a entrar con un nuevo enlace.';
  if (/Máximo 5 centros/.test(m)) return 'Puedes tener como máximo 5 centros.';
  if (/check constraint/i.test(m)) return 'Algún dato no es válido (revisa la longitud de los textos).';
  if (/Failed to fetch|NetworkError/i.test(m)) return 'No hay conexión. Revisa tu internet e inténtalo de nuevo.';
  return m;
}

/* ---------- Acceso (solo invitados: la base de datos rechaza emails que no están en "invitaciones") ---------- */
$('#lf').addEventListener('submit', async e => {
  e.preventDefault();
  const b = e.submitter; b.disabled = true;
  const {error} = await db.auth.signInWithOtp({email: $('#em').value.trim(), options: {emailRedirectTo: location.origin + location.pathname}});
  b.disabled = false;
  if (error && error.status === 429) { $('#lm').textContent = 'Has pedido demasiados códigos. Espera unos minutos e inténtalo de nuevo.'; return; }
  // Mismo mensaje exista o no el email, para no revelar quién es miembro.
  $('#lm').textContent = 'Si tu email está en la lista de invitados, recibirás un código en unos minutos. Revisa también la carpeta de spam.';
  $('#lf').classList.add('hide'); $('#cf').classList.remove('hide'); $('#cod').focus();
});
$('#cf').addEventListener('submit', async e => {
  e.preventDefault();
  const b = e.submitter; b.disabled = true;
  const {error} = await db.auth.verifyOtp({email: $('#em').value.trim(), token: $('#cod').value.replace(/\D/g, ''), type: 'email'});
  b.disabled = false;
  if (error) $('#lm').textContent = /expired|invalid/i.test(error.message) ? 'El código no es correcto o ha caducado. Revísalo o pide uno nuevo.' : 'No se ha podido entrar: ' + error.message;
});
$('#otro').addEventListener('click', () => { $('#cf').classList.add('hide'); $('#lf').classList.remove('hide'); $('#lm').textContent = ''; $('#cod').value = ''; });
$('#out').addEventListener('click', async () => { await db.auth.signOut(); location.replace(location.pathname); });
db.auth.onAuthStateChange((ev, s) => { if (s?.user && !started) { uid = s.user.id; start(); } });

async function start() {
  started = true;
  $('#login').classList.add('hide'); $('#app').classList.remove('hide'); $('#out').classList.remove('hide');
  if (location.hash.includes('access_token')) history.replaceState(null, '', location.pathname);
  try {
    const [pa, he, es] = await Promise.all(['patologias', 'herramientas', 'especialidades'].map(t => ok(db.from(t).select('*').order('nombre'))));
    cat = {pa, he, es};
    $('#mod').innerHTML = ck('mod', MOD); $('#pob').innerHTML = ck('pob', POB); $('#idi').innerHTML = ck('idi', IDI.map(x => [x, x]));
    $('#pat').innerHTML = ck('pat', pa.map(x => [x.id, x.nombre]));
    $('#dd').innerHTML = ck('dd', es.map(x => [x.id, x.nombre])); $('#eq').innerHTML = ck('eq', es.map(x => [x.id, x.nombre]));
    $('#her').innerHTML = he.map(x => `<div class="tool"><label><input type="checkbox" name="her" value="${x.id}"> ${esc(x.nombre)}</label><select data-h="${x.id}" aria-label="Frecuencia de uso de ${esc(x.nombre)}"><option value="habitual">Habitual</option><option value="poco">Uso poco</option></select></div>`).join('');
    $('#colegios').innerHTML = COLEGIOS.map(c => `<option value="${esc(c)}">`).join('');
    await load();
    db.rpc('es_admin').then(({data}) => { if (data) $('#admlink').classList.remove('hide'); });
  } catch (err) { msg('No se han podido cargar tus datos: ' + human(err), true); }
}

async function load() {
  const q = (t, c) => db.from(t).select('*').eq(c, uid);
  const [p, pr, int, pp, ph, dd, eq, ce, co] = await Promise.all([db.from('profesionales').select('*').eq('id', uid).single(), q('profesionales_privados', 'profesional_id').single(), q('profesionales_internos', 'profesional_id').maybeSingle(), q('profesional_patologia', 'profesional_id'), q('profesional_herramienta', 'profesional_id'), q('profesional_deriva_de', 'profesional_id'), q('profesional_equipo', 'profesional_id'), q('centros', 'profesional_id').order('id'), q('consentimientos', 'profesional_id')]);
  [p, pr, int, pp, ph, dd, eq, ce, co].forEach(r => { if (r.error) throw r.error; });
  const P = p.data; estado = pr.data.estado;
  $('#nombre').value = P.nombre; $('#apellidos').value = P.apellidos; $('#presentacion').value = P.presentacion || ''; $('#otras').value = P.otras_formaciones || '';
  $('#colegiado').value = pr.data.num_colegiado; $('#colegio').value = pr.data.colegio;
  showFoto(P.foto_url);
  setC('mod', P.modalidades); setC('pob', P.poblaciones); setC('idi', P.idiomas);
  $('#idiotros').value = (P.idiomas || []).filter(x => !IDI.includes(x)).join(', ');
  setC('pat', pp.data.map(x => x.patologia_id)); setC('dd', dd.data.map(x => x.especialidad_id)); setC('eq', eq.data.map(x => x.especialidad_id));
  setC('her', ph.data.map(x => x.herramienta_id)); ph.data.forEach(x => { const s = document.querySelector(`[data-h="${x.herramienta_id}"]`); if (s) s.value = x.nivel; });
  $('#deriv').checked = !!int.data?.acepta_derivaciones; $('#contacto').value = int.data?.contacto_directo || '';
  $('#centros').innerHTML = ''; (ce.data.length ? ce.data : [{es_principal: true}]).forEach(addCentro);
  const act = t => co.data.some(x => x.tipo === t && !x.revocado);
  $('#c_pub').checked = act('directorio_publico'); $('#c_int').checked = act('herramienta_interna'); $('#c_pol').checked = act('politica_privacidad');
  const B = {
    pendiente: 'Tu perfil está <b>pendiente de verificación</b>. Completa tus datos (sobre todo el nº de colegiado) y guarda: no será visible hasta que la administración lo apruebe.',
    verificado: act('directorio_publico') && act('politica_privacidad') ? 'Tu perfil está <b>verificado</b> y aparece en el directorio público.' : 'Tu perfil está <b>verificado</b>, pero <b>no aparece</b> en el directorio porque no has dado el consentimiento público.',
    rechazado: 'Tu perfil no ha sido aprobado. Contacta con la administración de la red.',
    baja: 'Tu perfil está de baja.'
  };
  $('#banner').innerHTML = B[estado] || '';
  const publico = estado === 'verificado' && act('directorio_publico') && act('politica_privacidad');
  $('#verficha').classList.toggle('hide', !publico); $('#verficha').href = './#p=' + uid;
  loadRed(estado === 'verificado' && act('herramienta_interna') && act('politica_privacidad'));
}

/* ---------- Compañeros de la red (zona interna) ---------- */
let red = [];
async function loadRed(activo) {
  $('#red').classList.toggle('hide', !activo); if (!activo) return;
  const {data, error} = await db.from('v_miembros').select('*').order('apellidos');
  if (error) return; red = data.filter(m => m.id !== uid); drawRed();
}
function drawRed() {
  const q = norm($('#redq').value);
  const r = red.filter(m => !q || norm([m.nombre, m.apellidos, m.ciudades, ...(m.patologias || [])].join(' ')).includes(q));
  $('#redlist').innerHTML = r.length ? r.map(m => {
    const img = safeUrl(m.foto_url);
    return `<div class="mem">${img ? `<img src="${esc(img)}" alt="">` : `<span class="ini">${esc((m.nombre[0] || '') + (m.apellidos[0] || ''))}</span>`}
      <div><b>${esc(m.nombre)} ${esc(m.apellidos)}</b> <span class="note">${esc(m.ciudades || '')}</span><br>
      ${m.acepta_derivaciones ? '<span class="tag">Acepta derivaciones</span>' : ''}${(m.patologias || []).slice(0, 5).map(t => `<span class="tag">${esc(t)}</span>`).join('')}
      ${m.equipo?.length ? `<div class="note">Trabaja en equipo con: ${esc(m.equipo.join(', '))}</div>` : ''}
      ${m.contacto_directo ? `<div>Contacto: ${esc(m.contacto_directo)}</div>` : ''}</div></div>`;
  }).join('') : '<p class="note">Todavía no hay otros compañeros en la zona interna.</p>';
}
$('#redq').addEventListener('input', drawRed);

/* ---------- Centros ---------- */
const addrKey = c => [c.direccion, c.codigo_postal, c.ciudad, c.provincia, c.visibilidad_direccion].map(x => norm(x)).join('|');
function addCentro(c = {}) {
  if (document.querySelectorAll('.centro').length >= MAX_CENTROS) return msg(`Puedes tener como máximo ${MAX_CENTROS} centros.`, true);
  const d = document.createElement('div'); d.className = 'centro';
  const f = (k, t, req, extra = '') => `<label>${t}${req ? ' *' : ''}<input data-f="${k}" ${req ? 'required' : ''} ${extra}></label>`;
  d.innerHTML = `<div class="row">${f('nombre', 'Nombre del centro', 0, 'maxlength="120"')}${f('direccion', 'Dirección', 0, 'maxlength="200" autocomplete="street-address"')}</div>
    <div class="row">${f('codigo_postal', 'Código postal', 0, 'inputmode="numeric" pattern="[0-9]{5}" maxlength="5" title="5 dígitos"')}${f('ciudad', 'Ciudad', 1, 'maxlength="80"')}<label>Provincia *<select data-f="provincia" required><option value="">Elige…</option>${PROV.map(p => `<option>${esc(p)}</option>`).join('')}</select></label></div>
    <label>Ubicación que se muestra al público<select data-f="visibilidad_direccion">${VIS.map(([v, l]) => `<option value="${v}">${l}</option>`).join('')}</select></label>
    <div class="row">${f('telefono', 'Teléfono', 0, 'type="tel" maxlength="30"')}${f('email', 'Email del centro', 0, 'type="email" maxlength="120"')}${f('web', 'Web', 0, 'maxlength="200" placeholder="www.ejemplo.es"')}</div>
    <label class="ck"><input type="checkbox" data-f="mostrar_telefono"> Mostrar teléfono</label><label class="ck"><input type="checkbox" data-f="mostrar_email"> Mostrar email</label><label class="ck"><input type="checkbox" data-f="mostrar_web"> Mostrar web</label><br>
    <label class="ck"><input type="radio" name="princ"> Centro principal</label> <button type="button" class="link rm">Quitar este centro</button>`;
  d.querySelectorAll('[data-f]').forEach(el => { const k = el.dataset.f; if (el.type === 'checkbox') el.checked = !!c[k]; else el.value = c[k] ?? (k === 'visibilidad_direccion' ? 'ciudad' : ''); });
  d.querySelector('[name=princ]').checked = !!c.es_principal;
  // Guardamos la posición ya calculada para no volver a geolocalizar si la dirección no cambia.
  if (c.latitud != null) { d.dataset.lat = c.latitud; d.dataset.lon = c.longitud; d.dataset.key = addrKey(c); }
  d.querySelector('.rm').onclick = () => { if (document.querySelectorAll('.centro').length > 1) d.remove(); };
  $('#centros').appendChild(d);
}
$('#addc').onclick = () => addCentro({});
const wait = ms => new Promise(r => setTimeout(r, ms));
async function geo(q) {
  // Nominatim (OpenStreetMap): máx. 1 petición por segundo.
  try { const j = await (await fetch('https://nominatim.openstreetmap.org/search?format=json&limit=1&countrycodes=es&accept-language=es&q=' + encodeURIComponent(q))).json(); return j[0] ? [+j[0].lat, +j[0].lon] : null; } catch { return null; }
}
async function readCentros() {
  const out = [], bl = [...document.querySelectorAll('.centro')]; let warn = false, calls = 0;
  for (const d of bl) {
    const c = {profesional_id: uid};
    d.querySelectorAll('[data-f]').forEach(el => { c[el.dataset.f] = el.type === 'checkbox' ? el.checked : (el.value.trim() || null); });
    c.es_principal = d.querySelector('[name=princ]').checked;
    if (d.dataset.key === addrKey(c)) { c.latitud = +d.dataset.lat; c.longitud = +d.dataset.lon; out.push(c); continue; }
    const city = `${c.ciudad}, ${c.provincia}, España`;
    const q = c.visibilidad_direccion === 'ciudad' ? city : `${c.direccion || ''} ${c.codigo_postal || ''} ${city}`;
    if (calls++) await wait(1100);
    let g = await geo(q);
    if (!g && q !== city) { await wait(1100); g = await geo(city); }
    if (g) [c.latitud, c.longitud] = g; else { warn = true; c.latitud = c.longitud = null; }
    out.push(c);
  }
  if (!out.some(c => c.es_principal)) out[0].es_principal = true;
  return {out, warn};
}

/* ---------- Foto ---------- */
function showFoto(u) { const s = safeUrl(u); if (s) $('#foto').src = s; else $('#foto').removeAttribute('src'); $('#fotodel').classList.toggle('hide', !s); }
$('#fotoin').addEventListener('change', async e => {
  const f = e.target.files[0]; if (!f) return;
  try {
    msg('Subiendo foto…');
    let bmp; try { bmp = await createImageBitmap(f); } catch { throw new Error('No podemos leer esa imagen. Usa una foto JPG o PNG.'); }
    const k = Math.min(1, 480 / Math.max(bmp.width, bmp.height));
    const cv = document.createElement('canvas'); cv.width = Math.round(bmp.width * k); cv.height = Math.round(bmp.height * k); cv.getContext('2d').drawImage(bmp, 0, 0, cv.width, cv.height);
    const blob = await new Promise(r => cv.toBlob(r, 'image/jpeg', .85));
    const path = `${uid}/foto.jpg`;
    const up = await db.storage.from('fotos').upload(path, blob, {upsert: true, contentType: 'image/jpeg'}); if (up.error) throw up.error;
    const u = db.storage.from('fotos').getPublicUrl(path).data.publicUrl + '?t=' + Date.now();
    await ok(db.from('profesionales').update({foto_url: u}).eq('id', uid));
    showFoto(u); msg('Foto actualizada ✓');
  } catch (err) { msg('No se ha podido subir la foto: ' + human(err), true); }
  e.target.value = '';
});
$('#fotodel').addEventListener('click', async () => {
  try { await ok(db.from('profesionales').update({foto_url: null}).eq('id', uid)); await db.storage.from('fotos').remove([`${uid}/foto.jpg`]); showFoto(null); msg('Foto eliminada ✓'); }
  catch (err) { msg('No se ha podido quitar la foto: ' + human(err), true); }
});

/* ---------- Guardar ---------- */
// Sustituye las filas del profesional en una tabla. Si la inserción falla, restaura las anteriores.
async function replace(t, rows) {
  const old = await ok(db.from(t).select('*').eq('profesional_id', uid));
  await ok(db.from(t).delete().eq('profesional_id', uid));
  if (!rows.length) return;
  try { await ok(db.from(t).insert(rows.map(r => ({profesional_id: uid, ...r})))); }
  catch (err) { if (old.length) await db.from(t).insert(old.map(({id, ...r}) => r)); throw err; }
}
async function consents() {
  const want = {directorio_publico: $('#c_pub').checked, herramienta_interna: $('#c_int').checked, politica_privacidad: $('#c_pol').checked};
  const cur = await ok(db.from('consentimientos').select('*').eq('profesional_id', uid));
  for (const [t, v] of Object.entries(want)) {
    const act = cur.some(x => x.tipo === t && !x.revocado);
    if (v && !act) await ok(db.from('consentimientos').insert({profesional_id: uid, tipo: t, version_texto: VERSION}));
    if (!v && act) await ok(db.from('consentimientos').update({revocado: true, revocado_en: new Date().toISOString()}).eq('profesional_id', uid).eq('tipo', t).eq('revocado', false));
  }
}
let saving = false;
$('#app').addEventListener('submit', async e => {
  e.preventDefault();
  if (saving) return;
  if (!$('#c_pol').checked) return msg('Para guardar debes aceptar la política de privacidad.', true);
  saving = true; $('#save').disabled = true;
  try {
    msg('Guardando… (situar los centros en el mapa puede tardar unos segundos)');
    const {out, warn} = await readCentros();
    const idi = [...new Set([...getC('idi'), ...$('#idiotros').value.split(',').map(x => x.trim()).filter(Boolean)])].slice(0, 15);
    await ok(db.from('profesionales').update({nombre: $('#nombre').value.trim(), apellidos: $('#apellidos').value.trim(), presentacion: $('#presentacion').value.trim() || null, otras_formaciones: $('#otras').value.trim() || null, modalidades: getC('mod'), poblaciones: getC('pob'), idiomas: idi}).eq('id', uid));
    await ok(db.from('profesionales_privados').update({num_colegiado: $('#colegiado').value.trim(), colegio: $('#colegio').value.trim()}).eq('profesional_id', uid));
    await ok(db.from('profesionales_internos').upsert({profesional_id: uid, acepta_derivaciones: $('#deriv').checked, contacto_directo: $('#contacto').value.trim() || null}));
    await replace('profesional_patologia', getC('pat').map(id => ({patologia_id: +id})));
    await replace('profesional_herramienta', getC('her').map(id => ({herramienta_id: +id, nivel: document.querySelector(`[data-h="${id}"]`).value})));
    await replace('profesional_deriva_de', getC('dd').map(id => ({especialidad_id: +id})));
    await replace('profesional_equipo', getC('eq').map(id => ({especialidad_id: +id})));
    await replace('centros', out);
    await consents();
    await load();
    msg(warn ? 'Guardado ✓. No hemos podido situar alguno de tus centros en el mapa; revisa la dirección.' : 'Guardado ✓');
  } catch (err) { msg('Error al guardar: ' + human(err), true); }
  finally { saving = false; $('#save').disabled = false; }
});
$('#retirar').addEventListener('click', async () => {
  if (!confirm('Se retirarán tus consentimientos y dejarás de aparecer en el directorio y en la zona interna. ¿Continuar?')) return;
  try { $('#c_pub').checked = $('#c_int').checked = false; await consents(); await load(); msg(`Ya no apareces en el directorio. Para borrar tus datos por completo, escribe a ${CONTACTO}.`); }
  catch (err) { msg('Error: ' + human(err), true); }
});
