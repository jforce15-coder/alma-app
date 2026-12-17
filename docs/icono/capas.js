/* Escribe las capas del ícono de la app (PNG 1024 con transparencia) y el ícono plano en clara, oscura y teñida.
   Juan eligió A · Cielo de noche con los ojos Λ Λ (17-dic-2026): sale de icono-grande.js, igual al de la prueba.
   Uso: node docs/icono/capas.js <salida>   → <salida>/capas/*.png se copian tal cual a Alma/AlmaRoca.icon/Assets/ */
const fs = require('fs'), path = require('path');
const I = require('./icono-grande'), render = require('./render');
const OUT = process.argv[2] || 'out', OP = 'A', OJOS = 'lambda';
(async () => {
  fs.mkdirSync(path.join(OUT, 'capas'), { recursive: true });
  const L = [];
  for (const c of ['halo', 'anillo', 'piedra', 'destello']) L.push({ svg: I.icono(OP, 'clara', null, OJOS, c), out: path.join(OUT, 'capas', c + '.png') });
  for (const m of I.modos) L.push({ svg: I.icono(OP, m, null, OJOS), out: path.join(OUT, 'plano-' + m + '.png') });
  await render(L);
  console.log('listo', L.length);
})();
