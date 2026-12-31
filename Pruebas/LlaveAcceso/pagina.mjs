// Prueba del JS de las llaves de acceso (Alma/LlaveAccesoReglas.swift) en un navegador de verdad (Chromium de Playwright), con
// páginas de ejemplo locales en dos sitios distintos (localhost y 127.0.0.1): nunca abre un sitio real.
//   node Pruebas/LlaveAcceso/pagina.mjs
// No la corre el robot: es la prueba de quien cambia ese JS (el robot sí corre main.swift).
import { readFileSync } from 'node:fs';
import http from 'node:http';
import { createRequire } from 'node:module';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
const require = createRequire(import.meta.url);
let pw; try { pw = require('playwright'); } catch { pw = require('/opt/node22/lib/node_modules/playwright'); }
const raiz = path.join(path.dirname(fileURLToPath(import.meta.url)), '..', '..');
const s = readFileSync(path.join(raiz, 'Alma', 'LlaveAccesoReglas.swift'), 'utf8');
const js = (n) => { const a = s.indexOf(`static let ${n} = #"""`); if (a < 0) throw new Error('No encuentro ' + n); return s.slice(s.indexOf('\n', a) + 1, s.indexOf('\n    """#', a)); };
const JS = js('js'), IR = js('jsIr'), MARCOS = js('jsMarcos');
let fallos = 0;
const revisa = (ok, que) => { console.log((ok ? '✓ ' : '✗ ') + que); if (!ok) fallos++; };

// La página mira al empezar, como las de verdad: si cree que hay llaves de acceso, no enseña la contraseña.
const ENTRA = `<script>var habia = !!window.PublicKeyCredential;</script><body><script>document.body.innerHTML = habia ? '<button id=llave>Usar llave de acceso</button>' : '<input id=u autocomplete=username><input id=c type=password>';</script>`;
const paginas = {
  '/entrar': ENTRA,
  '/con-marco': '<script>var habia = !!window.PublicKeyCredential;</script><iframe src="http://127.0.0.1:PUERTO/entrar" allow="publickey-credentials-get *"></iframe>',
  '/marcos': '<iframe src="http://127.0.0.1:PUERTO/usar" allow="camera; publickey-credentials-get *"></iframe><iframe src="http://sin.ejemplo:1/x" allow="camera"></iframe><iframe src="http://nada.ejemplo:1/x"></iframe>',
  '/usar': '<body><button id=b onclick="window.tocado=1">Usar contraseña</button><script>if (location.search) document.body.innerHTML += "<input id=c type=password>";</script>',
  '/insiste': '<script>var dijo = navigator.credentials.get({ publicKey: { challenge: 1 } }).then(() => "nada", (e) => e.name + (e instanceof DOMException));</script>',
  '/vacia': '<body></body>',
};
const servidor = http.createServer((q, r) => { r.writeHead(200, { 'content-type': 'text/html; charset=utf-8' }); r.end('<!doctype html><meta name=viewport content="width=device-width">' + (paginas[q.url.split('?')[0]] || '').replace('PUERTO', servidor.address().port)); });
await new Promise((f) => servidor.listen(0, f));
const base = 'http://localhost:' + servidor.address().port;
const nav = await pw.chromium.launch();
const con = async (script) => {
  const ctx = await nav.newContext({ viewport: { width: 390, height: 844 }, hasTouch: true });
  await ctx.addInitScript('window.__avisos=[];window.webkit={messageHandlers:{almaLlaveAcceso:{postMessage:function(o){window.__avisos.push(o)}}}};');
  // La función de siempre, contada: así se ve qué le llega.
  await ctx.addInitScript('window.__siempre=0;if(window.CredentialsContainer)CredentialsContainer.prototype.get=({get(){window.__siempre++;return Promise.resolve(null)}}).get;');
  if (script) await ctx.addInitScript(script);
  await ctx.route('https://hub.spacioam.com/**', (r) => r.fulfill({ contentType: 'text/html', body: ENTRA }));
  return ctx;
};

// Antes: así se ve hoy
let ctx = await con(''), p = await ctx.newPage();
await p.goto(base + '/entrar');
revisa(await p.locator('#llave').count() === 1 && await p.locator('#c').count() === 0, 'antes: la página cree que hay llaves de acceso y no enseña la contraseña');
await ctx.close();

ctx = await con(JS); p = await ctx.newPage();
await p.goto(base + '/entrar');
revisa(await p.locator('#c').count() === 1 && await p.locator('#llave').count() === 0, 'después: enseña el usuario y la contraseña');
revisa(await p.evaluate(() => typeof PublicKeyCredential === 'undefined' && !('PublicKeyCredential' in window)), 'no queda rastro de la función');
revisa(await p.evaluate(() => typeof navigator.credentials.get === 'function' && navigator.credentials.get.name === 'get' && navigator.credentials.get.length === 0 && navigator.credentials.create.name === 'create'), 'la página que solo mira si existe navigator.credentials la encuentra igual');
revisa(await p.evaluate(() => navigator.credentials.get({ password: true }).then((v) => v === null && window.__siempre === 1)), 'lo que no es llave de acceso pasa a la función de siempre');
revisa(await p.evaluate(() => navigator.credentials.get().then(() => window.__siempre === 2)), 'sin argumentos, también');
revisa(await p.evaluate(() => window.__avisos.length === 0), 'mirar no saca el aviso');

