// Directorio público: lee solo las vistas públicas (v_profesionales_publico, v_centros_publico).
const GROUPS = [
  {k: 'pat', t: 'Qué trata', field: 'patologias'},
  {k: 'pob', t: 'Población', field: 'poblaciones', opts: [['adultos', 'Adultos'], ['pediatria', 'Pediatría'], ['geriatria', 'Geriatría']]},
  {k: 'her', t: 'Herramientas', field: 'herramientas'},
  {k: 'mod', t: 'Modalidad', field: 'modalidades', opts: [['presencial', 'Presencial'], ['online', 'Online'], ['domicilio', 'A domicilio']]},
  {k: 'idi', t: 'Idioma', field: 'idiomas'}
];
const S = {profs: [], cen: {}, f: Object.fromEntries(GROUPS.map(g => [g.k, new Set()])), q: '', pos: null};
const labels = {};

const km = (a, b, c, d) => { const r = x => x * Math.PI / 180, h = Math.sin(r(c - a) / 2) ** 2 + Math.cos(r(a)) * Math.cos(r(c)) * Math.sin(r(d - b) / 2) ** 2; return 12742 * Math.asin(Math.sqrt(h)); };
const shuffle = a => { for (let i = a.length - 1; i > 0; i--) { const j = Math.random() * (i + 1) | 0; [a[i], a[j]] = [a[j], a[i]]; } return a; };
const debounce = (fn, ms) => { let t; return (...a) => { clearTimeout(t); t = setTimeout(() => fn(...a), ms); }; };

const map = L.map('map', {scrollWheelZoom: false}).setView([40.3, -3.7], 6);
L.tileLayer('https://tile.openstreetmap.org/{z}/{x}/{y}.png', {maxZoom: 18, attribution: '&copy; colaboradores de <a href="https://www.openstreetmap.org/copyright">OpenStreetMap</a>'}).addTo(map);
map.on('focus click', () => map.scrollWheelZoom.enable());
const layer = L.layerGroup().addTo(map);

async function init() {
  const [p, c, pa, he] = await Promise.all([
    db.from('v_profesionales_publico').select('*'),
    db.from('v_centros_publico').select('*'),
    db.from('patologias').select('nombre').order('nombre'),
    db.from('herramientas').select('nombre').order('nombre')
  ]);
  if (p.error || c.error) { $('#list').innerHTML = '<div class="empty">No se ha podido cargar el directorio. Inténtalo de nuevo en unos minutos.</div>'; return; }
  // Orden aleatorio: nadie aparece siempre primero.
  S.profs = shuffle(p.data);
  c.data.forEach(x => (S.cen[x.profesional_id] ||= []).push(x));
  // Solo mostramos filtros que tengan al menos un profesional.
  const used = f => new Set(S.profs.flatMap(x => x[f] || []));
  const up = used('patologias'), uh = used('herramientas');
  labels.pat = (pa.data || []).filter(x => up.has(x.nombre)).map(x => [x.nombre, x.nombre]);
  labels.her = (he.data || []).filter(x => uh.has(x.nombre)).map(x => [x.nombre, x.nombre]);
  labels.idi = [...used('idiomas')].sort((a, b) => a.localeCompare(b, 'es')).map(x => [x, x]);
  GROUPS.forEach(g => { if (g.opts) labels[g.k] = g.opts; });
  buildFilters(); render();
  const id = new URLSearchParams(location.hash.slice(1)).get('p');
  if (id) openFicha(id);
}

