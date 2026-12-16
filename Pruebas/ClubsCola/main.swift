// Pruebas de la cola del Grupo privado (Clubs/ClubsColaReglas.swift, T4 · Escuchar; Hub Decisión 067): lo nuevo en orden,
// las Últimas 10, seguir donde quedó, lo oído, la nota borrada que se salta, la única forma de no sonar (la llamada y la
// pantalla que se graba) y la envolvente que mueve el centro (Juan, 16-dic-2026). Las corre el robot en cada PR
// (testflight.yml, «Probar Clubs»). Datos inventados.
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}

typealias Q = ClubsColaReglas

let base = Date(timeIntervalSince1970: 1_797_000_000)
func nota(_ i: Int, vista: Bool, tipo: ClubsTipoNota = .voz, duracion: Double = 3, envolvente: [Float] = []) -> ClubsNota {
    ClubsNota(id: "n\(i)", de: "p\(i % 3)", tipo: tipo, creada: base.addingTimeInterval(Double(i) * 60), duracion: duracion,
              envolvente: envolvente, texto: "nota \(i)", archivo: nil, dibujo: nil, vista: vista)
}

// Lo nuevo y las Últimas 10.
let todas = (1...14).map { nota($0, vista: $0 <= 9) }.shuffled()
revisa(Q.nuevas(todas).map { $0.id } == ["n10", "n11", "n12", "n13", "n14"], "lo nuevo, de lo más viejo a lo más nuevo")
revisa(Q.ultimas == 10, "Últimas 10 son diez")
revisa(Q.ultimasDiez(todas).map { $0.id } == (5...14).map { "n\($0)" }, "las últimas diez, de la décima más reciente a la última")
let pocas = (1...4).map { nota($0, vista: true) }
revisa(Q.ultimasDiez(pocas).count == 4 && Q.nuevas(pocas).isEmpty, "con menos de diez, las que haya; nada nuevo si todo se oyó")
revisa(Q.ultimasDiez([]).isEmpty, "sin notas, nada suena")
revisa(Q.cola(.centro, notas: todas).ids == ["n10", "n11", "n12", "n13", "n14"], "tocar el centro: la cola de lo nuevo")
revisa(Q.cola(.centro, notas: pocas).ids == ["n1", "n2", "n3", "n4"], "tocar el centro al día: vuelven a sonar las últimas")
revisa(Q.cola(.ultimas, notas: todas).ids.count == 10 && Q.cola(.ultimas, notas: todas).modo == .ultimas, "«Últimas 10»: diez, en su modo")
revisa(Q.cola(.ultimas, notas: []).ids.isEmpty, "sin notas, la cola está vacía")

// Suena en orden y lo oído queda marcado.
var notas = todas
var c = Q.cola(.centro, notas: notas)
var oidas: [String] = []
var sonaron: [String] = []
while case .suena(let n) = Q.paso(&c, en: notas, puedoSonar: true) {
    sonaron.append(n.id)
    if let id = Q.termino(&c) { oidas.append(id) }
}
revisa(sonaron == ["n10", "n11", "n12", "n13", "n14"] && oidas == sonaron, "suena todo lo nuevo en orden y cada una queda oída")
notas = Q.marcar(notas, oidas: Set(oidas))
revisa(Q.nuevas(notas).isEmpty, "después de oírlo todo, «N nuevas» baja a cero")
revisa(Q.paso(&c, en: notas, puedoSonar: true) == .fin && c.actual == nil, "al final de la cola, se acaba")

// Seguir donde quedó: se paró en la tercera; la próxima vez empieza en ella.
notas = todas
c = Q.cola(.centro, notas: notas)
oidas = []
for _ in 0..<2 {
    if case .suena = Q.paso(&c, en: notas, puedoSonar: true), let id = Q.termino(&c) { oidas.append(id) }
}
if case .suena(let n) = Q.paso(&c, en: notas, puedoSonar: true) { revisa(n.id == "n12", "la tercera empieza a sonar") } else { revisa(false, "la tercera empieza a sonar") }
notas = Q.marcar(notas, oidas: Set(oidas))   // se paró a la mitad de la tercera: no cuenta como oída
revisa(Q.cola(.centro, notas: notas).ids == ["n12", "n13", "n14"], "al volver a tocar el centro, sigue desde la que se cortó")
revisa(notas.filter { !$0.vista }.count == 3, "«N nuevas» bajó solo por las que se oyeron enteras")

