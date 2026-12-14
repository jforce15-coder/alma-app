// Pruebas de la Carpeta de archivos · Ordenar todo (Alma/CarpetaReglas.swift; Juan eligió B el 14-dic-2026). Datos inventados.
//   swiftc Alma/CarpetaReglas.swift Pruebas/Carpeta/main.swift -o /tmp/carpeta && /tmp/carpeta
// Las corre el robot en cada PR (testflight.yml, «Probar Carpeta de archivos»).
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
typealias C = CarpetaReglas
C.calendario.timeZone = TimeZone(identifier: "UTC")!
func f(_ a: Int, _ m: Int, _ d: Int, _ h: Int = 12, _ mi: Int = 0) -> Date {
    var c = DateComponents(); c.year = a; c.month = m; c.day = d; c.hour = h; c.minute = mi
    return C.calendario.date(from: c)!
}
// 14-dic-2026 es lunes.
let lunes = f(2026, 12, 14, 18)

// El ritmo
revisa(C.ritmo(nil) == .tres && C.deFabrica == .tres, "de fábrica: Cada 3 días")
revisa(C.ritmo("7") == .semana && C.ritmo("2") == .dos && C.ritmo("avisa") == .avisa && C.ritmo("raro") == .tres, "lee el ritmo guardado")
revisa(C.Ritmo.allCases.map { $0.nombre } == ["Cada 2 días", "Cada 3 días", "Cada semana", "Solo avísame"], "los cuatro ritmos, en el orden del banco")
revisa(!C.Ritmo.avisa.ordenaSola && C.Ritmo.tres.ordenaSola, "Solo avísame nunca ordena sola")
revisa(C.Ritmo.tres.linea == "Ordena sola cada 3 días, de noche", "la línea del ritmo")
revisa(C.Ritmo.avisa.linea == "Solo te avisa cada 3 días a las 9:00", "la línea de Solo avísame")
revisa(!C.activo(ultimo: nil, elegido: false) && C.activo(ultimo: lunes, elegido: false) && C.activo(ultimo: nil, elegido: true), "el ritmo corre desde el primer orden o desde que Juan elige uno")

// Cuándo toca
revisa(C.vence(ultimo: lunes, ritmo: .tres) == f(2026, 12, 17, 9), "ordenado el lunes, Cada 3 días: el jueves a las 9:00")
revisa(C.vence(ultimo: lunes, ritmo: .semana) == f(2026, 12, 21, 9), "Cada semana: el lunes siguiente a las 9:00")
revisa(C.proximoAviso(ultimo: lunes, ritmo: .tres, ahora: f(2026, 12, 15, 10)) == f(2026, 12, 17, 9), "el aviso sale el día que toca")
revisa(C.proximoAviso(ultimo: lunes, ritmo: .tres, ahora: f(2026, 12, 17, 10)) == f(2026, 12, 20, 9), "si ya pasó sin ordenar, la vuelta siguiente (uno por vuelta, sin aviso diario)")
revisa(C.proximoAviso(ultimo: nil, ritmo: .tres, ahora: f(2026, 12, 14, 8)) == f(2026, 12, 14, 9), "nunca ordenado: la próxima 9:00 de hoy")
revisa(C.proximoAviso(ultimo: nil, ritmo: .tres, ahora: f(2026, 12, 14, 10)) == f(2026, 12, 15, 9), "nunca ordenado y ya son más de las 9: mañana")
revisa(C.proximoAviso(ultimo: lunes, ritmo: .tres, ahora: f(2026, 12, 15, 10), pospuesto: f(2026, 12, 16, 9)) == f(2026, 12, 16, 9), "«Mañana» manda mientras no llegue")
revisa(C.proximoAviso(ultimo: lunes, ritmo: .tres, ahora: f(2026, 12, 16, 10), pospuesto: f(2026, 12, 16, 9)) == f(2026, 12, 17, 9), "un «Mañana» que ya pasó no cuenta")
revisa(C.manana(f(2026, 12, 14, 23, 50)) == f(2026, 12, 15, 9), "Mañana: mañana a las 9:00")
revisa(C.noche(antesDe: f(2026, 12, 17, 9)) == f(2026, 12, 16, 22), "la noche antes del aviso, desde las 22:00")
revisa(C.inicioNoche(ultimo: lunes, ritmo: .tres, ahora: f(2026, 12, 15, 10)) == f(2026, 12, 16, 22), "a iOS se le pide desde la noche antes")
revisa(C.inicioNoche(ultimo: lunes, ritmo: .tres, ahora: f(2026, 12, 18, 10)) == f(2026, 12, 18, 10), "si ya tocaba, desde ya")
revisa(!C.tocaOrdenarSola(ultimo: lunes, elegido: true, ritmo: .tres, ahora: f(2026, 12, 16, 21)), "antes de la noche no ordena")
revisa(C.tocaOrdenarSola(ultimo: lunes, elegido: true, ritmo: .tres, ahora: f(2026, 12, 16, 23)), "la noche antes del día que toca, sí")
revisa(!C.tocaOrdenarSola(ultimo: lunes, elegido: true, ritmo: .avisa, ahora: f(2026, 12, 20, 3)), "con Solo avísame nunca ordena sola")
revisa(!C.tocaOrdenarSola(ultimo: nil, elegido: false, ritmo: .tres, ahora: lunes), "sin usar Ordenar nunca, nada")
revisa(C.tocaOrdenarSola(ultimo: nil, elegido: true, ritmo: .dos, ahora: lunes), "eligió el ritmo y nunca ordenó: la primera noche")
// E-02: con ritmo, nunca pasan más de ritmo + 1 día sin ordenar ni avisar.
for r in C.Ritmo.allCases {
    let p = C.proximoAviso(ultimo: lunes, ritmo: r, ahora: lunes)
    revisa(p.timeIntervalSince(lunes) <= Double(r.dias + 1) * 86_400, "\(r.nombre): el aviso llega en ritmo + 1 día o antes")
}

