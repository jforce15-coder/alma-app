import Foundation

// Pruebas de VozIDReglas (Voice ID, Hub #2011; Decisión 151 del Hub): la huella de voz con voces sintéticas (un tren de pulsos
// a cierto tono pasado por las resonancias de las vocales), sin micrófono ni iOS.
var fallos = 0
func ok(_ c: Bool, _ m: String) { if c { print("✓ " + m) } else { print("::error::" + m); fallos += 1 } }
typealias R = VozIDReglas

/// Números al azar que se repiten (la misma semilla da la misma voz en cada corrida).
struct Azar {
    var s: UInt32
    mutating func u() -> Double { s = 1664525 &* s &+ 1013904223; return Double(s) / 4294967296.0 }
}

let vocales: [(Double, Double, Double)] = [(730, 1100, 2450), (530, 1850, 2500), (300, 2250, 3000), (570, 850, 2400), (330, 900, 2300)]

/// Una voz: tono `f0` (Hz) y tamaño de garganta `escala` (las resonancias suben con una garganta más chica).
func voz(_ f0: Double, _ escala: Double, semilla: UInt32, segundos: Double = 3, ruido: Float = 0.003) -> [Float] {
    var r = Azar(s: semilla)
    let n = Int(segundos * R.hz)
    var x = [Float](repeating: 0, count: n)
    var fase = 0.0, i = 0
    while i < n {
        let v = vocales[Int(r.u() * 5) % 5]
        let dur = Int((0.18 + 0.12 * r.u()) * R.hz), pausa = Int((0.03 + 0.07 * r.u()) * R.hz)
        let fs = [v.0 * escala, v.1 * escala, v.2 * escala]
        let coefs = fs.enumerated().map { (k, f) -> (Double, Double) in
            let bw = 60 + 40 * Double(k), rr = exp(-Double.pi * bw / R.hz), th = 2 * Double.pi * f / R.hz
            return (2 * rr * cos(th), -rr * rr)
        }
        var st = [[Double]](repeating: [0, 0], count: coefs.count)
        for j in 0..<dur {
            if i >= n { break }
            let f = f0 * (1 + 0.03 * sin(2 * Double.pi * 5 * Double(i) / R.hz)) * (1 + 0.01 * (r.u() - 0.5))
            fase += f / R.hz
            var y = 0.0
            if fase >= 1 { fase -= 1; y = 1 }
            let env = sin(Double.pi * Double(j) / Double(dur))
            for k in 0..<coefs.count {
                let y2 = y + coefs[k].0 * st[k][0] + coefs[k].1 * st[k][1]
                st[k][1] = st[k][0]; st[k][0] = y2; y = y2
            }
            x[i] = Float(y * env); i += 1
        }
        i += pausa
    }
    let m = x.map { abs($0) }.max() ?? 1
    var nr = Azar(s: semilla &+ 77)
    return x.map { $0 / max(m, 1e-9) * 0.4 + ruido * Float(nr.u() * 2 - 1) }
}

// Las piezas: FFT, tono y banco de filtros.
var re = (0..<512).map { Float(sin(2 * Double.pi * 32 * Double($0) / 512)) }, im = [Float](repeating: 0, count: 512)
R.fft(&re, &im)
let mags = (0..<256).map { re[$0] * re[$0] + im[$0] * im[$0] }
ok(mags.firstIndex(of: mags.max()!) == 32, "la FFT encuentra un seno en su lugar (bin 32)")
let seno200 = (0..<2000).map { Float(0.3 * sin(2 * Double.pi * 200 * Double($0) / R.hz)) }
ok(abs((R.tonoMarco(seno200, desde: 0) ?? 0) - 200) < 6, "el tono de un seno de 200 Hz")
ok(R.tonoMarco([Float](repeating: 0, count: 2000), desde: 0) == nil, "en silencio no hay tono")
ok(R.bancoMel().count == R.bandas && R.bancoMel().allSatisfy { !$0.isEmpty }, "las 26 bandas tienen sus filtros")
ok(abs(R.semitonos(220, 110) - 12) < 0.01 && R.semitonos(0, 110) == 0, "una octava son 12 semitonos; sin tono, 0")
ok(R.mediana([3, 1, 2]) == 2 && R.mediana([]) == 0, "la mediana")