function buildFilters() {
  $('#filters').innerHTML = GROUPS.filter(g => labels[g.k].length).map(g =>
    `<div class="grp" role="group" aria-label="${g.t}"><b>${g.t}</b>${labels[g.k].map(([v, l]) => `<button class="chip" aria-pressed="false" data-k="${g.k}" data-v="${esc(v)}">${esc(l)}</button>`).join('')}</div>`).join('');
}
$('#filters').addEventListener('click', e => {
  const b = e.target.closest('.chip'); if (!b) return;
  const s = S.f[b.dataset.k], v = b.dataset.v;
  s.has(v) ? s.delete(v) : s.add(v);
  b.setAttribute('aria-pressed', s.has(v)); render();
});
$('#q').addEventListener('input', debounce(e => { S.q = norm(e.target.value); render(); }, 200));
$('#near').addEventListener('click', e => {
  const b = e.currentTarget;
  const set = on => { b.setAttribute('aria-pressed', on); b.classList.toggle('on', on); };
  if (S.pos) { S.pos = null; set(false); return render(); }
  if (!navigator.geolocation) return alert('Tu navegador no permite obtener la ubicación. Escribe tu ciudad.');
  // La ubicación se usa solo en tu navegador para ordenar por distancia; no se envía a ningún servidor.
  navigator.geolocation.getCurrentPosition(p => { S.pos = [p.coords.latitude, p.coords.longitude]; set(true); render(); },
    () => alert('No hemos podido obtener tu ubicación. Revisa el permiso del navegador o escribe tu ciudad.'), {maximumAge: 600000, timeout: 10000});
});

function matches(p) {
  for (const g of GROUPS) {
    const sel = S.f[g.k]; if (!sel.size) continue;
    const have = p[g.field] || [];
    if (![...sel].some(v => have.includes(v))) return false;
  }
  if (S.q) {
    const name = norm(p.nombre + ' ' + p.apellidos);
    const hit = name.includes(S.q) || (S.cen[p.id] || []).some(c => [c.ciudad, c.provincia, c.codigo_postal].some(x => norm(x).includes(S.q)));
    if (!hit) return false;
  }
  return true;
}
const mainCenter = p => { const c = S.cen[p.id] || []; return c.find(x => x.es_principal) || c[0]; };
const dist = p => { if (!S.pos) return null; const d = (S.cen[p.id] || []).filter(c => c.latitud != null).map(c => km(S.pos[0], S.pos[1], c.latitud, c.longitud)); return d.length ? Math.min(...d) : null; };
const fmtKm = d => d < 10 ? d.toFixed(1).replace('.', ',') : Math.round(d);

function render() {
  let res = S.profs.filter(matches);
  if (S.pos) res = res.map(p => [p, dist(p)]).sort((a, b) => (a[1] ?? 1e9) - (b[1] ?? 1e9)).map(x => x[0]);
  $('#count').textContent = res.length === 1 ? '1 profesional' : res.length + ' profesionales';
  $('#list').innerHTML = res.length ? res.map(card).join('') : S.profs.length
    ? '<div class="empty"><b>No hay profesionales con estos criterios.</b><br>Quita algún filtro o prueba con otra zona.</div>'
    : '<div class="empty"><b>Estamos incorporando a los primeros profesionales.</b><br>Vuelve pronto.</div>';
  drawMap(res);
}

function card(p) {
  const c = mainCenter(p) || {}, d = dist(p);
  const img = safeUrl(p.foto_url), ini = esc((p.nombre[0] || '') + (p.apellidos[0] || ''));
  const tel = telHref(c.telefono), web = safeUrl(c.web), n = (S.cen[p.id] || []).length;
  return `<article class="card" data-id="${esc(p.id)}" tabindex="0" aria-label="${esc(p.nombre + ' ' + p.apellidos)}, ver ficha">
    <div class="ph">${img ? `<img src="${esc(img)}" alt="" loading="lazy">` : ini}</div>
    <div><h2>${esc(p.nombre)} ${esc(p.apellidos)}</h2>
    <div class="sub">${esc([c.nombre, c.ciudad].filter(Boolean).join(' · '))}${n > 1 ? ` · ${n} centros` : ''}${d != null ? ` · a ${fmtKm(d)} km` : ''}</div>
    <div class="tags">${(p.patologias || []).slice(0, 4).map(t => `<span class="tag">${esc(t)}</span>`).join('')}</div>
    <div class="seal">✓ Miembro verificado de la red</div>
    <div class="acts">${tel ? `<a href="tel:${esc(tel)}">Llamar</a>` : ''}${c.email ? `<a href="mailto:${esc(c.email)}">Email</a>` : ''}${web ? `<a href="${esc(web)}" target="_blank" rel="noopener noreferrer">Web</a>` : ''}</div></div></article>`;
}
$('#list').addEventListener('click', e => { if (e.target.closest('a')) return; const a = e.target.closest('.card'); if (a) openFicha(a.dataset.id); });
$('#list').addEventListener('keydown', e => { if ((e.key === 'Enter' || e.key === ' ') && e.target.classList.contains('card')) { e.preventDefault(); openFicha(e.target.dataset.id); } });

