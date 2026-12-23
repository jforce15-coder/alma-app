// Prueba del JS del Navegador de Alma en un navegador de verdad (Chromium de Playwright), con páginas de ejemplo locales:
// nunca abre un sitio real (toda petición de red se corta). Saca el JS tal cual de Alma/Navegador.swift (jsPrivada) y de
// Alma/ManosAlma.swift (script) y revisa la pausa de privacidad, la lectura barata y que la página no vea marcas de Alma.
// También (ideas de Obscura, LecturaPagina.swift): el texto principal tipo Readability, los formularios, cuándo basta el
// texto en vez de una captura y el vigía de «página lista» (red quieta, DOM quieto, sin ruedas de «cargando»).
//   node Pruebas/Navegador/pagina.mjs [carpeta para capturas]
// Necesita Playwright (npm i -g playwright && npx playwright install chromium). No la corre el robot: es la prueba de quien
// cambia ese JS (el robot sí corre Pruebas/Navegador/main.swift, la lógica pura).
import { readFileSync, mkdirSync } from 'node:fs';
import http from 'node:http';
import { createRequire } from 'node:module';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const require = createRequire(import.meta.url);
let pw; try { pw = require('playwright'); } catch { pw = require('/opt/node22/lib/node_modules/playwright'); }
const raiz = path.join(path.dirname(fileURLToPath(import.meta.url)), '..', '..');
const crudo = (archivo, nombre) => {
  const s = readFileSync(path.join(raiz, 'Alma', archivo), 'utf8');
  const i = s.indexOf(nombre + ' = #"""'); if (i < 0) throw new Error('No encuentro ' + nombre);
  const a = s.indexOf('\n', i) + 1, b = s.indexOf('\n"""#', a);
  return s.slice(a, b);
};
const CAMPOS = '(function(){ if (window.__almaCampoTarjeta) return; var N = ' + crudo('TarjetaCampos.swift', 'static let lista') + ';\n' + crudo('TarjetaCampos.swift', 'static let jsCampo') + '\n';
const PRIVADA = CAMPOS + crudo('Navegador.swift', 'static let jsPrivadaPagina'), MANOS = crudo('ManosAlma.swift', 'static let script');
const VIGIA = crudo('LecturaPagina.swift', 'static let jsVigia');
const capturas = process.argv[2];
if (capturas) mkdirSync(capturas, { recursive: true });

let fallos = 0;
const revisa = (ok, que) => { console.log((ok ? '✓ ' : '✗ ') + que); if (!ok) fallos++; };

const navegador = await pw.chromium.launch();
const ctx = await navegador.newContext({ viewport: { width: 390, height: 844 }, deviceScaleFactor: 2, hasTouch: true });
// Páginas de ejemplo servidas por un servidor local de verdad (en 127.0.0.1): así el vigía corre desde que empiezan y las
// peticiones dejan su huella de tiempos, como en un sitio real. /lento tarda 700 ms.
const paginas = new Map();
const servidor = http.createServer((q, s) => setTimeout(() => {
  s.writeHead(200, { 'content-type': 'text/html; charset=utf-8' });
  s.end(paginas.get(q.url) || 'ok');
}, q.url === '/lento' ? 700 : 0));
await new Promise(f => servidor.listen(0, '127.0.0.1', f));
const base = 'http://127.0.0.1:' + servidor.address().port;
await ctx.route('**/*', async r => {
  const u = r.request().url();
  if (u.startsWith('data:') || u.startsWith(base + '/')) return r.continue();
  return r.fulfill({ status: 200, contentType: 'text/html', body: '<html><body></body></html>' });
});
await ctx.addInitScript(VIGIA);
await ctx.addInitScript(() => { window.__avisos = []; window.webkit = { messageHandlers: { almaPrivada: { postMessage: o => window.__avisos.push(o) } } }; });