// La huella de Juan (voz grave) con 3 frases.
let juan = [1, 2, 3].compactMap { R.huella(voz(115, 1.0, semilla: UInt32($0))) }
ok(juan.count == 3, "3 frases de 3 s dan 3 huellas")
ok(juan.allSatisfy { abs($0.tono - 115) < 6 }, "el tono de cada frase es el de la voz (115 Hz): \(juan.map { Int($0.tono) })")
guard let perfil = R.perfil(juan) else { print("::error::no salió el perfil"); exit(1) }
ok(perfil.frases == 3 && perfil.version == R.version && perfil.radio >= R.radioMin, "el perfil con sus 3 frases")
ok(R.perfil(Array(juan.prefix(2))) == nil, "con 2 frases no hay perfil")

let mezcla = [voz(115, 1.0, semilla: 1), voz(115, 1.0, semilla: 2), voz(210, 1.17, semilla: 3)].compactMap { R.huella($0) }
ok(R.perfil(mezcla) == nil, "2 frases de Juan y 1 de otra persona: no hay huella, se leen otra vez")

// Los veredictos.
for s: UInt32 in [11, 12] {
    let h = R.huella(voz(115, 1.0, semilla: s))
    ok(R.veredicto(h, perfil) == .tuya, "Juan otra vez (semilla \(s)): «tuya» (distancia \(h.map { R.distancia($0, perfil) } ?? -1))")
    let h2 = R.huella(voz(118, 1.0, semilla: s))
    ok(R.veredicto(h2, perfil) == .tuya, "Juan con la voz un poco más alta: «tuya»")
    let otra = R.huella(voz(210, 1.17, semilla: s))
    ok(R.veredicto(otra, perfil) == .otra, "una voz aguda y otra garganta (semilla \(s)): «otra»")
    let media = R.huella(voz(160, 1.05, semilla: s))
    ok(R.veredicto(media, perfil) == .otra, "una voz 5 semitonos más alta: «otra»")
    let parecida = R.huella(voz(130, 1.1, semilla: s))
    ok(R.veredicto(parecida, perfil) != .tuya, "una voz parecida pero no igual no pasa como «tuya»")
}
// La voz de Juan por otro micrófono (más agudos, o como teléfono): sigue siendo Juan, nunca «otra».
func inclinar(_ x: [Float], _ a: Float) -> [Float] {
    var y = x; for i in 1..<x.count { y[i] = x[i] - a * x[i - 1] }
    let m = y.map { abs($0) }.max() ?? 1; return y.map { $0 / max(m, 1e-9) * 0.4 }
}
func pasoBajo(_ x: [Float], _ a: Float) -> [Float] {
    var y = x, p: Float = 0; for i in 0..<x.count { p = (1 - a) * x[i] + a * p; y[i] = p }
    let m = y.map { abs($0) }.max() ?? 1; return y.map { $0 / max(m, 1e-9) * 0.4 }
}
for s: UInt32 in [11, 12] {
    let agudos = R.huella(inclinar(voz(115, 1.0, semilla: s), 0.7))
    ok(R.veredicto(agudos, perfil) != .otra, "Juan con un micrófono de más agudos no es «otra» (\(agudos.map { R.distancia($0, perfil) } ?? -1))")
    let tel = R.huella(pasoBajo(inclinar(voz(115, 1.0, semilla: s), 0.9), 0.5))
    ok(R.veredicto(tel, perfil) != .otra, "Juan como por teléfono no es «otra»")
    ok(R.veredicto(R.huella(inclinar(voz(210, 1.17, semilla: s), 0.7)), perfil) == .otra, "otra voz por el mismo micrófono sigue siendo «otra»")
}
ok(R.comparable([Float](repeating: 1, count: 24)).count == 22, "se comparan 22 de 24 (sin c1 ni c2 del promedio)")
ok(R.huella(voz(115, 1.0, semilla: 5, segundos: 0.5)) == nil, "medio segundo no alcanza para una huella")
ok(R.veredicto(nil, perfil) == .poca, "sin huella de la frase: «poca» (no frena)")
ok(R.veredicto(juan[0], nil) == .sinHuella, "sin perfil: «sin_huella» (no frena)")
var vieja = perfil; vieja.version = 0
ok(R.veredicto(juan[0], vieja) == .sinHuella, "un perfil de otra versión no se usa")
ok(R.huella([Float](repeating: 0.001, count: 16000)) == nil, "un segundo de silencio no es voz")

