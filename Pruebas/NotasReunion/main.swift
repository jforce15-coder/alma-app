// Pruebas de las notas de una reunión (Alma/NotasReunionReglas.swift; Juan, 27-dic-2026; Hub specs/2026-12-27-notas-de-reunion).
//   swiftc Alma/NotasReunionReglas.swift Pruebas/NotasReunion/main.swift -o /tmp/notas-reunion && /tmp/notas-reunion
// Las corre el robot en cada PR (testflight.yml, «Probar las notas de una reunión»). Las frases son las mismas del Hub
// (.github/guardia.js, bloque de las notas): si agregas una aquí, agrégala allá.
import Foundation

typealias N = NotasReunionReglas
var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}

let empiezan = [
    "toma notas de esta reunión",
    "Alma, toma notas de la reunión",
    "¿Puedes tomar notas de esta reunión, por favor?",
    "toma nota de esta reunión",
    "toma notas",
    "escucha en silencio y toma notas",
    "quiero que tomes notas de la reunión con Ana",
    "toma nota de la reunión, y al final me haces un resumen",
    "Toma notas de la llamada",
    "ponte en modo conferencia",
    "graba esta reunión",
    "toma apuntes de la clase",
    "take notes for this meeting",
    "toma notas de lo que se diga"
]
let noEmpiezan = [
    "toma nota",
    "toma nota: la reunión es el martes",
    "toma nota de la reunión de mañana",
    "no tomes notas de esta reunión",
    "¿tomaste notas de la reunión?",
    "toma notas de la reunión y mándaselas a Ana",
    "apunta que mañana tengo reunión",
    "escúchame, agenda la junta",
    "¿qué notas tomaste de la reunión con Ana?",
    "toma nota de que Ana llega tarde",
    "borra las notas de la reunión",
    "mándame las notas de la reunión",
    "toma notas de la reunión con Ana del jueves",
    "léeme las notas"
]
let terminan = [
    "termina las notas",
    "Alma, termina las notas",
    "deja de tomar notas",
    "para las notas de la reunión",
    "ya terminó la reunión",
    "apaga el modo conferencia",
    "deja de escuchar",
    "stop taking notes"
]
let noTerminan = [
    "no termines las notas",
    "¿ya terminó la reunión de Ana?",
    "termina el reporte",
    "para la reunión necesito el contrato",
    "deja las notas en mi correo",
    "¿cuándo termina la reunión?",
    "termina de escribir las notas y mándalas"
]
for f in empiezan { revisa(N.entender(f) == .empezar, "enciende: " + f) }
for f in noEmpiezan { revisa(N.entender(f) == nil, "no enciende: " + f) }
for f in terminan { revisa(N.entender(f) == .terminar, "termina: " + f) }
for f in noTerminan { revisa(N.entender(f) == nil, "no termina: " + f) }
revisa(N.entender("") == nil && N.entender("   ") == nil, "nada dicho, nada hace")

// En una llamada con Alma no se cuelga por «toma notas» a secas (puede venir el dictado de una nota)
revisa(N.entender("toma notas", enLlamada: true) == nil, "en la llamada, «toma notas» solo no cuelga")
revisa(N.entender("toma notas de esta reunión", enLlamada: true) == .empezar, "en la llamada, nombrando la reunión sí")
revisa(N.entender("termina las notas", enLlamada: true) == .terminar, "en la llamada, terminar también")

// ¿Oye de verdad?
revisa(N.oye(llamadaActiva: false, interrumpida: false, microfono: true, sinSonido: 1) == .si, "micrófono abierto y con sonido: oye")
revisa(N.oye(llamadaActiva: true, interrumpida: true, microfono: false, sinSonido: 0) == .llamada, "una llamada en el teléfono le quita el micrófono")
revisa(N.oye(llamadaActiva: true, interrumpida: false, microfono: true, sinSonido: 5) == .llamada, "iOS da puros ceros durante una llamada: no oye")
revisa(N.oye(llamadaActiva: true, interrumpida: false, microfono: true, sinSonido: 0) == .si, "hay una llamada pero sí llega sonido: no se queja")
revisa(N.oye(llamadaActiva: false, interrumpida: true, microfono: false, sinSonido: 0) == .otra, "otra app tomó el micrófono")
revisa(N.oye(llamadaActiva: false, interrumpida: false, microfono: true, sinSonido: 15) == .si, "15 s de ceros todavía no es un problema")
revisa(N.oye(llamadaActiva: false, interrumpida: false, microfono: true, sinSonido: 25) == .nada, "25 s de ceros: no llega sonido")
revisa(N.aviso(.si).isEmpty, "si oye, no dice nada")
for o in [N.Oye.llamada, .otra, .nada] { revisa(N.aviso(o).contains("con bocina"), "si no oye, dice qué hacer: " + o.rawValue) }

// Nunca una nota vacía en silencio
revisa(N.sinNota(oyo: true, ultimo: .llamada) == nil, "si oyó algo, hay nota")
revisa(N.sinNota(oyo: false, ultimo: .llamada)?.contains("llamada") == true, "sin oír nada por una llamada, lo dice")
revisa(N.sinNota(oyo: false, ultimo: .si)?.contains("No guardé") == true, "sin oír a nadie, dice que no guardó la nota")

// El cierre se reintenta y para
revisa(N.esperaReintento(van: 1) == 3 && N.esperaReintento(van: 5) == 240 && N.esperaReintento(van: 6) == nil && N.esperaReintento(van: 0) == nil, "cinco reintentos, cada vez más separados")

if fallos > 0 { print("\(fallos) fallos"); exit(1) }
print("OK")