const estilo = '<meta name="viewport" content="width=device-width"><style>body{font:16px -apple-system,system-ui,sans-serif;margin:0;padding:24px;color:#3E3F3F}input,button{font:inherit;display:block;margin:10px 0;padding:10px;width:100%;box-sizing:border-box;border:1px solid #ccc;border-radius:10px}button{background:#3E3F3F;color:#fff;border:0}</style>';
async function abrir(cuerpo) {
  const p = await ctx.newPage();
  await p.setContent('<!doctype html><html><head><title>Ejemplo</title>' + estilo + '</head><body>' + cuerpo + '</body></html>');
  await p.evaluate(PRIVADA + '\n;window.__almaPrivadaVigilar();');
  return p;
}
async function abrirSitio(cuerpo) {
  const u = '/p' + paginas.size;
  paginas.set(u, '<!doctype html><html><head><title>Ejemplo</title>' + estilo + '</head><body>' + cuerpo + '</body></html>');
  const p = await ctx.newPage(); await p.goto(base + u);
  return p;
}
const manos = (p, cmd, a = {}) => p.evaluate(([codigo, cmd, a]) => JSON.parse((0, eval)(codigo + '\n;window.__almaManos(' + JSON.stringify(cmd) + ', ' + JSON.stringify(a) + ');')), [PRIVADA + '\n' + MANOS, cmd, a]);
const motivo = p => p.evaluate(() => window.__almaPrivada().motivo);

// 1. Un formulario normal: Alma ve, y la página no ve marcas de Alma en su HTML.
{
  const p = await abrir('<h1>Tu reserva</h1><p>Reserva HM4K2Q del 3 al 5 de diciembre.</p><p>Política de mascotas: no se permiten.</p><label>Nombre <input name="nombre"></label><label>Correo <input type="email" name="correo"></label>' + '<a href="#">Ver más</a>'.repeat(40) + '<button>Buscar</button>');
  revisa(await motivo(p) === '', 'formulario normal: sin pausa');
  const r = await manos(p, 'leer');
  revisa(Array.isArray(r.elementos) && r.elementos.some(l => /campo · Nombre/.test(l)), 'leer_pagina da la lista numerada');
  revisa(await p.evaluate(() => document.querySelectorAll('[data-alma-id]').length) === 0, 'la página no ve marcas de Alma (data-alma-id)');
  revisa(r.elementos.filter(l => /Ver más/.test(l)).length === 3, '«Ver más» ×40 se lee solo 3 veces (más barato)');
  const f = await manos(p, 'leer', { para: 'mascotas' });
  revisa(/mascotas/.test(f.texto) && !/HM4K2Q/.test(f.texto), 'con «para» solo vienen las líneas que importan');
  const id = r.elementos.find(l => /Nombre/.test(l)).split(' · ')[0];
  const e = await manos(p, 'escribir', { id, texto: 'Juan' });
  revisa(e.ok === true && await p.evaluate(() => document.querySelector('[name=nombre]').value) === 'Juan', 'escribir por número sigue funcionando');
  const s = await manos(p, 'senalar', { id: r.elementos.find(l => /Correo/.test(l)).split(' · ')[0], texto: 'Escribe tu correo aquí' });
  revisa(s.ok === true, 'senalar marca el campo (modo guiado)');
  if (capturas) await p.screenshot({ path: path.join(capturas, 'guiado-senalar.png') });
  await p.close();
}

// 2. Contraseña: pausa, nada se lee ni se escribe; con «Listo» se lee, pero nunca el valor.
{
  const p = await abrir('<h1>Entrar</h1><label>Correo <input name="usuario"></label><label>Contraseña <input type="password" name="pw"></label><button>Entrar</button>');
  revisa(await motivo(p) === 'clave', 'una contraseña a la vista pausa');
  revisa((await manos(p, 'leer')).te_toca === true, 'leer_pagina responde te_toca (Alma no ve)');
  revisa((await manos(p, 'escribir', { id: '1', texto: 'x' })).te_toca === true, 'escribir responde te_toca');
  revisa((await manos(p, 'senalar', { id: '1', texto: 'x' })).te_toca === true, 'senalar responde te_toca');
  const av = await p.evaluate(() => window.__avisos[window.__avisos.length - 1]);
  revisa(av && av.clave === true && !('value' in av) && Object.keys(av).every(k => typeof av[k] === 'boolean'), 'el aviso a la app solo lleva sí/no, nunca un valor');
  await p.fill('[name=pw]', 'secreta-123');
  await p.evaluate(() => document.activeElement.blur());
  const l = await manos(p, 'leer', { libre: true });
  revisa(!l.te_toca && !JSON.stringify(l).includes('secreta-123') && l.elementos.some(x => /contraseña · .*\(la escribe Juan\)/.test(x)), 'con «Listo» se lee la página, sin la contraseña');
  await p.focus('[name=pw]');
  revisa((await manos(p, 'leer', { libre: true })).te_toca === true, 'si Juan vuelve al campo, otra vez te_toca');
  await p.close();
}

