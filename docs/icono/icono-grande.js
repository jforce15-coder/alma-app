/* El icono de la app Alma (pedido de Juan, 17-dic-2026): un círculo grande que llena casi todo el cuadro (Alma, la roca
   con sus dos ojos Λ) y el destello con halo fijo a las 2 en punto. Tres opciones (A cielo de noche, B gris oscuro,
   C crema con círculo de noche) y las tres variantes de iOS 18 (clara, oscura, teñida).
   Juan eligió A · Cielo de noche con los ojos Λ Λ (17-dic-2026, prueba del icono): es el de Alma/AlmaRoca.icon.
   icono(op, modo, uid, ojos, capa) → texto SVG de 1024 × 1024 (cuadrado lleno: iOS pone la máscara de esquinas).
   Con capa ('halo' · 'anillo' · 'piedra' · 'destello') sale solo esa capa, sin fondo y con transparencia: son las
   capas de Icon Composer (docs/icono/capas.js); el fondo va en icon.json (fill).
   La teñida es la oscura en escala de grises (lo que se entrega a Xcode); el sistema le pone el tinte. */
(function (raiz) {
  'use strict';
  var R = 410;            // radio de la piedra en px (diámetro 820 = 80 % del cuadro; con su aro, ~85 %)
  var K = R / 50;         // unidades de la roca (radio 50) → px
  var GRANO = "data:image/svg+xml,%3Csvg xmlns='http://www.w3.org/2000/svg' width='140' height='140'%3E%3Cfilter id='n'%3E%3CfeTurbulence type='fractalNoise' baseFrequency='.9' numOctaves='3' stitchTiles='stitch'/%3E%3CfeColorMatrix values='0 0 0 0 .45 0 0 0 0 .38 0 0 0 0 .34 0 0 0 .07 0'/%3E%3C/filter%3E%3Crect width='140' height='140' filter='url(%23n)'/%3E%3C/svg%3E";
  var MANCHA = "data:image/svg+xml,%3Csvg xmlns='http://www.w3.org/2000/svg' width='150' height='150'%3E%3Cfilter id='m'%3E%3CfeTurbulence type='fractalNoise' baseFrequency='.018' numOctaves='3' seed='7'/%3E%3CfeColorMatrix values='0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 .22 -.07'/%3E%3C/filter%3E%3Crect width='150' height='150' filter='url(%23m)'/%3E%3C/svg%3E";
  var OJOS = 'M-21.5 -11L-13.5 -20L-5.5 -11M5.5 -11L13.5 -20L21.5 -11';   // el monograma: las dos Λ (ds/tokens/roca.json, logo.monograma)
  var HALO = [['#8FA5C8', 0], ['#B8B6C8', 0.3], ['#E9826A', 0.56], ['#E3A47F', 0.74], ['#A98C93', 1]];   // el aro de Alma (halo.estados.alma)
  var LILA = [['#C9C6E4', 0], ['#B8B6C8', 0.35], ['#A9A4CC', 0.7], ['#8C86B8', 1]];                       // el aro lila (para la piedra de noche)

  /* Cada opción, en clara y oscura */
  var OP = {
    A: { clara: { fondo: [['#0E1430', 0], ['#151D3B', 0.45], ['#2F3550', 1]], brillo: 'rgba(166,124,90,.30)', piedra: 'crema', aro: HALO, luzAro: 0.42 },
         oscura: { fondo: [['#05070F', 0], ['#0A0E20', 0.55], ['#151A2E', 1]], brillo: 'rgba(166,124,90,.14)', piedra: 'crema', apaga: 0.1, aro: HALO, luzAro: 0.3 } },
    B: { clara: { fondo: [['#444446', 0], ['#3A3A3C', 0.5], ['#2E2E30', 1]], piedra: 'crema', aro: null },
         oscura: { fondo: [['#1E1E20', 0], ['#19191B', 0.5], ['#121213', 1]], piedra: 'crema', apaga: 0.08, aro: null } },
    C: { clara: { fondo: [['#FBF8F4', 0], ['#F3EEE8', 0.55], ['#E9E2DA', 1]], piedra: 'noche', aro: LILA, luzAro: 0 },
         oscura: { fondo: [['#0B0D18', 0], ['#090B14', 0.6], ['#06070D', 1]], piedra: 'noche', aro: LILA, luzAro: 0.35 } }
  };

  function f(x) { return +(+x).toFixed(3); }
  function paradas(l, op) { return l.map(function (p) { return '<stop offset="' + p[1] + '" stop-color="' + p[0] + '"' + (op != null ? ' stop-opacity="' + op + '"' : '') + '/>'; }).join(''); }

  function icono(op, modo, uid, ojos, capa) {
    var ver = function (n) { return !capa || capa === n; };
    var u = uid || ('i' + op + (modo || 'clara')[0] + (ojos === 'redondos' ? 'r' : 'l'));
    var teñida = modo === 'tenida';
    var c = OP[op][teñida ? 'oscura' : (modo || 'clara')];
    var d = '';
    /* Fondo */
    d += '<linearGradient id="' + u + 'f" x1="0" y1="0" x2="0" y2="1">' + paradas(c.fondo) + '</linearGradient>';
    if (c.brillo) d += '<radialGradient id="' + u + 'b" cx=".5" cy="1.02" r=".62"><stop offset="0" stop-color="' + c.brillo + '"/><stop offset="1" stop-color="' + c.brillo.replace(/[\d.]+\)$/, '0)') + '"/></radialGradient>';
    /* La piedra */
    if (c.piedra === 'crema') {
      d += '<radialGradient id="' + u + 'p" cx="0.4" cy="0.34" r="0.892">' + paradas([['#F7F5F2', 0], ['#EFECE8', 0.42], ['#E3DFDA', 0.78], ['#D3CEC8', 1]]) + '</radialGradient>';
    } else {
      d += '<radialGradient id="' + u + 'p" cx="0.4" cy="0.32" r="0.95">' + paradas([['#2E3A63', 0], ['#222C50', 0.45], ['#18203F', 0.8], ['#111834', 1]]) + '</radialGradient>';
    }
    d += '<radialGradient id="' + u + 'o" cx="0.36" cy="0.3" r="0.9485"><stop offset="0" stop-color="#fff" stop-opacity="' + (c.piedra === 'crema' ? 0.28 : 0.1) + '"/><stop offset="0.4" stop-color="#fff" stop-opacity="0"/><stop offset="0.46" stop-color="#000" stop-opacity="0"/><stop offset="0.74" stop-color="#000" stop-opacity="0.045"/><stop offset="1" stop-color="#000" stop-opacity="' + (c.piedra === 'crema' ? 0.1 : 0.22) + '"/></radialGradient>';
    d += '<pattern id="' + u + 'g" patternUnits="userSpaceOnUse" width="66.6667" height="66.6667"><image href="' + GRANO + '" width="66.6667" height="66.6667"/></pattern>';
    d += '<clipPath id="' + u + 'c"><circle r="50"/></clipPath>';
    d += '<filter id="' + u + 's" x="-1" y="-1" width="3" height="3"><feGaussianBlur stdDeviation="5"/></filter>';
    /* El aro (la banda fina de luz pegada al borde: el anillo del halo de Alma) */
    if (c.aro) {
      d += '<linearGradient id="' + u + 'a" x1="0" y1="0" x2="0" y2="1">' + paradas(c.aro) + '</linearGradient>';
      d += '<radialGradient id="' + u + 'am" cx=".5" cy=".5" r=".5"><stop offset="0.9044" stop-color="#fff" stop-opacity="0"/><stop offset="0.9141" stop-color="#fff"/><stop offset="0.9671" stop-color="#fff"/><stop offset="1" stop-color="#fff" stop-opacity="0"/></radialGradient>';
      d += '<mask id="' + u + 'amk" maskUnits="userSpaceOnUse" x="-55" y="-55" width="110" height="110"><circle r="54.7" fill="url(#' + u + 'am)"/></mask>';
      d += '<radialGradient id="' + u + 'bm" cx=".5" cy=".5" r=".5"><stop offset="0.72" stop-color="#fff" stop-opacity="0"/><stop offset="0.8" stop-color="#fff" stop-opacity="0.9"/><stop offset="0.88" stop-color="#fff" stop-opacity="0.35"/><stop offset="1" stop-color="#fff" stop-opacity="0"/></radialGradient>';
      d += '<mask id="' + u + 'bmk" maskUnits="userSpaceOnUse" x="-63" y="-63" width="126" height="126"><circle r="62" fill="url(#' + u + 'bm)"/></mask>';
    }
    /* El destello de la hora (punto con halo dorado), a las 2 en punto */
    d += '<radialGradient id="' + u + 'd">' + '<stop offset="0" stop-color="#FFE2A2" stop-opacity="0.95"/><stop offset="0.1" stop-color="#FFDA94" stop-opacity="0.82"/><stop offset="0.28" stop-color="#FFD58E" stop-opacity="0.48"/><stop offset="0.6" stop-color="#FFD89E" stop-opacity="0.15"/><stop offset="1" stop-color="#FFDCA0" stop-opacity="0"/></radialGradient>';
    if (teñida) d += '<filter id="' + u + 'gris" color-interpolation-filters="sRGB"><feColorMatrix type="saturate" values="0"/></filter>';

    var cuerpo = '';
    if (!capa) cuerpo += '<rect width="1024" height="1024" fill="url(#' + u + 'f)"/>';
    if (c.brillo && !capa) cuerpo += '<rect width="1024" height="1024" fill="url(#' + u + 'b)"/>';
    var g = '<g transform="translate(512 512) scale(' + f(K) + ')">';
    if (c.aro && c.luzAro && ver('halo')) g += '<circle r="62" fill="url(#' + u + 'a)" mask="url(#' + u + 'bmk)" opacity="' + c.luzAro + '"/>';
    /* La sombra de la piedra va debajo del aro (como en la prueba): con aro viaja en la capa anillo, sin aro en la piedra */
    var p = '', som = '<circle cy="3.4" r="48" fill="#000" fill-opacity="' + (c.piedra === 'crema' ? 0.28 : 0.35) + '" filter="url(#' + u + 's)"/>';
    if (!c.aro) p += som;
    else if (ver('anillo')) g += som + '<circle r="54.7" fill="url(#' + u + 'a)" mask="url(#' + u + 'amk)"/>';
    p += '<circle r="50" fill="url(#' + u + 'p)"/>';
    p += '<circle r="50" fill="url(#' + u + 'g)" opacity="' + (c.piedra === 'crema' ? 0.9 : 0.5) + '"/>';
    p += '<image href="' + MANCHA + '" x="-50" y="-50" width="100" height="100" preserveAspectRatio="none" clip-path="url(#' + u + 'c)" opacity="' + (c.piedra === 'crema' ? 0.45 : 0.35) + '"/>';
    p += '<circle r="50" fill="url(#' + u + 'o)"/>';
    if (c.apaga) p += '<circle r="50" fill="#000" fill-opacity="' + c.apaga + '"/>';
    /* Los ojos: las dos Λ grabadas (luz abajo, sombra arriba, el trazo), un poco más grandes y más al centro que en la roca chica */
    var ojo = function (dy, col, opa) { return '<path transform="translate(0 ' + dy + ')" d="' + OJOS + '" fill="none" stroke="' + col + '" stroke-opacity="' + opa + '" stroke-width="3.3" stroke-linecap="round" stroke-linejoin="round"/>'; };
    var cara;
    if (ojos === 'redondos') {
      /* Los ojos redondos de reposo (cara.robot: w = h, un círculo), grabados igual que las Λ */
      var bola = function (dy, col, opa) { return '<circle cx="-16.2" cy="' + f(-9.6 + dy) + '" r="6" fill="' + col + '" fill-opacity="' + opa + '"/><circle cx="16.2" cy="' + f(-9.6 + dy) + '" r="6" fill="' + col + '" fill-opacity="' + opa + '"/>'; };
      cara = c.piedra === 'crema' ? bola(0.9, '#fff', 0.85) + bola(-0.7, '#50463C', 0.3) + bola(0, '#9C9289', 1) : bola(0.8, '#000', 0.35) + bola(0, '#EDE4D8', 0.95);
    } else {
      cara = '<g transform="translate(0 11) scale(1.2) translate(0 -2)">';
      if (c.piedra === 'crema') cara += ojo(0.9, '#fff', 0.85) + ojo(-0.7, '#50463C', 0.3) + ojo(0, '#9C9289', 1);
      else cara += ojo(0.8, '#000', 0.35) + ojo(0, '#EDE4D8', 0.95);
      cara += '</g>';
    }
    p += cara;
    if (ver('piedra')) g += p;
    /* El destello: centro sobre el borde de la piedra, a las 2 (60° desde las 12, en el sentido del reloj) */
    var a = Math.PI / 3, rr = 50.6, x = f(rr * Math.sin(a)), y = f(-rr * Math.cos(a));
    var t = 5.6, i = t * 0.15;
    var pts = [[0, -t], [i, -i], [t, 0], [i, i], [0, t], [-i, i], [-t, 0], [-i, -i]].map(function (p) { return f(p[0]) + ',' + f(p[1]); }).join(' ');
    if (ver('destello')) g += '<g transform="translate(' + x + ' ' + y + ')"><circle r="19" fill="url(#' + u + 'd)"/><polygon points="' + pts + '" fill="#FFFFFF"/><circle r="1.25" fill="#FFFFFF"/></g>';
    g += '</g>';
    cuerpo += g;
    if (teñida) cuerpo = '<g filter="url(#' + u + 'gris)">' + cuerpo + '</g>';
    return '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1024 1024" width="1024" height="1024"><defs>' + d + '</defs>' + cuerpo + '</svg>';
  }

  var API = { icono: icono, opciones: ['A', 'B', 'C'], modos: ['clara', 'oscura', 'tenida'] };
  if (typeof module !== 'undefined' && module.exports) module.exports = API; else raiz.IconoAlma = API;
})(this);
