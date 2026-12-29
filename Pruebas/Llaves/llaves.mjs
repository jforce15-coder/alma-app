// Qué es una llave (Alma/LlavesReglas.swift), tal como la app lo pone antes del detector de la pausa.
import { readFileSync } from 'node:fs';
const s = readFileSync(new URL('../../Alma/LlavesReglas.swift', import.meta.url), 'utf8');
const largo = n => { const i = s.indexOf('static let ' + n + ' = #"""'); if (i < 0) throw new Error('No encuentro ' + n); const a = s.indexOf('\n', i) + 1; return s.slice(a, s.indexOf('\n"""#', a)); };
const corto = n => { const m = s.match(new RegExp('static let ' + n + ' = #"(.*)"#\\n')); if (!m) throw new Error('No encuentro ' + n); return m[1]; };
const cercania = s.match(/static let antes = (\d+), despues = (\d+)/);
const partes = { FORMAS: largo('formas').split('\n').join('|'), EJEMPLO: corto('ejemplo'), CANDIDATA: corto('candidata'), NOMBRA: corto('nombra'), OTRA: corto('otraCosa'), ENLACE: corto('enlace'), ANTES: cercania[1], DESPUES: cercania[2] };
export const LLAVES = Object.entries(partes).reduce((t, [k, v]) => t.split('__' + k + '__').join(JSON.stringify(v)), largo('jsMolde')) + '\n';
const casos = JSON.parse(readFileSync(new URL('./casos.json', import.meta.url), 'utf8'));
const lista = k => casos[k].map(([que, ...t]) => ({ que, texto: t.join('') }));
export const CASOS = { si: lista('si'), no: lista('no') };