// Dos personas en el mismo turno: lo último que se dijo se juzga también solo.
for s: UInt32 in 21...26 {
    let corta = R.veredicto(R.huella(voz(115, 1.0, semilla: s, segundos: 1.6)), perfil)
    ok(corta != .otra, "un pedazo corto de Juan (semilla \(s)) no sale «otra»: \(corta.rawValue)")
    let ajena = voz(210, 1.17, semilla: s, segundos: 1.8), todo = R.veredicto(R.huella(voz(115, 1.0, semilla: s, segundos: 5) + ajena), perfil)
    ok(R.peor(todo, R.veredicto(R.huella(ajena), perfil)) == .otra, "Juan 5 s y otra persona al final (semilla \(s)): «otra» (el promedio solo decía \(todo.rawValue))")
}
ok(R.peor(.tuya, .poca) == .tuya && R.peor(.tuya, .otra) == .otra && R.peor(.dudosa, .tuya) == .dudosa, "de dos veredictos queda el que más cuida")

// Lo que va al Hub: solo el veredicto y números redondeados, nunca la huella.
let hub = R.paraHub(.tuya, juan[0], perfil)
ok(hub["estado"] as? String == "tuya" && hub["timbre"] == nil && hub["centro"] == nil, "al Hub va el veredicto, sin la huella")
ok(R.paraHub(.sinHuella, nil, nil).count == 1, "sin huella, solo el estado")
ok(R.mandar(.otra, ultimo: .tuya, hace: 1) && !R.mandar(.tuya, ultimo: .tuya, hace: 3) && R.mandar(.tuya, ultimo: .tuya, hace: 25), "se manda si cambia o cada 20 s")
ok(!R.mandar(.sinHuella, ultimo: nil, hace: 100), "sin huella no se manda nada")
ok(R.frases.count == R.frasesHuella && R.frases.allSatisfy { $0.count > 60 }, "3 frases largas para leer")
ok(R.texto(.otra) == "No es tu voz", "los textos")

// Frases que se oyeron cortadas (dichas encima de Alma): cuándo se avisa y cuándo vale lo que sigue.
func frase(_ trozos: [(R.Sonido, Bool, Double)]) -> (avisos: Int, e: R.Encima) {
    var e = R.Encima(), n = 0
    for (s, voz, seg) in trozos { for _ in 0..<Int((seg / 0.05).rounded()) where e.sumar(s, voz: voz, 0.05) { n += 1 } }
    return (n, e)
}
ok(frase([(.limpia, true, 8)]).avisos == 0, "con Alma callada nunca se avisa")
ok(frase([(.encima, true, 0.2)]).avisos == 0, "un ruido corto encima de Alma no cuenta")
ok(frase([(.cola, true, 1)]).avisos == 0, "contestar enseguida (la cola del eco) no cuenta como encima")
ok(frase([(.encima, true, 0.6)]).avisos == 1 && frase([(.encima, true, 5)]).avisos == 1, "lo dicho encima de Alma se avisa una vez")
ok(frase([(.encima, true, 0.2), (.cola, true, 0.3)]).avisos == 1, "lo que empezó encima y siguió en la cola también es cortado")
let larga = frase([(.limpia, true, 11), (.encima, true, 3)])
ok(larga.avisos == 2 && larga.e.largo, "una frase larga se avisa y se dice que fue larga")
ok(!frase([(.encima, true, 3)]).e.largo, "3 segundos no es largo")
let otraFrase = frase([(.encima, true, 3), (.nada, false, 3.1), (.limpia, true, 2)]).e
ok(otraFrase.segundos == 0 && otraFrase.dicho < 2.2, "tras la pausa en que Alma pide repetir, es otra frase")
ok(frase([(.encima, true, 3), (.limpia, false, 1), (.limpia, true, 2)]).e.segundos > 2.9, "una pausa corta no borra lo cortado")
ok(R.conEncima(.tuya, 0, clara: 5) == .tuya && R.conEncima(.poca, 0, clara: 5) == .poca && R.conEncima(.dudosa, 0.2, clara: 5) == .dudosa, "sin nada encima, el veredicto de siempre")
ok(R.conEncima(.tuya, 0.6, clara: 2) == .tuya, "interrumpir un momento y seguir con tu voz clara vale")
ok(R.conEncima(.tuya, 0.6, clara: 0.9) == .cortada && R.conEncima(.tuya, 1.4, clara: 5) == .cortada, "poca voz clara después, o una frase entera encima: cortada")
let clarita = frase([(.encima, true, 0.6), (.limpia, true, 2)]).e
ok(abs(clarita.clara - 2) < 0.06 && R.conEncima(.tuya, clarita.segundos, clara: clarita.clara) == .tuya, "se cuenta lo dicho con Alma callada")
ok(frase([(.limpia, true, 5), (.encima, true, 0.6)]).e.clara == 0, "lo claro de antes no cuenta: tiene que venir después")
ok(R.conEncima(.tuya, 2.5, clara: 5) == .cortada && R.conEncima(.dudosa, 1, clara: 5) == .cortada && R.conEncima(.poca, 0.5, clara: 5) == .cortada, "con mucho encima, o sin voz clara después: cortada")
ok(R.conEncima(.otra, 3, clara: 5) == .otra && R.conEncima(.sinHuella, 3, clara: 5) == .sinHuella, "«otra» sigue siendo «otra» y sin huella no cambia nada")
ok(R.peor(.cortada, .tuya) == .cortada && R.peor(.cortada, .otra) == .otra, "cortada cuida más que tuya y menos que otra")
ok(R.mandar(.cortada, ultimo: .tuya, hace: 1) && R.mandar(.tuya, ultimo: .cortada, hace: 1), "cortada se manda enseguida y tu voz clara la quita enseguida")
ok(!R.mandar(.cortada, ultimo: .otra, hace: 5) && R.mandar(.cortada, ultimo: .otra, hace: 61), "una frase cortada no tapa un «otra» reciente")
ok(R.paraHub(.cortada, nil, perfil).count == 1, "de una frase cortada va solo el estado")