// Lo que dice cada fuente
revisa(C.dia(f(2026, 12, 14, 8), hoy: lunes) == "hoy" && C.dia(f(2026, 12, 13), hoy: lunes) == "ayer", "hoy y ayer")
revisa(C.dia(f(2026, 12, 7), hoy: f(2026, 12, 11)) == "el lunes", "esta semana: el día por su nombre")
revisa(C.dia(f(2026, 12, 3), hoy: lunes) == "el 3 de diciembre", "más atrás: la fecha")
revisa(C.textoFotos(nuevas: 84, desde: f(2026, 12, 7), hoy: f(2026, 12, 11), permiso: .si) == "84 nuevas desde el lunes", "«84 nuevas desde el lunes»")
revisa(C.textoFotos(nuevas: 1, desde: f(2026, 12, 13), hoy: lunes, permiso: .si) == "1 nueva desde ayer", "una sola")
revisa(C.textoFotos(nuevas: 0, desde: f(2026, 12, 13), hoy: lunes, permiso: .si) == "Todo en orden", "sin nada nuevo: Todo en orden")
revisa(C.textoFotos(nuevas: 2345, desde: nil, hoy: lunes, permiso: .si) == "2\u{00A0}345 fotos, nunca ordenadas", "nunca ordenadas, con miles")
revisa(C.textoFotos(nuevas: 5, desde: f(2026, 12, 13), hoy: lunes, permiso: .limitado).hasSuffix("(solo las que le diste)"), "acceso limitado: lo dice, no finge")
revisa(C.textoFotos(nuevas: 5, desde: nil, hoy: lunes, permiso: .no).contains("Ajustes › Alma › Fotos"), "sin permiso: dónde darlo")
revisa(C.textoArchivos(nuevos: 12, carpeta: "Descargas") == "Descargas: 12 nuevos", "«Descargas: 12 nuevos»")
revisa(C.textoArchivos(nuevos: 1, carpeta: "Descargas") == "Descargas: 1 nuevo" && C.textoArchivos(nuevos: 0, carpeta: "Descargas") == "Descargas: todo en orden", "uno y ninguno")
revisa(C.textoArchivos(nuevos: 3, carpeta: nil) == "Elige una carpeta de Archivos", "sin carpeta: elegirla")

// Los avisos
revisa(C.avisoAnoche(fotos: 84, archivos: 12, revisar: 9) == C.Aviso(titulo: "Anoche ordené 84 fotos y 12 archivos", cuerpo: "9 en Para revisar. Nada se borró."), "el aviso de la mañana")
revisa(C.avisoAnoche(fotos: 1, archivos: 0, revisar: 0).titulo == "Anoche ordené 1 foto", "solo fotos")
revisa(C.avisoAnoche(fotos: 0, archivos: 0, revisar: 0).titulo.contains("todo estaba en orden"), "nada nuevo")
revisa(C.avisoRespaldo(ritmo: .tres).cuerpo.contains("Nunca borro nada") && C.avisoRespaldo(ritmo: .avisa).cuerpo.contains("Nunca borro nada"), "el respaldo dice que nunca borra")
revisa(!C.avisoRespaldo(ritmo: .tres).titulo.contains(where: { $0.isNumber }), "el respaldo no promete un número (se programa días antes)")
revisa(C.respuesta(id: C.idAviso, accion: C.accionManana) == .manana, "Mañana pospone")
revisa(C.respuesta(id: C.idAviso, accion: C.accionOrdenar) == .ordenar && C.respuesta(id: C.idAviso, accion: "com.apple.UNNotificationDefaultActionIdentifier") == .ordenar, "Ordenar o tocar el aviso: ordena")
revisa(C.respuesta(id: C.idAnoche, accion: "com.apple.UNNotificationDefaultActionIdentifier") == .revisar, "tocar el de anoche: Para revisar")
revisa(C.respuesta(id: C.idAviso, accion: "com.apple.UNNotificationDismissActionIdentifier") == .nada, "descartarlo no hace nada")