// 3. Códigos, tarjetas y lo escondido.
{
  let p = await abrir('<label>Código <input autocomplete="one-time-code" name="c"></label>');
  revisa(await motivo(p) === 'codigo', 'autocomplete one-time-code pausa'); await p.close();
  p = await abrir('<p>Escribe el código que te mandamos</p>' + '<input maxlength="1" style="width:40px;display:inline-block">'.repeat(6));
  revisa(await motivo(p) === 'codigo', 'el código en 6 cajitas pausa'); await p.close();
  p = await abrir('<label>Código de verificación <input name="verif"></label>');
  revisa(await motivo(p) === 'codigo', '«Código de verificación» pausa'); await p.close();
  p = await abrir('<label>Número de tarjeta <input autocomplete="cc-number" name="t"></label>');
  revisa(await motivo(p) === 'tarjeta', 'un campo de tarjeta pausa'); await p.close();
  p = await abrir('<iframe src="https://js.stripe.com/v3/elements" width="300" height="60"></iframe>');
  revisa(await motivo(p) === 'tarjeta', 'el recuadro de pago de Stripe pausa'); await p.close();
  p = await abrir('<label>Código postal <input name="postal"></label><label>Código de cupón <input name="cupon"></label>');
  revisa(await motivo(p) === '', '«Código postal» y «cupón» no pausan'); await p.close();
  p = await abrir('<div style="display:none"><input type="password"></div><p>Hola</p>');
  revisa(await motivo(p) === '', 'una contraseña escondida no pausa'); await p.close();
  p = await abrir('<div style="height:3000px"></div><input type="password" id="abajo">');
  revisa(await motivo(p) === '', 'una contraseña fuera de la pantalla no pausa…');
  await p.focus('#abajo');
  revisa(await motivo(p) === 'clave', '…pero sí cuando tiene el cursor'); await p.close();
}

// 4. «Soy humano»: siempre Juan.
{
  let p = await abrir('<iframe title="reCAPTCHA" src="https://www.google.com/recaptcha/api2/anchor?k=x&size=normal" width="304" height="78"></iframe>');
  revisa(await motivo(p) === 'captcha', 'reCAPTCHA a la vista pausa');
  revisa((await manos(p, 'leer', { libre: true })).te_toca === true, '«Listo» no salta un captcha'); await p.close();
  p = await abrir('<div class="grecaptcha-badge"><iframe title="reCAPTCHA" src="https://www.google.com/recaptcha/api2/anchor?k=x&size=invisible" width="256" height="60"></iframe></div><input type="email">');
  revisa(await motivo(p) === '', 'el sello de reCAPTCHA invisible no pausa'); await p.close();
  p = await abrir('<h1>Verify you are human</h1><p>Press and hold the button</p>');
  revisa(await motivo(p) === 'captcha', '«Verify you are human» pausa'); await p.close();
  p = await abrir('<div class="cf-turnstile" style="width:300px;height:65px"></div>');
  revisa(await motivo(p) === 'captcha', 'Cloudflare Turnstile pausa'); await p.close();
}

// 5. El aviso llega solo cuando la página cambia (aparece el campo de contraseña después).
{
  const p = await abrir('<button id="b">Entrar</button>');
  await p.evaluate(() => { const i = document.createElement('input'); i.type = 'password'; document.body.appendChild(i); });
  await p.waitForTimeout(500);
  const av = await p.evaluate(() => window.__avisos.map(a => a.clave));
  revisa(av[0] === false && av[av.length - 1] === true, 'al aparecer una contraseña, la app se entera sola (en ~¼ s)');
  await p.close();
}

