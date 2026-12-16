// Pruebas de la Reunión del grupo (Clubs/ClubsReunionReglas.swift; Hub Decisión 067, T6): sale si hay una reunión y se va
// 2 h después de su hora; la zona de fábrica es la del calendario de Alma; la línea de la tarjeta («Martes · 7:00 pm ·
// Gimnasio del parque», como el banco v2), cuánto falta y el evento del calendario (título, hora, lugar y el grupo). Las
// corre el robot en cada PR (testflight.yml, «Probar Clubs»). Datos inventados.
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}

typealias R = ClubsReunionReglas

let madrid = TimeZone(identifier: "Europe/Madrid")!
let guatemala = TimeZone(identifier: "America/Guatemala")!
func fecha(_ a: Int, _ m: Int, _ d: Int, _ h: Int, _ min: Int = 0, en z: TimeZone = TimeZone(identifier: "Europe/Madrid")!) -> Date {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = z
    return c.date(from: DateComponents(year: a, month: m, day: d, hour: h, minute: min))!
}

// ── Cuándo sale y cuándo se va (T1) ──
let ahora = Date(timeIntervalSince1970: 1_797_000_000)
func reunion(en horas: Double) -> ClubsReunion {
    ClubsReunion(titulo: "Entrenar", lugar: "Gimnasio del parque", cuando: ahora.addingTimeInterval(horas * 3600), zona: R.zonaDeFabrica)
}
revisa(R.zonaDeFabrica == "Europe/Madrid" && TimeZone(identifier: R.zonaDeFabrica) != nil, "la zona de fábrica es la del calendario de Alma")
revisa(!R.sale(nil, ahora: ahora), "sin reunión, no hay tarjeta")
revisa(R.sale(reunion(en: 30), ahora: ahora), "con una reunión que viene, sale")
revisa(R.sale(reunion(en: -1.5), ahora: ahora), "sigue hasta 2 h después de su hora")
revisa(!R.sale(reunion(en: -2), ahora: ahora) && !R.sale(reunion(en: -5), ahora: ahora), "a las 2 h se va")
let r30 = reunion(en: 30)
revisa(R.seVa(r30) == r30.cuando.addingTimeInterval(2 * 3600), "la vista despierta justo cuando se va (2 h después)")

// ── La línea de la tarjeta, en la zona de la reunión ──
// Miércoles 16 dic 2026, 10:00 en Madrid; la reunión del banco: martes 22 a las 19:00.
let mie = fecha(2026, 12, 16, 10)
let martes = ClubsReunion(titulo: "Entrenamiento de boxeo", lugar: "Gimnasio del parque", cuando: fecha(2026, 12, 22, 19), zona: "Europe/Madrid")
revisa(R.linea(martes, ahora: mie, aqui: madrid) == "Martes · 7:00 pm · Gimnasio del parque", "la tarjeta del banco: «Martes · 7:00 pm · Gimnasio del parque»")
revisa(R.linea(martes, ahora: mie, aqui: guatemala) == "Martes · 7:00 pm hora de Madrid · Gimnasio del parque", "con el teléfono en otra zona, dice de qué ciudad es la hora")
revisa(R.hora(martes) == "7:00 pm", "la hora va en la zona de la reunión, aunque el teléfono esté en otra")

