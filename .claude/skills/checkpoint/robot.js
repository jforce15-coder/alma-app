/* Robot del Hub para el registro de proyectos (/checkpoint, 26-nov-2026). La llave del robot nunca se escribe: se lee
   de la variable de entorno ROBOT_TOKEN de la sesión y no se imprime. Sus acciones: proyecto_upsert y
   proyectos_listar (apps-script/registro.js), relevo y claudio_memoria (apps-script/claudiorelevo.js del Hub); para lo demás del robot, este script no sirve.
     node .claude/skills/checkpoint/robot.js proyecto_upsert '{"nombre":"…","estado":"en trabajo","que_falta":"…"}'
     node .claude/skills/checkpoint/robot.js proyectos_listar '{"abiertos":true,"quien_espera":"sesión"}'
     node .claude/skills/checkpoint/robot.js proyecto_upsert --archivo datos.json
   La URL /exec sale de HUB_URL, del js/alma-client.js del Hub si está en la sesión, o de la de siempre. POST text/plain y
   sigue la redirección de Apps Script, igual que «curl -sL --data» (sin -X POST). Es copia de la del Hub
   (Hub-Spacioam/.claude/skills/checkpoint/robot.js): se cambian juntas. */
const fs = require('fs'), path = require('path');

const ACCIONES = ['proyecto_upsert', 'proyectos_listar', 'relevo', 'claudio_memoria'];
const URL_DEF = 'https://script.google.com/macros/s/AKfycbycTV0MsPWym02-ZcbpBBtwg9-WLw8dK9SAEDBslPd_9mgmizPQJS4-B_Q4uEkTWFqQ/exec';

function urlHub() {
  if (process.env.HUB_URL) return process.env.HUB_URL;
  for (const f of [path.join(__dirname, '../../../../Hub-Spacioam/js/alma-client.js'), '/home/user/Hub-Spacioam/js/alma-client.js']) {
    try { const m = /url:\s*'(https:\/\/script\.google\.com\/macros\/s\/[\w-]+\/exec)'/.exec(fs.readFileSync(f, 'utf8')); if (m) return m[1]; } catch (e) {}
  }
  return URL_DEF;
}

async function main() {
  const [accion, ...resto] = process.argv.slice(2);
  if (ACCIONES.indexOf(accion) < 0) { console.error('Uso: robot.js ' + ACCIONES.join('|') + " '{…}' (o --archivo datos.json)"); return 2; }
  const i = resto.indexOf('--archivo');
  let datos = {};
  try { datos = JSON.parse(i >= 0 ? fs.readFileSync(resto[i + 1], 'utf8') : (resto[0] || '{}')); } catch (e) { console.error('Los datos no son JSON válido: ' + e.message); return 2; }
  if ('token' in datos || 'dsBot' in datos) { console.error('No pongas la llave en los datos: el script la toma de ROBOT_TOKEN.'); return 2; }
  const token = process.env.ROBOT_TOKEN || '';
  if (!token) { console.error('Falta la llave del robot en esta sesión (variable ROBOT_TOKEN). Pídela a la sesión o a Juan por el camino seguro; nunca en el chat ni en un archivo del repo. Sin ella, deja el estado en el resumen de la sesión.'); return 3; }
  const cuerpo = JSON.stringify(Object.assign({}, datos, { dsBot: 1, token, action: accion }));
  let r;
  try { r = await fetch(urlHub(), { method: 'POST', headers: { 'Content-Type': 'text/plain;charset=utf-8' }, body: cuerpo, redirect: 'follow' }); }
  catch (e) { console.error('No se pudo llegar al Hub: ' + e.message); return 4; }
  const texto = (await r.text()).split(token).join('<llave>');
  let j = null; try { j = JSON.parse(texto); } catch (e) {}
  if (!j) { console.error('El Hub no devolvió JSON (HTTP ' + r.status + '): ' + texto.slice(0, 300)); return 4; }
  console.log(JSON.stringify(j, null, 2));
  return j.ok === false ? 1 : 0;
}
main().then((c) => process.exit(c));
