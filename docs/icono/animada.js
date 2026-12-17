/* La foto de perfil animada: la roca respira (pulso) y el destello titila, un ciclo en bucle. Cuadros PNG → GIF y APNG.
   Uso: node animada.js <hub> <salida> <fondo A|B|C> <tam> <fps> <segundos> */
const fs = require('fs'), path = require('path'), { execFileSync } = require('child_process');
const [HUB, OUT, F, TAM, FPS, SEG] = [process.argv[2], process.argv[3], process.argv[4] || 'A', +process.argv[5] || 256, +process.argv[6] || 20, +process.argv[7] || 3];
const I = require('./icono-svg')(HUB), render = require('./render'), FONDOS = require('./fondos.json');
(async () => {
  const dir = path.join(OUT, 'cuadros-' + F + '-' + TAM); fs.mkdirSync(dir, { recursive: true });
  const n = Math.round(FPS * SEG), L = [];
  for (let i = 0; i < n; i++) L.push({ svg: I.svg({ fondo: FONDOS[F], t: i / n }), out: path.join(dir, String(i).padStart(3, '0') + '.png'), tam: TAM });
  await render(L);
  const base = path.join(OUT, 'alma-perfil-' + F + '-' + TAM);
  execFileSync('ffmpeg', ['-y', '-loglevel', 'error', '-framerate', String(FPS), '-i', path.join(dir, '%03d.png'), '-vf', 'split[a][b];[a]palettegen=max_colors=128:stats_mode=full[p];[b][p]paletteuse=dither=bayer:bayer_scale=4:diff_mode=rectangle', '-loop', '0', base + '.gif']);
  execFileSync('ffmpeg', ['-y', '-loglevel', 'error', '-framerate', String(FPS), '-i', path.join(dir, '%03d.png'), '-vf', 'split[a][b];[a]palettegen=max_colors=128:stats_mode=full[p];[b][p]paletteuse=dither=bayer:bayer_scale=4', '-pix_fmt', 'pal8', '-plays', '0', '-f', 'apng', base + '.png']);
  for (const e of ['.gif', '.png']) console.log(base + e, (fs.statSync(base + e).size / 1024).toFixed(0) + ' KB');
})();