function drawMap(res) {
  layer.clearLayers(); const pts = [];
  res.forEach(p => (S.cen[p.id] || []).forEach(c => {
    if (c.latitud == null) return;
    const ll = [c.latitud, c.longitud]; pts.push(ll);
    const m = c.visibilidad_direccion === 'zona'
      ? L.circle(ll, {radius: 2000, color: '#1d6b75', weight: 2, fillOpacity: .15})
      : L.marker(ll, {icon: L.divIcon({className: '', html: '<div class="dot"></div>', iconSize: [16, 16]}), title: p.nombre + ' ' + p.apellidos, alt: p.nombre + ' ' + p.apellidos});
    m.on('click', () => openFicha(p.id)).addTo(layer);
  }));
  if (pts.length) map.fitBounds(L.latLngBounds(pts).pad(.2), {maxZoom: 13});
}

const dlg = $('#dlg');
function list(t, a) { return a && a.length ? `<h3>${t}</h3><div>${a.map(x => `<span class="tag">${esc(x)}</span>`).join('')}</div>` : ''; }
function openFicha(id) {
  const p = S.profs.find(x => x.id === id); if (!p) return;
  const nice = (a, o) => (a || []).map(v => (o.find(y => y[0] === v) || [0, v])[1]);
  const cen = (S.cen[id] || []).sort((a, b) => b.es_principal - a.es_principal).map(c => {
    const w = safeUrl(c.web), t = telHref(c.telefono);
    const loc = c.visibilidad_direccion === 'exacta' ? [c.direccion, c.codigo_postal, c.ciudad, c.provincia]
      : c.visibilidad_direccion === 'zona' ? ['Zona de ' + c.ciudad, c.provincia, 'atiende a domicilio'] : [c.ciudad, c.provincia];
    return `<p><b>${esc(c.nombre || 'Centro')}</b><br>${esc(loc.filter(Boolean).join(', '))}
      ${t ? `<br>Tel. <a href="tel:${esc(t)}">${esc(c.telefono)}</a>` : ''}
      ${c.email ? `<br><a href="mailto:${esc(c.email)}">${esc(c.email)}</a>` : ''}
      ${w ? `<br><a href="${esc(w)}" target="_blank" rel="noopener noreferrer">${esc(w.replace(/^https?:\/\/(www\.)?/, '').replace(/\/$/, ''))}</a>` : ''}</p>`;
  }).join('');
  dlg.innerHTML = `<button class="btn x" id="dlg-x">Cerrar</button>
    <h2 id="dlg-t">${esc(p.nombre)} ${esc(p.apellidos)}</h2><div class="seal">✓ Miembro verificado de la ${RED}</div>
    ${p.presentacion ? `<p>${esc(p.presentacion)}</p>` : ''}
    ${list('Qué trata', p.patologias)}${list('Población', nice(p.poblaciones, labels.pob))}${list('Herramientas', p.herramientas)}
    ${list('Modalidad', nice(p.modalidades, labels.mod))}${list('Idiomas', p.idiomas)}
    ${p.otras_formaciones ? `<h3>Otras formaciones</h3><p>${esc(p.otras_formaciones)}</p>` : ''}
    <h3>Dónde atiende</h3>${cen || '<p>Sin centros publicados.</p>'}
    <p class="note">Datos facilitados por el profesional. La red verifica su colegiación, no la información de cada ficha.</p>`;
  $('#dlg-x').onclick = () => dlg.close();
  history.replaceState(null, '', '#p=' + encodeURIComponent(id));
  dlg.showModal();
}
dlg.addEventListener('close', () => history.replaceState(null, '', location.pathname + location.search));
dlg.addEventListener('click', e => { if (e.target === dlg) dlg.close(); });

init();
