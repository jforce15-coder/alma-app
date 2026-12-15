// El ícono de la app (Juan, 15-dic-2026, pedido «Ícono animado Alma»): Alma con sus dos ojos redondos, el halo de Día
// y el Astro (el sol) a las 2 p.m. en su órbita de reloj de 12 horas. Los números salen de ds/tokens/roca.json del Hub
// (halo.estados.alma, halo.brillo, halo.anillo, material.alabastro, astro). Para volver a generarlo:
//   node docs/icono/icono.js   (escribe docs/icono/icono-<variante>.html; luego Chrome sin interfaz los vuelve PNG)
// Variantes: claro (fondo crema, iOS lo exige opaco), oscuro y tintado (fondo transparente: iOS pone el suyo).
const fs = require("fs");
const path = require("path");

const L = 1024, C = L / 2;
const d = 500;                       // diámetro de la piedra en el ícono
const HALO = [["#8FA5C8", 0], ["#B8B6C8", 0.3], ["#E9826A", 0.56], ["#E3A47F", 0.74], ["#A98C93", 1]];
const ALAB = [["#F7F5F2", 0], ["#EFECE8", 0.42], ["#E3DFDA", 0.78], ["#D3CEC8", 1]];
const BRILLO = [[0, 0.547], [0.9, 0.463], [0.55, 0.316], [0.2, 0.158], [0, 0]]; // alfa, distancia al borde de afuera (fracción de d)
const R_GLOW = d / 2 + 0.505 * d;
// El sol a las 2 p.m.: la manecilla de 12 horas (arriba son las 12) gira 2/12 de vuelta = 60°.
const ang = (14 % 12) / 12 * 2 * Math.PI;
const orb = d / 2 + 0.14 * d;
const sx = C + orb * Math.sin(ang), sy = C - orb * Math.cos(ang);
// En el ícono la chispa crece (a 60 px un punto de 0,01 d no se vería); su resplandor es el del Astro (0,24 d).
const sol = 0.1 * d, solHalo = 0.32 * d;

function paradas(p, gris) {
  return p.map(([c, o]) => `<stop offset="${o}" stop-color="${gris ? aGris(c) : c}"/>`).join("");
}
function aGris(hex) {
  const n = parseInt(hex.slice(1), 16), r = n >> 16, g = (n >> 8) & 255, b = n & 255;
  const y = Math.round(0.3 * r + 0.59 * g + 0.11 * b).toString(16).padStart(2, "0");
  return "#" + y + y + y;
}
function estrella(cx, cy, r) {
  // El destello de la roca (caja de 24, centro 12,11): mismo trazo, escalado a radio r.
  const k = r / 8.5, X = (x) => (cx + (x - 12) * k).toFixed(1), Y = (y) => (cy + (y - 11) * k).toFixed(1);
  return `M${X(12)} ${Y(2.5)} C${X(12.4)} ${Y(7.1)} ${X(13.6)} ${Y(8.7)} ${X(19)} ${Y(10)} C${X(13.6)} ${Y(11.3)} ${X(12.4)} ${Y(12.9)} ${X(12)} ${Y(19.5)} C${X(11.6)} ${Y(12.9)} ${X(10.4)} ${Y(11.3)} ${X(5)} ${Y(10)} C${X(10.4)} ${Y(8.7)} ${X(11.6)} ${Y(7.1)} ${X(12)} ${Y(2.5)}Z`;
}