// 6. Leer rápido (Obscura): el texto principal sin menú, pie ni barra lateral; los formularios con sus números.
{
  const nota = 'La casa tiene tres habitaciones, dos baños y una terraza con vista al volcán, a cinco minutos del centro. ';
  const p = await abrir('<header><nav><a href="#">Inicio</a><a href="#">Precios</a><a href="#">Blog del menú</a></nav></header>' +
    '<aside><a href="#">Enlace lateral uno</a><p><a href="#">Publicidad de la barra lateral con muchos enlaces y nada de contenido útil</a></p></aside>' +
    '<div class="contenido"><h1>Casa Antigua 1104</h1>' + ('<p>' + nota + 'Check-in a las 15:00, salida a las 11:00, con estacionamiento incluido.</p>').repeat(5) + '</div>' +
    '<form aria-label="Reservar"><label>Fecha de llegada <input name="llegada"></label><label>Huéspedes <input name="huespedes" type="number"></label><button type="submit">Reservar ahora</button></form>' +
    '<footer><p>Pie de página: todos los derechos reservados, aviso legal, cookies, contacto y redes sociales.</p></footer>');
  const r = await manos(p, 'leer', { medir: true });
  revisa(/volcán/.test(r.texto) && /Casa Antigua 1104/.test(r.texto), 'el texto principal trae el contenido y el título');
  revisa(!/Pie de página/.test(r.texto) && !/barra lateral/.test(r.texto) && !/Blog del menú/.test(r.texto), 'sin menú, pie ni barra lateral');
  const f = (r.formularios || [])[0];
  revisa(f && f.nombre === 'Reservar' && f.campos.length === 2 && /Fecha de llegada/.test(f.campos[0]) && /Reservar ahora ⚠/.test(f.enviar), 'el formulario: sus campos y su botón (con ⚠, envía algo)');
  const id = f.campos[0].split(' · ')[0];
  revisa(r.elementos.some(l => l.startsWith(id + ' · campo · Fecha de llegada')), 'los números del formulario son los mismos de la lista');
  revisa(r.medida && r.medida.caracteres > 280 && r.medida.pantalla < 0.25, 'medida: mucho texto y sin fotos grandes → basta el texto');
  revisa(await p.evaluate(() => fetch.toString().includes('[native code]') && XMLHttpRequest.prototype.open.toString().includes('[native code]')), 'el vigía no toca fetch ni XHR de la página');
  await p.close();
}
{
  const foto = 'data:image/svg+xml,' + encodeURIComponent('<svg xmlns="http://www.w3.org/2000/svg" width="400" height="300"><rect width="400" height="300" fill="#E9826A"/></svg>');
  const p = await abrir('<img src="' + foto + '" style="width:100%;height:600px;display:block"><p>Foto del baño</p>');
  const r = await manos(p, 'leer', { medir: true });
  revisa(r.medida.pantalla >= 0.45 && r.medida.medios >= 1, 'una foto que llena la pantalla → va la captura');
  await p.close();
}

// 7. Página lista (Obscura): ruedas de «cargando», DOM que cambia y peticiones que terminan.
{
  const p = await abrirSitio('<div id="r" class="spinner" style="width:30px;height:30px;border:3px solid #ccc"></div><p>Cargando tus reservas…</p>');
  await p.waitForTimeout(600);
  let m = await manos(p, 'medir');
  revisa(m.ruedas === 1 && m.estado === 'complete', 'una rueda de «cargando» a la vista: no está lista');
  await p.evaluate(() => document.getElementById('r').remove());
  m = await manos(p, 'medir');
  revisa(m.ruedas === 0 && m.dom < 300, 'quitar la rueda cuenta como cambio del DOM (todavía no está quieta)');
  await p.waitForTimeout(400);
  m = await manos(p, 'medir');
  revisa(m.dom >= 300, 'a los 400 ms sin cambios, el DOM está quieto');
  await p.evaluate(() => { const a = document.createElement('div'); a.setAttribute('aria-busy', 'true'); a.style.cssText = 'width:20px;height:20px'; document.body.appendChild(a); });
  revisa((await manos(p, 'medir')).ruedas === 1, 'aria-busy cuenta como rueda');
  await p.evaluate(() => document.querySelector('[aria-busy]').remove());
  await p.evaluate(() => fetch('/lento').then(r => r.text()).catch(() => {}));
  m = await manos(p, 'medir');
  revisa(m.red < 500, 'una petición que acaba de terminar: la red no está quieta');
  await p.waitForTimeout(600);
  m = await manos(p, 'medir');
  revisa(m.red >= 500 && m.ruedas === 0, 'a los 600 ms sin peticiones, la red está quieta');
  const oculta = await abrir('<div class="loader" style="display:none;width:40px;height:40px"></div><div class="skeleton" style="width:200px;height:20px;visibility:hidden"></div>');
  revisa((await manos(oculta, 'medir')).ruedas === 0, 'una rueda escondida no cuenta');
  await oculta.close(); await p.close();
}

