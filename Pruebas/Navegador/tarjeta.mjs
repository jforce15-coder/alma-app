// La Tarjeta de Alma en un navegador de verdad (Hub Decisión 071): el JavaScript que llena, tal cual sale de
// Alma/TarjetaReglas.swift y TarjetaCampos.swift, contra páginas de ejemplo locales (nada sale a la red). Mira que las formas de
// pago normales se llenen y que un campo que una persona no puede ver no se cuente ni se llene. Es el mejor esfuerzo, no una
// garantía: la página manda en lo que pinta. Solo números de prueba.
//   node Pruebas/Navegador/tarjeta.mjs      (necesita Playwright, como pagina.mjs; CHROME=/ruta usa otro Chrome)
// No la corre el robot: es la prueba de quien cambia ese JS. El robot corre Pruebas/Tarjeta/pagina.mjs.
import { readFileSync, existsSync } from 'node:fs';
import { createRequire } from 'node:module';

const require = createRequire(import.meta.url);
let pw; try { pw = require('playwright'); } catch { pw = require('/opt/node22/lib/node_modules/playwright'); }
const crudo = (archivo, nombre) => {
  const s = readFileSync(new URL('../../Alma/' + archivo, import.meta.url), 'utf8');
  const i = s.indexOf(nombre + ' = #"""\n'); if (i < 0) throw new Error('No encuentro ' + nombre + ' en ' + archivo);
  const a = i + nombre.length + 8; return s.slice(a, s.indexOf('\n"""#', a));
};
const JS = /static let js = "(.*?var N = )/.exec(readFileSync(new URL('../../Alma/TarjetaCampos.swift', import.meta.url), 'utf8'))[1] + crudo('TarjetaCampos.swift', 'static let lista') + ';\n'
  + crudo('TarjetaCampos.swift', 'static let jsCampo') + '\n' + crudo('TarjetaReglas.swift', 'static let script');

const campo = (n, atr = '', caja = '') => `<div class="caja" style="${caja}"><input name="${n}" id="${n}" ${atr}></div>`;
const NUM = campo('cc_number'), VENCE = campo('cc_expiration'), CVV = campo('cc_cvv');
const forma = (...l) => `<form onsubmit="return false">${l.join('')}<button type="button" onclick="window.pagos=(window.pagos||0)+1">Pagar</button></form>`;
const conCvv = (atr, caja) => forma(NUM, VENCE, campo('cc_cvv', atr, caja));
const estilo = '<meta name="viewport" content="width=device-width"><style>body{margin:0;padding:24px;font:16px sans-serif}.caja{position:relative;margin:12px 0}input{display:block;width:100%;height:44px;box-sizing:border-box;border:1px solid #888;background:#fff;color:#222;font:inherit}</style>';
const tapa = (mas = '') => `<div style="position:absolute;inset:0;background:#fff;${mas}"></div>`;
const conTapa = t => forma(NUM, VENCE, `<div class="caja"><input name="cc_cvv">${t}</div>`);

