// Prueba de las manos de Alma (el JS de Alma/ManosAlma.swift) en un navegador de verdad (Chromium de Playwright), con páginas de
// ejemplo locales: pide el sí antes de cambiar una cuenta y campos personales tapados. Nunca abre un sitio real.
//   node Pruebas/Manos/pagina.mjs
// No la corre el robot (no hay Chromium en la Mac del PR): es la prueba de quien cambia ese JS.
import { readFileSync } from 'node:fs';
import http from 'node:http';
import { createRequire } from 'node:module';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { DELICADO, CASOS } from './delicado.mjs';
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
const PRIVADA = LLAVES + crudo('Navegador.swift', 'static let jsDetector'), MANOS = DELICADO + crudo('ManosAlma.swift', 'static let script');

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
await ctx.addInitScript(() => { window.webkit = { messageHandlers: { almaPrivada: { postMessage: () => {} }, almaEnfoque: { postMessage: () => {} } } }; });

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
  const sin1 = await manos(p, 'tocar', { id, confirmado: true }), otro = await manos(p, 'tocar', { id, confirmado: true, sello: 'otro' });
  revisa(sin1.necesita_permiso === true && otro.necesita_permiso === true && !(await p.evaluate(() => window.toco)), 'un sí que no dice de qué pregunta es, o dice otra, no toca');
  const s = await manos(p, 'tocar', { id, confirmado: true, sello: otro.sello }); revisa(s.ok && await p.evaluate(() => window.toco === 1), 'con el sí a esa pregunta, se toca');
  revisa((await manos(p, 'tocar', { id, confirmado: true, sello: otro.sello })).necesita_permiso === true, 'y una sola vez');
  revisa((await manos(p, 'tocar_texto', { texto: 'actualizar teléfono' })).riesgo === true, 'la Macro tampoco lo toca');
}
{ // La lista única: lo que actúa sobre la cuenta, una reserva o el dinero pide; lo que cierra, filtra o se lee, no
  const guarda = '<script>window.toco=0;addEventListener("click",e=>{e.preventDefault();window.toco++},true)</script>', sale = async (html, t) => {
    const p = await abrir(guarda + html, t); const l = (await manos(p, 'leer')).elementos, id = l[0].split(' · ')[0], r = await manos(p, 'tocar', { id, agente: true }), toco = await p.evaluate(() => window.toco); await p.close(); return { pide: (r.necesita_permiso === true || r.te_toca === true) && !toco, toca: r.ok === true && toco === 1, r }; };
  const mal = [];
  for (const u of CASOS.rutas_piden) if (!(await sale('<a href="' + u + '">Mi perfil</a>')).pide) mal.push(u);
  for (const u of CASOS.rutas_no) if (!(await sale('<a href="' + (u || '/') + '">Mi perfil</a>')).toca) mal.push('de más: ' + u);
  const antes = new RegExp(CASOS.lista_de_antes[0], 'i');
  for (const u of CASOS.antes_pedia) for (const h of ['<a href="' + u + '">Siguiente</a>', '<form method="post" action="' + u + '"><button formaction="/z">Va</button></form>']) if (!antes.test(u) || !(await sale(h)).pide) mal.push('ya no pide: ' + h);
  revisa(!mal.length, 'enlaces por su dirección: ' + CASOS.rutas_piden.length + ' piden y ' + CASOS.rutas_no.length + ' no ' + mal); mal.length = 0;
  for (const t of CASOS.botones_piden) for (const h of ['<button>' + t + '</button>', '<a href="/x">' + t + '</a>', '<a href="#">' + t + '</a>', '<div role="menuitem">' + t + '</div>', '<button aria-label="' + t + '"><i>✓</i></button>']) if (!(await sale('<main>' + h + '</main>')).pide) mal.push(h);
  for (const t of ['Cerrar sesión', 'Cancelar reserva', 'Eliminar']) for (const h of ['<button role="tab">' + t + '</button>', '<div role="option">' + t + '</div>', '<button aria-label="Ver">' + t + '</button>', '<button><span style="font-size:0">ver </span>' + t + '</button>', '<button>1<img alt="' + t + '" width="20" height="20"></button>', '<a href="javascript:void(0)">' + t + '</a>']) if (!(await sale('<main>' + h + '</main>')).pide) mal.push(h);
  for (const h of ['<button role="tab">Reservas</button>', '<div role="option">Madrid</div>', '<div role="dialog" aria-label="Filtros"><input type="checkbox" id="c"><label for="c">Cancelación gratis</label></div>', '<label><input type="checkbox">Acepta mascotas</label>', '<a href="javascript:void(0)">Ver más</a>', '<a href="javascript:cerrarVentana()">Cerrar</a>', '<a href="#fotos">Fotos</a>']) if (!(await sale('<main>' + h + '</main>')).toca) mal.push('de más: ' + h);
  for (const t of CASOS.botones_de_cuenta) for (const h of ['<button>' + t + '</button>', '<a href="#">' + t + '</a>', '<div role="menuitem">' + t + '</div>', '<button aria-label="' + t + '"><i>✓</i></button>']) if (!(await sale('<main>' + h + '</main>')).pide) mal.push(h);
  for (const t of CASOS.botones_no) for (const h of ['<button>' + t + '</button>', '<a href="/x">' + t + '</a>']) if (!(await sale('<main>' + h + '</main>')).toca) mal.push('de más: ' + h);
  revisa(!mal.length, 'botones y enlaces por su texto ' + mal); mal.length = 0;
  for (const [h, t] of [['<a href="/logout"><span role="button">Mi foto</span></a>'], ['<form method="post" action="/x"><button formaction="/reserva/cancelar">Va</button></form>'], ['<ul><li>Reserva 12 · Ana <button>Cancelar</button></li><li>Reserva 13 · Luz <button>Cancelar</button></li></ul>'],
    ['<div role="dialog">¿Cancelar esta reserva? <button>Cancelar</button><button>Volver</button></div>'], ['<h1>Tu reserva</h1><button>Cancelar</button>'], ['<h1>Solicitud</h1><button>Rechazar</button>'], ['<button>Cancel</button>', 'Your subscription']]) if (!(await sale(h, t)).pide) mal.push(h);
  for (const h of ['<div role="dialog"><h2>Editar reserva</h2><input aria-label="Nota"><button>Cancelar</button><button>Guardar</button></div>', '<h1>Tu reserva</h1><form><button type="button">Cancelar</button><input aria-label="Nota"><button>Guardar</button></form>',
    '<ul><li>Reserva 12 <button>Cancelar</button><input aria-label="Nota"><button>Guardar</button></li></ul>', '<div role="dialog" aria-label="Filtros"><input type="checkbox"><button>Cancelar</button><button>Aplicar</button></div>'.replace('<input type="checkbox">', ''), '<div role="dialog">Reservas <button>Cerrar</button></div>', '<button role="tab">Aceptar</button>']) if (!(await sale(h)).toca) mal.push('de más: ' + h);
  revisa(!mal.length, '«Cancelar» solo pide si lo que lo rodea es una reserva o algo así ' + mal);
}
{ // Los campos que solo llena Juan, por su rótulo o por su nombre
  const como = t => ['<input aria-label="' + t + '">', '<label>' + t + ' <input></label>', '<input name="' + t + '" placeholder="Escribe aquí">'], mal = [];
  const dice = async h => { const p = await abrir('<main>' + h + '</main>'), r = await manos(p, 'leer'), l = r.elementos; await p.close(); return l ? l.some(x => x.includes('(dato sensible: lo escribe Juan)')) : r.te_toca === true; };   // con un código a la vista, la página entera espera a Juan
  for (const t of CASOS.campos_de_juan) for (const h of como(t)) if (!(await dice(h))) mal.push(h);
  for (const t of CASOS.campos_no) for (const h of como(t)) if (await dice(h)) mal.push('de más: ' + h);
  for (const h of CASOS.paginas_de_juan) if (!(await dice(h))) mal.push(h.slice(0, 120));
  for (const h of CASOS.paginas_no) if (await dice(h)) mal.push('de más: ' + h.slice(0, 120));
  if (!(await dice('<input name="otc" aria-label="Code">'))) mal.push('Code con name=otc');
  if (!(await dice('<textarea aria-label="Secret Recovery Phrase"></textarea>'))) mal.push('la frase en un cuadro grande');
  for (const h of ['<input name="code" aria-label="Código postal">', '<input name="code" aria-label="Cupón">', '<textarea aria-label="Code"></textarea>', '<textarea aria-label="Mensaje de texto"></textarea>']) if (await dice(h)) mal.push('de más: ' + h);
  revisa(!mal.length, 'claves, tokens y códigos: ' + CASOS.campos_de_juan.length + ' los escribe Juan y ' + CASOS.campos_no.length + ' no ' + mal);
}
{ // El sí es de esa fila y de esa carga de la página
  const lista = l => '<script>window.borro=[]</script><ul>' + l.map(x => '<li><b>' + x + '</b> <button onclick="borro.push(this.parentNode.querySelector(\'b\').innerText)">Eliminar</button></li>').join('') + '</ul>';
  const borro = p => p.evaluate(() => window.borro.join()), con = r => ({ confirmado: true, sello: r.sello });
  const p = await abrir(lista(['Foto Uno', 'Foto Dos'])), id = await numero(p, 'Eliminar'); let r = await manos(p, 'tocar', { id });
  revisa(r.que === 'Tocar «Eliminar»' && r.fila === 'Foto Uno', 'la pregunta dice el botón y su fila: ' + r.fila);
  await p.evaluate(() => { const b = document.querySelectorAll('b'); [b[0].innerText, b[1].innerText] = [b[1].innerText, b[0].innerText]; });
  const r2 = await manos(p, 'tocar', { id, ...con(r) }); revisa(r2.necesita_permiso && r2.fila === 'Foto Dos' && await borro(p) === '', 'sin recargar, si ese número ya es de otra fila, se vuelve a pedir');
  revisa((await manos(p, 'tocar', { id, ...con(r2) })).ok && await borro(p) === 'Foto Dos', 'con el sí a esa fila, esa');
  r = await manos(p, 'tocar', { id }); paginas.set(new URL(p.url()).pathname, '<!doctype html><title>Ejemplo</title>' + lista(['Foto Uno', 'Foto Dos'])); await p.reload();
  const id2 = await numero(p, 'Eliminar'); revisa(id2 === id && (await manos(p, 'tocar', { id: id2, ...con(r) })).necesita_permiso === true && await borro(p) === '', 'al recargar, aunque el número, el texto y la fila sean iguales, se vuelve a pedir');
  const q = await abrir('<ul><li><img alt="Sala" src="/a.jpg" width="30" height="30"><button onclick="window.toco=1">Eliminar</button></li><li><img alt="Cocina" src="/b.jpg" width="30" height="30"><button>Eliminar</button></li></ul>'), iq = await numero(q, 'Eliminar'), rq = await manos(q, 'tocar', { id: iq });
  await q.evaluate(() => { document.querySelector('img').src = '/c.jpg'; }); revisa(rq.fila === 'Sala' && (await manos(q, 'tocar', { id: iq, ...con(rq) })).necesita_permiso === true && !(await q.evaluate(() => window.toco)), 'una fila que es una foto se llama como su texto alternativo; con otra foto se vuelve a pedir');
  const h = await abrir('<ul><li>Reserva de Ana, hace <b>2 min</b> <button onclick="window.toco=1">Eliminar</button></li></ul>'), ih = await numero(h, 'Eliminar'), rh = await manos(h, 'tocar', { id: ih });
  await h.evaluate(() => { document.querySelector('b').innerText = '9 min'; }); revisa((await manos(h, 'tocar', { id: ih, ...con(rh) })).ok === true, 'la hora que corre no cambia la fila');
  const m = await abrir('<table><tr><td>Foto Uno</td><td><button aria-expanded="false">Más</button></td></tr><tr><td>Foto Dos</td><td><button aria-expanded="true">Más</button></td></tr></table><ul role="menu" style="position:fixed;bottom:0"><li><button>Eliminar</button></li></ul>');
  revisa(/^Foto Dos/.test((await manos(m, 'tocar', { id: await numero(m, 'Eliminar') })).fila), 'en un menú abierto, la fila es la del que lo abrió');
}
{ // La fila se lee sin los otros botones, sus íconos ni sus enlaces de acción, y con todo su texto
  const G = f => '<script>window.borro=[]</script>' + ['Ana', 'Luz'].map(x => '<div class="f">' + f(x) + '</div>').join(''), B = '<button class="x" onclick="borro.push(this.closest(`.f`).querySelector(`b`).innerText)">Eliminar</button>';
  const formas = { 'al lado de Editar': x => '<b>' + x + '</b><div><button>Editar</button>' + B + '</div>', 'al lado de un enlace Editar': x => '<b>' + x + '</b><div><a href="/e/' + x + '">Editar</a>' + B + '</div>',
    'al lado de un ícono': x => '<b>' + x + '</b><span><img width="9" height="9" src="/i.png">' + B + '</span>', 'con más de 400 letras': x => '<p><b>' + x + '</b> ' + 'una descripción larga '.repeat(30) + '</p>' + B };
  for (const [que, f] of Object.entries(formas)) {
    const p = await abrir(G(f)), id = await numero(p, 'Eliminar'), r = await manos(p, 'tocar', { id, agente: true });
    await p.evaluate(() => { const b = document.querySelectorAll('b'); b[0].innerText = 'Luz'; b[1].innerText = 'Ana'; });
    const r2 = await manos(p, 'tocar', { id, agente: true, confirmado: true, sello: r.sello }), nada = await p.evaluate(() => !window.borro.length), r3 = await manos(p, 'tocar', { id, agente: true, confirmado: true, sello: r2.sello });
    revisa(/^Ana/.test(r.fila) && r2.necesita_permiso === true && /^Luz/.test(r2.fila) && nada && r3.ok === true && await p.evaluate(() => borro.join()) === 'Luz', 'Eliminar ' + que + ': la fila es la suya, y si cambió se vuelve a pedir (' + String(r.fila).slice(0, 12) + ')');
    await p.close();
  }
  { const p = await abrir('<script>window.toco=0;addEventListener("click",()=>window.toco++,true)</script><ul><li>Ana <button>Eliminar</button></li></ul>'), r = await manos(p, 'tocar', { id: await numero(p, 'Eliminar'), agente: true });
    await p.evaluate(() => { const b = document.createElement('button'); b.textContent = 'Eliminar'; document.querySelector('li button').replaceWith(b); });
    revisa((await manos(p, 'tocar', { id: await numero(p, 'Eliminar'), agente: true, confirmado: true, sello: r.sello })).necesita_permiso === true && !(await p.evaluate(() => window.toco)), 'si la página cambió ese botón por otro igual, se vuelve a pedir'); await p.close(); }
  // Si no se sabe de quién es, no hay sí: lo toca Juan
  const dudas = { 'sueltos, sin nada que los distinga': '<div><button class="x">Eliminar</button><button class="x">Eliminar</button></div>', 'dos filas que dicen lo mismo': '<ul><li>Foto <button class="x">Eliminar</button></li><li>Foto <button class="x">Eliminar</button></li></ul>',
    'fotos sin texto': '<div><img src="/a.jpg" width="40" height="40"><button class="x">Eliminar</button></div><div><img src="/b.jpg" width="40" height="40"><button class="x">Eliminar</button></div>', 'dos en la misma fila': '<ul><li>Ana <button class="x">Eliminar</button><button class="x">Eliminar</button></li></ul>',
    'un menú que no dice de quién es': '<ul role="menu"><li role="menuitem" class="x">Eliminar</li></ul>' };
  for (const [que, c] of Object.entries(dudas)) {
    const p = await abrir('<script>window.toco=0;addEventListener("click",()=>window.toco++,true)</script>' + c), id = await numero(p, 'Eliminar'), r = await manos(p, 'tocar', { id, agente: true, confirmado: true, sello: 'x' }), v = await manos(p, 'tocar', { id });
    revisa(r.te_toca === true && r.motivo === 'boton' && /^Eliminar/.test(r.que) && !r.sello && !v.ok && !v.sello && !!v.error && !(await p.evaluate(() => window.toco)), 'no se acepta un sí: ' + que); await p.close();
  }
}
{ // En la pestaña prestada lo delicado no se toca, con sí o sin sí: lo toca el dedo de Juan
  const p = await abrir('<script>window.borro=[]</script><ul>' + ['Ana', 'Luz'].map(x => '<li><b>' + x + '</b> <button onclick="borro.push(`' + x + '`)">Eliminar</button></li>').join('') + '</ul><button onclick="window.lista=1">Ver lista</button><a href="/cuenta/salir">Mi foto</a><label><input type="checkbox" onclick="borro.push(1)">Cancelar reserva</label><select aria-label="Acción"><option>Elige</option><option>Eliminar todo</option></select><p style="margin-top:2000px">fin</p>');
  const id = await numero(p, 'Eliminar'), P = { agente: true, prestada: true }, borro = () => p.evaluate(() => borro.join()), marca = () => p.evaluate(() => { const m = document.getElementById('__alma_senal'); return !!m && m.style.visibility !== 'hidden'; });
  const suSi = await manos(p, 'tocar', { id, agente: true });   // un sí de verdad, de su pestaña
  const r = await manos(p, 'tocar', { id, ...P, confirmado: true, sello: suSi.sello });
  revisa(r.te_toca === true && r.que === 'Eliminar · Ana' && await borro() === '' && await p.evaluate(() => { const b = document.querySelector('li button').getBoundingClientRect(); return !!document.getElementById('__alma_senal') && b.top >= 0 && b.bottom <= innerHeight; }), 'ni con un sí bueno: queda a la vista y resaltado («' + r.que + '»)');
  revisa((await manos(p, 'tocar', { id: await numero(p, 'Ver lista'), ...P })).ok && await p.evaluate(() => window.lista === 1), 'lo demás lo sigue tocando el agente');
  for (const [cmd, a, n] of [['escribir', { texto: 'sí' }, 'Cancelar reserva'], ['escribir', { texto: 'Eliminar todo' }, 'Acción'], ['tocar', { confirmado: true }, 'Cancelar reserva'], ['tocar', { confirmado: true }, 'Mi foto']]) { const x = await manos(p, cmd, { id: await numero(p, n), ...P, ...a }); revisa(!x.ok && !x.necesita_permiso && await borro() === '' && /\/p\d+$/.test(p.url()), cmd + ' «' + n + '»: no se hace'); }
  const d = await manos(p, 'dejar', { url: base + '/cuenta/salir', ...P }), d2 = await manos(p, 'dejar', { url: base + '/otra', ...P });
  revisa(d.te_toca && d.que === 'Mi foto · abre /cuenta/salir' && d2.te_toca && !d2.que && /\/p\d+$/.test(p.url()), 'una dirección delicada no se abre: se marca su enlace, si está');
  await manos(p, 'tocar', { id, ...P }); await p.locator('li button').nth(1).tap(); revisa(await marca() && await borro() === 'Luz', 'otro toque de Juan no quita la marca');
  await p.locator('li button').first().tap(); revisa(!(await marca()) && await borro() === 'Luz,Ana', 'el suyo, sí');
}
{ // Lo que pregunta la página después del toque de Juan también lo contesta él
  const P = { agente: true, prestada: true }, A = { agente: true };
  const V = (q, b, at = 'role="dialog" aria-modal="true"') => '<script>window.toco=0;addEventListener("click",()=>window.toco++,true)</script><p>Una lista de reservas con su texto debajo de la ventana</p><div ' + at + ' style="position:fixed;inset:100px 20px;background:#fff"><h2>' + q + '</h2><button>' + b + '</button></div>';
  const toca = async (h, b, a) => { const p = await abrir(h), x = await manos(p, 'tocar', { ...a, id: await numero(p, b) }), n = await p.evaluate(() => window.toco); await p.close(); return { ...x, n }; };
  const SI = ['Sí', 'Sí, estoy seguro', 'Sí, claro', 'Estoy seguro', "Yes, I'm sure", 'Proceed', 'Proceder', 'Adelante', 'De acuerdo', 'Entendido', 'Sí, continuar', 'Got it', 'Ja', 'OK', 'Lo que sea'], CIERRA = ['Cerrar', '✕', 'Close'], NO = ['No', 'No, gracias', 'Cancelar', 'Volver', ...CIERRA], mal = [];
  for (const at of ['role="dialog" aria-modal="true"', 'class="capa"']) {
    for (const b of SI) {
      const x = await toca(V('¿Eliminar a Ana?', b, at), b, P), y = await toca(V('¿Eliminar a Ana?', b, at), b, A), z = await toca(V('Tu lista', b, at), b, P);
      if (!x.te_toca || x.n || !x.que.includes('¿Eliminar a Ana')) mal.push(['prestada', at, b, x.que]);
      if (!y.necesita_permiso || y.n || !(y.que + y.fila).includes('Eliminar a Ana')) mal.push(['propia', at, b, y]);
      if (!z.te_toca || z.n) mal.push(['prestada, ventana cualquiera', at, b]);
    }
    for (const b of NO) for (const a of [P, A]) { const x = await toca(V('¿Eliminar a Ana?', b, at), b, a); const libre = a === A || CIERRA.includes(b); if (libre ? !x.ok || !x.n : !x.te_toca || x.n) mal.push(['cerrar', at, b, a, x]); }
  }
  for (const [q, b, a] of [['Usamos cookies', 'Rechazar todas', P], ['Usamos cookies. Acepta o rechaza', 'Entendido', A], ['Elige una fecha', '24', A], ['Novedades de la semana', 'Entendido', A]]) { const x = await toca(V(q, b), b, a); if (!x.ok) mal.push(['de más', q, b, x]); }
  revisa(!mal.length, 'en una ventana: en la prestada solo se cierra; en la de un agente, lo delicado pide su sí ' + JSON.stringify(mal));
  revisa((await toca('<div>Usamos cookies. <button>Rechazar todas</button></div>', 'Rechazar', P)).ok && (await toca(V('Tu solicitud de reserva. Usamos cookies', 'Rechazar'), 'Rechazar', P)).te_toca, 'rechazar las cookies es del agente; rechazar una reserva, no');
  revisa((await toca(V('¿Cerrar sesión?', 'Cerrar'), 'Cerrar', P)).te_toca && /«¿?Pagar 20 €/.test((await toca(V('¿Pagar 20 €?', 'Sí'), 'Sí', A)).que), 'cerrar una sesión no es cerrar la ventana, y la pregunta dice lo que se contesta');
  revisa((await toca('<div>¿Eliminar a Ana? <button>Sí, claro</button></div>', 'Sí', A)).necesita_permiso && (await toca('<header style="position:fixed;top:0;left:0;right:0"><button>Perfil</button></header><p>Una página cualquiera con texto</p>', 'Perfil', P)).ok && (await toca('<div style="position:fixed;inset:0"><p>Una página cualquiera con texto</p><button>Perfil</button></div>', 'Perfil', P)).ok, 'también sin ventana; una barra fija o una página fija no son ventanas');
  { const malos = [], v = async (q, bs, b, a, pide, at) => { const x = await toca(V(q, bs.join('</button><button>'), at), b, a); if (pide ? x.ok || x.n || !(x.te_toca || x.necesita_permiso) : !x.ok) malos.push([q, b, a, x]); };
    for (const a of [P, A]) for (const [q, b] of [['¿Quieres seguir con tu plan?', 'No'], ['Do you want to keep your subscription?', 'No thanks'], ['¿Conservar la reserva de Ana?', 'No'], ['¿Cancelar la reserva de Ana?', 'Cancelar'], ['Reserva de Ana', 'Cancelar'], ['Booking details', 'Cancel'], ['Tu pedido', 'Cancelar']]) await v(q, [b, 'Cerrar'], b, a, true);
    for (const b of ['No', 'Volver', 'Cerrar sesión', 'Cerrar cuenta', 'Cerrar reserva', 'Cerrar ventana']) await v('¿Seguir conectado?', [b, 'Sí'], b, P, true);
    for (const b of ['Cerrar', '×', 'Close']) { for (const a of [P, A]) await v('Reserva de Ana', ['Modificar', b], b, a, false); await v('Reserva de Ana', ['Cancelar', b], b, A, false); }
    for (const [q, bs, b] of [['Anuncio de Ana', ['Cerrar', 'Volver'], 'Cerrar'], ['Fotos de Ana', ['×', 'Cerrar'], '×'], ['Fotos de Ana', ['×', 'Cerrar'], 'Cerrar'], ['Invitados: Ana', ['×', '✕'], '×'], ['Reserva de Ana', ['Cancelar', 'Cerrar'], 'Cerrar'], ['Fotos de Ana <a href="#">Back</a>', ['Close'], 'Close'], ['Caso 12</h2><p>Quieres cerrar el caso de Ana</p><h2>', ['Cerrar'], 'Cerrar'], ['Close your account?', ['Close', 'Back'], 'Close']]) await v(q, bs, b, P, true);
    for (const [q, b, pide] of [['Ana quiere quedarse 3 noches</h2><p>Este sitio usa cookies.</p><h2>', 'Rechazar', true], ['Reserva de Ana</h2><p>Usamos cookies.</p><h2>', 'Rechazar', true], ['Mensaje de Ana</h2><p>Llevo cookies para todos</p><h2>', 'Decline', true], ['Usamos cookies. Ana quiere quedarse 3 noches', 'Rechazar todas', true], ['Usamos <b>cookies</b> para mejorar.', 'Rechazar todas', false], ['Tu privacidad</h2><p>Usamos cookies para mejorar.</p><h2>', 'Rechazar todas', false], ['Hola</h2><p>Usamos cookies para mejorar.</p><h2>', 'Rechazar todas', true], ['Hola</h2><p>Usamos cookies para mejorar.</p><h2>', 'Rechazar cookies', false]]) { await v(q, [b, 'Aceptar'], b, P, pide); if (!pide) await v(q, [b, 'Aceptar'], b, A, false); }
    for (const [q, b] of [
      ['Usamos cookies propias y de terceros para analizar el tráfico. Puedes cambiar tus preferencias en cualquier momento.', 'Rechazar todas'],
      ['Usamos cookies. Al continuar, aceptas su uso.', 'Rechazar'],
      ['Utilizamos cookies. Nos ayudan a mejorar tu experiencia y a mostrarte publicidad personalizada.', 'Rechazar todo'],
      ['Valoramos tu privacidad</h2><p>Usamos cookies. Con tu consentimiento, nuestros 842 socios pueden usar cookies. Puedes retirar tu consentimiento cuando quieras.</p><h2>', 'Rechazar todas'],
      ['Este sitio usa cookies. Analizar el tráfico nos ayuda a mejorar la web.', 'Rechazar opcionales'],
      ['We use cookies to improve your experience. By clicking Accept, you agree to our use of them.', 'Reject all'],
      ['We use cookies. We and our 120 partners measure ads and content. You can change your preferences at any time.', 'Decline'],
      ['Your privacy</h2><p>This site uses cookies. By continuing to browse, you consent to our use of them.</p><h2>', 'Decline all'],
      ['We use cookies. They help us analyze traffic. You can manage your consent at any time.', 'Reject all'],
      ['We value your privacy</h2><p>We use cookies to show personalized ads.</p><h2>', 'Reject all'],
      ['Tus preferencias de publicidad</h2><p>Usamos cookies. Puedes cambiar tus preferencias.</p><h2>', 'Rechazar'],
      ['Consentimiento</h2><p>Usamos cookies. Puedes retirar tu consentimiento.</p><h2>', 'Rechazar'],
    ]) await v(q, [b, 'Aceptar'], b, P, false);
    for (const [q, b] of [
      ['Usamos cookies. Ana cambió sus preferencias.', 'Rechazar'],
      ['Usamos cookies. Al continuar, aceptas a Ana en tu casa.', 'Rechazar todas'],
      ['Usamos cookies. Puedes cambiar tus preferencias de pago en cualquier momento.', 'Rechazar todas'],
      ['Usamos cookies. Una experiencia para 4 personas con Ana.', 'Rechazar'],
      ['Usamos cookies. Dos socios quieren entrar a tu grupo.', 'Rechazar todos'],
      ['Usamos cookies. Puedes rechazar a los socios.', 'Rechazar todos'],
      ['We use cookies. By clicking Accept, you agree to the new monthly price.', 'Reject all'],
      ['We use cookies. By continuing, you upgrade your plan.', 'Decline'],
      ['We use cookies. Ana wants to share an experience with you.', 'Decline'],
      ['Usamos cookies. Puedes aceptar o rechazar.', 'Rechazar'],
      ['Anuncios</h2><p>Usamos cookies.</p><h2>', 'Rechazar todos'],
      ['Tus anuncios</h2><p>Este sitio usa cookies.</p><h2>', 'Rechazar todos'],
      ['Your ads</h2><p>We use cookies.</p><h2>', 'Decline'],
      ['Privacidad</h2><p>Ana pide ver tu dirección según la política de privacidad. Usamos cookies.</p><h2>', 'Rechazar'],
      ['Preferencias de tu cuenta</h2><p>Usamos cookies.</p><h2>', 'Rechazar todas'],
      ['Experiencias</h2><p>Este sitio usa cookies.</p><h2>', 'Rechazar'],
      ['Socios</h2><p>Este sitio usa cookies.</p><h2>', 'Rechazar todos'],
      ['Consentimiento de datos</h2><p>Usamos cookies.</p><h2>', 'Rechazar'],
    ]) await v(q, [b, 'Aceptar'], b, P, true);
    await v('Nota de la reserva <input name="nota">', ['Guardar', 'Cancelar'], 'Cancelar', A, false); await v('Nota de la reserva <input name="nota">', ['Guardar', 'Cancelar'], 'Cancelar', P, true);
    await v('Reserva de Ana <input type="checkbox" aria-label="Entiendo">', ['Cerrar'], 'Entiendo', P, true);
    for (const [q, b] of [['Tienda de cookies. Mensajes pendientes', 'Rechazar todos'], ['Tu oferta de cookies artesanas por 40', 'Decline']]) await v(q, [b], b, P, true);
    for (const pos of ['position:absolute;top:300px;left:20px;width:300px;height:200px', 'position:fixed;left:0;right:0;bottom:0;height:200px']) for (const a of [P, A]) { const h = q => '<h1>Ajustes</h1><p>Texto largo de la página que queda detrás de todo.</p><div style="' + pos + '"><h2>' + q + '</h2><button>Hazlo</button></div>', x = await toca(h('¿Eliminar a Ana?'), 'Hazlo', a), y = await toca(h('Tu lista'), 'Hazlo', a); if (x.ok || x.n || !y.ok) malos.push([pos, a, x, y]); }
    revisa(!malos.length, 'en la prestada solo ×, Cerrar y las cookies; en la de un agente, el «No» de una reserva pide el sí ' + JSON.stringify(malos)); }
  { const p = await abrir(['Ana', 'Luz'].map(x => '<li><b>' + x + '</b> <button onclick="d.style.display=`block`">Eliminar</button></li>').join('') + '<div id=d role="dialog" style="display:none;position:fixed;inset:200px 20px;background:#fff"><h2>¿Eliminar a Ana?</h2><button>No</button> <button onclick="window.borro=1">Sí, estoy seguro</button></div>');
    await manos(p, 'tocar', { ...P, id: await numero(p, 'Eliminar') }); await p.locator('li button').first().tap(); await manos(p, 'limpiar', P);
    const x = await manos(p, 'tocar', { ...P, id: await numero(p, 'seguro'), confirmado: true }); revisa(x.te_toca && !(await p.evaluate(() => window.borro)), 'su toque abrió otra pregunta: «' + x.que + '»'); await p.close(); }
  // A dónde va, si eso es lo delicado
  for (const [h, b, que] of [['<a href="/logout?token=abc">Ver fotos</a>', 'Ver fotos', 'Ver fotos · abre /logout'], ['<form method="post" action="/reserva/cancelar?t=abc"><button>Ver detalles</button></form>', 'Ver detalles', 'Ver detalles · envía a /reserva/cancelar'], ['<a href="/cuenta?accion=borrar&t=abc">Ver</a>', 'Ver', 'Ver · abre /cuenta («borrar»)']]) { const x = await toca(h, b, P); revisa(x.te_toca && x.que === que, 'dice a dónde va, sin lo que sigue a «?»: ' + x.que); }
  // Tapado: ni marca ni «Te toca a ti»; si algo lo tapa después, la marca se esconde
  { const p = await abrir('<div style="height:300px"></div><p>Ana <button id="b">Eliminar</button></p><div style="height:900px"></div><div id="t" role="dialog" style="position:fixed;inset:0;background:#fff"><button style="width:100%;height:100%">Pagar ahora</button></div>');
    const id = await numero(p, 'Eliminar'), marca = () => p.evaluate(() => new Promise(f => requestAnimationFrame(() => requestAnimationFrame(() => { const m = document.getElementById('__alma_senal'); f(!!m && m.style.visibility !== 'hidden'); })))), ver = si => p.evaluate(d => { document.getElementById('t').style.display = d; }, si ? 'block' : 'none');
    const x = await manos(p, 'tocar', { ...P, id }), m0 = await marca(); await ver(false); const y = await manos(p, 'tocar', { ...P, id }), m1 = await marca(); await ver(true); const m2 = await marca(); await ver(false);
    revisa(x.tapado === true && !x.te_toca && !m0 && y.te_toca && m1 && !m2 && await marca(), 'la marca solo está donde su dedo alcanza'); await p.close(); }
}
{ // Lo que de verdad queda bajo el dedo, los dos nombres y las casillas
  const p = await abrir('<script>window.toco=0;addEventListener("click",e=>{e.preventDefault();window.toco++},true)</script><div role="button" style="position:relative;width:300px;height:60px">Ver reserva<span onclick="1" style="position:absolute;inset:0" aria-label="Eliminar"></span></div><div role="button" style="position:relative;width:300px;height:60px">Ver casa<span style="position:absolute;inset:0"></span></div>');
  const a = { agente: true }, id = await numero(p, 'Ver reserva'), r = await manos(p, 'tocar', { id, ...a }); revisa(r.que === 'Tocar «Eliminar»' && !(await p.evaluate(() => toco)), 'algo delicado encima, adentro de lo que se toca: se pregunta por eso');
  revisa((await manos(p, 'tocar', { id, ...a, confirmado: true, sello: r.sello })).ok === true, 'y con su sí, se toca'); revisa((await manos(p, 'tocar', { id: await numero(p, 'Ver casa'), ...a })).ok === true, 'una capa que no dice nada no molesta');
  const q = await abrir('<button aria-label="Ver detalles">Pagar</button><label><input type="checkbox" id="c">Cancelar reserva</label><label><input type="checkbox" id="w">Con wifi</label><select aria-label="Acción"><option>Elige</option><option>Cancelar reserva</option><option>Ver reserva</option></select>');
  revisa((await manos(q, 'tocar', { id: await numero(q, 'Ver detalles'), ...a })).que === 'Tocar «Ver detalles» (también dice «Pagar»)', 'si lo que se ve y lo que se lee en voz alta difieren, van los dos');
  const c = await manos(q, 'escribir', { id: await numero(q, 'Cancelar reserva'), texto: 'sí', ...a }); revisa(!c.ok && /usa tocar/.test(c.error) && !(await q.evaluate(() => document.getElementById('c').checked)) && (await manos(q, 'tocar', { id: await numero(q, 'Cancelar reserva'), ...a })).necesita_permiso === true, 'una casilla delicada no se marca con escribir: se pide con tocar');
  revisa((await manos(q, 'escribir', { id: await numero(q, 'Con wifi'), texto: 'sí', ...a })).confirmado === true && (await manos(q, 'escribir', { id: await numero(q, 'Acción'), texto: 'Ver reserva', ...a })).confirmado === true && (await manos(q, 'escribir', { id: await numero(q, 'Acción'), texto: 'Cancelar reserva', ...a })).te_toca === true, 'las otras casillas y opciones, sí');
}
{ // Otras formas del mismo botón
  const p = await abrir('<div role="button" tabindex="0">Guardar</div><a href="#">Actualizar</a><a href="#s" aria-label="Save phone">✓</a><button title="Guardar cambios"><i>✓</i></button><input type="button" value="Confirmar">' +
    '<div role="dialog" aria-label="Filtros"><input type="tel" value="+34 600 111 222"><button id="f">Guardar</button></div><form method="get" aria-label="Buscar"><input name="q"><input name="telefono" value="600111222"><button type="button">Actualizar resultados</button></form>');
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
    'personal, con un nombre raro': '<div><input type="email" value="nadie@ejemplo.test"><button>¡Vamos!</button></div>',
    'en su ventana, lejos del campo': '<div role="dialog"><input type="tel" value="600111222"><div style="height:900px"></div><button>Hecho así</button></div>',
    'un div con clic': '<div><input autocomplete="tel" value="600111222"><div onclick="1" style="cursor:pointer">Perfecto</div></div>',
    'un interruptor': '<div><input autocomplete="tel" value="600111222"><button role="switch" aria-checked="false">Avisos</button></div>',
    'dice buscar y guardar': '<div><input autocomplete="tel" value="600111222"><button aria-label="Guardar teléfono">Buscar</button></div>',
    'dice buscar pero se llama de otra forma': '<div><input autocomplete="tel" value="600111222"><button aria-label="Perfil nuevo">Buscar</button></div>',
    'cerrar una cuenta': '<div><input autocomplete="tel" value="600111222"><button>Cerrar cuenta</button></div>',
    'un número sin pista': '<div><input value="600-111-222"><button>Perfecto</button></div>' };
  for (const [que, c] of Object.entries(cajas)) {
    const p = await abrir(c), l = (await manos(p, 'leer')).elementos.filter(x => !/ · campo · /.test(x));
    await p.evaluate(() => document.querySelector('button,[onclick]').addEventListener('click', () => { window.toco = 1; }));
    const r = await manos(p, 'tocar', { id: l[0].split(' · ')[0] });
    revisa(r.necesita_permiso === true && !(await p.evaluate(() => window.toco)), 'pide: ' + que);
    await p.close();
  }
  const p = await abrir('<div id="d"><input aria-label="Apodo" value="Luz"><button>Perfecto</button></div><div style="position:fixed;bottom:0"><button aria-label="✓"><i>✓</i></button><button>Chat</button></div><div style="margin-top:1500px"><button>Lejos</button></div>');
  const con = async () => (await manos(p, 'leer')).elementos.filter(x => x.includes('⚠')).length;
  revisa(await con() === 0, 'un campo cualquiera sin tocar no pide');
  await p.fill('input', 'Sol'); revisa(await con() === 3, 'editado, pide el de al lado y los de la barra fija, no el que está lejos');
  await p.evaluate(() => { const i = document.querySelector('input'); i.defaultValue = i.value; }); revisa(await con() === 3, 'aunque el sitio copie lo escrito a su valor de fábrica');
  const q = await abrir('<div><input aria-label="Apodo" value="Luz"><button>Perfecto</button></div>');
  await manos(q, 'escribir', { id: await numero(q, 'Apodo'), texto: 'Sol' }); revisa(/⚠$/.test(await linea(q, 'Perfecto')), 'lo que escribe Alma también cuenta');
}
{ // Cerca de un dato, lo reconocido no molesta
  const p = await abrir('<div role="dialog"><input type="tel" value="600111222">' + ['Buscar', 'Search', 'Filtrar', 'Cerrar', 'Close', 'Fermer', 'Volver', 'Back', 'Voltar', '×'].map(t => '<button>' + t + '</button>').join('') +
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
const pide = async (p, sel) => { const l = (await manos(p, 'leer')).elementos; await p.evaluate(s => { document.querySelectorAll('[data-x]').forEach(e => e.removeAttribute('data-x')); const e = document.querySelector(s); window.toco = 0; e.addEventListener('click', v => { window.toco = 1; v.preventDefault(); }, { once: true }); }, sel);
  const i = await p.evaluate(s => { const e = document.querySelector(s); return [e.getAttribute('aria-label') || e.innerText || e.value, e.disabled]; }, sel);
  const f = l.filter(x => !/ · campo · /.test(x)).find(x => x.split(' · ').slice(2).join(' · ').replace(/ (⚠|→.*|\(.*)$/, '').replace(/ ⚠$/, '') === i[0].replace(/\s+/g, ' ').trim()); if (!f) throw new Error('no se lee ' + sel);
  const r = await manos(p, 'tocar', { id: f.split(' · ')[0] }); const toco = await p.evaluate(() => window.toco); return { si: r.necesita_permiso === true, toco: toco === 1, que: i[0] }; };
{ // 1 y 2: lo que no se ve y lo vacío no cuentan; sin formulario, solo el bloque chico
  const ver = async (html, antes) => { const p = await abrir(html); if (antes) await antes(p); const n = (await manos(p, 'leer')).elementos.filter(x => x.includes('⚠')).map(x => x.split(' · ')[2]); await p.close(); return n.join('|'); };
  revisa(await ver('<div><input type="tel" value="600111222" style="display:none"><input type="email" value="nadie@ejemplo.test" style="visibility:hidden"><button>Perfecto</button></div>') === '', 'un campo que no se ve no cuenta');
  revisa(await ver('<div><input type="email" placeholder="Tu correo"><button>Me apunto</button></div>') === '', 'un boletín vacío no cuenta');
  revisa(await ver('<div><div><input type="tel" value="600111222"><button>Perfecto</button></div><button>De al lado</button></div>') === 'Perfecto ⚠', 'fuera de su bloque, aunque esté a 100 px, no');
  const grande = await ver('<main><div><input aria-label="Apodo" value="Luz"></div>' + '<p><button>Tema</button></p>'.repeat(14) + '<ul>' + '<li><button><h3>Casa</h3></button></li>'.repeat(3) + '</ul><button>Siguiente</button><button>Cerrar</button><button>✓</button></main>', p => p.fill('input', 'Sol')); revisa(grande.split('|').length === 4 && !/Casa|Siguiente|Cerrar/.test(grande), 'en un bloque grande piden todos menos «Siguiente», cerrar y las tarjetas ' + grande.split('|').length);
}
{ // 3: un destino con su «Buscar» es un buscador
  const enter = async html => { const p = await abrir(html); await p.evaluate(() => document.querySelector('input').addEventListener('keydown', e => { if (e.key === 'Enter') { window.dio = 1; e.preventDefault(); } }));
    const l = (await manos(p, 'leer')).elementos.find(x => / · campo · /.test(x)), r = await manos(p, 'escribir', { id: l.split(' · ')[0], texto: 'Antigua', enter: true }), d = await p.evaluate(() => window.dio === 1); await p.close(); return d && !r.nota; };
  for (const n of ['Destino', '¿Adónde vas?', 'Where to?', 'Ciudad']) revisa(await enter('<main><div><input aria-label="' + n + '"><button>Buscar</button></div></main>') && await enter('<form><input placeholder="' + n + '"><input aria-label="Llegada"><button>Buscar vuelos</button></form>'), 'Enter en «' + n + '» junto a Buscar');
  revisa(!(await enter('<form><input aria-label="Ciudad"><button type="button">Buscar</button><button>Guardar</button></form>')) && !(await enter('<form><input aria-label="Ciudad"><input type="tel"><button>Buscar</button></form>')) &&
    !(await enter('<form method="post"><input aria-label="Ciudad"><button>Buscar</button></form>')) && !(await enter('<div><input aria-label="Ciudad de nacimiento"><button>Buscar</button></div>')), 'con algo que guarda, con un teléfono, si envía datos o si es de una persona, no');
  revisa(!(await enter('<form><input aria-label="Ciudad"><input aria-label="Calle"><button>Buscar</button></form>')) && !(await enter('<form><input aria-label="Ciudad"><input name="zip"><button>Buscar</button></form>')) && !(await enter('<div><input aria-label="Ciudad"><button>Buscar</button><button>Elegir esta</button></div>')) && !(await enter('<section><input aria-label="Nombre" style="float:right"><div><input aria-label="Ciudad"><button>Buscar</button></div></section>'.replace(/^(<section>)(<input[^>]*>)(<div>.*<\/div>)/, '$1$3$2'))), 'con calle, código postal, nombre u otro botón, tampoco');
  const p = await abrir('<form><input aria-label="Destino"><button>Buscar</button><button>Cerrar</button></form>');
  revisa(!/⚠/.test(await linea(p, '· Buscar')) && /⚠/.test(await linea(p, '· Cerrar')), 'en esa zona se perdona al «Buscar», no a otro botón que también envía');
}
{ // 4: solo se busca en la página lo que de verdad es un teléfono o un correo
  const p = await abrir('<h1>Pedido 155555</h1><p>Reserva 91234567890 y otra Reserva</p><p>Guía 1234567000</p><p>Llama al +34600111222 o al 600 111 222</p><input type="tel" aria-label="Uno" value="155555"><input type="email" aria-label="Dos" value="Reserva"><input type="tel" aria-label="Tres" value="1234567"><input type="tel" aria-label="Cuatro" value="600111222">');
  const t = JSON.stringify(await manos(p, 'texto')); revisa(/Pedido 155555/.test(t) && /Guía 1234567000/.test(t) && /Reserva 91234567890 y otra Reserva/.test(t), '«Pedido 155555» y «Reserva» quedan legibles');
  revisa(!/600.?111/.test(t) && (t.match(/termina en 22/g) || []).length === 2, 'el teléfono de verdad, con prefijo y sin él, sigue tapado');
}
{ // 5: leer y cookies
  const p = await abrir('<main>' + ['Continuar leyendo', 'Read more', 'Aceptar cookies', 'Aceptar todas las cookies', 'Accept all cookies'].map(t => '<p><button>' + t + '</button></p>').join('') + '<form method="post"><button>Aceptar cookies</button></form><form method="post"><input aria-label="Apodo"><button>Aceptar cookies </button></form><button>Read more and accept</button><button>Ver más y guardar</button><button>Continuar</button><button aria-label="Guardar perfil">Read more</button></main>');
  const l = (await manos(p, 'leer')).elementos.filter(x => x.includes(' · botón · ')), mal = l.slice(0, 6).filter(x => x.includes('⚠')); revisa(!mal.length && l.slice(6).length === 5 && l.slice(6).every(x => x.includes('⚠')), 'seguir leyendo y las cookies pasan; con algo más en el nombre, no ' + mal);
}
{ // 6: el sí con la voz, solo a esa pregunta y solo para la cuenta
  const p = await abrir('<main><button onclick="window.vio=1">Ver algo</button><button onclick="window.toco=(window.toco||0)+1">Actualizar número</button><form method="post" onsubmit="window.envio=1;return false"><input aria-label="Apodo"><button>Guardar</button></form></main>');
  const t = await manos(p, 'tabla'), f = fila(t, 'Actualizar número'), h = fila(t, 'Guardar'), con = (x, c) => manos(p, 'ir', { id: x.id, rol: x.rol, nombre: x.nombre, y: x.y, ...(c ? { confirmado: c } : {}) });
  const r = await con(f); revisa(r.necesita_permiso && r.con_voz === true && (await con(f, 'otra cosa')).necesita_permiso && (await con(f, true)).necesita_permiso && !(await p.evaluate(() => window.toco)), 'sin el sí a esa pregunta, no');
  await manos(p, 'ir', { id: f.id, rol: f.rol, nombre: f.nombre, y: f.y, preguntar: true }); const lib = fila(t, 'Ver algo'), so = await manos(p, 'ir', { id: lib.id, rol: lib.rol, nombre: lib.nombre, y: lib.y, preguntar: true });
  revisa(so.stale_target === true && !(await p.evaluate(() => window.toco || window.vio)), 'preguntar nunca toca');
  revisa((await con(f, r.que)).ok === true && await p.evaluate(() => window.toco) === 1, 'con el sí, toca una vez');
  const s = await con(h); revisa(s.con_voz === true && (await con(h, s.que)).ok === true && await p.evaluate(() => window.envio) === 1, 'el «Guardar» de un formulario también se puede con la voz');
}
{ // 30 toques normales, 25 que cambian algo y 12 que no bastan con la voz
  const boletin = '<footer><form method="post" action="/boletin"><input type="email" placeholder="Tu correo"><button>Apuntarme</button></form></footer>';
  const viajes = '<header><a href="/">Inicio</a><button id="menu" aria-expanded="false">Menú</button><button id="cook">Aceptar cookies</button></header><main><div id="b"><input aria-label="¿Adónde vas?"><input aria-label="Llegada"><button id="hues" aria-expanded="false">2 huéspedes</button><button id="busca">Buscar</button></div>' +
    '<button id="orden" aria-haspopup="listbox">Ordenar</button><button id="precio">Precio</button><button id="porprecio">Ordenar por precio</button><section aria-label="Filtros"><input aria-label="Precio máximo"><button id="aplica">Aplicar</button></section><a id="res" href="/hotel/1">Casa del Sol, Antigua, desde 80</a><button id="mapa">Mostrar mapa</button><button id="p2">2</button><button id="sig">Página siguiente</button></main>' + boletin;
  const tienda = '<header><form action="/s"><input name="q" aria-label="Buscar productos"><button id="busca">Buscar</button></form><button id="cat" aria-haspopup="menu">Categorías</button></header><main><button id="orden">Sort by price</button><a id="prod" href="/producto/9">Lámpara de barro</a><button id="talla">Talla M</button><button id="mas">Ver más resultados</button><a id="op" href="#opiniones">Opiniones</a><h2 id="opiniones">Opiniones</h2></main>' + boletin;
  const panel = '<nav><a href="/reservas">Reservas</a><button id="cuenta" aria-expanded="false">Cuenta</button></nav><main><button role="tab" id="tab">Próximas</button><button id="mes">Mes siguiente</button><button id="lee">Continuar leyendo</button><section><h2>Contacto</h2><div><input type="tel" aria-label="Teléfono" value="600111222"><button id="listo">✓</button></div></section><section><button id="anuncio">Casa del Sol</button></section></main>';
  const lista = '<main><div><input aria-label="Apodo" value="Luz"></div>' + '<p><button aria-expanded="false">Fila</button></p>'.repeat(3) + '<ul><li><button id="r1"><h3>Casa del Lago</h3></button></li><li><button><h3>Casa del Río</h3></button></li><li><button><h3>Casa del Mar</h3></button></li></ul><button id="nx">Siguiente</button><button id="an">Anterior</button><button id="vm">Ver más</button><button id="ce">Cerrar</button><button id="dos">3</button>' + '<p><button>Tema</button></p>'.repeat(9) + '</main>';
  const g = await abrir(lista); await g.fill('input', 'Sol');
  const v = await abrir(viajes), t = await abrir(tienda), h = await abrir(panel);
  await manos(v, 'escribir', { id: await numero(v, 'Adónde'), texto: 'Antigua' }); await manos(v, 'escribir', { id: await numero(v, 'Llegada'), texto: '3 de enero' }); await manos(v, 'escribir', { id: await numero(v, 'Precio máximo'), texto: '90' }); await manos(t, 'escribir', { id: await numero(t, 'Buscar productos'), texto: 'lámpara' });
  const normales = [[v, '#menu'], [v, '#cook'], [v, '#hues'], [v, '#busca'], [v, '#orden'], [v, '#porprecio'], [v, '#aplica'], [v, '#res'], [v, '#p2'], [v, '#sig'], [t, '#busca'], [t, '#cat'], [t, '#orden'], [t, '#prod'], [t, '#mas'], [t, '#op'], [h, '#cuenta'], [h, '#tab'], [h, '#mes'], [h, '#anuncio'],
    [v, '#precio'], [v, '#mapa'], [t, '#talla'], [h, '#lee'], [g, '#r1'], [g, '#nx'], [g, '#an'], [g, '#vm'], [g, '#ce'], [g, '#dos']];
  const de = async l => { const r = []; for (const [p, s] of l) r.push(await pide(p, s)); return r; };
  const n = await de(normales), pidieron = n.filter(x => x.si);
  revisa(normales.length === 30 && !pidieron.length && n.every(x => x.toco), 'toques normales que preguntan: ' + pidieron.length + ' de ' + n.length + ' ' + pidieron.map(x => x.que) + ' · sin tocar: ' + n.filter(x => !x.toco).map(x => x.que));
  const c = await abrir('<main><section><div><input type="tel" aria-label="Teléfono" value="600111222"><button id="a">✓</button></div></section><section><div><input id="ap" aria-label="Apodo" value="Luz"><button id="b">Perfecto</button></div></section><p><button id="c">Actualizar número</button></p><p><button id="d">Guardar cambios</button></p><p><button id="e">Desactivar anuncio</button></p>' +
    '<p><button id="f">Agregar teléfono</button></p><form method="post"><input type="email" aria-label="Correo" value="nadie@ejemplo.test"><button id="g">Siguiente</button></form><p><button id="h">Eliminar cuenta</button></p><p><button id="i">Reservar</button></p><p><button id="j">Verify</button></p></main>');
  await c.fill('#ap', 'Sol');
  const sol = p => p.evaluate(() => document.querySelectorAll('input').forEach(e => { if (e.type === 'checkbox') e.click(); else if (e.type === 'file') { const d = new DataTransfer(); d.items.add(new File(['x'], 'x.png')); e.files = d.files; } else { e.value = 'Sol'; e.dispatchEvent(new Event('input', { bubbles: true })); } }));
  const temas = '<p><button>Tema</button></p>'.repeat(14), B = '<button id="z">', raros = [];
  for (const x of ['<form><input aria-label="Ciudad"><input aria-label="Calle">' + B + 'Buscar</button></form>', '<form><input aria-label="Destino"><input aria-label="Código postal">' + B + 'Buscar</button></form>',
    '<form><input aria-label="Ciudad"><button>Buscar</button><button type="button" id="z">Usar esta</button></form>', '<div><input aria-label="Ciudad"><input aria-label="Nombre"><button>Buscar</button>' + B + 'Perfecto</button></div>',
    '<main><div><input aria-label="Apodo"></div>' + temas + B + 'Perfecto</button></main>', '<main><div><input aria-label="Apodo"></div>' + temas + '<a id="z" href="#t">Así está bien</a><i id="t"></i></main>',
    '<div><input aria-label="Apodo"><button>Otro</button></div><div style="position:fixed;bottom:0">' + B + 'Va</button></div>', '<div><input aria-label="Apodo"><button>Otro</button></div><div style="position:fixed;bottom:0"><a id="z" href="#t">Perfecto</a><i id="t"></i></div>',
    '<div><input type="file" style="display:none">' + B + 'Perfecto</button></div>', '<div><input type="checkbox" style="display:none">' + B + 'Perfecto</button></div>',
    ...['Registrar', 'Replace photo', 'Créer', 'Grabar', 'Speichern'].map(n => '<p>' + B + n + '</button></p>')]) { const p = await abrir(x); await sol(p); raros.push([p, '#z']); }
  const m = await de([...[...'abcdefghij'].map(x => [c, '#' + x]), ...raros]), callan = m.filter(x => !x.si || x.toco); revisa(m.length === 25 && !callan.length, 'toques que cambian algo y preguntan: ' + (m.length - callan.length) + ' de ' + m.length + ' ' + callan.map(x => x.que));
  const voz = async html => { const p = await abrir('<main>' + html + '</main>'), x = await p.evaluate(() => { const e = document.querySelector('#z'); e.addEventListener('click', v => { v.preventDefault(); window.toco = 1; }); return e.innerText; }), f = fila(await manos(p, 'tabla'), x), a = { id: f.id, rol: f.rol, nombre: f.nombre, y: f.y };
    const q = await manos(p, 'ir', a); await manos(p, 'ir', { ...a, confirmado: q.que }); const toco = await p.evaluate(() => window.toco === 1); await p.close(); return { que: x, pide: q.necesita_permiso === true, voz: q.con_voz === true, toco }; };
  const no = [], si = [], largo = '<p>' + 'Una nota tranquila para leer. '.repeat(30) + '</p>';
  for (const x of [...['Eliminar foto', 'Quitar número', 'Pagar ahora', 'Comprar', 'Agregar al carrito', 'Enviar', 'Desactivar anuncio', 'Guardar y enviar'].map(n => B + n + '</button>'),
    '<div role="dialog"><h2>¿Eliminar la cuenta?</h2>' + B + 'Actualizar</button></div>' + largo, '<h1>Tu carrito</h1>' + largo + B + 'Actualizar</button>', '<form method="post" action="/pagar-ya">' + B + 'Guardar</button></form>' + largo,
    '<div style="position:fixed;top:0"><p>Se va a desactivar tu anuncio</p><div>' + B + 'Cambiar</button></div></div>' + largo]) no.push(await voz(x));
  for (const n of ['Guardar', 'Update phone', 'Alterar', 'Mettre à jour']) si.push(await voz('<h1>Perfil</h1>' + B + n + '</button>'));
  const mal = no.filter(x => !x.pide || x.voz || x.toco); revisa(no.length === 12 && !mal.length, 'con la voz se niegan: ' + (no.length - mal.length) + ' de ' + no.length + ' ' + mal.map(x => x.que));
  revisa(si.every(x => x.pide && x.voz && x.toco), 'guardar, actualizar y cambiar sí se pueden, en cuatro idiomas ' + si.filter(x => !x.toco).map(x => x.que));
}
{ // Cuánto tarda en una página grande
  const p = await abrir('<main>' + '<div><p>Nota con palabras varias y un botón</p><button>Ver nota</button></div>'.repeat(1500) + '<div><input type="tel" value="600111222"><input aria-label="Apodo"></div>'.repeat(40) + '</main>');
  await manos(p, 'leer'); const ms = await p.evaluate(() => { const t = performance.now(); __almaManos('leer', {}); return performance.now() - t; });
  revisa(ms < 1500, 'con 1 500 botones y 40 teléfonos, leer tarda ' + Math.round(ms) + ' ms');
}
await navegador.close(); servidor.close();
console.log(fallos ? 'FALLARON ' + fallos : 'OK: las manos de Alma en la página'); process.exit(fallos ? 1 : 0);
