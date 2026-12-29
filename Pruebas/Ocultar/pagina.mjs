// Prueba en un navegador de verdad (Chromium de Playwright, páginas locales, sin red) del JS de «Ocultar algo de esta página»
// (Alma/OcultarReglas.swift) y de las pestañas dormidas (Alma/DormirReglas.swift). El JS sale tal cual de los .swift.
//   node Pruebas/Ocultar/pagina.mjs [carpeta para capturas]
// No la corre el robot: es la prueba de quien cambia ese JS (el robot corre Pruebas/Ocultar/main.swift y Pruebas/Dormir/main.swift).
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
  const s = readFileSync(path.join(raiz, 'Alma', archivo), 'utf8'), i = s.indexOf(nombre + ' = #"""');
  if (i < 0) throw new Error('No encuentro ' + nombre);
  const a = s.indexOf('\n', i) + 1; return s.slice(a, s.indexOf('\n"""#', a));
};
const OCULTAR = crudo('OcultarReglas.swift', 'static let js'), DORMIR = crudo('DormirReglas.swift', 'static let js'), PRIVADA = LLAVES + crudo('Navegador.swift', 'static let jsDetector'), MANOS = DELICADO + crudo('ManosAlma.swift', 'static let script');
const capturas = process.argv[2]; if (capturas) mkdirSync(capturas, { recursive: true });
let fallos = 0; const revisa = (ok, que) => { console.log((ok ? '✓ ' : '✗ ') + que); if (!ok) fallos++; };

let html = '', csp = '';
const servidor = http.createServer((q, s) => { s.writeHead(200, { 'content-type': 'text/html; charset=utf-8', ...(csp ? { 'content-security-policy': csp } : {}) }); s.end(html); });
await new Promise(f => servidor.listen(0, '127.0.0.1', f));
const base = 'http://127.0.0.1:' + servidor.address().port + '/';
const nav = await pw.chromium.launch();
// Abre una página con lo oculto de antes. El doble de la app: guarda como OcultarReglas y contesta con «poner».
async function abrir(cuerpo, ocultas = [], tam = { width: 375, height: 667 }, sal = 'sal1') {
  html = '<!doctype html><html><head><meta name="viewport" content="width=device-width"><style>body{font:16px sans-serif;margin:0;padding:16px}</style></head><body>' + cuerpo + '</body></html>';
  const ctx = await nav.newContext({ viewport: tam, hasTouch: true });
  await ctx.route(u => !String(u).startsWith(base), r => r.abort());   // sin red: solo la página local
  await ctx.addInitScript(l => {
    window.__guardadas = l; window.__toques = 0; window.__primero = null;
    window.webkit = { messageHandlers: { almaPrivada: { postMessage() {} }, almaEscribio: { postMessage() { top.__marco = true; } }, almaOcultar: { postMessage(o) {
      if (o.que === 'ocultar') { window.__guardadas.push({ s: o.selector, h: o.huella }); window.__ultimo = o; } else window.__guardadas.pop();
      __almaOcultos.poner(window.__guardadas.slice(), o.que === 'ocultar' ? 'Oculto: ' + o.tipo : 'Ya se ve otra vez');
    } } } };
    addEventListener('click', e => { if (e.target.closest && e.target.closest('[data-pagina]')) window.__toques++; });
    // La barra vive en un shadow cerrado: para probarla se abre solo aquí.
    const de = Element.prototype.attachShadow; Element.prototype.attachShadow = function () { return (window.__sombra = de.call(this, { mode: 'open' })); };
  }, ocultas);
  await ctx.addInitScript(PRIVADA);
  await ctx.addInitScript(OCULTAR + ';__almaOcultos.alEmpezar({"127.0.0.1":' + JSON.stringify(ocultas) + '},' + JSON.stringify(sal) + ');');
  await ctx.addInitScript(DORMIR);
  const p = await ctx.newPage(); p.errores = []; p.on('pageerror', e => p.errores.push(String(e)));
  await p.goto(base); await p.evaluate(PRIVADA + ';__almaPrivadaVigilar()');
  return p;
}
// Lo que la app guardaría al tocar eso (con el camino de verdad: señalar y ocultar).
async function guardar(cuerpo, s, sal) {
  const p = await abrir(cuerpo, [], undefined, sal); await p.evaluate(() => __almaOcultos.elegir()); await tocar(p, s); await boton(p, 'Ocultar');
  const g = await p.evaluate(() => __guardadas); await p.context().close(); if (g.length !== 1) throw new Error('No se guardó ' + s); return g;
}
const seVe = (p, s) => p.evaluate(s => { const e = document.querySelector(s); return !!e && getComputedStyle(e).display !== 'none'; }, s);
const dice = p => p.evaluate(() => __sombra.querySelector('#dice').textContent);
const boton = async (p, t) => { const r = await p.evaluate(t => { const b = [...__sombra.querySelectorAll('button')].find(b => b.textContent === t && !b.hidden); if (!b) return null; const r = b.getBoundingClientRect(); return { x: r.x + r.width / 2, y: r.y + r.height / 2 }; }, t); if (!r) throw new Error('No está «' + t + '»'); await p.mouse.click(r.x, r.y); };
const tocar = async (p, s) => { const r = await p.locator(s).boundingBox(); await p.mouse.click(r.x + r.width / 2, r.y + r.height / 2); };

