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
const fila = (t, nombre) => t.elementos.find(e => e.nombre === nombre);
const irA = (p, f) => manos(p, 'ir', { id: f.id, rol: f.rol, nombre: f.nombre, y: f.y });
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
{ // Al revés de una lista: cerca de un campo editado o personal, todo botón pide
  const cajas = {
    'personal, solo un ícono': '<div><input type="tel" value="+34 600 111 222"><button>✓</button></div>',
    'personal, con un nombre raro': '<div><input type="email"><button>¡Vamos!</button></div>',
    'en su ventana, lejos del campo': '<div role="dialog"><input type="tel" value="600111222"><div style="height:900px"></div><button>Hecho así</button></div>',
    'un div con clic': '<div><input autocomplete="tel"><div onclick="1" style="cursor:pointer">Perfecto</div></div>',
    'un interruptor': '<div><input autocomplete="tel"><button role="switch" aria-checked="false">Avisos</button></div>',
    'dice buscar y guardar': '<div><input autocomplete="tel"><button aria-label="Guardar teléfono">Buscar</button></div>',
    'dice buscar pero se llama de otra forma': '<div><input autocomplete="tel"><button aria-label="Perfil nuevo">Buscar</button></div>',
    'cerrar una cuenta': '<div><input autocomplete="tel"><button>Cerrar cuenta</button></div>',
    'un número sin pista': '<div><input value="600-111-222"><button>Perfecto</button></div>' };
  for (const [que, c] of Object.entries(cajas)) {
    const p = await abrir(c), l = (await manos(p, 'leer')).elementos.filter(x => !/ · campo · /.test(x));
    await p.evaluate(() => document.querySelector('button,[onclick]').addEventListener('click', () => { window.toco = 1; }));
    const r = await manos(p, 'tocar', { id: l[0].split(' · ')[0] });
    revisa(r.necesita_permiso === true && !(await p.evaluate(() => window.toco)), 'pide: ' + que);
    await p.close();
  }
  const p = await abrir('<div id="d"><input aria-label="Apodo" value="Luz"><button>Perfecto</button></div><div style="position:fixed;bottom:0"><button>✓ Va</button></div><div style="margin-top:1500px"><button>Lejos</button></div>');
  const con = async () => (await manos(p, 'leer')).elementos.filter(x => x.includes('⚠')).length;
  revisa(await con() === 0, 'un campo cualquiera sin tocar no pide');
  await p.fill('input', 'Sol'); revisa(await con() === 2, 'editado, pide el de al lado y el de la barra fija, no el que está lejos');
  await p.evaluate(() => { const i = document.querySelector('input'); i.defaultValue = i.value; }); revisa(await con() === 2, 'aunque el sitio copie lo escrito a su valor de fábrica');
  const q = await abrir('<div><input aria-label="Apodo" value="Luz"><button>Perfecto</button></div>');
  await manos(q, 'escribir', { id: await numero(q, 'Apodo'), texto: 'Sol' }); revisa(/⚠$/.test(await linea(q, 'Perfecto')), 'lo que escribe Alma también cuenta');
}
{ // Cerca de un dato, lo reconocido no molesta
  const p = await abrir('<div><input type="tel" value="600111222">' + ['Buscar', 'Search', 'Filtrar', 'Cerrar', 'Close', 'Fermer', 'Volver', 'Back', 'Voltar', '×'].map(t => '<button>' + t + '</button>').join('') +
    '<button aria-haspopup="menu">Más</button><button role="tab">Perfil</button><button aria-expanded="false">País</button><a href="/ayuda">Ayuda</a></div>');
  const l = (await manos(p, 'leer')).elementos, mal = l.filter(x => x.includes('⚠')); revisa(l.length === 15 && !mal.length, 'buscar, filtrar, cerrar, volver, menús, pestañas y enlaces ' + JSON.stringify([l.length, mal]));
}
{ // Más nombres, sin ningún campo
  const si = ['Verificar', 'Agregar', 'Añadir', 'Aplicar', 'Aceptar', 'Listo', 'Continuar', 'Quitar', 'Desactivar', 'Vincular', 'Autorizar', 'Verify', 'Add', 'Apply', 'Accept', 'Done', 'Continue', 'Remove', 'Disable', 'Link account', 'Authorize',
    'Adicionar', 'Aceitar', 'Pronto', 'Remover', 'Desativar', 'Vérifier', 'Ajouter', 'Appliquer', 'Accepter', 'Terminé', 'Continuer', 'Retirer', 'Désactiver', 'Associer', 'Autoriser'];
  const p = await abrir(si.map(t => '<p><button>' + t + '</button></p>').join('')), l = (await manos(p, 'leer')).elementos, sin = si.filter(t => !l.some(x => x.includes('· ' + t + ' ⚠')));
  revisa(!sin.length, 'los ' + si.length + ' piden ' + sin);
  const q = await abrir('<div role="dialog" aria-label="Filtros"><input type="checkbox" aria-label="Wifi"><button>Aplicar</button></div><button>Apply filters</button>');
  revisa(!JSON.stringify((await manos(q, 'leer')).elementos).includes('⚠'), 'aplicar un filtro, no');
}
{ // Enter: solo en un buscador reconocido
  const enter = async (html, sel = 'input') => { const p = await abrir(html); await p.evaluate(s => document.querySelector(s).addEventListener('keydown', e => { if (e.key === 'Enter') { window.dio = 1; e.preventDefault(); } }), sel);
    const l = (await manos(p, 'leer')).elementos.find(x => / · campo · /.test(x)); const r = await manos(p, 'escribir', { id: l.split(' · ')[0], texto: 'sol', enter: true }); const d = await p.evaluate(() => window.dio === 1); await p.close(); return d && !r.nota; };
  revisa(await enter('<input type="search">') && await enter('<input placeholder="Buscar en el sitio">') && await enter('<form><input name="q"></form>'), 'en un buscador, sí');
  revisa(!(await enter('<input aria-label="Apodo">')) && !(await enter('<input aria-label="Ciudad">')) && !(await enter('<div role="search"><input aria-label="Apodo"></div>')) && !(await enter('<form><input name="q"><input type="tel"></form>')) && !(await enter('<form method="post"><input name="q"></form>')), 'en cualquier otro, no');
}
{ // Las direcciones salen enteras de la página: las limpia la app, y cortadas no podría
  const cola = '?nota=' + 'a'.repeat(90) + '&token=ab12', p = await abrir('<a href="/checkout' + cola + '">Ir</a><a href="/ver' + cola + '">Ver</a><form action="/checkout' + cola + '" method="post"><button>Va</button></form>');
  const l = (await manos(p, 'leer')).elementos;
  for (const t of ['Ir', 'Va']) { const r = await manos(p, 'tocar', { id: l.find(x => x.includes('· ' + t)).split(' · ')[0] }); revisa(r.que.includes('http') && r.que.includes(cola), 'entera y con su sitio al pedir el sí: ' + t); }
  const f = fila(await manos(p, 'tabla'), 'Ver'); revisa(f.camino === '/ver' + cola && f.ruta.length <= 80, 'y en la tabla de la voz');
}
{ // Lo tapado no sale por ningún otro lado: se mira toda la respuesta de cada orden
  const p = await abrir('<h1>Hola nadie@ejemplo.test</h1><div role="alert">Se envió un código a +34 600-111-234</div><p>' + 'Una nota larga para leer con calma y sin prisa. '.repeat(8) + '</p>' +
    '<p>Tu número es (600) 111 234 y tu correo NADIE@ejemplo.test.</p><div contenteditable="true" aria-label="Teléfono">600 111 234</div><div contenteditable="true">Escribe a otra@ejemplo.test o al 5550-7788</div>' +
    '<select aria-label="Teléfono"><option>+34 600 111 234</option><option>+502 5550 9911</option><option>Casa de la playa 600 111 234</option></select><select aria-label="Enviar a"><option>otra@ejemplo.test</option></select>' +
    '<input aria-label="Contacto" value="Ana, +502 5550 6677"><input type="tel" aria-label="Tel" value="600111234"><input type="email" aria-label="Mail" value="nadie@ejemplo.test"><button>nadie@ejemplo.test</button><div onclick="1" style="cursor:pointer">Pedido de 600111234</div>', 'Cuenta de nadie@ejemplo.test');
  const malo = /ejemplo|600.{0,2}11|111.{0,2}234|5550/i, l = await manos(p, 'leer');
  const todo = { leer: l, 'leer con para': await manos(p, 'leer', { para: 'número correo' }), tabla: await manos(p, 'tabla'), estado: await manos(p, 'estado'), texto: await manos(p, 'texto'), tarjetas: await manos(p, 'tarjetas') };
  const sel = l.elementos.find(x => / · lista · Teléfono/.test(x)).split(' · ')[0];
  todo['una opción que no está'] = await manos(p, 'escribir', { id: sel, texto: 'zzz' }); todo['elegir'] = await manos(p, 'escribir', { id: sel, texto: '(teléfono tapado, termina en 11)' });
  todo.tocar = await manos(p, 'tocar', { id: l.elementos.find(x => / · botón · /.test(x)).split(' · ')[0] });
  for (const [k, r] of Object.entries(todo)) { const t = JSON.stringify(r); revisa(!malo.test(t), 'nada sale en: ' + k + (malo.test(t) ? ' ' + t.slice(Math.max(0, t.search(malo) - 60), t.search(malo) + 40) : '')); }
  revisa(todo.elegir.ok === true && await p.evaluate(() => document.querySelector('select').selectedIndex) === 1, 'una opción tapada se puede elegir como se leyó');
  revisa(/Ana, \(teléfono tapado, termina en 77\)/.test(JSON.stringify(l)), 'el número dentro de un valor con nombre: solo ese pedazo');
  const b = fila(todo.tabla, '(correo tapado)'); revisa(b && !(await irA(p, b)).stale_target, 'la voz encuentra el mismo botón aunque su nombre vaya tapado');
}
{ // Tapar no rompe lo normal
  const v = { Presupuesto: '12 345 678', Monto: '1.234.567', 'Número de reserva': '5550-123-456', Pedido: '555-123-4567', 'Código postal': '01014-1234', Buscar: '600-111-222', Referencia: '1234567890', Años: '2025-2026', Cuenta: '12345678', Precio: '600 111 222', 'Modelo de iPhone': '15' };
  const p = await abrir(Object.entries(v).map(([k, x]) => '<label>' + k + ' <input value="' + x + '"></label>').join('') + '<label>Presupuesto en dólares <input type="tel" value="250000"></label><input inputmode="tel" aria-label="Monto a pagar" value="9900011"><select aria-label="País del teléfono"><option>España (+34)</option></select>');
  const t = JSON.stringify(await manos(p, 'leer')), mal = Object.entries(v).filter(([, x]) => !t.includes('«' + x + '»')); revisa(!mal.length && t.includes('250000') && t.includes('9900011') && t.includes('España (+34)'), 'se siguen leyendo ' + JSON.stringify(mal));
}
{ // Campos personales tapados
  const tel = '+34 600 111 234', cor = 'nadie@ejemplo.test';
  const p = await abrir('<input type="tel" aria-label="Uno" value="' + tel + '"><input type="email" aria-label="Dos" value="' + cor + '"><label>Celular <input value="55501234"></label><input name="contact_email" value="a medias">' +
    '<input aria-label="Dato" value="5550 1234 56"><textarea aria-label="Nota">Escribe a ' + cor + '</textarea><div contenteditable="true">' + cor + '</div><input type="tel" aria-label="Corto" value="123">' +
    '<input aria-label="Ciudad" value="Antigua"><input aria-label="Llegada" value="24/12/2026"><input aria-label="Noches" value="12">');
  const r = await manos(p, 'leer'), t = JSON.stringify(r);
  revisa(!/600|111|ejemplo|nadie|5550|a medias|«123»/.test(t), 'ningún teléfono ni correo sale de un campo ' + (t.match(/.{0,50}(600|111|ejemplo|nadie|5550|a medias|«123»).{0,20}/) || [''])[0]);
  revisa(/Uno = \(teléfono tapado, termina en 34\)/.test(t) && /Dos = \(correo tapado\)/.test(t) && /Celular = \(teléfono tapado, termina en 34\)/.test(t) && /Corto = \(teléfono tapado\)/.test(t), 'se ve que hay uno y sus 2 últimas cifras');
  revisa(/«Antigua»/.test(t) && /«24\/12\/2026»/.test(t) && /«12»/.test(t), 'lo demás se sigue viendo');
  revisa(!/600|ejemplo/.test(JSON.stringify(await manos(p, 'tabla'))), 'tampoco en la tabla de la voz');
}
{ // Quedó bien escrito: se comprueba en el aparato
  const p = await abrir('<input type="tel" aria-label="Teléfono" oninput="this.value=this.value.replace(/\\D/g,\'\').replace(/(\\d{3})(?=\\d)/g,\'$1 \')"><input type="tel" aria-label="Terco" oninput="this.value=\'600999888\'"><input type="email" aria-label="Correo">');
  const a = await manos(p, 'escribir', { id: await numero(p, 'Teléfono'), texto: '600111222' });
  revisa(a.confirmado === true && !a.valor && await p.inputValue('[aria-label=Teléfono]') === '600 111 222', 'con los espacios que pone el sitio, quedó bien');
  const b = await manos(p, 'escribir', { id: await numero(p, 'Terco'), texto: '600111222' });
  revisa(b.confirmado === false && b.valor === '(teléfono tapado, termina en 88)', 'si quedó otro, dice que no y va tapado');
  const c = await manos(p, 'escribir', { id: await numero(p, 'Correo'), texto: 'nadie@ejemplo.test', enter: true });
  revisa(c.confirmado === true && /pide permiso/.test(c.nota || '') && !/ejemplo/.test(JSON.stringify(c)), 'sin formulario, Enter en un dato personal no se da');
}
{ // Cuánto tarda en una página grande
  const p = await abrir('<main>' + '<div><p>Nota con palabras varias y un botón</p><button>Ver nota</button></div>'.repeat(1500) + '<div><input type="tel" value="600111222"><input aria-label="Apodo"></div>'.repeat(40) + '</main>');
  await manos(p, 'leer'); const ms = await p.evaluate(() => { const t = performance.now(); __almaManos('leer', {}); return performance.now() - t; });
  revisa(ms < 1500, 'con 1 500 botones y 40 teléfonos, leer tarda ' + Math.round(ms) + ' ms');
}
await navegador.close(); servidor.close();
console.log(fallos ? 'FALLARON ' + fallos : 'OK: las manos de Alma en la página'); process.exit(fallos ? 1 : 0);
