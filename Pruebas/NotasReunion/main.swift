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

// Cuánto duran: por voz, 7 minutos; con el toque, siguen; todas, 3 horas como mucho
let T0 = Date(timeIntervalSince1970: 1_800_000_000)
func toca(_ o: N.Origen, _ min: Double, desde: Double = 0, voz: Bool = false, tope: Bool = false) -> N.Toca {
    N.toca(o, inicio: T0, desde: T0.addingTimeInterval(desde * 60), ahora: T0.addingTimeInterval(min * 60), avisoVozDado: voz, avisoTopeDado: tope)
}
revisa(toca(.voz, 5) == .sigue && toca(.voz, 6) == .avisaVoz && toca(.voz, 6.5, voz: true) == .sigue, "por voz: avisa un minuto antes, una vez")
revisa(toca(.voz, 7) == .apagaVoz && toca(.voz, 90, voz: true) == .apagaVoz, "por voz: sin el toque se apaga a los 7 minutos")
revisa(toca(.toque, 7) == .sigue && toca(.toque, 169) == .sigue, "con el toque sigue")
revisa(toca(.toque, 170) == .avisaTope && toca(.toque, 175, tope: true) == .sigue && toca(.toque, 180, tope: true) == .apagaTope, "con el toque: aviso a las 2 h 50 y fin a las 3 h")
revisa(toca(.alma, 7) == .apagaVoz && toca(.llamada, 7) == .apagaVoz && toca(.alma, 6.5) == .sigue, "la escucha de «Alma» también son 7 minutos")
revisa(toca(.alma, 200, desde: 199) == .apagaTope, "aunque la llamen a cada rato, 3 horas como mucho")
revisa(N.cambiar(.voz, pide: .voz) == .voz && N.cambiar(.alma, pide: .voz) == .voz && N.cambiar(.llamada, pide: .voz) == .voz, "la voz nunca quita el límite")
revisa([N.Origen.toque, .voz, .alma, .llamada].allSatisfy { N.cambiar($0, pide: .toque) == .toque } && N.cambiar(.toque, pide: .voz) == .toque, "solo el toque lo quita")
revisa(!N.renueva(.voz) && !N.renueva(.toque) && N.renueva(.alma) && N.renueva(.llamada), "hablar con Alma no alarga las pedidas por voz")
revisa(N.alDecir.contains("Avísales") && N.alDecir.contains("siete minutos"), "Alma dice que toma notas y por cuánto")

// En la llamada, con Voice ID guardada
revisa(N.vozVale(huella: false, nuevos: [], previos: []), "sin huella, como siempre")
revisa(N.vozVale(huella: true, nuevos: ["tuya"], previos: []) && N.vozVale(huella: true, nuevos: ["poca", "tuya"], previos: ["tuya"]), "la voz de Juan en este turno vale")
for v in ["otra", "dudosa", "poca", "cortada", "sin_huella"] { revisa(!N.vozVale(huella: true, nuevos: [v], previos: []), "con huella no vale: " + v) }
revisa(!N.vozVale(huella: true, nuevos: [nil], previos: []) && !N.vozVale(huella: true, nuevos: ["tuya", nil], previos: []), "sin el veredicto de todo el turno no vale")
revisa(!N.vozVale(huella: true, nuevos: [], previos: ["tuya"]) && !N.vozVale(huella: true, nuevos: ["poca"], previos: ["tuya"]), "el veredicto de un turno anterior no vale")
revisa(!N.vozVale(huella: true, nuevos: ["otra", "tuya"], previos: []) && !N.vozVale(huella: true, nuevos: ["tuya"], previos: ["otra"]), "si en el turno habló otra persona, tampoco")

// Con una llamada viva no se enciende
revisa(N.impide(telefono: false, alma: false) == nil, "sin llamadas se puede")
revisa(N.impide(telefono: true, alma: false)?.contains("hay una llamada") == true && N.impide(telefono: false, alma: true)?.contains("Termina la llamada") == true, "con una llamada no, y dice por qué")

