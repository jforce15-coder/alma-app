// Pruebas de los signos vitales de la portada de Health (Alma/Health/SignosVitalesReglas.swift): cada lugar con su cifra y su
// hora, o con lo que falta y cómo se resuelve. Corren solas, sin iOS ni Apple Salud:
//   swiftc Alma/Health/SaludPortadaReglas.swift Alma/Health/SignosVitalesReglas.swift Pruebas/SignosVitales/main.swift -o /tmp/signos-vitales && /tmp/signos-vitales
// Las corre el robot en cada PR (testflight.yml, «Probar los signos vitales»). Los números de aquí son de ejemplo, de nadie.
import Foundation

var fallas = 0
func vale(_ c: Bool, _ q: String) { print((c ? "✓ " : "✗ ") + q); if !c { fallas += 1 } }

let R = SignosVitalesReglas.self
typealias D = SaludPortadaReglas.Dato
typealias L = SignosVitalesReglas.Lectura
var cal = Calendar(identifier: .gregorian)
cal.timeZone = TimeZone(identifier: "America/Guatemala") ?? .current
func dia(_ d: Int, _ h: Int, _ m: Int = 0) -> Date { cal.date(from: DateComponents(year: 2026, month: 12, day: d, hour: h, minute: m)) ?? Date() }
let ahora = dia(31, 14, 30)   // jueves
func s(_ d: D, _ l: [L?] = [], _ p: SignosVitalesReglas.Permiso = .preguntado, _ a: SignosVitalesReglas.Anillo = .ninguno, midiendo: Bool = false, hubo: Bool = false) -> SignosVitalesReglas.Signo {
    R.signo(d, l, permiso: p, anillo: a, midiendo: midiendo, hubo: hubo, ahora: ahora, cal: cal)
}
func cifra(_ x: SignosVitalesReglas.Signo) -> [String]? { if case .cifra(let v, let u, let c) = x.estado { return [v, u, c] } else { return nil } }
func falta(_ x: SignosVitalesReglas.Signo) -> String? { if case .falta(let t, _) = x.estado { return t } else { return nil } }

// Con dato: la cifra, su unidad y su hora
vale(cifra(s(.ritmo, [L(62, dia(31, 14, 18))])) == ["62", "lpm", "hace 12 min"], "el pulso sale con su hora")
vale(s(.ritmo, [L(62, dia(31, 14, 18))]).voz == "Pulso: 62 latidos por minuto, hace 12 minutos", "VoiceOver dice la cifra y cuándo fue")
vale(cifra(s(.oxigeno, [L(97, dia(31, 6, 5))])) == ["97", "%", "hoy 6:05"], "de hoy: «hoy» y la hora")
vale(cifra(s(.hrv, [L(45, dia(30, 23, 40))])) == ["45", "ms", "ayer 23:40"], "de ayer: «ayer» y la hora")
vale(cifra(s(.temperatura, [L(36.5, dia(28, 9))])) == ["36.5", "°", "lun 9:00"], "de esta semana: el día y la hora")
vale(cifra(s(.sueno, [L(425, dia(31, 6, 40), desde: dia(30, 23, 10))])) == ["7 h 05", "", "23:10–6:40"], "la noche dice de qué hora a qué hora")
vale(cifra(s(.sueno, [L(425, dia(30, 6, 40), desde: dia(29, 23, 10))])) == ["7 h 05", "", "ayer 6:40"], "una noche de antes no pasa por la de hoy")
vale(cifra(s(.pasos, [L(8432, dia(31, 14, 29))])) == ["8 432", "", "ahora"], "los pasos de hoy")
vale(R.hora(dia(31, 14, 29), ahora: ahora, cal: cal).corto == "ahora" && R.hora(dia(31, 14, 28), ahora: ahora, cal: cal).voz == "hace 2 minutos", "los primeros minutos")
vale(R.hora(ahora.addingTimeInterval(-95), ahora: ahora, cal: cal).voz == "hace 1 minuto", "un minuto va en singular")
vale(R.hora(dia(31, 0, 5), ahora: dia(31, 0, 10), cal: cal).corto == "hace 5 min" && R.hora(dia(30, 23, 55), ahora: dia(31, 0, 10), cal: cal).corto == "hace 15 min", "pasar la medianoche no cambia los minutos")

// La del reloj en la muñeca no se hace pasar por la del cuerpo
let m = s(.temperatura, [L(34.6, dia(31, 6), muneca: true)])
vale(m.nombre == "Temp. muñeca" && m.muneca && m.voz.hasPrefix("Temperatura de la muñeca al dormir"), "la temperatura de la muñeca lo dice")
vale(!s(.temperatura, [L(36.6, dia(31, 6))]).muneca, "la del cuerpo se llama temperatura")

// La más nueva que valga
vale(cifra(s(.ritmo, [L(62, dia(31, 8)), L(71, dia(31, 14, 20))]))?.first == "71", "entre Apple Salud y el anillo, la más nueva")
vale(cifra(s(.ritmo, [L(62, dia(31, 8)), L(0, dia(31, 14, 20)), nil]))?.first == "62", "si la más nueva vino rota, la de antes")

