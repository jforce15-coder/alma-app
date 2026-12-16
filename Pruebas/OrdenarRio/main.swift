// Pruebas de Ordenar el teléfono · C · Río (Alma/OrdenarRioReglas.swift; Juan eligió C el 14-dic-2026). Datos inventados.
//   swiftc Alma/OrdenarReglas.swift Alma/ActividadReglas.swift Alma/OrdenarRioReglas.swift Pruebas/OrdenarRio/main.swift -o /tmp/ordenar-rio
// Las corre el robot en cada PR (testflight.yml, «Probar Ordenar el teléfono · Río»).
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
typealias O = OrdenarReglas
typealias R = OrdenarRioReglas
O.calendario.timeZone = TimeZone(identifier: "UTC")!
func dia(_ a: Int, _ m: Int, _ d: Int) -> Date {
    var c = DateComponents(); c.year = a; c.month = m; c.day = d; c.hour = 12
    return O.calendario.date(from: c)!
}
let hoy = dia(2026, 12, 14)
let nb = "\u{00A0}"
func foto(_ id: String, _ f: Date?) -> O.Foto { O.Foto(id: id, fecha: f, bytes: 3_000_000, ancho: 4032, alto: 3024) }

// Las carpetas: este año, el pasado, antes y «Para revisar»
do {
    revisa(R.Carpeta.esteAnio.titulo(hoy: hoy) == "2026" && R.Carpeta.pasado.titulo(hoy: hoy) == "2025", "este año y el pasado se llaman por su año")
    revisa(R.Carpeta.antes.titulo(hoy: hoy) == "2024 y antes" && R.Carpeta.revisar.titulo(hoy: hoy) == "Para revisar", "«2024 y antes» y «Para revisar»")
    revisa(R.carpeta(foto("a", dia(2026, 1, 3)), sobra: false, hoy: hoy) == .esteAnio, "una foto de enero de este año va a este año")
    revisa(R.carpeta(foto("b", dia(2025, 12, 31)), sobra: false, hoy: hoy) == .pasado, "una del 31 de diciembre pasado va al pasado")
    revisa(R.carpeta(foto("c", dia(2019, 5, 1)), sobra: false, hoy: hoy) == .antes, "una de 2019 va a antes")
    revisa(R.carpeta(foto("d", nil), sobra: false, hoy: hoy) == .antes, "sin fecha va a antes")
    revisa(R.carpeta(foto("e", dia(2026, 6, 1)), sobra: true, hoy: hoy) == .revisar, "lo que sobra va a «Para revisar» aunque sea de este año")
    let fs = [foto("1", dia(2026, 2, 1)), foto("2", dia(2026, 3, 1)), foto("3", dia(2025, 1, 1)), foto("4", dia(2010, 1, 1)), foto("5", dia(2026, 4, 1))]
    let c = R.cuentas(fs, sobran: ["5"], hoy: hoy)
    revisa(c == [2, 1, 1, 1], "cuenta por carpeta: 2 de este año, 1 del pasado, 1 de antes, 1 para revisar")
    revisa(c.reduce(0, +) == fs.count, "las cuentas suman todas las fotos")
    revisa(R.lleno(699, avance: 0.5) == 350 && R.lleno(699, avance: 1) == 699 && R.lleno(699, avance: 2) == 699 && R.lleno(699, avance: .nan) == 0, "cada carpeta se llena con el avance, sin pasarse")
}

// Una sola barra para las tres fases
do {
    revisa(R.avance(.leyendo, hechos: 0, total: 0, conMirar: true) == 0, "empieza en 0")
    revisa(abs(R.avance(.leyendo, hechos: 100, total: 100, conMirar: true) - 0.15) < 1e-9, "leer llega al 15 %")
    revisa(abs(R.avance(.mirando, hechos: 50, total: 100, conMirar: true) - 0.45) < 1e-9, "mirar a la mitad: 45 %")
    revisa(abs(R.avance(.armando, hechos: 0, total: 10, conMirar: true) - 0.75) < 1e-9, "armar empieza donde terminó mirar (75 %)")
    revisa(abs(R.avance(.armando, hechos: 0, total: 10, conMirar: false) - 0.15) < 1e-9, "sin mirar, armar empieza donde terminó leer: nunca salta para atrás")
    revisa(R.avance(.armando, hechos: 10, total: 10, conMirar: false) == 1 && R.avance(.armando, hechos: 10, total: 10, conMirar: true) == 1, "armar termina en 100 %")
    revisa(R.avance(.mirando, hechos: 500, total: 100, conMirar: true) <= R.pesoLeer + R.pesoMirar && R.avance(.leyendo, hechos: -4, total: 10, conMirar: true) == 0, "nunca sale de su tramo")
    var antes = 0.0, sube = true
    let fases: [(R.Fase, Int)] = [(.leyendo, 20), (.mirando, 20), (.armando, 20)]
    for (f, n) in fases {
        for h in 0...n { let a = R.avance(f, hechos: h, total: n, conMirar: true); if a + 1e-12 < antes { sube = false }; antes = a }
    }
    revisa(sube, "la barra solo sube, de leer a armar")
    revisa(R.contador(avance: 2473.0 / 8300, total: 8300) == "2" + nb + "473 de 8" + nb + "300", "contador «2 473 de 8 300»")
    revisa(R.contador(avance: 0, total: 0) == "0 de 0", "sin fotos: «0 de 0»")
    revisa(R.queHace(.mirando).contains("en tu teléfono"), "dice que mirar pasa en el teléfono")
}