await p.goto(base + '/insiste');
let r = await p.evaluate(async () => [await dijo, window.__avisos, window.__siempre]);
revisa(r[2] === 0 && r[0] === 'NotAllowedErrortrue' && r[1].length === 1 && r[1][0] === true, 'si insiste, contesta «no» en el acto y avisa sin un dato de la página');
r = await p.evaluate(async () => {
  const n = window.__avisos.length, c = new AbortController(); let v = 'espera';
  const q = navigator.credentials.get({ publicKey: {}, mediation: 'conditional', signal: c.signal }).then(() => { v = 'si'; }, (e) => { v = e.name; });
  await new Promise((f) => setTimeout(f, 200)); const antes = v; c.abort(); await q;
  return [antes, v, window.__avisos.length - n];
});
revisa(r.join() === 'espera,AbortError,0', 'la sugerencia en el campo espera callada y se suelta cuando la página la cancela');
r = await p.evaluate(async () => { const n = window.__avisos.length; const e = await navigator.credentials.create({ publicKey: {} }).catch((e) => e.name); return [e, window.__avisos.length - n]; });
revisa(r.join() === 'NotAllowedError,0', 'crear una tampoco, y sin aviso');

await p.goto(base + '/con-marco'); await p.waitForTimeout(300);
const marco = p.frames().find((f) => f.url().includes('127.0.0.1'));
revisa(await p.evaluate(() => habia === false) && await marco.evaluate(() => habia === false && !!document.querySelector('#c')), 'también en un marco de otro dominio');

await p.goto(base + '/marcos');
revisa((await p.evaluate(MARCOS)).join() === 'localhost,127.0.0.1', 'solo cuenta el marco al que la página le dio permiso');
const dentro = p.frames().find((f) => f.url().includes('127.0.0.1'));
revisa(await dentro.evaluate(IR + '(["127.0.0.1"])') === '' && await dentro.evaluate(() => window.tocado === undefined), '«Ir a la contraseña» dentro de un marco no toca nada');
await dentro.goto(dentro.url() + '?campo');
revisa(await dentro.evaluate(IR + '(["localhost"])') === '' && await dentro.evaluate(() => document.querySelector('#c').style.outline === ''), 'si el marco ya es de otro dominio, no hace nada');
revisa(await dentro.evaluate(IR + '(["127.0.0.1"])') === 'clave' && await dentro.evaluate(() => window.tocado === undefined && document.querySelector('#c').style.outline !== ''), 'ahí solo marca el campo');

await p.goto('https://hub.spacioam.com/entrar');
revisa(await p.evaluate(() => habia && typeof PublicKeyCredential === 'function' && navigator.credentials.get({ publicKey: {} }).then(() => window.__siempre === 1 && window.__avisos.length === 0)), 'en Spacio AM no cambia nada');

// «Ir a la contraseña»
const ir = async (html) => { await p.goto(base + '/vacia'); await p.evaluate((h) => { document.body.innerHTML = h; window.tocados = []; document.addEventListener('click', (e) => { tocados.push(e.target.id); e.preventDefault(); }); }, html); return [await p.evaluate(IR + '(["localhost"])'), await p.evaluate(() => tocados.join()), await p.evaluate(() => [...document.querySelectorAll('input')].filter((e) => e.style.outline).map((e) => e.id).join()), await p.evaluate(() => document.activeElement === document.body)]; };
const es = (r, que, toco, marco) => r[0] === que && r[1] === toco && r[2] === marco && r[3];
revisa(es(await ir('<div style="height:2000px"></div><input id=u type=email><input id=c type=password><a href="#" id=o>¿Olvidaste tu contraseña?</a>'), 'clave', '', 'c'), 'marca la contraseña, sin poner el cursor ni tocar nada');
revisa(await p.evaluate(() => { const x = document.querySelector('#c').getBoundingClientRect(); return x.top > 0 && x.bottom < innerHeight; }), 'y la deja a la vista');
revisa(await p.evaluate(IR + '(["otro.com"])') === '', 'si la página ya es otro sitio, no hace nada');
await p.click('#c');
revisa(await p.evaluate(() => document.querySelector('#c').style.outline === ''), 'al tocarla, la marca se va');
revisa(es(await ir('<input id=u type=email><button id=k>Usar llave de acceso</button><button id=b>Usar contraseña</button>'), 'camino', 'b', ''), 'sin campo, toca «Usar contraseña»');
revisa(es(await ir('<input id=u name=email type=text><a href="#" id=o>¿Olvidaste tu contraseña?</a><a href="#" id=f>Forgot password?</a><a href="#" id=r>Reset password</a>'), 'usuario', '', 'u'), 'nunca «¿Olvidaste tu contraseña?»: marca el usuario');
revisa(es(await ir('<button id=n>Cancel</button><button id=b>Try another way</button>'), 'camino', 'b', ''), 'si no hay más, «Probar de otra forma»');
revisa(es(await ir('<input id=q type=search><input id=n type=password autocomplete=new-password><input id=h type=password style="display:none"><button id=x>Crear contraseña</button>'), '', '', ''), 'un buscador, una contraseña nueva o una escondida no cuentan');

await nav.close(); servidor.close();
console.log(fallos ? `\n${fallos} fallo(s).` : '\nTodo bien.');
process.exit(fallos ? 1 : 0);
