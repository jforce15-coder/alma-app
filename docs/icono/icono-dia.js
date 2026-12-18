/* El ícono de Alma con el cielo de Día y el brillo largo (pedido de Juan, 18-dic-2026: «que el fondo fuese el mismo fondo de
   la pantalla de inicio de día… el glow que le ponemos a Alma alrededor tiene que ser más fuerte de lo normal para que
   destaque… un glow largo, más lejos del centro, que abarque más espacio… no un borde marcado: un glow difuminado que se
   expanda más lejos»).
   · El cielo: el fondo base del inicio de Día, la misma foto (Hub assets/alma/atardecer-difuso.jpg, AlmaFondo.base;
     Decisión 035 del Hub), estirada al cuadro entero para que entren el azul de arriba, la franja durazno y el malva de abajo.
   · Alma: la roca oficial de icono-grande.js (piedra con los ojos Λ Λ, su aro y el destello a las 2) sin cambiar el dibujo,
     solo un poco más chica para que el brillo tenga dónde extenderse.
   · El brillo: el mismo halo de Alma (ROCA.halo.estados.alma: el Día no lo tiñe), difuminado en dos capas (una cerca y otra
     que llega lejos) y un núcleo de luz cálida (ROCA.material.luz.nucleo) que lo hace resaltar sobre el cielo claro.
   Tres opciones: A suave y amplio · B fuerte y amplio · C muy fuerte y muy amplio.
   icono(op, modo, uid, capa, cielo) → SVG de 1024 × 1024. modo: clara (cielo de Día) · oscura (cielo de noche) · tenida.
   capa: 'cielo' · 'brillo' · 'halo' · 'anillo' · 'piedra' · 'destello' (las capas de Icon Composer; docs/icono/capas-dia.js).
   cielo: el href de la foto del cielo de Día (data: o ruta); sin ella, su degradado muestreado (CIELO_DIA). */
