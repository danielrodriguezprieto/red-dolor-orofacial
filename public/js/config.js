// Configuración común. La clave "publishable" es pública por diseño:
// la seguridad real está en las políticas RLS de Supabase (supabase/schema.sql).
const SUPABASE_URL = 'https://axsfjjhszjgjzlhesdti.supabase.co';
const SUPABASE_KEY = 'sb_publishable_7PjIuZRkaf8DTyQbWQ-HYA_ic983WxT';
const RED = 'Red de Profesionales Especialistas en Dolor Orofacial';
const db = supabase.createClient(SUPABASE_URL, SUPABASE_KEY);

const $ = s => document.querySelector(s);
const esc = s => String(s ?? '').replace(/[&<>"']/g, c => ({'&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;'}[c]));
const norm = s => String(s ?? '').normalize('NFD').replace(/[̀-ͯ]/g, '').toLowerCase().trim();
// Solo enlaces http(s) válidos; si falta el protocolo, se añade https://
const safeUrl = u => { if (!u) return ''; u = String(u).trim(); if (!/^https?:\/\//i.test(u)) u = 'https://' + u; try { const x = new URL(u); return /^https?:$/.test(x.protocol) ? x.href : ''; } catch { return ''; } };
const telHref = t => String(t || '').replace(/[^\d+]/g, '');
// PENDIENTE: pon aquí el email de contacto real de la red (también en las páginas legales).
const CONTACTO = 'contacto@[tu-dominio].es';
