// Rellena los enlaces de contacto con el email definido en config.js (CONTACTO).
document.querySelectorAll('[data-contacto]').forEach(a => {
  a.href = 'mailto:' + CONTACTO + '?subject=' + encodeURIComponent('Red de Dolor Orofacial: solicitud de invitación');
  if (a.dataset.contacto === 'texto') a.textContent = CONTACTO;
});