function svg(variante) {
  const gris = variante === "tintado";
  const fondo = variante === "claro"
    ? `<rect width="${L}" height="${L}" fill="url(#cielo)"/>` : "";
  const fuerzaHalo = variante === "claro" ? 0.95 : 1;
  const ojoR = 0.06 * d, ojoX = 0.15 * d, ojoY = C - 0.035 * d;
  const mascara = BRILLO.map(([a, t]) => [a, (R_GLOW - t * d) / R_GLOW]).sort((p, q) => p[1] - q[1]);
  return `<svg xmlns="http://www.w3.org/2000/svg" width="${L}" height="${L}" viewBox="0 0 ${L} ${L}">
<defs>
  <linearGradient id="cielo" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#FBFAF8"/><stop offset="1" stop-color="#F4EFEA"/></linearGradient>
  <linearGradient id="halo" x1="0" y1="0" x2="0" y2="1">${paradas(HALO, gris)}</linearGradient>
  <radialGradient id="mascaraGlow" cx="${C}" cy="${C}" r="${R_GLOW}" gradientUnits="userSpaceOnUse">
    ${mascara.map(([a, o]) => `<stop offset="${o.toFixed(4)}" stop-color="#fff" stop-opacity="${a * fuerzaHalo}"/>`).join("")}
  </radialGradient>
  <mask id="glow"><rect width="${L}" height="${L}" fill="url(#mascaraGlow)"/></mask>
  <radialGradient id="piedra" cx="0.4" cy="0.34" r="0.62">${paradas(ALAB, gris)}</radialGradient>
  <radialGradient id="brilloBorde" cx="0.36" cy="0.3" r="0.7"><stop offset="0" stop-color="#fff" stop-opacity="0.28"/><stop offset="0.4" stop-color="#fff" stop-opacity="0"/></radialGradient>
  <radialGradient id="sombraBorde" cx="0.5" cy="0.5" r="0.5"><stop offset="0.46" stop-color="#463228" stop-opacity="0"/><stop offset="0.74" stop-color="#463228" stop-opacity="0.045"/><stop offset="1" stop-color="#463228" stop-opacity="0.1"/></radialGradient>
  <radialGradient id="luz" cx="0.5" cy="0.42" r="0.5"><stop offset="0" stop-color="#FFF8EC" stop-opacity="0.5"/><stop offset="0.6" stop-color="${gris ? "#DDDDDD" : "#F9CDB0"}" stop-opacity="0.12"/><stop offset="1" stop-color="#F9CDB0" stop-opacity="0"/></radialGradient>
  <radialGradient id="resplandor" cx="${sx}" cy="${sy}" r="${solHalo}" gradientUnits="userSpaceOnUse">
    <stop offset="0" stop-color="${gris ? "#FFFFFF" : "#FFE7A8"}" stop-opacity="0.95"/>
    <stop offset="0.25" stop-color="${gris ? "#EEEEEE" : "#FFD27A"}" stop-opacity="0.55"/>
    <stop offset="0.6" stop-color="${gris ? "#DDDDDD" : "#F6B25E"}" stop-opacity="0.16"/>
    <stop offset="1" stop-color="#F6B25E" stop-opacity="0"/>
  </radialGradient>
  <radialGradient id="oro" cx="0.5" cy="0.5" r="0.5"><stop offset="0" stop-color="#FFFBEA"/><stop offset="0.55" stop-color="#FFD77A"/><stop offset="1" stop-color="#F4A23C"/></radialGradient>
  <radialGradient id="ojo" cx="0.42" cy="0.38" r="0.7"><stop offset="0" stop-color="#7A6F66"/><stop offset="1" stop-color="#5A5049"/></radialGradient>
  <filter id="sombra" x="-50%" y="-50%" width="200%" height="200%"><feDropShadow dx="0" dy="${0.042 * d}" stdDeviation="${0.037 * d}" flood-color="#463228" flood-opacity="${variante === "claro" ? 0.18 : 0.3}"/></filter>
</defs>
${fondo}
<rect width="${L}" height="${L}" fill="url(#halo)" mask="url(#glow)"/>
<circle cx="${C}" cy="${C}" r="${d / 2 + 0.047 * d - 0.0145 * d}" fill="none" stroke="url(#halo)" stroke-width="${0.029 * d}"/>
<g filter="url(#sombra)"><circle cx="${C}" cy="${C}" r="${d / 2}" fill="url(#piedra)"/></g>
<circle cx="${C}" cy="${C}" r="${d / 2}" fill="url(#luz)"/>
<circle cx="${C}" cy="${C}" r="${d / 2}" fill="url(#brilloBorde)"/>
<circle cx="${C}" cy="${C}" r="${d / 2}" fill="url(#sombraBorde)"/>
<g class="ojos">
  <circle cx="${C - ojoX}" cy="${ojoY}" r="${ojoR}" fill="${gris ? "#555" : "url(#ojo)"}"/>
  <circle cx="${C + ojoX}" cy="${ojoY}" r="${ojoR}" fill="${gris ? "#555" : "url(#ojo)"}"/>
  <circle cx="${C - ojoX - ojoR * 0.3}" cy="${ojoY - ojoR * 0.35}" r="${ojoR * 0.22}" fill="#fff" opacity="0.55"/>
  <circle cx="${C + ojoX - ojoR * 0.3}" cy="${ojoY - ojoR * 0.35}" r="${ojoR * 0.22}" fill="#fff" opacity="0.55"/>
</g>
<circle cx="${sx}" cy="${sy}" r="${solHalo}" fill="url(#resplandor)"/>
<path d="${estrella(sx, sy, sol)}" fill="${gris ? "#FFFFFF" : "url(#oro)"}"/>
</svg>`;
}

for (const v of ["claro", "oscuro", "tintado"]) {
  const html = `<!doctype html><html><head><style>html,body{margin:0;background:transparent}</style></head><body>${svg(v)}</body></html>`;
  fs.writeFileSync(path.join(__dirname, `icono-${v}.html`), html);
}
module.exports = { svg };
