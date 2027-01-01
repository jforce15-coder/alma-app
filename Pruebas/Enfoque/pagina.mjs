// Lo que se pide por su nombre (Alma/EnfoqueReglas.swift, pedir), en un navegador de verdad (Chromium de Playwright) y con
// páginas de ejemplo: nunca abre un sitio real.
//   node Pruebas/Enfoque/pagina.mjs
// Necesita Playwright. No la corre el robot: es la prueba de quien cambia ese JS (el robot corre main.swift).
import { readFileSync } from 'node:fs';
import { createRequire } from 'node:module';

const require = createRequire(import.meta.url);
let pw; try { pw = require('playwright'); } catch { pw = require('/opt/node22/lib/node_modules/playwright'); }
const s = readFileSync(new URL('../../Alma/EnfoqueReglas.swift', import.meta.url), 'utf8'), i = s.indexOf('static let script = #"""'), a = s.indexOf('\n', i) + 1;
const JS = s.slice(a, s.indexOf('\n"""#', a));

let fallos = 0;
const revisa = (ok, que) => { console.log((ok ? '✓ ' : '✗ ') + que); if (!ok) fallos++; };
const nav = await pw.chromium.launch(), pag = await nav.newPage({ viewport: { width: 390, height: 844 } });
await pag.route('**/*', r => r.fulfill({ status: 200, contentType: 'text/html; charset=utf-8', body: '<!doctype html><body>' }));
/* Qué elemento quedó pedido: se escucha el clic que «pedir» le puso (el único elemento con esa escucha). */
const pide = async (html, texto) => {
  await pag.goto('https://www.ejemplo.com/'); await pag.evaluate(JS);
  return pag.evaluate(([html, texto]) => {
    document.body.innerHTML = html; let quien = '';
    const o = EventTarget.prototype.addEventListener; EventTarget.prototype.addEventListener = function (t) { if (t === 'click' && this.id) quien = this.id; return o.apply(this, arguments); };
    const r = window.__almaEnfoque.pedir({ texto, soloVer: true, soloMarca: true }); EventTarget.prototype.addEventListener = o;
    return { ok: r.ok, quien, escondidos: document.querySelectorAll('[style*="display: none"]').length };
  }, [html, texto]);
};
const es = async (html, texto, id, que) => { const r = await pide(html, texto); revisa(r.quien === id && (id === '' ? !r.ok : r.ok), que + (r.quien === id ? '' : '  → «' + r.quien + '»')); return r; };

const entrar = '<form><input id=u type=email aria-label="Correo"><input id=c type=password aria-label="Contraseña"><button id=b>Iniciar sesión</button><a href="#" id=o>¿Olvidaste tu contraseña?</a><button type=button id=n>Crear cuenta nueva</button><button type=button id=g>Iniciar sesión con Google</button></form>';
await es(entrar, 'contraseña', 'c', '«contraseña» es el campo, no «¿Olvidaste tu contraseña?»');
await es(entrar, 'Tu contraseña', 'c', '«Tu contraseña», también');
await es(entrar, 'correo', 'u', '«correo» es el campo');
await es(entrar, 'cuenta', '', 'nada que apenas lo contenga si es crear cuenta');
await es(entrar, 'Crear cuenta nueva', 'n', 'nombrado entero, sí');
await es(entrar.replace('<button id=b>Iniciar sesión</button>', ''), 'iniciar sesión', '', 'sin su botón, no se conforma con «con Google»');

const llaves = '<nav style="position:fixed;bottom:0;left:0;height:40px" id=barra>Menú</nav><h2>API keys and IDs</h2><section><h3>Organization ID</h3><p>00000000-0000-4000-8000-000000000001</p></section><section><h3 id=app><span>App ID</span></h3><p>00000000-0000-4000-8000-000000000002</p></section><section><h3>App API Keys</h3><button id=add>Add Key</button></section>';
const r = await es(llaves.replace('<span>App ID</span>', '<span id=app2>App ID</span>'), 'App ID', 'app2', 'el rótulo «App ID», no la «Organization ID» de al lado');
revisa(r.escondidos === 0, 'solo marca: no esconde el menú ni la barra de la página');
await es(llaves, 'Add Key', 'add', 'el botón «Add Key»');
await es(llaves, 'API Key', '', 'un nombre que no está tal cual, nada');
await es(llaves + '<p>App ID</p>', 'App ID', '', 'dos que se llaman igual: no se sabe cuál');

await nav.close();
console.log(fallos ? `\n${fallos} fallo(s).` : '\nTodo bien.');
process.exit(fallos ? 1 : 0);