// Que siempre se vea
revisa(N.alSalir(.alma, mudo: false, seVe: false, ipad: false) == .apaga, "la de «Alma» no sigue fuera de la app")
revisa(N.alSalir(.toque, mudo: false, seVe: true, ipad: false) == .nada && N.alSalir(.toque, mudo: false, seVe: false, ipad: false) == .notifica, "con la Actividad basta; sin ella, notificación")
revisa(N.alSalir(.voz, mudo: false, seVe: true, ipad: true) == .notifica && N.alSalir(.llamada, mudo: false, seVe: false, ipad: true) == .notifica, "en el iPad siempre va la notificación")
revisa(N.alSalir(.toque, mudo: true, seVe: false, ipad: true) == .nada, "en silencio no se anuncia")
revisa(N.rotulo(.toque, mudo: false, oye: .si).titulo == "Tomando notas" && N.rotulo(.toque, mudo: true, oye: .si).titulo == "Notas en pausa", "el rótulo dice si escucha")
revisa(N.rotulo(.voz, mudo: false, oye: .llamada).linea.contains("No oigo"), "y si no oye")

// Apagar mientras enciende
do {
    var i = N.Intento()
    let a = i.nuevo(); revisa(i.vale(a), "el intento vale")
    i.cancelar(); revisa(!i.vale(a), "apagado mientras encendía: ya no enciende")
    let b = i.nuevo(), c = i.nuevo(); revisa(!i.vale(b) && i.vale(c), "vale solo el último")
}
revisa(N.idNuevo(ahora: T0, antes: "") == "cf1800000000" && N.idNuevo(ahora: T0, antes: "cf1800000000") == "cf1800000001", "dos reuniones en el mismo segundo no comparten id")

// Cada reunión con lo suyo
let u = { (s: String) in URL(fileURLWithPath: "/tmp/" + s) }
do {   // un trozo de A falla con B ya encendida
    let a = HojaNotas(id: "cf1", inicio: T0), b = HojaNotas(id: "cf2", inicio: T0.addingTimeInterval(60))
    a.anotar("a1"); revisa(a.trozo() == "a1" && a.trozo() == nil, "un trozo a la vez")
    a.anotar("a2"); a.cerrar(); b.anotar("b1")
    revisa(a.fin() == nil, "el cierre espera el trozo en camino")
    a.trozoLlego(false)
    let f = a.fin()
    revisa(f?.texto == "a1\na2" && a.id == "cf1" && a.inicio == T0, "lo que falló sale en el cierre de A, en orden y con su inicio")
    revisa(b.trozo() == "b1" && a.fin() == nil, "B solo lleva lo suyo, y A cierra una vez")
}
do {   // el trozo sí llegó: el cierre no lo repite
    let a = HojaNotas(id: "cf1", inicio: T0); a.anotar("a1"); _ = a.trozo(); a.cerrar(); a.trozoLlego(true)
    revisa(a.fin()?.texto == "" && a.oyo, "lo que ya llegó no se manda dos veces")
}
do {   // falla sin cerrar: vuelve a la próxima vuelta
    let a = HojaNotas(id: "cf1", inicio: T0); a.anotar("a1"); _ = a.trozo(); a.anotar("a2"); a.trozoLlego(false)
    revisa(a.trozo() == "a1\na2", "un trozo que falla va en la próxima vuelta, en orden")
    a.cerrar(); a.trozoLlego(false); revisa(a.trozo() == nil && a.fin()?.texto == "a1\na2", "ya cerrada, lo lleva el cierre")
}
do {   // el audio
    let a = HojaNotas(id: "cf1", inicio: T0); a.nuevaParte(u("0")); a.nuevaParte(u("1"))
    revisa(a.porSubir().isEmpty, "sin voces, el audio no sale del teléfono")
    a.cerrar(); revisa(!a.conVoces() && Set(a.soltarAudio()) == [u("0"), u("1")] && a.partes.isEmpty && a.fin()?.partes == 0, "sin voces, se borra al cerrar")
    let r = HojaNotas(id: "cf3", inicio: T0); r.nuevaParte(u("0")); r.nuevaParte(u("1"))
    revisa(r.conVoces() && !r.conVoces() && r.porSubir().map { $0.n } == [0, 1] && r.porSubir().isEmpty, "con voces suben las de antes, una vez cada una")
    revisa(r.parteLlego(0, ok: true) == u("0") && r.parteLlego(1, ok: false) == nil, "la que subió se borra; la que falló se queda")
    r.cerrar(); revisa(r.fin() == nil, "el cierre espera el audio")
    for v in 1...HojaNotas.subidasMax { _ = r.porSubir(); let q = r.parteLlego(1, ok: false); revisa((q != nil) == (v == HojaNotas.subidasMax), "agotados los intentos, se borra") }
    revisa(r.partes.isEmpty && r.fin()?.partes == 1, "y cierra con las partes que sí llegaron")
}

