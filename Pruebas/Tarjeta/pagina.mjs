// El JavaScript de la Tarjeta de Alma, corrido de verdad contra una página de mentira (Hub Decisión 071): qué campos se
// detectan (los mismos que se llenan), en qué dirección se escribe, que sea entera o nada y que Pagar solo lo toque Juan.
//   node Pruebas/Tarjeta/pagina.mjs      (también en testflight.yml, «Probar la Tarjeta de Alma»). Solo números de prueba.
import fs from 'node:fs';
import vm from 'node:vm';

const crudo = (archivo, nombre) => {
  const s = fs.readFileSync(new URL('../../Alma/' + archivo, import.meta.url), 'utf8');
  const i = s.indexOf(nombre + ' = #"""\n'); if (i < 0) throw new Error('No encuentro ' + nombre + ' en ' + archivo);
  const a = i + nombre.length + 8; return s.slice(a, s.indexOf('\n"""#', a));
};
const CAMPOS = '(function(){ if (window.__almaCampoTarjeta) return; var N = ' + crudo('TarjetaCampos.swift', 'static let lista') + ';\n' + crudo('TarjetaCampos.swift', 'static let jsCampo');
const LLENAR = crudo('TarjetaReglas.swift', 'static let script');
const nombres = JSON.parse(fs.readFileSync(new URL('nombres.json', import.meta.url), 'utf8'));

let fallos = 0;
const revisa = (ok, que) => { console.log((ok ? '✓ ' : '✗ ') + que); if (!ok) fallos++; };

/* Lo justo de una página: campos con su nombre, un formulario y un botón que cuenta los toques. */
function pagina(url, campos, rechaza) {
  class HTMLInputElement {
    constructor(o) { this.o = o; this._v = ''; this.type = 'text'; this.tagName = 'INPUT'; this.name = o.nombre || ''; this.id = ''; this.maxLength = -1; this.labels = o.etiqueta ? [{ textContent: o.etiqueta }] : []; }
    get value() { return this._v; }
    set value(v) { this._v = this.o.nombre === rechaza ? '' : v; }
    get placeholder() { return this.o.pista || ''; }
    getAttribute(k) { return k === 'autocomplete' ? this.o.ac || null : k === 'placeholder' ? this.o.pista || null : k === 'aria-label' ? this.o.etiqueta || null : null; }
    getBoundingClientRect() { return { width: 100, height: 30 }; }
    dispatchEvent() {} focus() {} blur() {} closest() { return null; }
  }
  const pagar = { toques: 0, disabled: false, tagName: 'BUTTON', textContent: 'Pagar', getBoundingClientRect: () => ({ width: 100, height: 30 }), click() { this.toques++; } };
  const form = { querySelector: () => pagar, querySelectorAll: () => [pagar] };
  const l = campos.map(c => { const e = new HTMLInputElement(c); e.form = form; return e; });
  const w = { location: new URL(url), document: { querySelectorAll: () => l, querySelector: () => null, contains: e => l.includes(e) }, HTMLInputElement, Event: class {}, getComputedStyle: () => ({}), CSS: { escape: s => s } };
  w.window = w; vm.createContext(w); vm.runInContext(CAMPOS + '\n' + LLENAR, w);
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
  const promo = p.nuevo({ nombre: 'promo' }); p.l.unshift(promo); let r = pide(p, f);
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
console.log(fallos ? 'La página de la Tarjeta de Alma: ' + fallos + ' fallos' : 'La página de la Tarjeta de Alma: todo bien');
process.exit(fallos ? 1 : 0);
