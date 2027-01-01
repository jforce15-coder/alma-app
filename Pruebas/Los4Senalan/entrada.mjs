// Los 4 señalan bien en una página de entrar (Alma/Los4EntradaReglas.swift, sondeo), en un navegador de verdad (Chromium de
// Playwright) y con páginas de ejemplo: nunca abre un sitio real.
//   node Pruebas/Los4Senalan/entrada.mjs
// Necesita Playwright. No la corre el robot: es la prueba de quien cambia ese JS (el robot corre main.swift).
import { readFileSync } from 'node:fs';
import { createRequire } from 'node:module';

const require = createRequire(import.meta.url);
let pw; try { pw = require('playwright'); } catch { pw = require('/opt/node22/lib/node_modules/playwright'); }
const saca = (archivo, marca) => {
  const s = readFileSync(new URL('../../Alma/' + archivo, import.meta.url), 'utf8'), i = s.indexOf(marca + ' = #"""');
  if (i < 0) throw new Error('No está ' + marca); const a = s.indexOf('\n', i) + 1; return s.slice(a, s.indexOf('\n    """#', a));
};
const ENTRADA = saca('Los4EntradaReglas.swift', 'static let sondeo'), VIEJO = saca('Los4SenalanReglas.swift', 'static let sondeo').replace('SOLO=false', 'SOLO=true');

let fallos = 0;
const revisa = (ok, que) => { console.log((ok ? '✓ ' : '✗ ') + que); if (!ok) fallos++; };
const nav = await pw.chromium.launch();
const pag = await nav.newPage({ viewport: { width: 390, height: 844 } });
let cuerpo = '';
const marcos = {};
await pag.route('**/*', r => { const u = new URL(r.request().url()); r.fulfill({ status: 200, contentType: 'text/html; charset=utf-8', body: marcos[u.host + u.pathname] ?? cuerpo }); });
const abre = async (html, ruta = '/', host = 'www.ejemplo.com') => { cuerpo = '<!doctype html><meta name=viewport content="width=device-width"><body style="margin:0">' + html; await pag.goto('https://' + host + ruta); };
const mira = async () => { const o = JSON.parse(await pag.evaluate(ENTRADA)); return { ...o, m: o.a[0] || null, s: o.a[0] ? o.a[0].s : '' }; };
/* ¿Qué elemento quedó marcado? El que está en el centro del recuadro (también dentro de un marco del mismo sitio). */
const cual = (m, y = 0) => pag.evaluate(([m, y]) => {
  let px = m.x + m.w / 2 - scrollX, py = m.y + m.h / 2 - scrollY + y, e = document.elementFromPoint(px, py);
  if (e && e.tagName === 'IFRAME') { const r = e.getBoundingClientRect(); e = e.contentDocument.elementFromPoint(px - r.left, py - r.top); }
  return e ? (e.closest('[id]') || {}).id || '' : ''; }, [m, y]);

// (a) una página de entrar como la de Facebook: sin <form>, con botones de mentira y su etiqueta flotante, en los dos idiomas
const red = t => `<style>.c{position:relative;margin:12px 16px;height:56px;border:1px solid #ccc;border-radius:12px}.c input{width:100%;height:100%;border:0;background:none;font-size:16px;padding:20px 12px 4px;box-sizing:border-box}
  .c span{position:absolute;left:12px;top:18px;pointer-events:none}.b{margin:12px 16px;height:44px;line-height:44px;text-align:center;border-radius:22px;background:#eee}</style>
  <div id=aviso style="height:0"></div><h1 id=t>Red de ejemplo</h1><div id=caja>
  <div class=c><input id=correo name=email autocomplete="username" type=text aria-label="${t.correo}"><span>${t.correo}</span></div>
  <div class=c><input id=clave name=pass type=password aria-label="${t.clave}"><span>${t.clave}</span></div>
  <div class=b role=button id=entrar tabindex=0 aria-label="${t.entrar}"><span>${t.entrar}</span></div>
  <div class=b role=button id=olvido tabindex=0><span>${t.olvido}</span></div></div>
  <div class=b role=button id=google>${t.google}</div><div class=b role=button id=crear>${t.crear}</div><a id=ayuda href="/help">${t.ayuda}</a>`;
const ES = { correo: 'Número de celular o correo electrónico', clave: 'Contraseña', entrar: 'Iniciar sesión', olvido: '¿Olvidaste tu contraseña?', google: 'Continuar con Google', crear: 'Crear cuenta nueva', ayuda: 'Ayuda' };
const EN = { correo: 'Mobile number or email', clave: 'Password', entrar: 'Log in', olvido: 'Forgot password?', google: 'Continue with Google', crear: 'Create new account', ayuda: 'Help' };
for (const [idioma, t] of [['español', ES], ['inglés', EN]]) {
  await abre(red(t), '/', 'www.facebook.example.com');
  let o = await mira();
  revisa(o.e && o.s === 'usuario' && await cual(o.m) === 'correo', idioma + ': vacía, señala el usuario o correo');
  await pag.fill('#correo', 'ana@prueba.test'); o = await mira();
  revisa(o.s === 'clave' && await cual(o.m) === 'clave', idioma + ': con el correo lleno, la contraseña');
  revisa(o.f === true, idioma + ': dice que hay un campo con el cursor (y ahí la app no señala)');
  await pag.fill('#clave', 'no-es-una-clave'); o = await mira();
  revisa(o.s === 'entrar' && await cual(o.m) === 'entrar', idioma + ': con los dos llenos, el botón de entrar');
  await pag.evaluate(() => document.getElementById('entrar').remove()); o = await mira();
  revisa(o.e && !o.m, idioma + ': sin botón de entrar no señala «olvidaste», «crear cuenta» ni «con Google»');
}

