// Prueba del JS de la navegación por voz («tabla» e «ir» de Alma/ManosAlma.swift) en un navegador de verdad (Chromium de
// Playwright), con páginas de ejemplo locales: nunca abre un sitio real (toda petición de afuera se corta).
//   node Pruebas/NavegadorVoz/pagina.mjs [carpeta para capturas]
// No la corre el robot (no hay Chromium en la Mac del PR): es la prueba de quien cambia ese JS. La lógica pura (puntaje,
// atajos, inicio de sesión) se prueba en Pruebas/NavegadorVoz/main.swift, que sí corre en cada PR.
import { readFileSync, mkdirSync } from 'node:fs';
import http from 'node:http';
import { createRequire } from 'node:module';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { DELICADO } from '../Manos/delicado.mjs';
import { LLAVES } from '../Llaves/llaves.mjs';

const require = createRequire(import.meta.url);
let pw; try { pw = require('playwright'); } catch { pw = require('/opt/node22/lib/node_modules/playwright'); }
const raiz = path.join(path.dirname(fileURLToPath(import.meta.url)), '..', '..');
const crudo = (archivo, nombre) => {
  const s = readFileSync(path.join(raiz, 'Alma', archivo), 'utf8');
  const i = s.indexOf(nombre + ' = #"""'); if (i < 0) throw new Error('No encuentro ' + nombre);
  const a = s.indexOf('\n', i) + 1, b = s.indexOf('\n"""#', a);
  return s.slice(a, b);
};
const CAMPOS = /static let js = "(.*?var N = )/.exec(readFileSync(path.join(raiz, 'Alma/TarjetaCampos.swift'), 'utf8'))[1] + crudo('TarjetaCampos.swift', 'static let lista') + ';\n' + crudo('TarjetaCampos.swift', 'static let jsCampo') + '\n';
const PRIVADA = LLAVES + crudo('Navegador.swift', 'static let jsDetector') + '\n' + CAMPOS, MANOS = DELICADO + crudo('ManosAlma.swift', 'static let script');
const capturas = process.argv[2];
if (capturas) mkdirSync(capturas, { recursive: true });

let fallos = 0;
const revisa = (ok, que) => { console.log((ok ? '✓ ' : '✗ ') + que); if (!ok) fallos++; };

const navegador = await pw.chromium.launch();
const ancho = Number(process.env.ANCHO || 390), alto = Number(process.env.ALTO || 844);
const ctx = await navegador.newContext({ viewport: { width: ancho, height: alto }, deviceScaleFactor: 2, hasTouch: true });
const paginas = new Map();
const servidor = http.createServer((q, s) => {
  s.writeHead(200, { 'content-type': 'text/html; charset=utf-8' });
  s.end(paginas.get(q.url.split('?')[0]) || '<!doctype html><title>' + q.url + '</title><h1>' + q.url + '</h1>');
});
await new Promise(f => servidor.listen(0, '127.0.0.1', f));
const base = 'http://127.0.0.1:' + servidor.address().port;
await ctx.route('**/*', r => r.request().url().startsWith(base + '/') ? r.continue() : r.fulfill({ status: 200, contentType: 'text/html', body: '' }));
await ctx.addInitScript(() => { window.webkit = { messageHandlers: { almaPrivada: { postMessage: () => {} } } }; });

const estilo = '<meta name="viewport" content="width=device-width"><style>body{font:16px -apple-system,system-ui,sans-serif;margin:0;color:#3E3F3F}' +
  'header{display:flex;gap:14px;padding:14px 18px;border-bottom:1px solid #eee;align-items:center}header a{color:#3E3F3F;text-decoration:none}' +
  'main{padding:18px}.menu{display:none}input,button{font:inherit;padding:10px;border:1px solid #ccc;border-radius:10px}' +
  'dialog{border:0;border-radius:16px;box-shadow:0 10px 40px #0003}footer{padding:18px;border-top:1px solid #eee;margin-top:600px}</style>';
let k = 0;
async function abrir(cuerpo, titulo = 'Ejemplo') {
  const u = '/p' + (++k);
  paginas.set(u, '<!doctype html><html><head><title>' + titulo + '</title>' + estilo + '</head><body>' + cuerpo + '</body></html>');
  const p = await ctx.newPage(); await p.goto(base + u);
  await p.evaluate(PRIVADA + '\n;window.__almaPrivadaVigilar();');
  return p;
}
const manos = (p, cmd, a = {}) => p.evaluate(([codigo, cmd, a]) => JSON.parse((0, eval)(codigo + '\n;window.__almaManos(' + JSON.stringify(cmd) + ', ' + JSON.stringify(a) + ');')), [PRIVADA + '\n' + MANOS, cmd, a]);
const fila = (t, nombre) => t.elementos.find(e => e.nombre === nombre);
const irA = (p, f) => manos(p, 'ir', { id: f.id, rol: f.rol, nombre: f.nombre, y: f.y });

