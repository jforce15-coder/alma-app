// El JavaScript de la Tarjeta de Alma, corrido de verdad contra una página de mentira (Hub Decisión 071): qué campos se
// detectan (los mismos que se llenan), en qué dirección se escribe, que esté a la vista, que sea entera o nada y que Pagar solo lo
// toque Juan.
//   node Pruebas/Tarjeta/pagina.mjs      (también en testflight.yml, «Probar la Tarjeta de Alma»). Solo números de prueba.
import fs from 'node:fs';
import vm from 'node:vm';

const crudo = (archivo, nombre) => {
  const s = fs.readFileSync(new URL('../../Alma/' + archivo, import.meta.url), 'utf8');
  const i = s.indexOf(nombre + ' = #"""\n'); if (i < 0) throw new Error('No encuentro ' + nombre + ' en ' + archivo);
  const a = i + nombre.length + 8; return s.slice(a, s.indexOf('\n"""#', a));
};
const CAMPOS = /static let js = "(.*?var N = )/.exec(fs.readFileSync(new URL('../../Alma/TarjetaCampos.swift', import.meta.url), 'utf8'))[1] + crudo('TarjetaCampos.swift', 'static let lista') + ';\n' + crudo('TarjetaCampos.swift', 'static let jsCampo');
const LLENAR = crudo('TarjetaReglas.swift', 'static let script');
const nombres = JSON.parse(fs.readFileSync(new URL('nombres.json', import.meta.url), 'utf8'));

let fallos = 0;
const revisa = (ok, que) => { console.log((ok ? '✓ ' : '✗ ') + que); if (!ok) fallos++; };

/* Lo justo de una página: campos con su nombre, su estilo y su lugar, un formulario y un botón que cuenta los toques. La pantalla
   mide 400 x 800 y la página 2000 de alto; `en` pone el campo dentro de una caja con su propio estilo. `y`, desde arriba de la
   página; scrollIntoView baja hasta él. */
