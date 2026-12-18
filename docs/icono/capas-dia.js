/* El ícono de Alma con el cielo de Día y el brillo largo (Juan, 18-dic-2026; dibujo: icono-dia.js). Cuando Juan elige
   A · B · C en la prueba «Ícono de Alma», esto deja el ícono listo para el PR corto:
     node docs/icono/capas-dia.js <A|B|C> <ruta del Hub> [salida]
   · Escribe las capas (PNG 1024 con transparencia) en Alma/AlmaRoca.icon/Assets/: cielo (opaco, la foto del inicio de Día),
     brillo, halo, anillo, piedra y destello; y en <salida>/ el plano en clara, oscura y teñida para mirar.
   · Reescribe Alma/AlmaRoca.icon/icon.json: de adelante hacia atrás destello, piedra, anillo + halo, brillo y cielo; el
     relleno del modo normal es el cielo de Día (primer y último color muestreado), el oscuro sigue siendo el cielo de noche
     (la foto se esconde en Oscuro) y en Tintado se esconden el brillo y el cielo.
   En el mismo PR, el paso «Probar el ícono de Alma» de testflight.yml cambia a estas capas y a este relleno. */
const fs = require('fs'), path = require('path');
const D = require('./icono-dia'), render = require('./render');
const OP = (process.argv[2] || '').toUpperCase(), HUB = process.argv[3], OUT = process.argv[4] || 'salida-dia';
if (!D.OP[OP] || !HUB) { console.error('uso: node docs/icono/capas-dia.js <A|B|C> <ruta del Hub> [salida]'); process.exit(1); }
const FOTO = path.join(HUB, 'assets/alma/atardecer-difuso.jpg');
const cielo = 'data:image/jpeg;base64,' + fs.readFileSync(FOTO).toString('base64');
const ICONO = path.join(__dirname, '../../Alma/AlmaRoca.icon');
const CAPAS = ['cielo', 'brillo', 'halo', 'anillo', 'piedra', 'destello'];
function srgb(hex) { const n = parseInt(hex.slice(1), 16); return 'extended-srgb:' + [n >> 16, (n >> 8) & 255, n & 255].map(v => (v / 255).toFixed(5)).join(',') + ',1.00000'; }
const grupo = (name, layers) => ({ name, layers, shadow: { kind: 'neutral', opacity: 0 }, translucency: { enabled: false, value: 0.5 } });
const capa = (n, sinTinte, sinOscuro) => { const h = []; if (sinTinte) h.push({ appearance: 'tinted', value: true }); if (sinOscuro) h.push({ appearance: 'dark', value: true });
  return Object.assign({ 'image-name': n + '.png', name: n, glass: false }, h.length ? { 'hidden-specializations': h } : {}); };
(async () => {
  fs.mkdirSync(OUT, { recursive: true });
  const L = CAPAS.map(c => ({ svg: D.icono(OP, 'clara', null, c, cielo), out: path.join(ICONO, 'Assets', c + '.png'), espera: 150 }));
  for (const m of D.modos) L.push({ svg: D.icono(OP, m, null, null, cielo), out: path.join(OUT, 'plano-' + m + '.png'), espera: 150 });
  await render(L);
  const j = JSON.parse(fs.readFileSync(path.join(ICONO, 'icon.json'), 'utf8'));
  const c = D.cieloDia;
  j.fill = { 'linear-gradient': [srgb(c[0][0]), srgb(c[c.length - 1][0])], orientation: { start: { x: 0.5, y: 0 }, stop: { x: 0.5, y: 1 } } };
  j.groups = [grupo('Destello', [capa('destello')]), grupo('Piedra', [capa('piedra')]), grupo('Halo', [capa('anillo'), capa('halo', true)]),
    grupo('Brillo', [capa('brillo', true)]), grupo('Cielo', [capa('cielo', true, true)])];
  fs.writeFileSync(path.join(ICONO, 'icon.json'), JSON.stringify(j, null, 2) + '\n');
  console.log('listo', OP, L.length, 'imágenes; icon.json con', j.groups.length, 'grupos');
})();
