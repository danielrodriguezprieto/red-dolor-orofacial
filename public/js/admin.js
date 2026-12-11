// Administración. La vista v_admin_profesionales y la función cambiar_estado
// solo funcionan si tu usuario está en la tabla "admins" (lo comprueba la base de datos).
let rows = [];
const fecha = d => d ? new Date(d).toLocaleDateString('es-ES') : '';

async function init() {
  const {data: {session}} = await db.auth.getSession();
  const {data: admin} = session ? await db.rpc('es_admin') : {data: false};
  if (!admin) return $('#no').classList.remove('hide');
  $('#ok').classList.remove('hide');
  $('#panelurl').textContent = location.origin + '/panel.html';
  await Promise.all([load(), loadInv(), loadSol()]);
}
async function load() {
  const {data, error} = await db.from('v_admin_profesionales').select('*').order('creado_en', {ascending: false});
  if (error) return alert('Error: ' + error.message);
  rows = data; draw();
}
function draw() {
  const e = $('#fe').value, q = norm($('#fq').value);
  const r = rows.filter(x => (!e || x.estado === e) && (!q || norm([x.nombre, x.apellidos, x.email, x.colegio, x.num_colegiado, x.ciudades].join(' ')).includes(q)));
  $('#cnt').textContent = `${r.length} de ${rows.length} · ${rows.filter(x => x.estado === 'pendiente').length} pendientes`;
  const yes = (b, t) => b ? `<div>✓ ${t}</div>` : `<div class="note">✗ ${t}</div>`;
  $('#tb').innerHTML = r.map(x => `<tr>
    <td><b>${esc(x.nombre || '(sin nombre)')} ${esc(x.apellidos)}</b><br><span class="note">${esc(x.email)}<br>${esc(x.ciudades || '')}</span></td>
    <td>${esc(x.num_colegiado) || '<span class="note">sin nº</span>'}<br><span class="note">${esc(x.colegio)}</span></td>
    <td><span class="est ${esc(x.estado)}">${esc(x.estado)}</span><br><span class="note">${x.verificado_en ? 'desde ' + fecha(x.verificado_en) : 'alta ' + fecha(x.creado_en)}</span>${x.notas_admin ? `<div class="note">${esc(x.notas_admin)}</div>` : ''}</td>
    <td>${yes(x.acepta_privacidad, 'Privacidad')}${yes(x.en_directorio, 'Directorio')}${yes(x.en_zona_interna, 'Zona interna')}</td>
    <td class="acts">${['verificado', 'rechazado', 'baja', 'pendiente'].filter(s => s !== x.estado).map(s => `<button class="btn" data-id="${esc(x.id)}" data-s="${s}">${{verificado: 'Verificar', rechazado: 'Rechazar', baja: 'Dar de baja', pendiente: 'Volver a pendiente'}[s]}</button>`).join('')}</td></tr>`).join('');
}
$('#tb').addEventListener('click', async e => {
  const b = e.target.closest('button'); if (!b) return;
  const x = rows.find(r => r.id === b.dataset.id);
  if (b.dataset.s === 'verificado' && !x.num_colegiado) return alert('No ha indicado su nº de colegiado todavía.');
  const nota = prompt(`¿${b.textContent} a ${x.nombre} ${x.apellidos}? Nota interna opcional:`, '');
  if (nota === null) return;
  const {error} = await db.rpc('cambiar_estado', {p: x.id, nuevo: b.dataset.s, nota: nota.trim() || null});
  if (error) return alert('Error: ' + error.message);
  await load();
});
$('#fe').addEventListener('change', draw);
$('#fq').addEventListener('input', draw);
init();

/* ---------- Invitaciones ---------- */
async function loadInv() {
  const {data, error} = await db.from('invitaciones').select('*').order('creada_en', {ascending: false});
  if (error) return;
  $('#invlist').innerHTML = data.map(i => `<div class="inv"><span><b>${esc(i.nombre || '')}</b> · ${esc(i.email)} <span class="note">${i.usada ? '✓ ya ha entrado' : 'pendiente de entrar · ' + fecha(i.creada_en)}</span></span>${i.usada ? '' : `<button class="link" data-del="${esc(i.id)}">Anular</button>`}</div>`).join('') || '<p class="note">No hay invitaciones.</p>';
}
$('#inv').addEventListener('submit', async e => {
  e.preventDefault();
  const email = $('#in_e').value.trim().toLowerCase();
  const {error} = await db.from('invitaciones').insert({nombre: $('#in_n').value.trim(), email});
  if (error) return alert(/duplicate|unique/i.test(error.message) ? 'Ese email ya está invitado.' : 'Error: ' + error.message);
  e.target.reset(); loadInv();
});
$('#invlist').addEventListener('click', async e => {
  const id = e.target.dataset.del; if (!id || !confirm('¿Anular esta invitación?')) return;
  const {error} = await db.from('invitaciones').delete().eq('id', id);
  if (error) return alert('Error: ' + error.message);
  loadInv();
});

/* ---------- Solicitudes ---------- */
let sols = [];
async function loadSol() {
  const {data, error} = await db.from('solicitudes').select('*').order('creada_en', {ascending: false});
  if (error) return;
  sols = data; drawSol();
}
function drawSol() {
  const todas = $('#soltodas').checked, r = sols.filter(x => todas || x.estado === 'nueva');
  const n = sols.filter(x => x.estado === 'nueva').length;
  $('#solcnt').textContent = n ? `· ${n} nueva${n > 1 ? 's' : ''}` : '';
  $('#sollist').innerHTML = r.map(x => `<div class="sol">
    <b>${esc(x.nombre)}</b> · <a href="mailto:${esc(x.email)}">${esc(x.email)}</a> · ${esc(x.ciudad)}${x.num_colegiado ? ' · Col. ' + esc(x.num_colegiado) : ''}
    <span class="note">· ${fecha(x.creada_en)} · ${esc(x.estado)}</span>
    <p>${esc(x.formacion)}</p>
    <div class="acts">${x.estado === 'nueva' ? `<button class="btn fill" data-sol="${esc(x.id)}" data-a="invitar">Invitar</button><button class="btn" data-sol="${esc(x.id)}" data-a="descartar">Descartar</button>` : ''}<button class="btn" data-sol="${esc(x.id)}" data-a="borrar">Borrar</button></div></div>`).join('')
    || `<p class="note">${todas ? 'No hay solicitudes.' : 'No hay solicitudes nuevas.'}</p>`;
}
$('#soltodas').addEventListener('change', drawSol);
$('#sollist').addEventListener('click', async e => {
  const b = e.target.closest('[data-sol]'); if (!b) return;
  const x = sols.find(s => s.id === b.dataset.sol), a = b.dataset.a;
  if (a === 'borrar' && !confirm(`¿Borrar definitivamente la solicitud de ${x.nombre}?`)) return;
  let error;
  if (a === 'invitar') {
    ({error} = await db.from('invitaciones').insert({nombre: x.nombre, email: x.email}));
    if (error && !/duplicate|unique/i.test(error.message)) return alert('Error: ' + error.message);
    ({error} = await db.from('solicitudes').update({estado: 'invitada'}).eq('id', x.id));
  } else if (a === 'descartar') ({error} = await db.from('solicitudes').update({estado: 'descartada'}).eq('id', x.id));
  else ({error} = await db.from('solicitudes').delete().eq('id', x.id));
  if (error) return alert('Error: ' + error.message);
  if (a === 'invitar') alert(`${x.nombre} ya está en la lista de invitados. Escríbele para que entre en el panel con ${x.email}.`);
  await Promise.all([loadSol(), loadInv()]);
});