// Una nota borrada se salta.
notas = todas
c = Q.cola(.centro, notas: notas)
notas.removeAll { $0.id == "n11" || $0.id == "n14" }
sonaron = []
while case .suena(let n) = Q.paso(&c, en: notas, puedoSonar: true) { sonaron.append(n.id); _ = Q.termino(&c) }
revisa(sonaron == ["n10", "n12", "n13"], "una nota borrada mientras suena la cola se salta")

// Una sola forma de no sonar: puedoSonar (la llamada con Alma o la pantalla que se graba).
c = Q.cola(.centro, notas: todas)
revisa(Q.paso(&c, en: todas, puedoSonar: false) == .callada && c.k == 0, "si no puede sonar, nada suena y la cola no avanza")
_ = Q.paso(&c, en: todas, puedoSonar: true); _ = Q.termino(&c)
revisa(Q.paso(&c, en: todas, puedoSonar: false) == .callada, "a la mitad de la cola también se calla (llamada o pantalla grabándose)")
revisa(Q.puedeSonar(enLlamada: false, pantallaGrabada: false), "sin llamada y sin grabar la pantalla, suena")
revisa(!Q.puedeSonar(enLlamada: true, pantallaGrabada: false), "en una llamada con Alma, no suena")
revisa(!Q.puedeSonar(enLlamada: false, pantallaGrabada: true), "con la pantalla grabándose, no suena")
revisa(!Q.puedeSonar(enLlamada: true, pantallaGrabada: true), "con los dos motivos, no suena")
revisa(!Q.noSuena.isEmpty && !Q.noSuena.contains("@"), "hay una línea simple para cuando no suena")

// La posición «k de N».
var p = Q.Cola(modo: .centro, ids: ["a", "b", "c"])
revisa(p.posicion == "1 de 3", "la primera de tres dice «1 de 3»")
p.k = 2
revisa(p.posicion == "3 de 3", "la última dice «3 de 3»")
revisa(Q.Cola(modo: .ultimas, ids: ["a"]).posicion == nil, "una sola nota no dice «1 de 1»")

// Cuánto dura en el centro y la envolvente que mueve el centro (20 por segundo).
revisa(Q.duracion(nota(1, vista: false, tipo: .foto, duracion: 0)) == Q.mostrar && Q.mostrar == 3, "una foto se ve 3 s")
revisa(Q.duracion(nota(1, vista: false, tipo: .texto, duracion: 0)) == 3, "un texto se ve 3 s (no se lee en voz alta todavía)")
revisa(Q.duracion(nota(1, vista: false, tipo: .voz, duracion: 4.2)) == 4.2, "una nota de voz dura lo que dura su voz")
revisa(Q.duracion(nota(1, vista: false, tipo: .video, duracion: 1, envolvente: Array(repeating: 0.5, count: 60))) == 3,
       "si la envolvente es más larga que la duración, manda la envolvente")
revisa(Q.duracion(nota(1, vista: false, tipo: .voz, duracion: .nan)) == 0.5, "una duración rota no se queda en cero")
let env: [Float] = [0, 1, 0.5]
revisa(Q.nivel(env, en: 0) == 0, "al empezar, el nivel del primer punto")
revisa(abs(Q.nivel(env, en: 0.025) - 0.5) < 0.0001, "entre dos puntos, el nivel de en medio")
revisa(abs(Q.nivel(env, en: 0.05) - 1) < 0.0001, "en el segundo punto, su nivel")
revisa(Q.nivel(env, en: 0.12) == 0.5, "el último punto se sostiene hasta su final")
revisa(Q.nivel(env, en: 0.2) == 0 && Q.nivel(env, en: -1) == 0 && Q.nivel([], en: 1) == 0 && Q.nivel(env, en: .nan) == 0,
       "fuera de la envolvente, sin ella o con un tiempo roto: silencio")
revisa(Q.nivel([2, -1], en: 0) == 1 && Q.nivel([2, -1], en: 0.05) == 0, "el nivel siempre queda entre 0 y 1")
revisa(Q.avance(transcurrido: 1.5, duracion: 3) == 0.5 && Q.avance(transcurrido: 9, duracion: 3) == 1
       && Q.avance(transcurrido: 1, duracion: 0) == 0, "la rayita del avance va de 0 a 1")

print(fallos == 0 ? "\nTodo bien." : "\n\(fallos) fallos.")
exit(fallos == 0 ? 0 : 1)
