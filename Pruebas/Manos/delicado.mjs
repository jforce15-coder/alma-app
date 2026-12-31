// La lista única de lo delicado (Alma/DelicadoReglas.swift), tal como la app la pone antes de las manos.
import { readFileSync } from 'node:fs';
const s = readFileSync(new URL('../../Alma/DelicadoReglas.swift', import.meta.url), 'utf8');
const lista = n => { const i = s.indexOf('static let ' + n + ' = #"""'); if (i < 0) throw new Error('No encuentro ' + n); const a = s.indexOf('\n', i) + 1; return s.slice(a, s.indexOf('\n"""#', a)).split('\n').join('|'); };
const texto = n => { const m = s.match(new RegExp('static let ' + n + ' = "(.*)"\\n')); if (!m) throw new Error('No encuentro ' + n); return m[1]; };
export const DELICADO = '\n;var DELICADO = ' + JSON.stringify(Object.fromEntries(['accion', 'campo', 'responde', 'ruta', 'lectura', 'busca', 'siempre'].map(n => [n, lista(n)]).concat([['letras', texto('letras')], ['ocultas', texto('ocultas').replace(/\\\\/g, '\\')]]))) + ';\n';
export const CASOS = JSON.parse(readFileSync(new URL('./delicado.json', import.meta.url), 'utf8'));