// Nunca una cifra inventada, rota, vieja o del futuro
for d in D.allCases {
    let rotas: [Double] = [0, -1, .nan, .infinity, 1e9, d == .oxigeno ? 101 : 1e7, d == .temperatura ? 12 : -5]
    vale(rotas.allSatisfy { cifra(s(d, [L($0, dia(31, 14))])) == nil }, "\(d.rawValue): una lectura rota no sale")
    vale(cifra(s(d, [L(98, dia(22, 14))])) == nil && cifra(s(d, [L(98, dia(31, 16))])) == nil, "\(d.rawValue): ni una vieja ni una del futuro")
    vale(cifra(s(d)) == nil && falta(s(d))?.isEmpty == false, "\(d.rawValue): sin lectura dice qué falta")
}
vale(cifra(s(.pasos, [L(8432, dia(30, 23, 59))])) == nil, "los pasos de ayer no son los de hoy")

// Sin dato: qué falta y qué hace el toque, con cualquier mezcla
vale(D.allCases.allSatisfy { s($0, [], .sinPreguntar).accion == .permiso && falta(s($0, [], .sinPreguntar)) == "Da permiso" }, "sin permiso, el toque lo pide")
vale(D.allCases.allSatisfy { s($0, [], .leyendo).accion == .nada }, "mientras lee, no pide nada")
vale(s(.ritmo).accion == .anillo && s(.oxigeno).accion == .anillo && s(.pasos).accion == .anillo, "sin anillo, el toque lo conecta")
vale(s(.ritmo, [], .preguntado, .lejos).accion == .anillo && falta(s(.ritmo, [], .preguntado, .lejos)) == "Acerca tu anillo", "con el anillo lejos, lo dice")
vale(s(.ritmo, [], .preguntado, .conectado).accion == .medir && s(.oxigeno, [], .preguntado, .conectado).accion == .medir, "con el anillo puesto, el toque mide")
vale([D.hrv, .temperatura, .sueno].allSatisfy { d in [SignosVitalesReglas.Anillo.ninguno, .lejos, .conectado].allSatisfy { s(d, [], .preguntado, $0).accion == .revisar } }, "lo que el anillo no le da a Alma no promete el anillo: dice cómo revisar Apple Salud")
vale(s(.ritmo, [], .preguntado, .conectado, midiendo: true).accion == .nada && falta(s(.ritmo, [], .sinPreguntar, .conectado, midiendo: true)) == "Midiendo…", "mientras mide, lo dice")
vale(falta(s(.pasos, hubo: true)) == "Aún nada hoy" && falta(s(.hrv, hubo: true)) == "Sin dato esta semana", "si antes sí había, lo dice")
vale(s(.ritmo, [], .noHay).accion == .anillo && s(.hrv, [], .noHay).accion == .nada, "en un equipo sin Apple Salud queda el anillo")
vale(cifra(s(.ritmo, [L(62, dia(31, 14, 18))], .sinPreguntar)) != nil, "una lectura del anillo sale aunque falte el permiso de Salud")
var todosDicen = true
for d in D.allCases { for p in [SignosVitalesReglas.Permiso.leyendo, .noHay, .sinPreguntar, .preguntado] { for a in [SignosVitalesReglas.Anillo.ninguno, .lejos, .conectado] { for h in [true, false] {
    let x = s(d, [], p, a, hubo: h)
    if x.nombre.isEmpty || !x.voz.hasPrefix(x.nombre) || (falta(x)?.count ?? 0) < 6 || (falta(x)?.count ?? 99) > 21 || falta(x)?.contains(where: \.isNumber) == true { todosDicen = false }
} } } }
vale(todosDicen, "ningún lugar queda vacío, ni largo, ni con un número que parezca dato")
vale(D.allCases.allSatisfy { let r = R.revisar($0); return !r.titulo.isEmpty && r.texto.contains("Apps › Alma") }, "la ayuda dice dónde se arregla")

// La última noche
func t(_ a: Date, _ b: Date, _ f: String = "reloj") -> SignosVitalesReglas.Tramo { .init(desde: a, hasta: b, fuente: f) }
let noche = [t(dia(30, 23), dia(31, 2)), t(dia(31, 2, 20), dia(31, 6))]
vale(R.ultimaNoche([]) == nil && R.ultimaNoche([t(dia(31, 6), dia(31, 6))]) == nil, "sin tramos no hay noche")
vale(R.ultimaNoche(noche) == L(400, dia(31, 6), desde: dia(30, 23)), "suma lo dormido, sin el rato despierto")
vale(R.ultimaNoche(noche + noche) == L(400, dia(31, 6), desde: dia(30, 23)), "lo que se encima no se cuenta dos veces")
vale(R.ultimaNoche(noche + [t(dia(31, 1), dia(31, 6, 10), "anillo")]) == L(400, dia(31, 6), desde: dia(30, 23)), "con dos aparatos, el que más registró; no los dos")
vale(R.ultimaNoche(noche + [t(dia(31, 13), dia(31, 13, 40))]) == L(400, dia(31, 6), desde: dia(30, 23)), "una siesta no tapa la noche")
vale(R.ultimaNoche([t(dia(29, 22), dia(30, 7))] + noche)?.cuando == dia(31, 6), "de varias noches, la última")
vale(R.ultimaNoche([t(dia(31, 13), dia(31, 13, 40))])?.valor == 40, "si solo hay siesta, la siesta")

// El latido solo sigue una lectura de ahora
vale(R.latido(L(62, dia(31, 14, 25)), ahora: ahora) == 62, "late con el pulso de hace poco")
vale(R.latido(L(62, dia(31, 14, 10)), ahora: ahora) == nil && R.latido(nil, ahora: ahora) == nil && R.latido(L(.nan, ahora), ahora: ahora) == nil, "con uno viejo, roto o sin él, quieto")

print(fallas == 0 ? "Signos vitales: todo bien" : "Signos vitales: \(fallas) fallas")
exit(fallas == 0 ? 0 : 1)
