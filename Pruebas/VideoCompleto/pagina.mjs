// Prueba del JS de un video a pantalla completa (Alma/VideoCompletoReglas.swift) en un navegador de verdad (Chromium de Playwright),
// con páginas de ejemplo locales en dos sitios distintos (127.0.0.1 y localhost). Los videos se graban ahí mismo, de un canvas.
//   node Pruebas/VideoCompleto/pagina.mjs
// No la corre el robot: es la prueba de quien cambia ese JS (el robot sí corre main.swift, la lógica pura).
import { readFileSync } from 'node:fs';
import http from 'node:http';
import { createRequire } from 'node:module';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
const require = createRequire(import.meta.url);
let pw; try { pw = require('playwright'); } catch { pw = require('/opt/node22/lib/node_modules/playwright'); }
const raiz = path.join(path.dirname(fileURLToPath(import.meta.url)), '..', '..');
const s = readFileSync(path.join(raiz, 'Alma', 'VideoCompletoReglas.swift'), 'utf8');
const a = s.indexOf('static let js = #"""'), JS = s.slice(s.indexOf('\n', a) + 1, s.indexOf('\n"""#', a));
let fallos = 0;
const revisa = (ok, que) => { console.log((ok ? '✓ ' : '✗ ') + que); if (!ok) fallos++; };

const VIDEO = `<script>
function arma(v, o) { o = o || {}; var c = document.createElement('canvas'); c.width = 640; c.height = 360; var x = c.getContext('2d'), n = 0;
  setInterval(function () { x.fillStyle = 'hsl(' + (n += 7) + ',60%,50%)'; x.fillRect(0, 0, 640, 360); }, 40);
  v.srcObject = c.captureStream(25); v.muted = !!o.mudo; v.loop = !!o.bucle; v.controls = !!o.controles; return v; }
</script>`;
const paginas = new Map();
const servidor = http.createServer((q, r) => { r.writeHead(200, { 'content-type': 'text/html; charset=utf-8' }); r.end('<!doctype html><meta name=viewport content="width=device-width"><body style="margin:0">' + (paginas.get(q.url) || '')); });
await new Promise((f) => servidor.listen(0, f));
const puerto = servidor.address().port;
paginas.set('/solo', VIDEO + '<input id=q><video id=v style="width:100%;height:600px;display:block"></video><div style="height:3000px"></div><script>arma(v)</script>');
paginas.set('/fondo', VIDEO + '<video id=v style="width:100%;height:600px"></video><script>arma(v,{mudo:1,bucle:1}).play()</script>');
paginas.set('/mudo', VIDEO + '<video id=v style="width:100%;height:600px"></video><script>arma(v,{mudo:1}).play()</script>');
paginas.set('/marco', VIDEO + '<video id=v style="width:100vw;height:100vh;display:block"></video><script>arma(v)</script>');
paginas.set('/con-marco', `<div style="height:100px"></div><iframe id=m src="http://localhost:${puerto}/marco" allow="autoplay" style="width:100%;height:600px;border:0"></iframe><div style="height:3000px"></div>`);
paginas.set('/sombra', VIDEO + '<div id=h></div><script>var r=h.attachShadow({mode:"open"});r.innerHTML="<video style=\\"width:100%;height:600px\\"></video>";arma(r.querySelector("video"));</script>');
paginas.set('/entrar', '<input type=password style="width:200px;height:40px">');
paginas.set('/con-entrar', `<iframe src="http://localhost:${puerto}/entrar" style="width:400px;height:300px"></iframe>`);

const nav = await pw.chromium.launch({ args: ['--autoplay-policy=no-user-gesture-required'] });
const ctx = await nav.newContext({ viewport: { width: 1194, height: 740 }, hasTouch: true });
let dichos = [];
await ctx.exposeBinding('__dijo', (_, o) => { dichos.push(o); });
await ctx.addInitScript('window.webkit={messageHandlers:{almaVideo:{postMessage:function(o){window.__dijo(JSON.parse(JSON.stringify(o)))}}}};');
await ctx.addInitScript(`addEventListener('DOMContentLoaded',function(){${JS}\n});`);
const ultimo = () => dichos[dichos.length - 1];
const abre = async (u) => { const p = await ctx.newPage(); dichos = []; await p.goto(`http://127.0.0.1:${puerto}${u}`); await p.waitForTimeout(500); return p; };
const espera = (p, ms = 500) => p.waitForTimeout(ms);