const relleno = '<p>' + 'Una nota larga con muchas palabras para leer con calma. '.repeat(30) + '</p>';
const aviso = '<div id="aviso-cookies" style="position:fixed;top:40px;left:0;right:0;background:#ddd;padding:20px"><p>Usamos <b id="b" data-pagina>cookies</b></p><button data-pagina>Aceptar</button></div>';

{ // Un aviso que flota: se toca un pedazo y se va entero; la página no recibe el toque
  const p = await abrir(aviso + relleno);
  revisa(await p.evaluate(() => __almaOcultos.elegir()) === 'ok', 'empieza a señalar');
  await tocar(p, '#b');
  if (capturas) await p.screenshot({ path: path.join(capturas, 'senalar-375.png') });
  revisa(await p.evaluate(() => __toques) === 0, 'la página no recibe el toque');
  await boton(p, 'Ocultar');
  revisa(!(await seVe(p, '#aviso-cookies')) && (await dice(p)).startsWith('Oculto: '), 'tocar un pedazo oculta el aviso entero y lo dice');
  if (capturas) await p.screenshot({ path: path.join(capturas, 'oculto-375.png') });
  const u = await p.evaluate(() => __ultimo);
  revisa(u.selector === '#aviso-cookies' && u.huella.length > 0 && u.tipo === 'aviso', 'con nombre propio también guarda su huella, y qué tipo de cosa es');
  revisa(!/cookies<|Usamos|Aceptar/i.test(JSON.stringify({ ...u, selector: '' })), 'nada del texto de la página sale de ella');
  await boton(p, 'Deshacer'); revisa(await seVe(p, '#aviso-cookies'), 'Deshacer lo devuelve');
  await boton(p, 'Listo'); await tocar(p, '#b');
  revisa(await p.evaluate(() => __toques) === 1, 'con «Listo» la página vuelve a recibir toques');
  revisa(!p.errores.length, 'sin errores en la página ' + p.errores);
}
{ // La próxima vez, antes de pintar y con una política estricta de estilos
  const cuerpo = '<div id="aviso-cookies" style="height:40px">Aviso de galletas</div><script>window.x=1</script>' + relleno, g = await guardar(cuerpo, '#aviso-cookies');
  csp = "style-src 'none'"; const p = await abrir(cuerpo, g); csp = '';
  revisa(!(await seVe(p, '#aviso-cookies')), 'sigue oculto la próxima vez, aunque el sitio limite los estilos');
  const q = await abrir(cuerpo.replace('Aviso de galletas', 'Tu pedido llega mañana temprano'), g);
  revisa(await seVe(q, '#aviso-cookies'), 'si el sitio usa ese nombre para otra cosa, se ve');
  const otro = await guardar(cuerpo, '#aviso-cookies', 'sal2');
  revisa(!g[0].h.some(x => otro[0].h.includes(x)), 'la huella de un aparato no sirve en otro');
}
{ // El sitio insiste con !important, y cambia sus hojas de estilo
  const cuerpo = '<style>#caja #promo{display:block!important}</style><div id="caja" style="padding:20px"><div id="promo">Promo de temporada</div></div>' + relleno;
  const p = await abrir(cuerpo, await guardar(cuerpo, '#promo'));
  revisa(!(await seVe(p, '#promo')), 'gana sobre un !important del sitio');
  await p.evaluate(() => { document.adoptedStyleSheets = [new CSSStyleSheet()]; }); revisa(await seVe(p, '#promo'), '(el sitio cambió sus hojas y se ve)');
  await p.waitForTimeout(2300); revisa(!(await seVe(p, '#promo')) && await p.evaluate(() => document.adoptedStyleSheets.length) === 2, 'y a los 2 s vuelve a quedar oculto, sin quitar las del sitio');
}
{ // Nunca en blanco
  const casos = [
    ['#root fijo que es toda la página', '<div id="root" style="position:fixed;inset:0"><p id="t">' + 'Hola a todos. '.repeat(80) + '</p></div>'],
    ['una raíz fija sin ese nombre', '<div id="capa" style="position:fixed;inset:0"><p id="t">' + 'Hola a todos. '.repeat(80) + '</p></div><a style="position:absolute;left:-9999px">Saltar al contenido principal de esta página</a>'],
    ['#app corto', '<div id="app"><p id="t">Saldo de hoy</p></div>'],
    ['una página corta', '<div id="corta"><p id="t">Saldo de hoy</p></div>']];
  for (const [que, cuerpo] of casos) {
    const p = await abrir(cuerpo); await p.evaluate(() => __almaOcultos.elegir()); await tocar(p, '#t');
    if (!(await dice(p)).includes('toda la página')) { await p.evaluate(() => 0); await boton(p, 'Ocultar'); }
    revisa((await dice(p)).includes('toda la página') && await p.evaluate(() => __guardadas.length) === 0 && await seVe(p, '#t'), 'no se oculta ' + que);
  }
  const foto = await abrir('<div id="promo" style="height:60px">Promo</div><canvas width="300" height="200"></canvas>');
  await foto.evaluate(() => __almaOcultos.elegir()); await tocar(foto, '#promo'); await boton(foto, 'Ocultar'); revisa(!(await seVe(foto, '#promo')), 'si queda un dibujo a la vista, sí se puede');
  // Dos avisos: el segundo dejaría la página vacía
  const dos = '<div id="uno" style="height:60px">' + 'Primer bloque de la nota. '.repeat(4) + '</div><div id="dos" style="height:60px">' + 'Otro bloque muy distinto. '.repeat(4) + '</div>';
  const q = await abrir(dos); await q.evaluate(() => __almaOcultos.elegir()); await tocar(q, '#uno'); await boton(q, 'Ocultar'); await tocar(q, '#dos');
  revisa((await dice(q)).includes('casi toda') && await seVe(q, '#dos'), 'lo ya oculto cuenta: el último pedazo se queda');
  const g = await q.evaluate(() => __guardadas), r = await abrir(dos.replace(/<div id="dos".*/, ''), g);
  revisa(!(await seVe(r, '#uno')), 'recién cargada espera: el contenido puede venir en camino');
  await r.waitForTimeout(1900); revisa(await seVe(r, '#uno'), 'si el sitio cambia y solo queda eso, vuelve a verse');
  // El contenido llega 0,9 s después de cargar: lo oculto no se asoma ni un momento
  const t = await abrir(dos.replace(/<div id="dos".*/, '') + `<script>window.__asomo = 0; (function f(){ if (getComputedStyle(document.querySelector('#uno')).display !== 'none') __asomo++; requestAnimationFrame(f); })();
    setInterval(() => document.body.append(document.createElement('i')), 100);   // la página se mueve mientras tanto
    addEventListener('load', () => setTimeout(() => { const d = document.createElement('main'); d.textContent = 'El contenido de verdad, que llegó tarde. '.repeat(9); document.body.append(d); }, 900));</script>`, g);
  await t.waitForTimeout(3200); revisa(await t.evaluate(() => __asomo) === 0 && !(await seVe(t, '#uno')), 'si el contenido llega tarde, lo oculto no se asoma');
}
{ // Con la página escondida no se repasa; al volver, sí
  const cuerpo = '<div id="promo" style="height:60px">Promo de temporada</div>' + relleno, p = await abrir(cuerpo, await guardar(cuerpo, '#promo'));
  const esconder = si => p.evaluate(si => { Object.defineProperty(document, 'hidden', { configurable: true, get: () => si }); if (!si) document.dispatchEvent(new Event('visibilitychange')); }, si);
  await esconder(true); await p.evaluate(() => { document.adoptedStyleSheets = [new CSSStyleSheet()]; }); await p.waitForTimeout(2400);
  revisa(await seVe(p, '#promo'), 'escondida, no gasta en repasar');
  await esconder(false); revisa(!(await seVe(p, '#promo')), 'al volver, se repasa en el acto');
}
{ // Sin nombre propio: lugar y huella
  const lista = (a, b) => '<main id="lista"><div class="t">' + a + '</div><div class="t">' + b + '</div></main>' + relleno;
  const promo = 'Oferta especial de verano para suscriptores nuevos', nota = 'El concierto de anoche llenó la plaza mayor';
  const p = await abrir(lista(nota, promo));
  await p.evaluate(() => __almaOcultos.elegir()); await tocar(p, '.t:nth-of-type(2)'); await boton(p, 'Ocultar');
  const c = await p.evaluate(() => __guardadas[0]);
  revisa(c.h.length > 0 && !JSON.stringify(c).toLowerCase().includes('oferta'), 'se guarda su huella, no su texto');
  const q = await abrir(lista(nota, promo.replace('verano', 'invierno')), [c]);
  revisa(!(await seVe(q, '.t:nth-of-type(2)')) && await seVe(q, '.t:nth-of-type(1)'), 'con una palabra cambiada sigue oculta, y solo ella');
  const r = await abrir(lista(promo, nota), [c]);
  revisa(await seVe(r, '.t:nth-of-type(1)') && await seVe(r, '.t:nth-of-type(2)'), 'si en su lugar hay otra cosa, no se oculta nada');
  await r.evaluate(([a, b]) => { document.querySelectorAll('.t')[0].textContent = a; document.querySelectorAll('.t')[1].textContent = b; }, [nota, promo]); await r.waitForTimeout(350);
  revisa(!(await seVe(r, '.t:nth-of-type(2)')), 'si aparece después, se oculta');
}
{ // Lo privado: la misma lista del detector de la pausa
  const promo = '<div id="promo">Promo de hoy</div>', gp = await guardar(promo + relleno, '#promo');
  const entrar = '<div id="entrar"><h2>Entra a tu cuenta</h2></div>', ge = await guardar(entrar + relleno, '#entrar h2').catch(() => null) || await guardar(entrar + relleno, '#entrar');
  const abajo = '<div style="height:3000px"></div>';
  const privados = { contraseña: '<input type="password">', cvv: '<input name="cvv">', otp: '<input id="otp">', cajitas: '<input maxlength="1">'.repeat(6), 'marco de pago': '<iframe src="https://js.stripe.com/v3/x"></iframe>', captcha: '<div class="cf-turnstile" style="height:50px"></div>', 'marco de captcha': '<iframe src="https://geo.captcha-delivery.com/x"></iframe>' };
  for (const [que, campo] of Object.entries(privados)) {
    const p = await abrir(relleno + abajo + '<div id="entrar"><h2>Entra a tu cuenta</h2>' + campo + '</div>', ge.map(x => ({ ...x, s: '#entrar' })));
    revisa(await seVe(p, '#entrar'), 'con ' + que + ' dentro (sin estar en pantalla), no se oculta aunque esté guardado'); await p.context().close();
  }
  const d = await abrir(relleno + abajo + entrar, ge); revisa(!(await seVe(d, '#entrar')), '(sin nada privado, sí)');
  await d.evaluate(() => { document.querySelector('#entrar').innerHTML += '<input name="cvc">'; }); await d.waitForTimeout(350);
  revisa(await seVe(d, '#entrar'), 'si el campo privado llega después, vuelve a verse');
  const p = await abrir('<input id="k" type="password">' + promo + relleno + abajo, gp);
  revisa(await seVe(p, '#promo'), 'con la pausa de privacidad, lo demás también vuelve a verse');
  revisa(await p.evaluate(() => __almaOcultos.elegir()) === 'privado', 'y no deja señalar: dice que hay algo privado');
  let cambios = 0; for (let i = 0; i < 4; i++) { await p.evaluate(i => scrollTo(0, i % 2 ? 0 : 2500), i); await p.waitForTimeout(400); if (!(await seVe(p, '#promo'))) cambios++; }
  await p.evaluate(() => scrollTo(0, 2500)); await p.waitForTimeout(2400);
  revisa(cambios === 0 && await seVe(p, '#promo'), 'bajar y subir la página no lo hace parpadear');
  await p.evaluate(() => document.querySelector('#k').remove()); await p.waitForTimeout(2400);
  revisa(!(await seVe(p, '#promo')), 'cuando el campo sale de la página vuelve a quedar oculto');
  const q = await abrir('<div id="pago" style="height:60px">Paga<input name="cvv" style="position:absolute;top:3000px"></div>' + relleno);
  await q.evaluate(() => __almaOcultos.elegir()); await tocar(q, '#pago');
  revisa((await dice(q)).includes('privado') && await q.evaluate(() => __guardadas.length) === 0, 'una caja con el código de la tarjeta no se deja elegir');
  const s = await abrir('<main id="todo">' + relleno + relleno + '</main>');
  await s.evaluate(() => __almaOcultos.elegir()); await tocar(s, '#todo p:first-child');
  await boton(s, 'Más grande'); revisa((await dice(s)).includes('casi toda') || (await dice(s)).includes('toda la página'), 'no se oculta la página entera');
}
{ // Una ventana modal del sitio por encima
  const p = await abrir('<dialog id="modal"><p id="t">Suscríbete</p><button>Sí</button></dialog>' + relleno);
  await p.evaluate(() => { document.querySelector('#modal').showModal(); __almaOcultos.elegir(); }); await tocar(p, '#t');
  await boton(p, 'Ocultar'); revisa(!(await seVe(p, '#modal')), 'una ventana que tapa todo también se oculta');
}
{ // Medidas: nada se sale ni es chico
  for (const t of [{ width: 320, height: 568 }, { width: 375, height: 667 }, { width: 844, height: 390 }, { width: 820, height: 1180 }]) {
    const p = await abrir(aviso + relleno, [], t); await p.evaluate(() => __almaOcultos.elegir()); await tocar(p, '#b');
    const m = await p.evaluate(() => { const b = __sombra.querySelector('#barra').getBoundingClientRect(); return { dentro: b.left >= 0 && b.right <= innerWidth && b.top >= 0 && b.bottom <= innerHeight, alto: Math.min(...[...__sombra.querySelectorAll('button')].filter(x => !x.hidden).map(x => x.getBoundingClientRect().height)), derrame: [...__sombra.querySelectorAll('button')].some(x => !x.hidden && (x.getBoundingClientRect().right > b.right || x.getBoundingClientRect().left < b.left)) }; });
    revisa(m.dentro && m.alto >= 44 && !m.derrame, t.width + '×' + t.height + ': la barra cabe y sus botones miden 44 o más ' + JSON.stringify(m));
    if (capturas) await p.screenshot({ path: path.join(capturas, 'barra-' + t.width + '.png') });
  }
}
{ // Dormir: lo escrito, lo privado y la sesión
  const p = await abrir('<input id="i" value="de fábrica"><textarea id="t"></textarea><div id="e" contenteditable>Texto del sitio</div><input id="c" type="checkbox">' + relleno);
  const est = () => p.evaluate(() => __almaDormir(262144));
  revisa(!(await est()).escrito, 'una página sin tocar puede dormir');
  await p.evaluate(() => { const t = document.querySelector('#t'); t.value = 'x'; t.dispatchEvent(new Event('input', { bubbles: true })); t.value = ''; });
  revisa(!(await est()).escrito, 'lo que finge la página no cuenta');
  await p.type('#t', 'hola'); revisa((await est()).escrito, 'con algo escrito sin enviar, no');
  await p.evaluate(() => { const t = document.querySelector('#t'); t.defaultValue = t.value; }); revisa((await est()).escrito, 'aunque el sitio copie lo escrito a su valor de fábrica (React)');
  await p.focus('#t'); await p.keyboard.press('Control+A'); await p.keyboard.press('Backspace'); revisa(!(await est()).escrito, 'si se borra, sí');
  for (const [que, hacer] of [['un campo escrito que desaparece', async x => { await x.type('#t', 'a'); await x.evaluate(() => document.querySelector('#t').remove()); }], ['una casilla tocada', x => x.click('#c')], ['un editor de texto', async x => { await x.click('#e'); await x.keyboard.type('a'); }],
    ['lo que escribe Alma en el campo activo', x => x.evaluate(() => __almaEscribi())]]) {
    const x = await abrir('<textarea id="t"></textarea><div id="e" contenteditable>Texto</div><input id="c" type="checkbox">' + relleno); await hacer(x);
    revisa((await x.evaluate(() => __almaDormir(262144))).escrito, que + ' cuenta'); await x.context().close();
  }
  { // Las manos de Alma, con su código de verdad
    const lineas = MANOS.split('\n').filter(l => l.includes('__almaEscribi'));
    revisa(lineas.length === 6 && ["'value').set.call(e, texto)", "'insertText'", 'e.selectedIndex', 'e.click()', 'campo.files'].every(k => lineas.some(l => l.includes(k))), 'las manos de Alma anotan todo lo que escriben, marcan o adjuntan');
  }
  await p.evaluate(() => { document.querySelector('#e').remove(); sessionStorage.setItem('paso', '3'); });
  revisa((await est()).sesion === JSON.stringify([base.slice(0, -1), [['paso', '3']]]), 'se lleva la sesión de pestaña');
  revisa((await p.evaluate(() => __almaDormir(5))).grande, 'una sesión muy grande la deja despierta');
  await p.evaluate(() => { const i = document.createElement('input'); i.type = 'password'; document.body.prepend(i); }); revisa((await est()).privada, 'una contraseña a la vista la deja despierta');
  const q = await abrir('<iframe id="m" srcdoc="<input id=x>"></iframe>'); await q.frameLocator('#m').locator('#x').pressSequentially('a');
  revisa(await q.evaluate(() => window.__marco === true), 'lo escrito en un recuadro de adentro avisa a la app');
}
{ // Cuánto cuesta en una página grande que cambia
  const cajas = '<main id="g">' + '<div class="t"><p>Nota con palabras varias</p></div>'.repeat(3000) + '</main>', p = await abrir(cajas);
  await p.evaluate(() => __almaOcultos.elegir()); await tocar(p, '#g > div:nth-of-type(3)'); await boton(p, 'Ocultar');
  const [ms, ocultas] = await p.evaluate(() => {
    const h = __ultimo.huella, l = Array.from({ length: 40 }, (_, k) => ({ s: '#g > div:nth-of-type(' + (k + 1) + ')', h })), main = document.querySelector('#g');
    __almaOcultos.poner(l, ''); getComputedStyle(main).height;
    const t = performance.now();
    for (let i = 0; i < 20; i++) { main.appendChild(document.createElement('p')).textContent = 'Nota nueva ' + i; __almaOcultos.pausa(false); }   // la página cambia y se repasa
    return [(performance.now() - t) / 20, [...document.querySelectorAll('#g > div')].filter(e => getComputedStyle(e).display === 'none').length];
  });
  revisa(ocultas === 40 && ms < 10, 'con 3 000 cajas y ' + ocultas + ' ocultas, cada repaso tarda ' + ms.toFixed(2) + ' ms');
}
await nav.close(); servidor.close();
console.log(fallos ? 'FALLARON ' + fallos : 'OK: Ocultar y dormir en la página'); process.exit(fallos ? 1 : 0);