// Lo que pide la página
revisa(C.pedido([:]) == .abrir && C.pedido(["que": "otra"]) == .abrir, "sin «que», como siempre: abre Ordenar el teléfono")
revisa(C.pedido(["que": "estado"]) == .estado, "estado")
revisa(C.pedido(["que": "todo", "fotos": true, "archivos": false]) == .todo(fotos: true, archivos: false), "Ordenar ahora con lo marcado")
revisa(C.pedido(["que": "todo", "fotos": NSNumber(value: false)]) == .todo(fotos: false, archivos: true), "los números de JavaScript también")
revisa(C.pedido(["que": "ritmo", "ritmo": "7"]) == .ritmo(.semana), "cambiar el ritmo")
revisa(C.pedido(["que": "fuentes", "fotos": false, "archivos": true]) == .fuentes(fotos: false, archivos: true), "los círculos de cada fuente")

// Cómo arranca la pantalla
let t1 = C.arranque(.todo(fotos: true, archivos: true), hayCarpeta: true)!
revisa(t1.pestana == 0 && t1.ordenarFotos && t1.ordenarArchivos && !t1.elegirCarpeta, "Ordenar ahora: fotos y archivos a la vez, en Fotos")
let t2 = C.arranque(.todo(fotos: false, archivos: true), hayCarpeta: false)!
revisa(t2.pestana == 1 && !t2.ordenarArchivos && t2.elegirCarpeta, "solo Archivos sin carpeta: el selector de iOS")
let t3 = C.arranque(.todo(fotos: true, archivos: true), hayCarpeta: false)!
revisa(t3.ordenarFotos && !t3.elegirCarpeta && !t3.ordenarArchivos, "fotos y archivos sin carpeta: ordena fotos; la carpeta se elige aparte")
revisa(C.arranque(.archivos, hayCarpeta: true)!.ordenarArchivos && C.arranque(.carpeta, hayCarpeta: true)!.elegirCarpeta, "Archivos y Cambiar carpeta")
revisa(C.arranque(.revisar, hayCarpeta: true)!.revisar, "Revisar abre Para revisar")
revisa(C.arranque(.estado, hayCarpeta: true) == nil && C.arranque(.abrir, hayCarpeta: true) == nil && C.arranque(.ritmo(.dos), hayCarpeta: true) == nil, "estado y ritmo no abren nada")
revisa(C.arranque(.fotos, hayCarpeta: true) != C.arranque(.fotos, hayCarpeta: true), "dos pedidos iguales seguidos son dos")

// El estado para la página: números y textos de aquí
let e = C.Estado(permiso: .si, fotosNuevas: 84, desde: f(2026, 12, 7), revisar: 9, archivosNuevos: 12, carpeta: "Descargas", ritmo: .tres,
                 incluirFotos: true, incluirArchivos: false, trabajando: false, proximo: f(2026, 12, 15, 9))
let pg = C.paraPagina(e, hoy: f(2026, 12, 11))
let pf = pg["fotos"] as? [String: Any], pa = pg["archivos"] as? [String: Any]
revisa(pf?["texto"] as? String == "84 nuevas desde el lunes" && pf?["nuevas"] as? Int == 84, "la fila de Fotos")
revisa(pa?["texto"] as? String == "Descargas: 12 nuevos" && pa?["incluir"] as? Bool == false && pa?["carpeta"] as? Bool == true, "la fila de Archivos")
revisa(pg["ritmo"] as? String == "3" && pg["revisar"] as? Int == 9 && (pg["ritmos"] as? [[String: String]])?.count == 4, "ritmo, revisar y los cuatro ritmos")
revisa(C.proximoTexto(f(2026, 12, 15, 9), hoy: f(2026, 12, 14, 20)) == "Próximo aviso: mañana a las 9:00", "el próximo aviso, en palabras")
revisa(JSONSerialization.isValidJSONObject(pg), "lo que va a la página se puede mandar como JSON")

if fallos > 0 { print("\(fallos) fallo(s)"); exit(1) }
print("Todo bien.")
