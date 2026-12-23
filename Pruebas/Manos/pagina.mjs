// Prueba de las manos de Alma (el JS de Alma/ManosAlma.swift) en un navegador de verdad (Chromium de Playwright), con páginas de
// ejemplo locales: pide el sí antes de cambiar una cuenta y campos personales tapados. Nunca abre un sitio real.
//   node Pruebas/Manos/pagina.mjs
// No la corre el robot (no hay Chromium en la Mac del PR): es la prueba de quien cambia ese JS.
import { readFileSync } from 'node:fs';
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
const PRIVADA = crudo('Navegador.swift', 'static let jsPrivada'), MANOS = crudo('ManosAlma.swift', 'static let script');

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
const linea = async (p, nombre) => (await manos(p, 'leer')).elementos.find(l => l.includes(nombre)) || '';
const numero = async (p, nombre) => (await linea(p, nombre)).split(' · ')[0];

{ // Pide el sí: con o sin formulario, en cuatro idiomas
  const si = ['Guardar', 'Guardar cambios', 'Actualizar', 'Actualizar teléfono', 'Cambiar número', 'Confirmar', 'Save', 'Save changes', 'Update', 'Change number', 'Confirm',
    'Salvar', 'Atualizar', 'Alterar telefone', 'Mudar', 'Confirme', 'Enregistrer', 'Mettre à jour', 'Modifier', 'Changer', 'Confirmer', 'Valider'];
  const p = await abrir('<main>' + si.map(t => '<p><button type="button" onclick="window.toco=1">' + t + '</button></p>').join('') + '</main>');
  const l = (await manos(p, 'leer')).elementos;
  const sin = si.filter(t => !l.some(x => x.includes('· botón · ' + t + ' ⚠')));
  revisa(!sin.length, 'los ' + si.length + ' botones sueltos llevan ⚠' + (sin.length ? ': faltan ' + sin : ''));
  const id = await numero(p, 'Save changes'), r = await manos(p, 'tocar', { id });
  revisa(r.necesita_permiso === true && !(await p.evaluate(() => window.toco)), 'sin el sí no se toca y lo dice: ' + r.que);
  const s = await manos(p, 'tocar', { id, confirmado: true }); revisa(s.ok && await p.evaluate(() => window.toco === 1), 'con el sí, se toca');
  revisa((await manos(p, 'tocar_texto', { texto: 'actualizar teléfono' })).riesgo === true, 'la Macro tampoco lo toca');
}
{ // Otras formas del mismo botón
  const p = await abrir('<div role="button" tabindex="0">Guardar</div><a href="#">Actualizar</a><a href="#s" aria-label="Save phone">✓</a><button title="Guardar cambios"><i>✓</i></button><input type="button" value="Confirmar">' +
    '<div role="dialog" aria-label="Filtros"><input type="tel" value="+34 600 111 222"><button id="f">Guardar</button></div><form method="get" aria-label="Buscar"><input name="q"><input name="telefono"><button type="button">Actualizar resultados</button></form>');
  const l = (await manos(p, 'leer')).elementos.filter(x => !/campo/.test(x)); revisa(l.length === 7 && l.every(x => x.endsWith('⚠')), 'un div, un enlace vacío, un ícono y un filtro con un teléfono adentro también piden ' + JSON.stringify(l.filter(x => !x.endsWith('⚠'))));
}
{ // No molesta
  const p = await abrir('<div role="dialog" aria-label="Filtros"><input type="checkbox" aria-label="Wifi"><button>Guardar</button></div><section role="search"><input name="q"><button>Actualizar</button></section>' +
    '<form><h2>Filters</h2><input type="number" name="min"><button>Save</button></form><button>Guardar búsqueda</button><button>Actualizar resultados</button><button>Save filter</button>' +
    '<a href="/cuenta/telefono">Cambiar teléfono</a><button role="tab">Cambiar</button><button aria-haspopup="menu">Cambiar foto</button><button>Guardados</button><button>Ver cambios</button><button>Siguiente</button><input aria-label="Guardar como">');
  const l = (await manos(p, 'leer')).elementos, mal = l.filter(x => x.includes('⚠'));
  revisa(l.length === 16 && !mal.length, 'un filtro, una búsqueda, un menú, una pestaña o ir a otra página no lo piden ' + JSON.stringify([l.length, mal]));
}
{ // Campos personales tapados
  const tel = '+34 600 111 234', cor = 'nadie@ejemplo.test';
  const p = await abrir('<input type="tel" aria-label="Uno" value="' + tel + '"><input type="email" aria-label="Dos" value="' + cor + '"><label>Celular <input value="55501234"></label><input name="contact_email" value="a medias">' +
    '<input aria-label="Dato" value="5550 1234 56"><textarea aria-label="Nota">Escribe a ' + cor + '</textarea><div contenteditable="true">' + cor + '</div><input type="tel" aria-label="Corto" value="123">' +
    '<input aria-label="Ciudad" value="Antigua"><input aria-label="Llegada" value="24/12/2026"><input aria-label="Noches" value="12">');
  const r = await manos(p, 'leer'), t = JSON.stringify([r.elementos, r.formularios || '']);
  revisa(!/600|111|ejemplo|nadie|5550|a medias|«123»/.test(t), 'ningún teléfono ni correo sale de un campo ' + t.slice(0, 0));
  revisa(/Uno = \(teléfono tapado, termina en 34\)/.test(t) && /Dos = \(correo tapado\)/.test(t) && /Celular = \(teléfono tapado, termina en 34\)/.test(t) && /Corto = \(teléfono tapado\)/.test(t), 'se ve que hay uno y sus 2 últimas cifras');
  revisa(/«Antigua»/.test(t) && /«24\/12\/2026»/.test(t) && /«12»/.test(t), 'lo demás se sigue viendo');
  revisa(!/600|ejemplo/.test(JSON.stringify(await manos(p, 'tabla'))), 'tampoco en la tabla de la voz');
}
{ // Quedó bien escrito: se comprueba en el aparato
  const p = await abrir('<input type="tel" aria-label="Teléfono" oninput="this.value=this.value.replace(/\\D/g,\'\').replace(/(\\d{3})(?=\\d)/g,\'$1 \')"><input type="tel" aria-label="Terco" oninput="this.value=\'600999888\'"><input type="email" aria-label="Correo">');
  const a = await manos(p, 'escribir', { id: await numero(p, 'Teléfono'), texto: '600111222' });
  revisa(a.confirmado === true && !a.valor && await p.inputValue('[aria-label=Teléfono]') === '600 111 222', 'con los espacios que pone el sitio, quedó bien');
  const b = await manos(p, 'escribir', { id: await numero(p, 'Terco'), texto: '600111222' });
  revisa(b.confirmado === false && b.valor === 'teléfono tapado, termina en 88', 'si quedó otro, dice que no y va tapado');
  const c = await manos(p, 'escribir', { id: await numero(p, 'Correo'), texto: 'nadie@ejemplo.test', enter: true });
  revisa(c.confirmado === true && /pide permiso/.test(c.nota || '') && !/ejemplo/.test(JSON.stringify(c)), 'sin formulario, Enter en un dato personal no se da');
}
await navegador.close(); servidor.close();
console.log(fallos ? 'FALLARON ' + fallos : 'OK: las manos de Alma en la página'); process.exit(fallos ? 1 : 0);