const sitio = '<header><a href="/">Inicio</a><nav><a href="/tarifas">Tarifas</a> <a href="/contacto">Contacto</a>' +
  '<div class="menu"><a href="/cuenta/facturacion">Facturación</a><a href="/cuenta/perfil">Mi perfil</a></div></nav>' +
  '<input type="search" placeholder="Buscar en el sitio" aria-label="Buscar en el sitio"></header>' +
  '<main><h1>Bienvenido</h1><p>Texto de la página.</p><button>Pagar ahora</button></main>' +
  '<footer><a href="/contacto">Contacto</a> <a href="/legal">Aviso legal</a></footer>';

// 1. La tabla: el menú primero, los enlaces de un menú cerrado como «oculto», y la página sin marcas de Alma.
{
  const p = await abrir(sitio);
  const t = await manos(p, 'tabla');
  revisa(Array.isArray(t.elementos) && t.elementos.length >= 7, 'la tabla trae los elementos (' + (t.elementos || []).length + ')');
  revisa(t.elementos[0].zona === 'nav', 'lo del menú va primero');
  const fac = fila(t, 'Facturación');
  revisa(fac && fac.zona === 'oculto' && fac.ruta === '/cuenta/facturacion', 'un enlace de un menú cerrado entra como «oculto», con su ruta');
  revisa(t.elementos.findIndex(e => e.zona === 'oculto') > t.elementos.findIndex(e => e.nombre === 'Aviso legal'), 'lo oculto va al final');
  revisa(fila(t, 'Pagar ahora').riesgo === true, '«Pagar ahora» viene marcado como riesgo');
  revisa(t.elementos.some(e => e.rol === 'campo' && /Buscar/.test(e.nombre)), 'el buscador del sitio está en la tabla');
  revisa(t.clave === false && t.codigo === false && /Bienvenido/.test(t.titulos), 'sin contraseña ni código; el título y el h1');
  revisa(await p.evaluate(() => document.querySelectorAll('[data-alma-id]').length) === 0, 'la página no ve marcas de Alma');
  if (capturas) await p.screenshot({ path: path.join(capturas, 'tabla-' + ancho + '.png') });
  await p.close();
}

// 2. Ir: un enlace visible navega; uno de un menú cerrado va por su dirección; «Pagar» nunca se toca.
{
  let p = await abrir(sitio);
  let t = await manos(p, 'tabla');
  const s = await manos(p, 'senalar', { id: fila(t, 'Tarifas').id, texto: 'Tarifas' });
  revisa(s.ok === true, 'marca «Tarifas» con el círculo antes de ir');
  if (capturas) await p.screenshot({ path: path.join(capturas, 'senal-' + ancho + '.png') });
  const nav = p.waitForURL(base + '/tarifas', { timeout: 4000 }).then(() => true, () => false);
  const r = await irA(p, fila(t, 'Tarifas'));
  revisa(r.ok === true && r.antes && typeof r.antes.url === 'string', 'ir a «Tarifas»: ok, con el estado de antes');
  revisa(await nav, 'llegó a /tarifas');
  await p.close();

  p = await abrir(sitio);
  t = await manos(p, 'tabla');
  const nav2 = p.waitForURL(base + '/cuenta/facturacion', { timeout: 4000 }).then(() => true, () => false);
  const r2 = await irA(p, fila(t, 'Facturación'));
  revisa(r2.ok === true && r2.como === 'dirección', 'lo de un menú cerrado se abre por su dirección');
  revisa(await nav2, 'llegó a /cuenta/facturacion');
  await p.close();

  p = await abrir(sitio + '<script>window.__pago = 0; document.querySelector("main button").onclick = () => window.__pago++;</script>');
  t = await manos(p, 'tabla');
  const r3 = await irA(p, fila(t, 'Pagar ahora'));
  revisa(r3.necesita_permiso === true && await p.evaluate(() => window.__pago) === 0, '«Pagar ahora» pide permiso y no se toca');
  await p.close();
}

// 3. stale_target: si el elemento cambió, se fue o se movió, no se toca.
{
  let p = await abrir(sitio);
  let t = await manos(p, 'tabla');
  let f = fila(t, 'Contacto');
  await p.evaluate(() => { document.querySelector('nav a[href="/contacto"]').textContent = 'Soporte'; });
  let r = await irA(p, f);
  revisa(r.stale_target === true && r.motivo === 'cambió', 'cambió de nombre: stale_target');
  await p.evaluate(() => document.querySelector('nav a[href="/contacto"]').remove());
  r = await irA(p, f);
  revisa(r.stale_target === true, 'ya no está: stale_target');
  await p.close();

  p = await abrir('<main><p id="x">Hola</p><a href="/lejos">Lejos</a></main>');
  t = await manos(p, 'tabla');
  f = fila(t, 'Lejos');
  await p.evaluate(() => { document.getElementById('x').style.height = '900px'; });
  r = await irA(p, f);
  revisa(r.stale_target === true && r.motivo === 'se movió', 'se movió mucho (la página cambió sola): stale_target');
  await p.close();
}