// La Actividad falta con la app fuera de la vista: la notificación, una vez
func fuera(_ o: N.Origen = .toque, mudo: Bool = false, seVe: Bool = false, ipad: Bool = false, fuera: Bool = true, dada: Bool = false) -> Bool { N.notificaFuera(o, mudo: mudo, seVe: seVe, ipad: ipad, fuera: fuera, dada: dada) }
revisa(fuera() && fuera(.voz) && fuera(.llamada), "quitaron la Actividad: sale la notificación")
revisa(!fuera(dada: true) && !fuera(seVe: true) && !fuera(fuera: false) && !fuera(mudo: true) && !fuera(.alma), "una sola vez, y no si se ve, con la app a la vista, en silencio o la de «Alma»")
revisa(fuera(seVe: true, ipad: true) && !fuera(seVe: true, ipad: true, dada: true), "en el iPad también una vez")
revisa(N.sinDondeVerse(isla: false, ipad: false, permiso: false) && N.sinDondeVerse(isla: true, ipad: true, permiso: false), "sin isla ni permiso no hay dónde verlo")
revisa(!N.sinDondeVerse(isla: true, ipad: false, permiso: false) && !N.sinDondeVerse(isla: false, ipad: false, permiso: true) && !N.sinDondeVerse(isla: false, ipad: true, permiso: true), "con una de las dos basta")
revisa(N.frase(yaConToque: false, sinDonde: false) == N.alDecir && N.frase(yaConToque: false, sinDonde: true).hasPrefix(N.alDecir) && N.frase(yaConToque: false, sinDonde: true).contains("notificaciones"), "y Alma lo dice al encender")
for con in [true, false] { for falta in [true, false] { revisa(!N.llano(N.frase(yaConToque: con, sinDonde: falta)).contains("alma"), "lo que dice en voz alta no lleva «Alma»: la despertaría") } }
// Fuera de la vista, sin la Actividad y sin permiso de notificaciones: nunca escucha sin que se sepa
for o in [N.Origen.toque, .voz, .alma, .llamada] { revisa(N.sinActividad(o, puedeAvisar: true, dicho: false) == .notifica, "con permiso, la notificación: " + o.rawValue) }
revisa(N.sinActividad(.llamada, puedeAvisar: false, dicho: false) == .apaga && N.sinActividad(.alma, puedeAvisar: false, dicho: true) == .apaga, "lo que nadie pidió como notas se apaga")
revisa(N.sinActividad(.toque, puedeAvisar: false, dicho: false) == .dice && N.sinActividad(.voz, puedeAvisar: false, dicho: false) == .dice, "las notas se dicen en voz alta")
revisa(N.sinActividad(.toque, puedeAvisar: false, dicho: true) == .sigue && N.sinActividad(.voz, puedeAvisar: false, dicho: true) == .sigue, "ya lo sabe: siguen, sin repetirlo")
revisa(N.apagadaSinVerse(oyo: true).contains("Guardé") && !N.apagadaSinVerse(oyo: false).contains("Guardé"), "al volver dice que guardó solo si oyó algo")

if fallos > 0 { print("\(fallos) fallos"); exit(1) }
print("OK")
