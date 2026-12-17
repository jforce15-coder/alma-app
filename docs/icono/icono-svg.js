/* El ícono de Alma por capas, desde las piezas oficiales (ds/tokens/roca.json y docs/plantillas/roca-quieta.svg del Hub).
   Uso: const I = require('./icono-svg')(rutaHub); I.svg({ capas, fondo, t }) → SVG de 1024 × 1024.
   Capas (de atrás hacia adelante): halo (el brillo de afuera) · anillo · piedra (sombra, alabastro, grano, borde y los ojos
   redondos de la cara) · destello (el astro de día a las 2 p. m.). Nada se dibuja a mano: los colores, radios y paradas
   salen de la roca quieta generada y de los tokens. */
const fs = require('fs'), path = require('path');
module.exports = function (HUB) {
  const R = JSON.parse(fs.readFileSync(path.join(HUB, 'ds/tokens/roca.json'), 'utf8'));
  const Q = fs.readFileSync(path.join(HUB, 'docs/plantillas/roca-quieta.svg'), 'utf8').split('\n');
  const DEFS = Q[2], HALO = Q[3], ANILLO = Q[4], SOMBRA = Q[5], CUERPO = Q[6];
  if (!/^<defs>/.test(DEFS) || !/rq-mb/.test(HALO) || !/rq-ma/.test(ANILLO) || !/rq-s0/.test(SOMBRA) || !/rq-alab/.test(CUERPO)) throw new Error('roca-quieta.svg cambió de forma: revisa las líneas');
  /* Los ojos redondos (ROCA.cara.robot en reposo: w = h = 80, r = 40, en unidades del logo) donde los pone rocaCaraPose:
     cx = 51 (a1) o 491 (a2) + ojos.dx; cy = 50.25 + ojos.dy. El logo completo va en la roca con su caja (viewBox y ancho). */
  const L = R.logo.completo, vb = L.viewBox, k = (L.ancho * 100) / vb[2], x0 = -(L.ancho * 100) / 2, y0 = -(vb[3] * k) / 2;
  const C = R.cara, RB = C.robot;
  const ojo = (lx, ly) => ({ x: x0 + (lx - vb[0]) * k, y: y0 + (ly - vb[1]) * k });
  const OJOS = [ojo(51 + C.ojos.a1.dx, 50.25 + C.ojos.a1.dy), ojo(491 + C.ojos.a2.dx, 50.25 + C.ojos.a2.dy)], ROJO = (RB.w / 2) * k;
  /* El grabado del logo (como en la roca quieta): luz blanca abajo, sombra arriba y el color del logo. */
  const grabado = (o) => OJOS.map(p => `<circle cx="${p.x.toFixed(3)}" cy="${(p.y + o.dy).toFixed(3)}" r="${ROJO.toFixed(3)}" fill="${o.c}"${o.a < 1 ? ` fill-opacity="${o.a}"` : ''}/>`).join('');
  const CARA = grabado({ dy: 0.9, c: '#fff', a: 0.85 }) + grabado({ dy: -0.7, c: '#50463C', a: 0.3 }) + grabado({ dy: 0, c: R.logo.color, a: 1 });
  /* El astro a las 14:00 (astroPon): grados = ((h·60 + m) mod 720) / 720 · 360, desde las 12 en el sentido del reloj;
     su centro a (0,5 + orbita) diámetros del centro de Alma. */
  const A = R.astro, HORA = 14, MIN = 0, GRADOS = (((HORA * 60 + MIN) % 720) / 720) * 360, rad = GRADOS * Math.PI / 180;
  const ORB = (0.5 + A.orbita) * 100, SX = ORB * Math.sin(rad), SY = -ORB * Math.cos(rad);
  function destello(chispaK, t) {
    const S = A.sol_halo * 100, Lz = A.sol_luz, sol = A.sol * 100 * chispaK;
    const luz = (o, c, kk) => `<stop offset="${o}" stop-color="${c}" stop-opacity="${(Lz * kk).toFixed(3)}"/>`;
    const pts = []; for (let i = 0; i < 8; i++) { const an = i * Math.PI / 4, r = i % 2 ? 0.2 : 1; pts.push((r * Math.sin(an)).toFixed(3) + ',' + (-r * Math.cos(an)).toFixed(3)); }
    const tw = t == null ? 1 : 1 + 0.16 * Math.sin(2 * Math.PI * t), gl = t == null ? 1 : 0.86 + 0.14 * (1 - Math.cos(2 * Math.PI * t)) / 2;
    return `<g transform="translate(${SX.toFixed(3)} ${SY.toFixed(3)})"><defs><radialGradient id="ic-sol">${luz(0, '#FFE2A2', 1)}${luz(0.1, '#FFDA94', 0.86)}${luz(0.28, '#FFD58E', 0.5)}${luz(0.6, '#FFD89E', 0.16)}${luz(1, '#FFDCA0', 0)}</radialGradient></defs>` +
      `<circle r="${S}" fill="url(#ic-sol)" opacity="${gl.toFixed(3)}"/><g transform="scale(${(sol * tw).toFixed(4)})"><polygon points="${pts.join(' ')}" fill="#FFFFFF"/><circle r=".24" fill="#FFFFFF"/></g></g>`;
  }
  /* Respirar (pulso): la roca quieta respira hacia adentro (quieta) con la curva (1 − cos)/2 y el halo en fase
     (halo.opacidad.respira). t de 0 a 1 = un ciclo. */
  function respira(t) { if (t == null) return { s: 1, h: 1 }; const w = (1 - Math.cos(2 * Math.PI * t)) / 2, rs = R.halo.opacidad.respira; return { s: 1 + R.pulso.quieta * w, h: rs[0] + (rs[1] - rs[0]) * (1 - w) }; }
  const COMPO = { d: 600, cx: 490, cy: 532 };
  function svg(o) {
    o = Object.assign({ capas: ['halo', 'anillo', 'piedra', 'destello'], fondo: null, t: null, chispa: 3, tam: 1024, compo: COMPO }, o);
    const c = o.compo, s = c.d / 100, b = respira(o.t);
    let fondo = '';
    if (o.fondo && o.fondo.solido) fondo = `<rect width="1024" height="1024" fill="${o.fondo.solido}"/>`;
    else if (o.fondo && o.fondo.degradado) fondo = `<defs><linearGradient id="ic-f" x1="0" y1="0" x2="0" y2="1">${o.fondo.degradado.map((p, i, a) => `<stop offset="${(i / (a.length - 1)).toFixed(3)}" stop-color="${p}"/>`).join('')}</linearGradient></defs><rect width="1024" height="1024" fill="url(#ic-f)"/>`;
    const parte = {
      halo: `<g opacity="${b.h.toFixed(3)}">${HALO}</g>`,
      anillo: ANILLO,
      piedra: SOMBRA + CUERPO + CARA,
      destello: destello(o.chispa, o.t)
    };
    const cuerpo = o.capas.map(n => {
      const g = parte[n]; if (n === 'destello') return g;   // el astro no respira con la piedra: va en su órbita
      return `<g transform="scale(${b.s.toFixed(5)})">${g}</g>`;
    }).join('');
    return `<svg xmlns="http://www.w3.org/2000/svg" width="${o.tam}" height="${o.tam}" viewBox="0 0 1024 1024">${fondo}<g transform="translate(${c.cx} ${c.cy}) scale(${s})">${DEFS}${cuerpo}</g></svg>`;
  }
  return { svg, R, GRADOS, astro: { x: SX, y: SY, orbita: ORB }, ojos: OJOS, ojoR: ROJO, COMPO };
};