let p = await abre('/solo');
revisa(dichos.length === 0, 'sin video corriendo no dice nada');
await p.evaluate(() => v.play()); await espera(p);
revisa(ultimo()?.video?.sonido && !ultimo().video.fondo && Math.round(ultimo().video.ancho) >= 1170 && ultimo().video.alto === 600 && ultimo().video.visto === 1, 'al correr dice cuánto mide y que se ve entero');
const n = dichos.length; await espera(p, 2400);
revisa(dichos.length - n >= 2 && dichos.length - n <= 3, 'mientras corre, avisa cada segundo');
await p.evaluate(() => scrollTo(0, 500)); await espera(p, 1300);
revisa(ultimo().video.visto < 0.4, 'al bajar la página, dice que casi no se ve');
await p.evaluate(() => scrollTo(0, 0)); await p.focus('#q'); await espera(p);
revisa(ultimo().campo === true, 'con un campo activo lo dice');
await p.evaluate(() => q.blur()); await espera(p);
revisa(ultimo().campo === false && ultimo().video, 'al soltarlo, también');
await p.evaluate(() => v.pause()); await espera(p);
revisa(ultimo().video === null, 'en pausa lo dice en seguida');
const k = dichos.length; await espera(p, 2500);
revisa(dichos.length === k, 'y después se calla');
await p.close();

p = await abre('/fondo');
revisa(ultimo()?.video?.fondo === true, 'un fondo en silencio y en bucle se reconoce');
await p.close();
p = await abre('/mudo');
revisa(ultimo()?.video && !ultimo().video.sonido && !ultimo().video.tocado && !ultimo().video.fondo, 'en silencio: sin sonido y sin tocar');
await p.evaluate(() => v.dispatchEvent(new PointerEvent('pointerdown', { bubbles: true, clientX: 300, clientY: 300 })) && v.dispatchEvent(new PointerEvent('pointerup', { bubbles: true, clientX: 300, clientY: 300 }))); await espera(p);
revisa(!ultimo().video.tocado, 'un toque inventado por la página no cuenta');
await p.touchscreen.tap(300, 300); await espera(p);
revisa(ultimo().video.tocado === true, 'el dedo de la persona, sí');
await p.close();

p = await abre('/solo');
await p.evaluate(() => { v.style.opacity = 0; v.play(); }); await espera(p);
revisa(!ultimo()?.video, 'un video transparente no cuenta');
await p.evaluate(() => { v.style.opacity = 1; document.body.style.opacity = 0.05; }); await espera(p, 2200);
revisa(!ultimo()?.video, 'ni dentro de algo transparente');
await p.evaluate(() => { document.body.style.opacity = 1; v.style.visibility = 'hidden'; }); await espera(p, 2200);
revisa(!ultimo()?.video, 'ni uno oculto');
await p.evaluate(() => { v.style.visibility = ''; }); await espera(p, 2200);
revisa(!!ultimo()?.video, 'al verse, sí');
await p.close();

p = await abre('/con-marco');
const m = p.frames().find((f) => f.url().includes('localhost'));
await m.evaluate(() => v.play()); await espera(p);
revisa(ultimo()?.video?.visto === 1 && Math.round(ultimo().video.alto) === 600, 'en un marco de otro sitio también se sabe');
await p.evaluate(() => scrollTo(0, 600)); await espera(p, 1400);
revisa(ultimo().video.visto < 0.4, 'y se mide contra la pantalla, no contra el marco');
await p.evaluate(() => m.remove()); const q0 = dichos.length; await espera(p, 1500);
revisa(dichos.slice(q0).every((d) => !d.video) , 'si el marco se va, deja de avisar (la app, sin saber de él, devuelve las barras)');
await p.close();

p = await abre('/sombra');
await p.touchscreen.tap(300, 300); await p.evaluate(() => h.shadowRoot.querySelector('video').play()); await espera(p);
revisa(ultimo()?.video?.tocado === true, 'un reproductor dentro de un componente, desde que se toca');
await p.close();
p = await abre('/con-entrar'); await espera(p);
revisa(ultimo()?.clave === true, 'una contraseña en un marco de otro sitio se avisa');
await p.close();

await nav.close(); servidor.close();
console.log(fallos ? `FALLARON ${fallos}` : 'OK: la página de un video a pantalla completa');
process.exit(fallos ? 1 : 0);