func en(_ d: Date, _ h: Int = 19, _ min: Int = 0) -> ClubsReunion {
    var c = Calendar(identifier: .gregorian); c.timeZone = madrid
    let p = c.dateComponents([.year, .month, .day], from: d)
    return ClubsReunion(titulo: "T", lugar: "L", cuando: fecha(p.year!, p.month!, p.day!, h, min), zona: "Europe/Madrid")
}
revisa(R.dia(en(mie), ahora: mie) == "Hoy", "el mismo día: «Hoy»")
revisa(R.dia(en(fecha(2026, 12, 17, 9)), ahora: mie) == "Mañana", "al día siguiente: «Mañana»")
revisa(R.dia(en(fecha(2026, 12, 15, 9)), ahora: mie) == "Ayer", "pasada la medianoche: «Ayer»")
revisa(R.dia(en(fecha(2026, 12, 20, 9)), ahora: mie) == "Domingo", "en la semana: el nombre del día")
revisa(R.dia(en(fecha(2026, 12, 29, 9)), ahora: mie) == "Martes 29 dic", "más de una semana: el día con su fecha")
revisa(R.dia(en(fecha(2027, 1, 5, 9)), ahora: mie) == "Martes 5 ene", "el mes en tres letras, también al cambiar de año")
// El día se cuenta en la zona de la reunión: las 23:30 del miércoles en Guatemala ya son jueves en Madrid.
let nocheGT = fecha(2026, 12, 16, 23, 30, en: guatemala)
revisa(R.dia(en(fecha(2026, 12, 17, 9)), ahora: nocheGT) == "Hoy", "el día se cuenta en la zona de la reunión")

revisa(R.hora(en(mie, 0, 0)) == "12:00 am" && R.hora(en(mie, 12, 30)) == "12:30 pm" && R.hora(en(mie, 9, 5)) == "9:05 am",
       "la hora como el banco: 12:00 am, 12:30 pm, 9:05 am")
revisa(R.ciudad(ClubsReunion(titulo: "", lugar: "", cuando: mie, zona: "America/Los_Angeles")) == "Los Angeles", "la ciudad de la zona, sin guiones")
revisa(R.zona(ClubsReunion(titulo: "", lugar: "", cuando: mie, zona: "Marte/Olimpo")).identifier == R.zonaDeFabrica, "una zona que no existe usa la de fábrica")
revisa(!R.otraHora(martes, aqui: TimeZone(identifier: "Europe/Paris")!), "otra ciudad con la misma hora no se anota")

// ── Cuánto falta ──
func falta(_ s: TimeInterval) -> String { R.falta(ClubsReunion(titulo: "", lugar: "", cuando: mie.addingTimeInterval(s), zona: "Europe/Madrid"), ahora: mie) }
revisa(falta(3 * 86400 + 600) == "en 3 días" && falta(86400 + 60) == "en 1 día", "en días")
revisa(falta(5 * 3600 + 120) == "en 5 h", "en horas")
revisa(falta(20 * 60 + 5) == "en 20 min", "en minutos")
revisa(falta(30) == "ahora" && falta(-30) == "ahora", "al empezar: «ahora»")
revisa(falta(-40 * 60) == "empezó hace 40 min" && falta(-90 * 60) == "empezó hace 1 h", "ya empezó")
revisa(R.etiqueta(martes, ahora: mie, aqui: madrid) == "Reunión acordada: Entrenamiento de boxeo, martes a las 7:00 pm, en Gimnasio del parque; en 6 días.",
       "VoiceOver dice qué, cuándo, dónde y cuánto falta")

// ── El evento del calendario ──
let ev = R.evento(martes, grupo: "Boxeo de los martes")
revisa(ev.titulo == "Entrenamiento de boxeo" && ev.lugar == "Gimnasio del parque", "el evento lleva el título y el lugar de la reunión")
revisa(ev.inicio == martes.cuando && ev.fin == martes.cuando.addingTimeInterval(3600), "el evento empieza a su hora y dura 1 h")
revisa(ev.zona == "Europe/Madrid", "el evento va en la zona de la reunión")
revisa(ev.notas.contains("Boxeo de los martes"), "las notas del evento dicen el grupo")
let evSinZona = R.evento(ClubsReunion(titulo: "T", lugar: "L", cuando: mie, zona: ""), grupo: "G")
revisa(evSinZona.zona == R.zonaDeFabrica, "sin zona, el evento va con la del calendario de Alma")

print(fallos == 0 ? "\nTodo bien." : "\n\(fallos) fallos.")
exit(fallos == 0 ? 0 : 1)