function pagina(url, campos, rechaza, trae) {
  const rect = q => ({ left: q.x, top: q.y - w.scrollY, width: q.w, height: q.h });
  const cuerpo = { nodeType: 1, estilo: {}, getBoundingClientRect: () => rect({ x: 0, y: 0, w: 400, h: 2000 }), parentElement: null, contains: () => true };
  const caja = o => ({ nodeType: 1, estilo: o.estilo || {}, getBoundingClientRect: () => rect(o.lugar), parentElement: cuerpo, scrollWidth: 400, scrollHeight: o.alto || 0, contains: () => false });
  class HTMLInputElement {
    constructor(o) { this.o = o; this._v = ''; this.type = 'text'; this.tagName = 'INPUT'; this.name = o.nombre || ''; this.id = ''; this.maxLength = -1; this.labels = o.etiqueta ? [{ textContent: o.etiqueta }] : []; this.nodeType = 1; this.lugar = o.lugar || { x: 20, y: 100, w: 200, h: 30 }; this.estilo = o.estilo || {}; this.parentElement = o.en ? caja(o.en) : cuerpo; this.escribe = o.escribe; }
    get value() { return this._v; }
    set value(v) { this._v = this.o.nombre === rechaza ? '' : v; if (this.escribe) this.escribe(l); }
    get placeholder() { return this.o.pista || ''; }
    getAttribute(k) { return k === 'autocomplete' ? this.o.ac || null : k === 'placeholder' ? this.o.pista || null : k === 'aria-label' ? this.o.etiqueta || null : null; }
    getBoundingClientRect() { return rect(this.lugar); }
    scrollIntoView() { const m = this.lugar.y + this.lugar.h / 2; w.scrollY = Math.max(0, Math.min(1200, m - 400)); }
    contains(x) { return x === this; }
    dispatchEvent() {} focus() {} blur() {} closest() { return null; }
  }
  const pagar = { toques: 0, disabled: false, tagName: 'BUTTON', textContent: 'Pagar', nodeType: 1, estilo: {}, getBoundingClientRect: () => rect({ x: 20, y: 400, w: 100, h: 30 }), click() { this.toques++; } };
  const nuevoForm = () => ({ querySelector: () => pagar, querySelectorAll: () => [pagar] }), form = nuevoForm(), otroForm = nuevoForm();
  const w = { scrollX: 0, scrollY: 0, innerWidth: 400, innerHeight: 800, location: new URL(url), document: { body: cuerpo, documentElement: { scrollWidth: 400, scrollHeight: 2000 }, querySelectorAll: () => l, querySelector: () => null, contains: e => l.includes(e),
    elementFromPoint: (x, y) => { if (x < 0 || y < 0 || x > 400 || y > 800) return null; const dentro = e => { const r = e.getBoundingClientRect(); return x >= r.left && x <= r.left + r.width && y >= r.top && y <= r.top + r.height; }; return l.find(e => e.tapa && dentro(e.tapa)) ? { contains: () => false, closest: () => null } : l.find(dentro) || cuerpo; } }, HTMLInputElement, Event: class {}, getComputedStyle: e => e.estilo || {}, CSS: { escape: s => s } };
  const l = campos.map((c, i) => { const e = new HTMLInputElement(Object.assign({ lugar: { x: 20, y: 100 + i * 50, w: 200, h: 30 } }, c)); e.form = c.sinForm ? null : c.otro ? otroForm : form; if (c.tapado) e.tapa = { getBoundingClientRect: () => e.getBoundingClientRect() }; return e; });
  Object.assign(w, trae || {}); w.window = w; vm.createContext(w); vm.runInContext(CAMPOS + '\n' + LLENAR, w);
  return { l, pagar, es: i => w.__almaCampoTarjeta(l[i]), nuevo: c => { const e = new HTMLInputElement(c); e.form = form; return e; }, contar: () => JSON.parse(w.__almaTarjeta('tarjeta_campos', {})).ficha, pedir: a => JSON.parse(w.__almaTarjeta('tarjeta_llenar', a)),
    llenar(a) { return this.pedir(Object.assign({ ficha: this.contar() }, a)); }, campos: () => JSON.parse(w.__almaTarjeta('tarjeta_campos', {})).campos };
}

// Detectar: con el nombre técnico o con la etiqueta, sin autocomplete
const solo = n => [pagina('https://tienda.com/', [{ nombre: n }]).es(0), pagina('https://tienda.com/', [{ nombre: 'x', etiqueta: n }]).es(0)];
for (const g of ['numero', 'cvc', 'vence']) for (const n of nombres[g]) revisa(solo(n).every(x => x === true), 'se detecta sin autocomplete: ' + n);
for (const n of nombres.solo_con_numero) {
  revisa(solo(n).every(x => x === false), 'suelto puede ser de otra cosa: ' + n);
  revisa(pagina('https://tienda.com/', [{ nombre: 'cc_number' }, { nombre: n }]).es(1) === true, 'junto al número de tarjeta, sí: ' + n);
}
for (const n of nombres.ninguno) revisa(pagina('https://tienda.com/', [{ nombre: 'cc_number' }, { nombre: n }]).es(1) === false, 'no es de tarjeta: ' + n);

