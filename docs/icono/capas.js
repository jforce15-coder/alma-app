/* Escribe las capas del ícono (PNG 1024 con transparencia) y los íconos planos de cada fondo (A · B · C). */
const fs = require('fs'), path = require('path');
const I = require('./icono-svg')(process.argv[2] || '../hub'), render = require('./render');
const OUT = process.argv[3] || 'out';
const FONDOS = require('./fondos.json');
(async () => {
  fs.mkdirSync(path.join(OUT, 'capas'), { recursive: true });
  const L = [];
  for (const c of ['halo', 'anillo', 'piedra', 'destello']) L.push({ svg: I.svg({ capas: [c] }), out: path.join(OUT, 'capas', c + '.png') });
  for (const k of Object.keys(FONDOS)) L.push({ svg: I.svg({ fondo: FONDOS[k] }), out: path.join(OUT, 'plano-' + k + '.png') });
  L.push({ svg: I.svg({}), out: path.join(OUT, 'sin-fondo.png') });
  await render(L);
  console.log('listo', L.length);
})();