// De qué turno es cada veredicto (las notas pedidas en una llamada)
var tr = R.Tramos()
tr.abrir(1); tr.juzgar(1, .tuya)
let t1 = tr.turno()
ok(t1 == .init(nuevos: [1], previos: []) && tr.de(t1.nuevos) == [.tuya], "el primer turno trae su tramo")
tr.abrir(2)
let t2 = tr.turno()
ok(t2.nuevos == [2] && tr.de(t2.nuevos) == [nil], "otro turno: el veredicto del anterior no cuenta, se espera el suyo")
tr.juzgar(2, .otra)
ok(tr.de(t2.nuevos) == [.otra], "y llega el suyo")
tr.abrir(3)
_ = tr.turno()
tr.abrir(4); tr.juzgar(3, .otra); tr.juzgar(4, .tuya)
let t4 = tr.turno()
ok(t4 == .init(nuevos: [4], previos: [3]) && tr.de(t4.previos) == [.otra], "un tramo que seguía sin veredicto también se mira en el turno siguiente")
let t5 = tr.turno()
ok(t5 == .init(nuevos: [], previos: []), "un turno sin voz nueva no hereda nada")
tr.abrir(5); tr.juzgar(5, .cortada); tr.juzgar(5, .tuya)
ok(tr.de([5]) == [.tuya], "empezó encima de Alma y siguió claro: vale lo último")
tr.abrir(6); tr.limpiar(); tr.abrir(7); tr.juzgar(7, .tuya)
ok(tr.turno() == .init(nuevos: [7], previos: []) && tr.de([5]) == [nil], "otra llamada: lo de antes no cuenta")
var largo = R.Tramos()
for n in 1...500 { largo.abrir(n); largo.juzgar(n, .tuya); if n < 500 { _ = largo.turno() } }
ok(largo.de(largo.turno().nuevos) == [.tuya], "en una llamada larga sigue igual")

// La huella se guarda y se lee igual (JSON en el llavero del aparato).
let datos = try! JSONEncoder().encode(perfil)
ok((try? JSONDecoder().decode(R.Perfil.self, from: datos)) == perfil, "el perfil se guarda y se lee igual")

if fallos > 0 { exit(1) }
print("Todo bien: Voice ID reconoce la voz de la huella y frena solo una voz claramente distinta.")