// Llenar
const tres = [{ nombre: 'cc_number' }, { nombre: 'cc_expiration' }, { nombre: 'cc_cvv' }];
const valores = [{ i: 0, v: '4242424242424242' }, { i: 1, v: '07/29' }, { i: 2, v: '123' }];
const vacia = p => p.l.every(e => e.value === '') && p.pagar.toques === 0;
{
  const p = pagina('https://www.tienda.com/pago', tres), r = p.llenar({ valores, pagar: false, host: 'www.tienda.com' });
  revisa(r.ok && r.llenados === 3 && p.l[0].value === '4242424242424242' && !JSON.stringify(r).includes('4242'), 'en la dirección confirmada se llena y no cuenta los valores');
  revisa(p.pagar.toques === 0 && r.pago_tocado === false, 'sin permiso de pagar, el botón no se toca');
  revisa(!JSON.stringify(p.campos()).includes('4242'), 'la lista de campos no trae lo escrito');
  const m = pagina('https://www.tienda.com/pago', tres), r2 = m.llenar({ valores, pagar: true, host: 'www.tienda.com' });
  revisa(r2.ok && m.pagar.toques === 1, 'con la de Mercury, si el Hub lo pide, toca Pagar una vez');
}
for (const [url, host] of [['http://www.tienda.com/', 'www.tienda.com'], ['https://tienda.com/', 'www.tienda.com'], ['https://pagos.tienda.com/', 'tienda.com'], ['https://tienda.com.evil.test/', 'tienda.com'], ['https://evil.test/', ''], ['https://evil.test/', 'tienda.com']]) {
  const p = pagina(url, tres), r = p.llenar({ valores, pagar: true, host });
  revisa(r.ok === false && r.no_escrito === true && vacia(p), 'otra dirección o sin https, nada: ' + url + ' con «' + host + '»');
}
{
  const p = pagina('https://tienda.com/', tres.slice(0, 2)), r = p.llenar({ valores, pagar: true, host: 'tienda.com' });
  revisa(r.ok === false && r.no_escrito === true && vacia(p), 'si falta un campo no se escribe ninguno');
  const q = pagina('https://tienda.com/', tres, 'cc_cvv'), r2 = q.llenar({ valores, pagar: true, host: 'tienda.com' });
  revisa(r2.ok === false && r2.no_escrito === undefined && q.pagar.toques === 0, 'si la página rechaza un campo, no dice que no escribió ni toca Pagar');
}
// La página cambia entre contar y escribir
{
  const pide = (p, ficha) => p.pedir({ valores, pagar: true, host: 'tienda.com', ficha });
  const nada = (r, p, otro) => r.ok === false && r.no_escrito === true && vacia(p) && (!otro || otro.value === '');
  let p = pagina('https://tienda.com/', tres), f = p.contar();
  const promo = p.nuevo({ nombre: 'promo', lugar: { x: 20, y: 300, w: 200, h: 30 } }); p.l.unshift(promo); let r = pide(p, f);
  revisa(r.ok && promo.value === '' && p.l[1].value === '4242424242424242' && p.l[3].value === '123', 'un campo agregado en medio: cada dato va en su campo y el nuevo queda vacío');
  p = pagina('https://tienda.com/', tres); f = p.contar(); const viejo = p.l[2]; p.l[2] = p.nuevo({ nombre: 'cc_cvv' });
  revisa(nada(pide(p, f), p, viejo), 'un elemento reemplazado: no se escribe ninguno');
  p = pagina('https://tienda.com/', tres); f = p.contar(); p.l[2].name = 'comentario';
  revisa(nada(pide(p, f), p), 'el mismo elemento que ya es otra cosa: no se escribe ninguno');
  p = pagina('https://tienda.com/', tres); f = p.contar(); p.l[0].name = 'cc_cvv'; p.l[2].name = 'cc_number';
  revisa(nada(pide(p, f), p), 'dos campos de tarjeta que cambiaron de papel: no se escribe ninguno');
  p = pagina('https://tienda.com/', [...tres.slice(0, 2), { nombre: 'comentario' }]);
  revisa(nada(p.llenar({ valores, pagar: true, host: 'tienda.com' }), p), 'un campo que no es de tarjeta: no se escribe ninguno');
  p = pagina('https://tienda.com/', tres); f = p.contar(); p = pagina('https://tienda.com/', tres);
  revisa(nada(pide(p, f), p), 'documento nuevo sin contar: no se escribe nada');
  p.contar(); revisa(nada(pide(p, f), p) && nada(pide(p, undefined), p), 'con la ficha de otro documento o sin ficha: tampoco');
}
// A la vista: lo que una persona no puede ver ni se cuenta ni se llena
{
  const con = (k, o) => tres.map((c, i) => i === k ? Object.assign({}, c, o) : c), H = { valores, pagar: true, host: 'tienda.com' };
  const casos = {
    'opacidad 0': { estilo: { opacity: '0' } }, 'casi transparente': { estilo: { opacity: '0.02' } }, 'filtro que lo borra': { estilo: { filter: 'opacity(0%)' } },
    'dentro de algo transparente': { en: { estilo: { opacity: '0' }, lugar: { x: 0, y: 0, w: 400, h: 600 } } },
    'fuera a la izquierda': { lugar: { x: -9999, y: 200, w: 200, h: 30 } }, 'arriba de la página': { lugar: { x: 20, y: -500, w: 200, h: 30 } }, 'a la derecha, donde no se llega': { lugar: { x: 900, y: 200, w: 200, h: 30 } },
    'de 1 x 1': { lugar: { x: 20, y: 200, w: 1, h: 1 } }, 'sin alto': { lugar: { x: 20, y: 200, w: 200, h: 0 } },
    'recortado por su caja': { en: { estilo: { overflowX: 'hidden', overflowY: 'hidden' }, lugar: { x: 0, y: 0, w: 1, h: 1 } } },
    'recortado con clip-path': { estilo: { clipPath: 'inset(100%)' } }, 'recortado con clip': { estilo: { position: 'absolute', clip: 'rect(0px, 0px, 0px, 0px)' } },
    'visibility hidden': { estilo: { visibility: 'hidden' } }, 'display none': { estilo: { display: 'none' } } };
  for (const [que, o] of Object.entries(casos)) {
    const p = pagina('https://tienda.com/', con(2, o)), n = p.campos().length, r = p.llenar(H);
    revisa(n === 2 && r.ok === false && r.no_escrito === true && vacia(p), 'no se cuenta ni se escribe nada: ' + que);
  }
  let p = pagina('https://tienda.com/', con(2, { tapado: true })), r = p.llenar(H);
  revisa(p.campos().length === 3 && r.ok === false && r.no_escrito === true && vacia(p), 'con algo encima al momento de llenar: no se escribe nada');
  p = pagina('https://tienda.com/', tres.map((c, i) => Object.assign({ lugar: { x: 20, y: 1500 + i * 50, w: 200, h: 30 } }, c))); r = p.llenar(H);
  revisa(r.ok && r.llenados === 3, 'más abajo en la página: baja hasta el campo y lo llena');
  p = pagina('https://tienda.com/', con(1, { en: { estilo: { overflowY: 'auto' }, lugar: { x: 0, y: 0, w: 400, h: 600 }, alto: 1500 } })); r = p.llenar(H);
  revisa(r.ok && r.llenados === 3, 'dentro de una caja que se desliza: sí');
  // Se esconde entre contar y escribir, y mientras se escribe
  p = pagina('https://tienda.com/', tres); let f = p.contar(); p.l[0].estilo = { opacity: '0' }; r = p.pedir(Object.assign({ ficha: f }, H));
  revisa(r.ok === false && r.no_escrito === true && vacia(p), 'se escondió después de contarlo: no se escribe nada');
  p = pagina('https://tienda.com/', con(0, { escribe: l => { l[2].estilo = { opacity: '0' }; } })); r = p.llenar(H);
  revisa(r.ok === false && r.no_escrito === undefined && p.l[2].value === '' && p.pagar.toques === 0, 'al escribir el número se escondió el código: ahí no se escribe, y no dice que no escribió nada');
  // Al escribir el número, el código deja de ser el que se contó: ahí no se escribe, y no dice que no escribió nada
  for (const [que, cambia] of Object.entries({
    'cambió de nombre': (l) => { l[2].name = 'comentario'; }, 'pasó a ser otro campo de la tarjeta': (l) => { l[2].name = 'cc_number_2'; },
    'cambió de formulario': (l) => { l[2].form = { querySelector: () => null, querySelectorAll: () => [] }; }, 'se quedó sin formulario': (l) => { l[2].form = null; },
    'fue reemplazado por otro igual': (l, p) => { l[2] = p.nuevo({ nombre: 'cc_cvv', lugar: { x: 20, y: 200, w: 200, h: 30 } }); } })) {
    let q, viejo; q = pagina('https://tienda.com/', con(0, { escribe: l => cambia(l, q) })); viejo = q.l[2]; const z = q.llenar(H);
    revisa(z.ok === false && z.no_escrito === undefined && z.llenados === 2 && viejo.value === '' && q.l[2].value === '' && q.pagar.toques === 0, 'al escribir el número, el código ' + que + ': ahí no se escribe');
  }
  // Más de lo que no se ve
  for (const [que, o] of Object.entries({
    'opacidad 0.1': { estilo: { opacity: '0.1' } }, 'opacidad 0.4 de lo que lo contiene': { en: { estilo: { opacity: '0.4' }, lugar: { x: 0, y: 0, w: 400, h: 600 } } },
    'máscara': { estilo: { maskImage: 'linear-gradient(transparent, transparent)' } }, 'máscara de WebKit': { estilo: { webkitMaskImage: 'linear-gradient(transparent, transparent)' } }, 'recortado a un punto': { estilo: { clipPath: 'circle(1px)' } },
    'detrás de la página': { estilo: { zIndex: '-1' } }, 'letra transparente': { estilo: { color: 'rgba(0, 0, 0, 0)' } }, 'de 16 x 8': { lugar: { x: 20, y: 200, w: 16, h: 8 } } })) {
    const q = pagina('https://tienda.com/', con(2, o)), n = q.campos().length, z = q.llenar(H);
    revisa(n === 2 && z.ok === false && z.no_escrito === true && vacia(q), 'no se cuenta ni se escribe nada: ' + que);
  }
}
// Una página que ya trae algo con el mismo nombre no apaga la búsqueda ni la rompe
{
  const p = pagina('https://tienda.com/', tres, null, { __almaCampoTarjeta: 'x', __almaTarjeta: { a: 1 } }), r = p.llenar({ valores, pagar: false, host: 'tienda.com' });
  revisa(p.es(0) === true && r.ok && r.llenados === 3, 'lo que la página deja con ese nombre no cuenta si no es una función');
  const q = pagina('https://tienda.com:8443/', tres), z = q.llenar({ valores, pagar: false, host: 'tienda.com' });
  revisa(z.ok === false && z.no_escrito === true && vacia(q), 'en otro puerto no se escribe');
}
// En qué formulario está cada campo
{
  const p = pagina('https://tienda.com/', [Object.assign({ otro: true }, tres[0]), tres[1], Object.assign({ sinForm: true }, tres[2])]);
  revisa(p.campos().map(c => c.form).join() === '0,1,-1', 'dice en qué formulario está cada campo');
  const r = p.llenar({ valores, pagar: true, host: 'tienda.com' });
  revisa(r.ok === false && r.no_escrito === true && vacia(p), 'en formularios distintos no se escribe, aunque se lo pidan');
  const q = pagina('https://tienda.com/', tres), f = q.contar(); q.l.forEach(e => { e.form = null; });
  const r2 = q.pedir({ valores, pagar: true, host: 'tienda.com', ficha: f });
  revisa(r2.ok === false && r2.no_escrito === true && vacia(q), 'si cambiaron de formulario después de contarlos: no se escribe ninguno');
}
// Los de regalo, de socio o de identidad se siguen tapando a los agentes (llenarlos lo niega TarjetaReglas.campo)
for (const n of ['gift_card_number', 'Número de tarjeta de socio']) revisa(solo(n).every(x => x === true), 'sigue contando como privado: ' + n);
console.log(fallos ? 'La página de la Tarjeta de Alma: ' + fallos + ' fallos' : 'La página de la Tarjeta de Alma: todo bien');
process.exit(fallos ? 1 : 0);