// La falla de antes, reproducida: la página se acomoda (se abre un aviso arriba, o rueda un cuadro por dentro) mientras se señala
await abre(red(EN));
const viejo = JSON.parse(await pag.evaluate(VIEJO)).a[0], nuevo = async () => (await mira()).m;
await pag.fill('#correo', 'x'); await pag.evaluate(() => { document.activeElement.blur(); document.getElementById('t').style.display = 'none'; document.getElementById('correo').parentElement.style.height = '10px'; });
const donde = await cual(viejo);
revisa(donde !== 'clave', 'antes: el recuadro se quedaba quieto y al acomodarse la página caía en otra cosa («' + donde + '»)');
revisa(await cual(await nuevo()) === 'clave', 'ahora: al volver a medir, el recuadro va con el campo');

// (b) en dos pasos: primero el correo, después la contraseña
await abre('<form><label for=u>Correo o teléfono</label><input id=u type=email autocomplete=username><button type=button id=olvido>¿Olvidaste tu correo?</button><button type=button id=crear>Crear cuenta</button><button id=sig>Siguiente</button></form>', '/v3/signin/identifier');
let o = await mira(); revisa(o.s === 'usuario' && await cual(o.m) === 'u', 'dos pasos: primero el correo');
await pag.fill('#u', 'ana@prueba.test'); o = await mira(); revisa(o.s === 'entrar' && await cual(o.m) === 'sig', 'dos pasos: con el correo lleno, «Siguiente»');
await abre('<form><div>ana@prueba.test</div><input id=p type=password><button type=button id=olvido>¿Olvidaste la contraseña?</button><button id=sig>Siguiente</button></form>', '/v3/signin/challenge/pwd');
o = await mira(); revisa(o.s === 'clave' && await cual(o.m) === 'p', 'dos pasos: en el segundo, la contraseña');

// (b) dentro de un marco del mismo sitio se mide; en uno de otro sitio no se señala nada
marcos['www.ejemplo.com/marco'] = red(ES); marcos['otro.ejemplo.net/marco'] = red(ES);
await abre('<div style="height:80px">Entra</div><iframe id=m src="/marco" style="width:370px;height:500px;border:3px solid"></iframe>'); await pag.waitForLoadState();
o = await mira(); revisa(o.s === 'usuario' && await cual(o.m) === 'correo', 'marco del mismo sitio: señala el correo, en su lugar de la página');
await abre('<button>Continuar</button><iframe src="https://otro.ejemplo.net/marco" style="width:370px;height:500px"></iframe>'); await pag.waitForLoadState();
o = await mira(); revisa(!o.e && !o.m, 'marco de otro sitio: no se señala nada');

// Si no se sabe, nada
const nada = async (html, que, ruta) => { await abre(html, ruta); const o = await mira(); revisa(!o.m, que + (o.m ? '  → ' + o.s : '')); };
await nada('<form><input type=email name=email><input type=password autocomplete=new-password><button>Crear cuenta</button></form>', 'crear una cuenta no es entrar');
await nada('<form><input type=password><input type=password><button>Continuar</button></form>', 'cambiar la contraseña tampoco');
await nada('<form><input name=nombre><input name=apellido><input type=email name=email><input type=tel name=phone><input type=password><button>Entrar</button></form>', 'un formulario largo es de registro');
await nada('<form action=/buscar><input type=text name=q placeholder="Buscar"><button>Continuar</button></form>', 'una búsqueda no es de entrar');
await nada('<form><input type=email placeholder="Tu correo para el boletín"><button>Continuar</button></form>', 'un boletín fuera de una página de entrar, tampoco');
await nada('<form><input name=email type=email value=a><input name=phone type=tel value=b><input type=password></form>', 'dos que podrían ser el usuario: no se sabe cuál');
await nada('<form><input type=text name=user value=a><input type=password value=b><button>Entrar</button><button>Continuar</button></form>', 'dos botones que podrían ser: ninguno');
await nada('<form><input type=text name=user value=a><input type=password value=b><button>Entrar con Google</button><button>Iniciar sesión con llave de acceso</button></form>', 'entrar con otra red, nunca');
await nada('<form><input type=text name=user><input type=password></form><div style="position:fixed;inset:0;background:#fff"></div>', 'tapada por otra cosa: nada');

// Solo se mira si está vacío: nada de lo escrito sale, ni se toca el campo
await abre(red(ES)); await pag.fill('#correo', 'secreto-uno'); await pag.fill('#clave', 'secreto-dos');
const crudo = await pag.evaluate(ENTRADA);
revisa(!/secreto|\b11\b/.test(crudo) && Object.keys(JSON.parse(crudo)).sort().join() === 'a,e,f,t' && Object.keys(JSON.parse(crudo).a[0]).sort().join() === 'h,k,s,w,x,y', 'solo sale qué paso es y su recuadro');
const quieto = await pag.evaluate(js => { window.n = 0; for (const t of ['focus', 'blur', 'input', 'change', 'click']) document.addEventListener(t, () => window.n++, true); const a = document.activeElement.id; (0, eval)(js); return window.n === 0 && document.activeElement.id === a; }, ENTRADA);
revisa(quieto, 'no toca el campo ni mueve el cursor');

await nav.close();
console.log(fallos ? `\n${fallos} fallo(s).` : '\nTodo bien.');
process.exit(fallos ? 1 : 0);