// Pedidos (PedidosYa, 7-dic-2026): ver un pedido solo lee (sin ⚠), las tarjetas sin enlace se ven y se tocan, y si algo
// tapa el toque Alma lo dice. Página de ejemplo, sin datos reales.
{
  const p = await abrir('<h1>Mis pedidos</h1>' +
    '<a id="ped" href="/order-details?orderId=111&origin=myOrders">Restaurante de prueba · Entregado · Pago con tarjeta · Q120</a>' +
    '<div class="card" id="card" style="cursor:pointer;padding:16px;border:1px solid #ccc"><b>Otro restaurante</b><p>Entregado · Q80</p></div>' +
    '<a href="/checkout">Pagar ahora</a><button>Repetir pedido y pagar</button>' +
    '<script>window.__toques = 0; document.getElementById("card").addEventListener("click", () => window.__toques++); document.getElementById("ped").addEventListener("click", ev => { ev.preventDefault(); window.__abrio = 1; });</script>');
  const r = await manos(p, 'leer');
  const linea = re => r.elementos.find(l => re.test(l)) || '';
  revisa(/Restaurante de prueba/.test(linea(/Restaurante de prueba/)) && !/⚠/.test(linea(/Restaurante de prueba/)), 'un pedido (order-details) no lleva ⚠');
  revisa(/tarjeta · Otro restaurante/.test(linea(/Otro restaurante/)) && !/⚠/.test(linea(/Otro restaurante/)), 'la tarjeta sin enlace sale como «tarjeta», sin ⚠');
  revisa(/⚠/.test(linea(/Pagar ahora/)), '«Pagar ahora» (checkout) sí lleva ⚠');
  revisa(/⚠/.test(linea(/Repetir pedido y pagar/)), '«Repetir pedido y pagar» sí lleva ⚠');
  const t1 = await manos(p, 'tocar', { id: linea(/Restaurante de prueba/).split(' · ')[0] });
  revisa(t1.ok === true && !t1.necesita_permiso && await p.evaluate(() => window.__abrio === 1), 'tocar el pedido lo toca sin pedir permiso');
  const t2 = await manos(p, 'tocar', { id: linea(/Otro restaurante/).split(' · ')[0] });
  revisa(t2.ok === true && await p.evaluate(() => window.__toques) === 1, 'tocar la tarjeta dispara su clic');
  const t3 = await manos(p, 'tocar_texto', { texto: 'Entregado' });
  revisa(t3.ok === true && !t3.riesgo, 'tocar_texto «Entregado» no responde riesgo');
  await p.close();
  // El Macro en una lista sin enlaces: cuenta las tarjetas (todas o las de un mes) y las toca por su orden.
  const m = await abrir('<h1>Mis pedidos</h1>' + [['5 de dic', 'A'], ['30 de nov', 'B'], ['29 de nov', 'C'], ['28 de nov', 'D']].map(([f, n]) =>
    '<div class="c" data-n="' + n + '" style="cursor:pointer;padding:60px 16px;border:1px solid #ccc"><span>Entregado</span> <b>' + f + '</b> Tienda ' + n + ' Q 80.10 <button>Opinar</button><button>Repetir</button></div>').join('') +
    '<script>window.__t = []; document.querySelectorAll(".c").forEach(c => c.addEventListener("click", ev => { if (ev.target.tagName !== "BUTTON") window.__t.push(c.dataset.n); }));</script>');
  const c0 = await manos(m, 'tarjetas', {}), c1 = await manos(m, 'tarjetas', { filtro: 'de nov' });
  revisa(c0.cuantas === 4 && c1.cuantas === 3 && /30 de nov/.test(c1.muestra[0]), 'el Macro cuenta las tarjetas: 4 en total, 3 «de nov»');
  const k1 = await manos(m, 'tocar_tarjeta', { filtro: 'de nov', n: 1 });
  revisa(k1.ok === true && /29 de nov/.test(k1.texto) && (await m.evaluate(() => window.__t.join())) === 'C', 'toca la segunda de noviembre (y no un botón de adentro), y devuelve su texto');
  const k9 = await manos(m, 'tocar_tarjeta', { filtro: 'de nov', n: 9 });
  revisa(k9.ok === false && k9.falta === true && k9.hay === 3 && (await m.evaluate(() => window.__t.length)) === 1, 'si esa tarjeta no ha cargado, no toca nada y lo dice');
  await m.close();
  const q = await abrir('<div style="height:900px"></div><div id="card" style="cursor:pointer;padding:16px">Otro restaurante · Entregado · Q80</div><div style="height:900px"></div>' +
    '<div id="tapa" style="position:fixed;left:0;right:0;top:0;bottom:0;background:#fff">Abre la app <button>Ahora no</button></div>');
  const rq = await manos(q, 'leer');
  const id = (rq.elementos.find(l => /Otro restaurante/.test(l)) || '').split(' · ')[0];
  const t4 = await manos(q, 'tocar', { id });
  revisa(t4.tapado === true && /Ahora no|Abre la app/.test(t4.tapado_por || '') && !!t4.id_tapa, 'con un aviso encima, tocar dice qué lo tapa (sin tocar)');
  await q.close();
  // 7-dic-2026: el recorrido se quedó en 16 de ~100 pedidos. Una lista larga como la de PedidosYa: carga de 10 en 10 al bajar y
  // solo deja en la página el tramo que se ve (quita los de arriba). Al volver de un pedido, la lista empieza otra vez arriba.
  // El recorrido tiene que tocar cada tarjeta de noviembre una vez, sin repetir, y terminar al final. Datos inventados.
  for (const caja of [false, true]) {
    const larga = await abrir('<h1>Mis pedidos</h1>' + (caja ? '<div id="caja" style="height:700px;overflow-y:auto">' : '<div id="caja">') + '<div id="arriba"></div><div id="v"></div><div id="abajo"></div></div><script>' +
      'const C = ' + (caja ? 'caja' : 'null') + ', Y = () => C ? C.scrollTop : scrollY, ALTURA = () => C ? C.clientHeight : innerHeight, TOTAL = () => C ? C.scrollHeight : document.body.scrollHeight;' +
      'const T = []; for (let i = 0; i < 5; i++) T.push((5 - i) + " de dic"); for (let i = 0; i < 60; i++) T.push((30 - Math.floor(i / 2)) + " de nov");' +
      'for (let i = 0; i < 4; i++) T.push("31 de oct"); for (let i = 0; i < 6; i++) T.push((20 - i) + " de sep"); for (let i = 0; i < 20; i++) T.push((30 - i) + " de nov");' +
      'const ALTO = 120; let cargadas = 10; window.__t = [];' +
      'function pinta() { const de = Math.max(0, Math.floor(Y() / ALTO) - 3), a = Math.min(cargadas, de + 16);' +
      '  arriba.style.height = (de * ALTO) + "px"; abajo.style.height = ((cargadas - a) * ALTO) + "px";' +
      '  v.innerHTML = ""; for (let i = de; i < a; i++) { const c = document.createElement("div"); c.style.cssText = "cursor:pointer;height:" + (ALTO - 2) + "px;border:1px solid #ccc";' +
      '    c.innerHTML = "<span>Entregado</span> <b>" + T[i] + "</b> Tienda " + i + " Q " + (10 + i) + ".50 <button>Repetir</button>"; c.onclick = ev => { if (ev.target.tagName !== "BUTTON") window.__t.push(i); }; v.appendChild(c); }' +
      '  if (Y() + ALTURA() > TOTAL() - 200 && cargadas < T.length) setTimeout(() => { cargadas = Math.min(T.length, cargadas + 10); pinta(); }, 50); }' +
      '(C || window).addEventListener("scroll", pinta); pinta(); window.__volver = () => { cargadas = 10; if (C) C.scrollTop = 0; scrollTo(0, 0); pinta(); };</script>');
    // Misma regla que MacroReglas.trasFalta: baja mientras se mueva; quieta 4 vueltas → UNA vez arriba a repasar; luego, fin.
    const claves = []; let vueltas = 0, quieta = 0, repasada = false, arriba = false, fin = false;
    while (vueltas++ < 3000) {
      const r = await manos(larga, 'tocar_nueva', { filtro: 'de nov', hechas: claves, desde_arriba: arriba }); arriba = false;
      if (r.ok) { claves.push(r.clave); quieta = 0; repasada = false; await larga.evaluate(() => window.__volver()); continue; }
      if (!r.falta) break;
      if (r.corte) { if (repasada) { fin = true; break; } repasada = true; quieta = 0; arriba = true; }   // pasó el bloque del mes
      else if (r.movio) quieta = 0; else if (++quieta >= 4) { if (repasada) { fin = true; break; } repasada = true; quieta = 0; arriba = true; }
      await new Promise(z => setTimeout(z, 120));
    }
    const tocadas = await larga.evaluate(() => window.__t);
    revisa(fin && tocadas.length === 60 && new Set(tocadas).size === 60 && tocadas.every(i => i >= 5 && i < 65), (caja ? 'en un recuadro con su propio desplazamiento: ' : '') + 'lista larga que quita lo de arriba: toca las 60 de noviembre una vez cada una y termina al pasar el mes, sin seguir al noviembre del año anterior (tocó ' + tocadas.length + ')');
    revisa(new Set(claves).size === 60 && claves.every(k => /de nov/.test(k)), (caja ? '(recuadro) ' : '') + '…recordando cada una por su texto (las que la página se saltó entran en el repaso, al final)');
    await larga.close();
  }
  // Atado al año (8-dic-2026): si la tarjeta dice el año, la de otro año no calza aunque traiga «de nov»; y pasado el
  // bloque, tocar_nueva avisa el corte en vez de bajar. Datos inventados.
  const anios = await abrir('<h1>Mis pedidos</h1>' + ['2 de dic de 2026', '30 de nov de 2026', '29 de nov de 2026', '30 de nov de 2025', '29 de nov de 2025', '28 de nov de 2025'].map((f, n) =>
    '<div class="c" data-n="' + n + '" style="cursor:pointer;padding:40px 16px;border:1px solid #ccc"><span>Entregado</span> <b>' + f + '</b> Tienda ' + n + ' Q 2025.50</div>').join('') +
    '<script>window.__t = []; document.querySelectorAll(".c").forEach(c => c.addEventListener("click", () => window.__t.push(Number(c.dataset.n))));</script>');
  const ca = [], ra = [];
  for (let k = 0; k < 5; k++) { const r = await manos(anios, 'tocar_nueva', { filtro: 'de nov', hechas: ca, anio: 2026 }); ra.push(r); if (r.ok) ca.push(r.clave); else break; }
  const ta = await anios.evaluate(() => window.__t);
  revisa(ta.join() === '1,2' && ra[2] && ra[2].falta === true && ra[2].corte === true, 'atado al año: toca solo noviembre de 2026 y avisa el corte, sin bajar a 2025 (tocó ' + ta.join() + ')');
  const sinAnio = await manos(anios, 'tarjetas', { filtro: 'de nov' });
  revisa(sinAnio.cuantas === 5, 'sin año pedido, contar sigue viendo todas las «de nov» (5)');
  await anios.close();
}

await navegador.close(); servidor.close();
console.log(fallos ? 'FALLARON ' + fallos : 'OK: el JS del Navegador de Alma');
process.exit(fallos ? 1 : 0);