// La pantalla
do {
    revisa(R.pantalla(trabajando: true, ordenado: false, eliminadas: 0) == .ordenando, "trabajando: el río")
    revisa(R.pantalla(trabajando: false, ordenado: true, eliminadas: 0) == .listo, "ordenado: «Libera X GB»")
    revisa(R.pantalla(trabajando: false, ordenado: true, eliminadas: 412) == .vaciar, "movidas a Eliminado: el recordatorio de vaciar")
    revisa(R.pantalla(trabajando: false, ordenado: false, eliminadas: 0) == .empezar, "lo demás: el botón «Ordenar»")
}

// La tarjeta final y el recordatorio
do {
    var s: [O.Sugerencia] = []
    for i in 0..<214 { s.append(O.Sugerencia(id: "d\(i)", motivo: .duplicado, bytes: 15_000_000)) }
    for i in 0..<121 { s.append(O.Sugerencia(id: "r\(i)", motivo: .rafaga, bytes: 15_000_000)) }
    for i in 0..<77 { s.append(O.Sugerencia(id: "c\(i)", motivo: .capturaVieja, bytes: 15_000_000)) }
    revisa(R.detalleSobra(s) == "412 fotos: 214 repetidas, 121 de ráfagas y 77 capturas de hace más de 30 días. Tú decides cuáles se van.", "«412 fotos: 214 repetidas, 121 de ráfagas y 77 capturas…»")
    revisa(R.detalleSobra(s, sin: Set((0..<121).map { "r\($0)" } + (0..<77).map { "c\($0)" })) == "214 fotos: 214 repetidas. Tú decides cuáles se van.", "lo guardado (corazón) ya no cuenta")
    revisa(R.detalleSobra([O.Sugerencia(id: "x", motivo: .capturaVieja, bytes: 1)]) == "1 foto: 1 captura de hace más de 30 días. Tú decides cuáles se van.", "una sola, en singular")
    revisa(R.detalleSobra([]) == "No sobra nada: todo quedó en su lugar.", "sin nada que sobre lo dice")
    let conDescargas = [O.Sugerencia(id: "c", motivo: .capturaVieja, bytes: 1), O.Sugerencia(id: "d1", motivo: .descargaVieja, bytes: 1), O.Sugerencia(id: "d2", motivo: .descargaVieja, bytes: 1)]
    revisa(R.detalleSobra(conDescargas) == "3 fotos: 1 captura de hace más de 30 días y 2 descargas viejas. Tú decides cuáles se van.", "las descargas viejas también se cuentan")
    revisa(R.libera(bytes: 6_200_000_000) == "Libera 6,2 GB", "«Libera 6,2 GB»")
    revisa(R.tituloVaciar(cantidad: 412) == "412 fotos en Eliminado" && R.tituloVaciar(cantidad: 1) == "1 foto en Eliminado", "«412 fotos en Eliminado»")
    revisa(R.textoVaciar(bytes: 6_200_000_000).contains("vacía Eliminado en Fotos") && R.textoVaciar(bytes: 6_200_000_000).contains("6,2 GB"), "recuerda vaciar Eliminado para liberar el espacio")
}

// La isla: no más de lo que iOS deja
do {
    let t0 = Date(timeIntervalSince1970: 1_797_000_000)
    revisa(R.islaToca(antes: nil, ahora: 0, ultima: nil, reloj: t0), "la primera vez, sí")
    revisa(!R.islaToca(antes: 0.10, ahora: 0.105, ultima: t0, reloj: t0.addingTimeInterval(5)), "menos de 1 %: no")
    revisa(!R.islaToca(antes: 0.10, ahora: 0.2, ultima: t0, reloj: t0.addingTimeInterval(1)), "antes de 2 s: no")
    revisa(R.islaToca(antes: 0.10, ahora: 0.2, ultima: t0, reloj: t0.addingTimeInterval(2.5)), "sube 1 % y pasaron 2 s: sí")
    revisa(R.islaToca(antes: 0.99, ahora: 1, ultima: t0, reloj: t0), "al terminar: sí, enseguida")
}

if fallos > 0 { print("\(fallos) fallo(s)"); exit(1) }
print("Todo bien.")