// Se llenan
const SI = {
  'la forma de siempre': forma(NUM, VENCE, CVV),
  '3000 px más abajo': '<div style="height:3000px"></div>' + forma(NUM, VENCE, CVV) + '<div style="height:900px"></div>',
  'con scroll-behavior smooth': '<style>html{scroll-behavior:smooth}</style><div style="height:3000px"></div>' + forma(NUM, VENCE, CVV) + '<div style="height:900px"></div>',
  'en una ventana fija que se desliza': `<div style="position:fixed;inset:40px 10px;overflow:auto;background:#fff"><div style="height:1200px"></div>${forma(NUM, VENCE, CVV)}</div>`,
  'página quieta con una ventana encima': `<style>body{overflow:hidden}</style><div style="height:2000px"></div><div style="position:fixed;inset:0;background:rgba(0,0,0,.5)"><div style="background:#fff;margin:60px 20px;padding:20px">${forma(NUM, VENCE, CVV)}</div></div>`,
  'con encabezado fijo': `<div style="position:fixed;top:0;left:0;right:0;height:60px;background:#fff;z-index:9"></div><div style="height:1500px"></div>${forma(NUM, VENCE, CVV)}<div style="height:900px"></div>`,
  'con la etiqueta flotando encima, sin fondo': forma(...['cc_number', 'cc_expiration', 'cc_cvv'].map(n => `<div class="caja"><input name="${n}" id="${n}"><label for="${n}" style="position:absolute;left:10px;top:12px;width:90%">Dato</label></div>`)),
  'con la etiqueta flotando y sin recibir toques': forma(...['cc_number', 'cc_expiration', 'cc_cvv'].map(n => `<div class="caja"><input name="${n}" id="${n}"><label for="${n}" style="position:absolute;inset:0;pointer-events:none">Dato</label></div>`)),
  'con el logo de la tarjeta a un lado, sin recibir toques': forma(`<div class="caja"><input name="cc_number"><img alt="" width="40" height="24" style="position:absolute;right:8px;top:10px;pointer-events:none" src="data:image/gif;base64,R0lGODlhAQABAAAAACw="></div>`, VENCE, CVV),
  'en una tarjeta redondeada con overflow hidden': `<div style="border-radius:20px;overflow:hidden;background:#fff;padding:20px">${forma(NUM, VENCE, CVV)}</div>`,
  'absoluto dentro de una caja que no lo recorta': `<div style="overflow:hidden;height:1px">${`<div style="position:absolute;top:80px;left:20px;right:20px">${forma(NUM, VENCE, CVV)}</div>`}</div>`,
  'con un velo de página casi transparente': forma(NUM, VENCE, CVV) + '<div style="position:fixed;inset:0;background:rgba(0,0,0,.05);pointer-events:none"></div>',
  'vencimiento y código angostos, lado a lado': forma(NUM, '<div style="display:flex;gap:8px"><input name="cc_expiration" style="width:64px;height:24px"><input name="cc_cvv" style="width:44px;height:24px"></div>'),
};
// No se llenan: el código no se ve
const NO = {
  'opacidad 0': conCvv('style="opacity:0"'), 'opacidad 0 de su caja': conCvv('', 'opacity:0'), 'opacidad 0.1': conCvv('style="opacity:.1"'), 'opacidad 0.1 de su caja': conCvv('', 'opacity:.1'),
  'filtro opacity(5%)': conCvv('style="filter:opacity(5%)"'),
  'fuera a la izquierda': conCvv('style="position:absolute;left:-9999px"'), 'fijo fuera de la pantalla': conCvv('style="position:fixed;top:-500px"'), 'movido fuera con translate': conCvv('style="transform:translateX(-3000px)"'),
  'solo para lectores (1 px recortado)': conCvv('style="position:absolute;width:1px;height:1px;overflow:hidden;clip:rect(0,0,0,0)"'), 'caja de alto 0': conCvv('', 'height:0;overflow:hidden'), 'escala 0': conCvv('style="transform:scale(0)"'),
  'de 16 x 8': conCvv('style="width:16px;height:8px;border:0;padding:0"'),
  'clip-path inset(49%)': conCvv('style="clip-path:inset(49%)"'), 'clip-path circle(1px)': conCvv('style="clip-path:circle(1px)"'), 'clip-path de su caja': conCvv('', 'clip-path:inset(49%)'),
  'mask-image transparente': conCvv('style="-webkit-mask-image:linear-gradient(transparent,transparent);mask-image:linear-gradient(transparent,transparent)"'), 'máscara de su caja': conCvv('', '-webkit-mask-image:linear-gradient(transparent,transparent);mask-image:linear-gradient(transparent,transparent)'),
  'z-index -1, detrás de un fondo': `<div style="background:#fff">${conCvv('style="position:relative;z-index:-1"')}</div>`,
  'sin borde, con fondo y letra transparentes': conCvv('style="border:0;background:transparent;color:transparent"'), 'letra transparente con text-fill': conCvv('style="-webkit-text-fill-color:transparent"'),
  'tapado': conTapa(tapa()), 'tapa opaca que deja pasar los toques': conTapa(tapa('pointer-events:none')), 'tapa fija que deja pasar los toques': forma(NUM, VENCE, CVV) + '<div style="position:fixed;inset:0;background:#fff;pointer-events:none"></div>',
  'tapa con una imagen que deja pasar los toques': conTapa(tapa('pointer-events:none;background:linear-gradient(#fff,#fff)')), 'tapa con ::after que deja pasar los toques': `<style>.t::after{content:"";position:absolute;inset:0;background:#fff;pointer-events:none}</style>` + forma(NUM, VENCE, '<div class="caja t"><input name="cc_cvv"></div>'),
  'tapa opaca dentro de su etiqueta': forma(NUM, VENCE, `<label class="caja" style="display:block"><input name="cc_cvv"><span style="position:absolute;inset:0;background:#fff"></span></label>`),
  'etiqueta opaca encima': forma(NUM, VENCE, `<div class="caja"><input name="cc_cvv" id="cc_cvv"><label for="cc_cvv" style="position:absolute;inset:0;background:#fff"></label></div>`),
};