// 4. Un modal abierto va primero; el inicio de sesión responde te_toca y no lee nada.
{
  let p = await abrir(sitio + '<dialog open><p>¿Aceptas las cookies?</p><button>Aceptar todas</button><button>Configurar</button></dialog>');
  const t = await manos(p, 'tabla');
  revisa(t.elementos[0].zona === 'modal', 'con un aviso abierto, lo del aviso va primero');
  await p.close();

  p = await abrir('<main><h1>Iniciar sesión</h1><label>Usuario <input name="u"></label><label>Contraseña <input type="password" name="c"></label><button>Entrar</button></main>', 'Iniciar sesión');
  const l = await manos(p, 'tabla');
  revisa(l.te_toca === true && !l.elementos, 'un inicio de sesión: te_toca, sin tabla');
  revisa((await manos(p, 'ir', { id: '1', rol: 'campo', nombre: 'Usuario' })).te_toca === true, 'e «ir» tampoco toca nada ahí');
  if (capturas) await p.screenshot({ path: path.join(capturas, 'login-' + ancho + '.png') });
  await p.close();
}

// 5. El buscador del sitio: escribe lo buscado y lo manda (Enter).
{
  const p = await abrir('<header><form action="/buscar"><input type="search" name="q" aria-label="Buscar"></form></header><main><h1>Tienda</h1></main>');
  const t = await manos(p, 'tabla');
  const b = t.elementos.find(e => e.rol === 'campo');
  const nav = p.waitForURL(u => u.pathname === '/buscar' && u.searchParams.get('q') === 'horarios', { timeout: 4000 }).then(() => true, () => false);
  const r = await manos(p, 'escribir', { id: b.id, texto: 'horarios', enter: true });
  revisa(r.ok === true, 'escribe en el buscador');
  revisa(await nav, 'y busca (/buscar?q=horarios)');
  await p.close();
}

// 6. Tope: una página enorme da como mucho 150 filas, rápido.
{
  const p = await abrir('<nav>' + Array.from({ length: 400 }, (_, i) => '<a href="/s' + i + '">Sección ' + i + '</a> ').join('') + '</nav>');
  const t0 = Date.now(); const t = await manos(p, 'tabla'); const ms = Date.now() - t0;
  revisa(t.elementos.length === 150, 'como mucho 150 filas (' + t.elementos.length + ')');
  revisa(ms < 1500, 'la tabla tarda poco (' + ms + ' ms)');
  await p.close();
}

// 7. Resultados de un buscador: cada enlace dice su sitio (dominio), también los envueltos (/url?q=…); ir abre el sitio.
{
  const p = await abrir('<main><h1>Resultados</h1>' +
    '<div><a href="https://es.wikipedia.org/wiki/Seguridad_social"><h3>Seguridad social - Wikipedia</h3></a></div>' +
    '<div><a href="/url?q=https://sede.seg-social.gob.es/&sa=U"><h3>Sede Electrónica de la Seguridad Social</h3></a></div>' +
    '<div><a href="https://www.seg-social.es/"><h3>Seguridad Social: Inicio</h3></a></div>' +
    '<div><a href="/preferencias">Preferencias</a></div></main>', 'seguridad social de espana - Buscar');
  const t = await manos(p, 'tabla');
  const dom = n => (t.elementos.find(e => e.nombre.includes(n)) || {}).dominio;
  revisa(dom('Wikipedia') === 'es.wikipedia.org' && dom('Seguridad Social: Inicio') === 'seg-social.es', 'cada resultado dice su sitio, sin «www.»');
  revisa(dom('Sede Electrónica') === 'sede.seg-social.gob.es', 'el enlace envuelto (/url?q=) dice el sitio de adentro');
  revisa(dom('Preferencias') === '', 'un enlace del mismo sitio no tiene dominio');
  const f = t.elementos.find(e => e.nombre.includes('Seguridad Social: Inicio'));
  const nav = p.waitForURL(u => u.hostname === 'www.seg-social.es', { timeout: 4000 }).then(() => true, () => false);
  const r = await irA(p, f);
  revisa(r.ok === true && await nav, 'ir abre el sitio elegido');
  await p.close();
}

// 8. Lo dicho a medias ya marcó la opción: la tabla con «conservar» no borra el círculo; sin él, sí.
{
  const p = await abrir(sitio);
  let t = await manos(p, 'tabla');
  await manos(p, 'senalar', { id: fila(t, 'Tarifas').id, texto: 'Tarifas' });
  const hay = () => p.evaluate(() => !!document.querySelector('#__alma_senal') || document.querySelectorAll('[id^=__alma]').length > 0);
  const antes = await hay();
  t = await manos(p, 'tabla', { conservar: true });
  const queda = await hay();
  t = await manos(p, 'tabla');
  const sinEl = await hay();
  revisa(antes && queda && !sinEl, 'conservar deja el círculo; una tabla normal lo quita');
  await p.close();
}

await navegador.close(); servidor.close();
console.log(fallos ? 'FALLARON ' + fallos : 'OK: la navegación por voz en la página');
process.exit(fallos ? 1 : 0);
