// Prueba del sondeo de Los 4 te ayudan (Alma/Los4SenalanReglas.swift, sondeo) en un navegador de verdad (Chromium de
// Playwright), con páginas de ejemplo: nunca abre un sitio real. Saca el JS tal cual del .swift y revisa que solo cuente lo
// que de verdad se ve, qué es cada cosa y qué botones son «seguir».
//   node Pruebas/Los4Senalan/pagina.mjs
// Necesita Playwright. No la corre el robot: es la prueba de quien cambia ese JS (el robot corre main.swift).
import { readFileSync } from 'node:fs';
import { createRequire } from 'node:module';

const require = createRequire(import.meta.url);
let pw; try { pw = require('playwright'); } catch { pw = require('/opt/node22/lib/node_modules/playwright'); }
const s = readFileSync(new URL('../../Alma/Los4SenalanReglas.swift', import.meta.url), 'utf8');
const i = s.indexOf('static let sondeo = #"""'), a = s.indexOf('\n', i) + 1;
const SONDEO = s.slice(a, s.indexOf('\n    """#', a));

let fallos = 0;
const revisa = (ok, que) => { console.log((ok ? '✓ ' : '✗ ') + que); if (!ok) fallos++; };
const nav = await pw.chromium.launch();
const pag = await nav.newPage({ viewport: { width: 390, height: 844 } });
await pag.route('**/*', r => r.fulfill({ status: 200, contentType: 'text/html', body: '' }));
const mira = async html => {
  await pag.setContent('<style>body{margin:8px}input,select,button{display:block;width:200px;height:36px;margin:6px}</style>' + html);
  const o = JSON.parse(await pag.evaluate(SONDEO));
  return { t: o.t, a: o.a, k: o.a.map(x => x.k + (x.s ? ':' + x.s : '')).join(' ') };
};
const es = async (html, k, que, t = false) => { const o = await mira(html); revisa(o.k === k && o.t === t, que + (o.k === k && o.t === t ? '' : `  → «${o.k}» t:${o.t}`)); };

await es('<input type=search><input required><input type=password><input autocomplete=one-time-code><button>Continuar</button>',
  'busca falta clave:clave clave:codigo sigue', 'encuentra la búsqueda, lo que falta, la contraseña, el código y el botón');
await es('<input autocomplete=cc-number><button>Continuar</button>', 'clave:tarjeta sigue', 'la tarjeta, y avisa que la hay', true);
await es('<button>Continuar</button><div style="height:3000px"></div><input name=cardnumber>', 'sigue', 'una tarjeta más abajo también avisa', true);
await es('<button>Continuar</button><iframe src="https://js.stripe.com/v3/campo" width=200 height=40></iframe>', 'sigue', 'un marco de pago a la vista también avisa', true);
await es('<button>Continuar</button><iframe src="https://js.stripe.com/v3/aparte" style="display:none"></iframe>', 'sigue', 'uno que no se dibuja, no');

// lo que tapa
const tapa = '<div style="position:fixed;inset:0;background:#fff;z-index:9"></div>';
await es('<input type=password><button>Continuar</button>' + tapa, '', 'tapado por otra cosa: no se señala');
await es('<div style="position:relative"><input type=password><div style="position:absolute;inset:0;background:#fff">Otra cosa</div></div>', '', 'con algo encima solo del campo: tampoco');
await es('<button><span><b>Continuar</b></span></button>', 'sigue', 'algo suyo en el centro sí es la cosa');
await es('<div style="opacity:0"><div><input type=password><button>Entrar</button></div></div>', '', 'un padre transparente: no se señala');
await es('<div style="opacity:.4"><div style="opacity:.4"><input type=password></div></div>', '', 'la opacidad de los padres se multiplica');
await es('<div style="opacity:.9"><input type=password></div>', 'clave:clave', 'casi entera, sí');
await es('<div style="visibility:hidden"><input type=password></div><div style="display:none"><input type=password></div>', '', 'escondido por su padre: no');
await es('<div style="height:3000px"></div><input type=password>', '', 'fuera de la pantalla: no');

