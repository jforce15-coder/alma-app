// Pruebas de los Sonidos de Alma (Alma/SonidosReglas.swift; Hub specs/2026-12-18-sonidos-de-alma, Juan, 18-dic-2026).
//   swiftc Alma/SonidosReglas.swift Pruebas/Sonidos/main.swift -o /tmp/sonidos && /tmp/sonidos
// Las corre el robot en cada PR (testflight.yml, «Probar Sonidos de Alma»). Decisión 154 del Hub.
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
typealias S = SonidosReglas
let t0 = Date(timeIntervalSince1970: 1_000_000)
let libre = S.Estado()

// Los nueve momentos
revisa(S.Momento.allCases.count == 9, "son nueve momentos")
revisa(!S.Momento.inicio.esBarra && !S.Momento.fin.esBarra, "inicio y fin son la campana de la llamada")
revisa(S.Momento.allCases.filter { $0.esBarra }.count == 7, "siete son de barra (isla, arriba, abajo y el botón clave)")

// Nombres
revisa(S.momento("alma-isla-abre") == .islaAbre, "con prefijo «alma-»")
revisa(S.momento("isla-abre") == .islaAbre && S.momento("clave") == .clave, "sin prefijo")
revisa(S.momento("alma-inicio") == .inicio && S.momento("fin") == .fin, "inicio y fin, con y sin prefijo")
revisa(S.momento("alma-trabaja") == nil && S.momento("pestana") == nil && S.momento("") == nil, "un nombre desconocido no suena (nil)")

// Suena sin nada antes
revisa(S.decidir(.islaAbre, ahora: t0, ultimo: [:], estado: libre) == .suena, "la isla suena sola")
revisa(S.decidir(.inicio, ahora: t0, ultimo: [:], estado: libre) == .suena, "el inicio suena solo")

// Repetido (2,5 s)
revisa(S.decidir(.clave, ahora: t0 + 1, ultimo: [.clave: t0], estado: libre) == .calla("repetido"), "el mismo sonido en 1 s calla")
revisa(S.decidir(.clave, ahora: t0 + 2.6, ultimo: [.clave: t0], estado: libre) == .suena, "pasados 2,5 s vuelve a sonar")
revisa(S.decidir(.fin, ahora: t0 + 1, ultimo: [.fin: t0], estado: libre) == .calla("repetido"), "el fin tampoco se repite en 2,5 s")

// Encimado (0,25 s entre barras)
revisa(S.decidir(.abajoAbre, ahora: t0 + 0.1, ultimo: [.islaCierra: t0], estado: libre) == .calla("encimado"), "dos de barra encimados: el nuevo calla")
revisa(S.decidir(.abajoAbre, ahora: t0 + 0.3, ultimo: [.islaCierra: t0], estado: libre) == .suena, "pasados 0,25 s, suena")

// Campana (0,8 s tras inicio o fin)
revisa(S.decidir(.islaAbre, ahora: t0 + 0.5, ultimo: [.inicio: t0], estado: libre) == .calla("campana"), "tras el inicio, uno de barra calla")
revisa(S.decidir(.arribaEncoge, ahora: t0 + 0.5, ultimo: [.fin: t0], estado: libre) == .calla("campana"), "tras el fin, uno de barra calla")
revisa(S.decidir(.islaAbre, ahora: t0 + 0.9, ultimo: [.inicio: t0], estado: libre) == .suena, "pasados 0,8 s, suena")
revisa(S.decidir(.inicio, ahora: t0 + 0.1, ultimo: [.islaAbre: t0], estado: libre) == .suena, "el inicio no calla por uno de barra")
revisa(S.decidir(.fin, ahora: t0 + 0.1, ultimo: [.inicio: t0 - 0.5], estado: libre) == .suena, "el fin no calla por el inicio (solo la regla de 2,5 s)")

// Llamada, conferencia y solo texto
revisa(S.decidir(.islaAbre, ahora: t0, ultimo: [:], estado: S.Estado(enLlamada: true)) == .calla("llamada"), "en llamada viva, los de barra callan")
revisa(S.decidir(.clave, ahora: t0, ultimo: [:], estado: S.Estado(conferencia: true)) == .calla("conferencia"), "en Modo conferencia, callan")
revisa(S.decidir(.abajoCierra, ahora: t0, ultimo: [:], estado: S.Estado(soloTexto: true)) == .calla("solo texto"), "en solo texto, callan")
revisa(S.decidir(.inicio, ahora: t0, ultimo: [:], estado: S.Estado(enLlamada: true, conferencia: true, soloTexto: true)) == .suena, "el inicio pasa en conferencia, llamada y solo texto (como hoy)")
revisa(S.decidir(.fin, ahora: t0, ultimo: [:], estado: S.Estado(enLlamada: true, conferencia: true)) == .suena, "el fin pasa en conferencia y en llamada (como hoy)")
revisa(S.decidir(.islaAbre, ahora: t0, ultimo: [:], estado: S.Estado(enLlamada: true, conferencia: true)) == .calla("conferencia"), "conferencia manda sobre llamada")

// Los WAV: están los nueve y los de barra duran menos de 0,30 s
let carpeta = URL(fileURLWithPath: "Alma/Recursos/Sonidos")
func segundos(_ u: URL) -> Double? {
    guard let d = try? Data(contentsOf: u), d.count > 12,
          String(data: d.subdata(in: 0..<4), encoding: .ascii) == "RIFF",
          String(data: d.subdata(in: 8..<12), encoding: .ascii) == "WAVE" else { return nil }
    func u32(_ i: Int) -> Int { Int(d[i]) | Int(d[i + 1]) << 8 | Int(d[i + 2]) << 16 | Int(d[i + 3]) << 24 }
    var i = 12, porSegundo = 48000 * 2
    while i + 8 <= d.count {
        let id = String(data: d.subdata(in: i..<(i + 4)), encoding: .ascii) ?? "", n = u32(i + 4)
        if id == "fmt ", i + 20 <= d.count { porSegundo = u32(i + 16) }   // byte rate del WAV
        if id == "data" { return Double(n) / Double(porSegundo > 0 ? porSegundo : 48000 * 2) }
        i += 8 + n + (n & 1)
    }
    return nil
}
let arreglo = "baja la duración en tools/sonidos-de-alma.py del Hub y vuelve a generar con --app"
for m in S.Momento.allCases {
    let u = carpeta.appendingPathComponent(m.rawValue + ".wav")
    guard let s = segundos(u) else {
        revisa(false, "falta o no se lee \(m.rawValue).wav: genéralo con tools/sonidos-de-alma.py del Hub (--app)"); continue
    }
    if m.esBarra {
        revisa(s < S.duracionMaxBarra, "\(m.rawValue).wav dura \(String(format: "%.3f", s)) s (menos de \(S.duracionMaxBarra) s)" + (s < S.duracionMaxBarra ? "" : ": " + arreglo))
    } else {
        revisa(s > 0, "\(m.rawValue).wav suena (\(String(format: "%.2f", s)) s)")
    }
}

if fallos > 0 { print("\n\(fallos) prueba(s) fallaron"); exit(1) }
print("\nSonidos de Alma: todo bien")