(function (raiz) {
  'use strict';
  var G = typeof require === 'function' ? require('./icono-grande') : raiz.IconoAlma;
  /* El cielo de Día muestreado de la foto, de arriba abajo (fila del medio): solo para el relleno de icon.json y sin foto */
  var CIELO_DIA = [['#7B96BD', 0], ['#8DA1C0', 0.22], ['#ACB1BF', 0.44], ['#BFB4B1', 0.56], ['#CAAA97', 0.67], ['#B99485', 0.78], ['#958382', 0.89], ['#827E84', 1]];
  var NOCHE = [['#05070F', 0], ['#0A0E20', 0.55], ['#151A2E', 1]];
  var HALO = [['#8FA5C8', 0], ['#B8B6C8', 0.3], ['#E9826A', 0.56], ['#E3A47F', 0.74], ['#A98C93', 1]];   // ROCA.halo.estados.alma
  var NUCLEO = '#FFF6E8';                                                                                 // ROCA.material.luz.nucleo[1]
  /* R: radio de la piedra en px (icono-grande usa 410). El brillo en unidades de la roca (radio 50):
     cerca/lejos = desenfoque (stdDeviation) y su fuerza; luz = el núcleo cálido; alcance = hasta dónde llega (aprox., en px desde el centro) */
  var OP = {
    A: { R: 360, disco: 60, capas: 1, cerca: [6, 0.9], lejos: [16, 0.95], luz: [14, 0.5] },
    B: { R: 345, disco: 64, capas: 2, cerca: [7, 1], lejos: [23, 1], luz: [18, 0.68] },
    C: { R: 330, disco: 68, capas: 3, cerca: [8, 1], lejos: [32, 1], luz: [24, 0.85] }
  };
  function paradas(l) { return l.map(function (p) { return '<stop offset="' + p[1] + '" stop-color="' + p[0] + '"/>'; }).join(''); }
  function f(x) { return +(+x).toFixed(3); }
  function interior(svg) { return svg.replace(/^<svg[^>]*>/, '').replace(/<\/svg>$/, ''); }

  function icono(op, modo, uid, capa, cielo) {
    var o = OP[op], K = o.R / 50, u = uid || ('d' + op + (modo || 'clara')[0]);
    var ver = function (n) { return !capa || capa === n; };
    var teñida = modo === 'tenida', clara = !modo || modo === 'clara';
    var d = '', cuerpo = '';
    /* 1 · El cielo */
    if (ver('cielo')) {
      if (clara && cielo) cuerpo += '<image href="' + cielo + '" x="0" y="0" width="1024" height="1024" preserveAspectRatio="none"/>';
      else { d += '<linearGradient id="' + u + 'cf" x1="0" y1="0" x2="0" y2="1">' + paradas(clara ? CIELO_DIA : NOCHE) + '</linearGradient>'; cuerpo += '<rect width="1024" height="1024" fill="url(#' + u + 'cf)"/>'; }
    }
    /* 2 · El brillo largo (no va en Tintado: ahí el sistema solo deja la forma) */
    if (ver('brillo') && !teñida) {
      d += '<linearGradient id="' + u + 'h" x1="0" y1="0" x2="0" y2="1">' + paradas(HALO) + '</linearGradient>';
      var flt = function (id, sd) { return '<filter id="' + u + id + '" x="-6" y="-6" width="13" height="13" color-interpolation-filters="sRGB"><feGaussianBlur stdDeviation="' + sd + '"/></filter>'; };
      d += flt('bc', o.cerca[0]) + flt('bl', o.lejos[0]) + flt('bn', o.luz[0]);
      var g = '<g transform="translate(512 512) scale(' + f(K) + ')">';
      for (var i = 0; i < o.capas; i++) g += '<circle r="' + o.disco + '" fill="url(#' + u + 'h)" filter="url(#' + u + 'bl)" opacity="' + o.lejos[1] + '"/>';
      g += '<circle r="' + (o.disco - 4) + '" fill="' + NUCLEO + '" filter="url(#' + u + 'bn)" opacity="' + o.luz[1] + '"/>';
      g += '<circle r="53" fill="url(#' + u + 'h)" filter="url(#' + u + 'bc)" opacity="' + o.cerca[1] + '"/>';
      g += '</g>';
      cuerpo += g;
    }
    /* 3 · Alma, la oficial (icono-grande.js, opción A con los ojos Λ Λ), más chica: halo fino, anillo, piedra y destello */
    var roca = '';
    ['halo', 'anillo', 'piedra', 'destello'].forEach(function (c) {
      if (!ver(c)) return;
      var s = G.icono('A', teñida ? 'tenida' : (clara ? 'clara' : 'oscura'), u + c, 'lambda', c);
      var defs = (s.match(/<defs>([\s\S]*?)<\/defs>/) || [])[1] || '';
      var resto = interior(s).replace(/<defs>[\s\S]*?<\/defs>/, '');
      var antes = resto;
      resto = resto.replace(/translate\(512 512\) scale\(8\.2\)/, 'translate(512 512) scale(' + f(K) + ')');
      if (resto === antes && resto.indexOf('<g') >= 0) throw new Error('icono-grande cambió: no encuentro su escala (8.2)');
      d += defs; roca += resto;
    });
    cuerpo += roca;
    if (teñida) { d += '<filter id="' + u + 'gris" color-interpolation-filters="sRGB"><feColorMatrix type="saturate" values="0"/></filter>'; cuerpo = '<g filter="url(#' + u + 'gris)">' + cuerpo + '</g>'; }
    return '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1024 1024" width="1024" height="1024"><defs>' + d + '</defs>' + cuerpo + '</svg>';
  }

  var API = { icono: icono, opciones: ['A', 'B', 'C'], modos: ['clara', 'oscura', 'tenida'], cieloDia: CIELO_DIA, OP: OP };
  if (typeof module !== 'undefined' && module.exports) module.exports = API; else raiz.IconoAlmaDia = API;
})(this);