// qué es cada cosa (las reglas del detector)
await es('<label for=z>Código postal</label><input id=z name=zip required>', 'falta', 'el código postal no es un código de verificación');
await es('<input name=codigo_postal placeholder="Código postal">', '', 'ni sin ser obligatorio');
await es('<label for=c>Código de verificación</label><input id=c>', 'clave:codigo', 'el código de verificación sí, por su etiqueta');
await es('<input name=discard required><input name=cardigan required><input name=postcard required>', 'falta falta falta', '«card» dentro de otra palabra no es una tarjeta');
await es('<input placeholder="Número de tarjeta">', 'clave:tarjeta', 'el número de tarjeta sí', true);
await es('<input name=opinion required><input name=pin_de_mapa required>', 'falta falta', '«pin» dentro de otra cosa no es un código');

// qué botones son «seguir»
for (const b of ['Enviar', 'Confirmar', 'Aceptar', 'Submit', 'Confirm', 'Confirmar compra', 'Pagar']) await es(`<button>${b}</button>`, '', `«${b}» no es seguir`);
for (const b of ['Continuar', 'Siguiente', 'Entrar', 'Iniciar sesión', 'Next', 'Log in']) await es(`<button>${b}</button>`, 'sigue', `«${b}» sí`);
for (const b of ['Continuar con Google', 'Entrar con Facebook', 'Continue with Apple', 'Log in with a passkey', 'Continuar y crear cuenta']) await es(`<button>${b}</button>`, '', `«${b}» no es seguir`);
await es('<button style="opacity:0">Continuar</button><button>Siguiente</button>', 'sigue', 'si el primero no se ve, sigue con el otro');

// nada de lo escrito sale
await pag.setContent('<input type=password value="secreto-1"><input required aria-label="etiqueta-2"><input type=search value="texto-3">');
const crudo = await pag.evaluate(SONDEO), o = JSON.parse(crudo);
revisa(!/secreto|etiqueta|texto/.test(crudo) && Object.keys(o).sort().join() === 'a,t' && o.a.every(x => Object.keys(x).sort().join() === 'h,k,s,w,x,y'), 'solo tipo, detalle y recuadro');

// el Revisor solo (con la pausa de privacidad): únicamente dónde está el campo, sin leer ni tocar nada de él
const CLAVE = SONDEO.replace('SOLO=false', 'SOLO=true');
await pag.setContent('<input type=search><input required name=n><input type=password id=p value="secreto-1"><input autocomplete=one-time-code><button id=b>Continuar</button>');
const antes = await pag.evaluate(() => { document.getElementById('p').focus(); window.leyo = 0;
  for (const c of [HTMLInputElement, HTMLButtonElement]) { const d = Object.getOwnPropertyDescriptor(c.prototype, 'value'); Object.defineProperty(c.prototype, 'value', { ...d, get() { window.leyo++; return d.get.call(this); } }); }
  window.eventos = 0; for (const t of ['focus', 'blur', 'input', 'change', 'click']) document.addEventListener(t, () => window.eventos++, true);
  return document.activeElement.id; });
const solo = await pag.evaluate(CLAVE), q = JSON.parse(solo);
const luego = await pag.evaluate(() => ({ leyo: window.leyo, eventos: window.eventos, foco: document.activeElement.id }));
revisa(CLAVE !== SONDEO && q.a.map(x => x.k + ':' + x.s).join(' ') === 'clave:clave clave:codigo', 'el Revisor solo: ni la búsqueda, ni lo que falta, ni el botón');
revisa(!solo.includes('secreto') && luego.leyo === 0, 'no lee lo escrito en ningún campo');
revisa(luego.eventos === 0 && luego.foco === antes && antes === 'p', 'no toca el campo ni mueve el cursor');

await nav.close();
console.log(fallos ? `\n${fallos} fallo(s).` : '\nTodo bien.');
process.exit(fallos ? 1 : 0);