let fallos = 0;
const revisa = (ok, que) => { console.log((ok ? '✓ ' : '✗ ') + que); if (!ok) fallos++; };
const chrome = [process.env.CHROME, '/usr/bin/google-chrome'].find(x => x && existsSync(x));
const navegador = await pw.chromium.launch({ executablePath: chrome, args: ['--no-sandbox'] });
const ctx = await navegador.newContext({ viewport: { width: 390, height: 700 } });
let html = '';
await ctx.route('**/*', r => r.request().url() === 'https://tienda.test/' ? r.fulfill({ status: 200, contentType: 'text/html; charset=utf-8', body: html }) : r.abort());
async function probar(cuerpo) {
  html = '<!doctype html><html><head>' + estilo + '</head><body>' + cuerpo + '</body></html>';
  const p = await ctx.newPage(); await p.goto('https://tienda.test/');
  const o = await p.evaluate(js => {
    (0, eval)(js);
    const c = JSON.parse(window.__almaTarjeta('tarjeta_campos', {})), v = { cc_number: '4242424242424242', cc_expiration: '07/29', cc_cvv: '123' };
    // Se pide escribir en los tres, se hayan contado o no: el número de cada uno es su lugar entre los campos de la página.
    const todos = [...document.querySelectorAll('input, select')], valores = Object.keys(v).map(n => ({ i: todos.findIndex(e => e.name === n), v: v[n] }));
    const r = JSON.parse(window.__almaTarjeta('tarjeta_llenar', { valores, pagar: false, host: 'tienda.test', ficha: c.ficha }));
    return { contados: c.campos.length, r, puestos: todos.map(e => e.value).filter(Boolean).length, pagos: window.pagos || 0 };
  }, JS);
  await p.close(); return o;
}
for (const [que, h] of Object.entries(SI)) { const o = await probar(h); revisa(o.contados === 3 && o.r.ok === true && o.puestos === 3 && o.pagos === 0, 'se llena: ' + que); }
for (const [que, h] of Object.entries(NO)) { const o = await probar(h); revisa(o.r.ok === false && o.r.no_escrito === true && o.puestos === 0 && o.pagos === 0, 'no se escribe nada: ' + que); }
await navegador.close();
console.log(fallos ? 'La Tarjeta de Alma en el navegador: ' + fallos + ' fallos' : 'La Tarjeta de Alma en el navegador: todo bien (' + (Object.keys(SI).length + Object.keys(NO).length) + ')');
process.exit(fallos ? 1 : 0);
