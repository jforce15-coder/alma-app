import Foundation

// Pruebas de MiVozReglas (Mi voz: la primera grabación guiada). Señales sintéticas, sin micrófono ni iOS: una «voz» (un tono
// con sus armónicos y sílabas) sobre ruido de fondo, con el pico y el ruido que se piden. Los umbrales son los del Mini
// estudio del Hub (js/estudio-calidad.js): estas mismas señales dan allá el mismo semáforo.
var fallos = 0
func ok(_ c: Bool, _ m: String) { if c { print("✓ " + m) } else { print("::error::" + m); fallos += 1 } }
typealias R = MiVozReglas

/// Números al azar que se repiten (la misma semilla da la misma señal en cada corrida).
struct Azar {
    var s: UInt32
    mutating func u() -> Double { s = 1664525 &* s &+ 1013904223; return Double(s) / 4294967296.0 }
}

/// Una señal: `inicio` s de silencio, `habla` s de voz con su `pico` (dBFS; nil = sin voz) y `fin` s de silencio, sobre ruido
/// de fondo de `ruido` dBFS. `hueco`: (desde, cuánto) un silencio dentro de la voz. `golpe`: (desde, cuánto, dBFS) un ruido.
func senal(hz: Double = 16000, inicio: Double = 0.5, habla: Double = 4, fin: Double = 0.6, pico: Double? = nil, ruido: Double = -70,
           semilla: UInt32 = 1, hueco: (Double, Double)? = nil, golpe: (Double, Double, Double)? = nil, dc: Double = 0,
           satura: Double = 0) -> [Float] {
    let n = Int(((inicio + habla + fin) * hz).rounded()), i0 = Int((inicio * hz).rounded()), nv = Int((habla * hz).rounded())
    var x = [Double](repeating: 0, count: n)
    if let pico {
        var v = [Double](repeating: 0, count: nv), mx = 0.0
        for i in 0..<nv {
            let t = Double(i) / hz, env = 0.6 + 0.4 * abs(sin(2 * Double.pi * 2.5 * t))
            v[i] = env * (0.6 * sin(2 * Double.pi * 180 * t) + 0.3 * sin(2 * Double.pi * 360 * t) + 0.1 * sin(2 * Double.pi * 540 * t))
            mx = max(mx, abs(v[i]))
        }
        let a = pow(10, pico / 20) / mx
        for i in 0..<nv {
            let t = Double(i) / hz
            if let h = hueco, t >= h.0, t < h.0 + h.1 { continue }
            x[i0 + i] = v[i] * a
        }
    }
    var r = Azar(s: semilla)
    let amp = pow(10, ruido / 20) * 3.0.squareRoot()
    for i in 0..<n { x[i] += amp * (2 * r.u() - 1) }
    if let g = golpe {
        let g0 = Int((g.0 * hz).rounded()), g1 = min(n, g0 + Int((g.1 * hz).rounded())), ga = pow(10, g.2 / 20) * 3.0.squareRoot()
        for i in g0..<g1 { x[i] += ga * (2 * r.u() - 1) }
    }
    if dc != 0 { for i in 0..<n { x[i] += dc } }
    if satura > 0 { for i in 0..<n { x[i] = max(-1, min(1, x[i] * satura)) } }
    return x.map { Float($0) }
}

func claves(_ r: R.Revision) -> [String] { r.problemas.map { ($0.nivel == .rojo ? "r:" : "a:") + $0.clave } }
func cerca(_ a: Double, _ b: Double, _ margen: Double = 0.5) -> Bool { abs(a - b) <= margen }

// MARK: - Una toma: lo que sirve y lo que no

let buena = R.analizarToma(senal(pico: -9, semilla: 11), hz: 16000, ruidoSala: -70, esperado: 4.5)
ok(buena.estado == .verde && buena.problemas.isEmpty, "una toma limpia sale en verde, sin nada que corregir")
ok(cerca(buena.m.pico, -9) && cerca(buena.m.ruido, -70, 1) && cerca(buena.m.snr, 55, 1.5), "mide el pico (−9), el ruido (−70) y cuánto pasa la voz al ruido (55 dB)")
ok(cerca(buena.m.voz, 4, 0.05) && cerca(buena.m.inicio, 0.5, 0.03) && cerca(buena.m.fin, 0.6, 0.03) && cerca(buena.m.dur, 5.1, 0.01), "mide la voz (4 s), el silencio de antes (0,5 s) y el de después (0,6 s)")
let buena48 = R.analizarToma(senal(hz: 48000, pico: -9, semilla: 12), hz: 48000, ruidoSala: -70, esperado: 4.5)
ok(buena48.estado == .verde && cerca(buena48.m.voz, 4, 0.05), "a 48 kHz (el micrófono del iPhone) sale igual")

let saturada = R.analizarToma(senal(pico: -3, semilla: 13, satura: 2.2), hz: 16000, esperado: 4.5)
ok(saturada.estado == .rojo && claves(saturada) == ["r:recorte"] && saturada.m.recortes > 0, "una toma saturada sale en rojo")
let casi = R.analizarToma(senal(pico: -0.5, semilla: 14), hz: 16000, esperado: 4.5)
ok(casi.estado == .amarillo && claves(casi) == ["a:casi"], "muy cerca del tope, sin saturar: amarillo")
let muyBaja = R.analizarToma(senal(pico: -30, ruido: -80, semilla: 15), hz: 16000, esperado: 4.5)
ok(muyBaja.estado == .rojo && claves(muyBaja) == ["r:bajo"], "muy baja (pico −30): rojo")
let pocoBaja = R.analizarToma(senal(pico: -22, ruido: -80, semilla: 16), hz: 16000, esperado: 4.5)
ok(pocoBaja.estado == .amarillo && claves(pocoBaja) == ["a:bajo"], "un poco baja (pico −22): amarillo")
let muchoRuido = R.analizarToma(senal(pico: -9, ruido: -38, semilla: 17), hz: 16000, esperado: 4.5)
ok(muchoRuido.estado == .rojo && claves(muchoRuido) == ["r:snr"], "mucho ruido junto a la voz (23 dB): rojo")
let algoRuido = R.analizarToma(senal(pico: -9, ruido: -46, semilla: 18), hz: 16000, esperado: 4.5)
ok(algoRuido.estado == .amarillo && claves(algoRuido) == ["a:snr"], "algo de ruido (31 dB): amarillo")
let pronto = R.analizarToma(senal(inicio: 0.1, pico: -9, semilla: 19), hz: 16000, esperado: 4.5)
ok(pronto.estado == .amarillo && claves(pronto) == ["a:inicio"], "empezar a hablar muy pronto: amarillo")
let paroPronto = R.analizarToma(senal(fin: 0.1, pico: -9, semilla: 20), hz: 16000, esperado: 4.5)
ok(paroPronto.estado == .amarillo && claves(paroPronto) == ["a:fin"], "parar muy pronto: amarillo")
let sinVoz = R.analizarToma(senal(semilla: 21), hz: 16000, esperado: 4.5)
ok(sinVoz.estado == .rojo && claves(sinVoz) == ["r:sinvoz"], "solo el ruido del cuarto: no hay voz, rojo")
let cortaRoja = R.analizarToma(senal(habla: 2, pico: -9, semilla: 22), hz: 16000, esperado: 6)
ok(cortaRoja.estado == .rojo && claves(cortaRoja) == ["r:corta"], "2 s de una frase de 6: faltó texto, rojo")
let cortaAmarilla = R.analizarToma(senal(habla: 3.5, pico: -9, semilla: 23), hz: 16000, esperado: 6)
ok(cortaAmarilla.estado == .amarillo && claves(cortaAmarilla) == ["a:corta"], "3,5 s de una frase de 6: amarillo")
let larga = R.analizarToma(senal(habla: 11, pico: -9, semilla: 24), hz: 16000, esperado: 3)
ok(larga.estado == .amarillo && claves(larga) == ["a:larga"], "11 s para una frase de 3: se repitió algo, amarillo")
let hueco = R.analizarToma(senal(habla: 10, pico: -9, semilla: 25, hueco: (2, 6)), hz: 16000, esperado: 4)
ok(hueco.estado == .amarillo && claves(hueco) == ["a:hueco"] && cerca(hueco.m.silencioMax, 6, 0.1), "un silencio de 6 s en medio: amarillo")
let pausa = R.analizarToma(senal(habla: 5, pico: -9, semilla: 28, hueco: (2, 0.5)), hz: 16000, esperado: 4.5)
ok(pausa.estado == .verde, "una pausa corta entre palabras no es un problema")
let ruidoNuevo = R.analizarToma(senal(pico: -9, ruido: -55, semilla: 26), hz: 16000, ruidoSala: -70, esperado: 4.5)
ok(ruidoNuevo.estado == .amarillo && claves(ruidoNuevo) == ["a:ruidonuevo"], "un ruido que no estaba en el silencio del cuarto: amarillo")
let mismoRuido = R.analizarToma(senal(pico: -9, ruido: -55, semilla: 26), hz: 16000, ruidoSala: -52, esperado: 4.5)
ok(mismoRuido.estado == .verde, "el mismo ruido que ya tenía el cuarto no cuenta como ruido nuevo")
let conDC = R.analizarToma(senal(pico: -3, semilla: 27, dc: 0.025), hz: 16000, esperado: 4.5)
ok(claves(conDC).contains("a:dc"), "una señal desbalanceada se avisa")
ok(R.analizarToma([], hz: 16000).estado == .rojo && R.analizarToma([Float](repeating: 0, count: 100), hz: 0).estado == .rojo, "una toma vacía (o sin frecuencia) sale en rojo y no se cae")
ok(buena.problemas.isEmpty && [saturada, muyBaja, muchoRuido, pronto, cortaRoja].allSatisfy { r in r.problemas.allSatisfy { !$0.texto.isEmpty && !$0.arreglo.isEmpty } },
   "cada problema dice qué pasó y cómo corregirlo")

// MARK: - El tono de sala (el silencio del cuarto)

let salaBuena = R.analizarSala(senal(inicio: 10, habla: 0, fin: 0, ruido: -68, semilla: 31), hz: 16000)
ok(salaBuena.estado == .verde && cerca(salaBuena.m.ruido, -68), "un cuarto callado (−68): verde")
let salaRegular = R.analizarSala(senal(inicio: 10, habla: 0, fin: 0, ruido: -55, semilla: 32), hz: 16000)
ok(salaRegular.estado == .amarillo && claves(salaRegular) == ["a:ruido"], "un cuarto con algo de ruido (−55): amarillo")
let salaMala = R.analizarSala(senal(inicio: 10, habla: 0, fin: 0, ruido: -45, semilla: 33), hz: 16000)
ok(salaMala.estado == .rojo && claves(salaMala) == ["r:ruido"], "un cuarto ruidoso (−45): rojo")
let salaCorta = R.analizarSala(senal(inicio: 5, habla: 0, fin: 0, ruido: -68, semilla: 34), hz: 16000)
ok(salaCorta.estado == .rojo && claves(salaCorta) == ["r:corta"], "5 s de silencio no alcanzan: rojo")
let salaGolpe = R.analizarSala(senal(inicio: 10, habla: 0, fin: 0, ruido: -68, semilla: 35, golpe: (4, 0.5, -35)), hz: 16000)
ok(salaGolpe.estado == .amarillo && claves(salaGolpe) == ["a:golpe"], "un golpe durante el silencio: amarillo")
let salaVoz = R.analizarSala(senal(inicio: 4, habla: 2, fin: 4, pico: -6, ruido: -68, semilla: 36), hz: 16000)
ok(salaVoz.estado == .amarillo && claves(salaVoz) == ["a:golpe", "a:voz"], "hablar durante el silencio: amarillo")

// MARK: - El medidor en vivo y la toma que se para sola

let picos: [Double] = [-2, -4, -9, -18, -25]
let zonas: [R.Semaforo] = [.rojo, .amarillo, .verde, .verde, .amarillo]
ok(picos.map { R.zona($0) } == zonas, "las zonas del medidor: rojo arriba de −3, verde de −18 a −6")
let llenos: [Double] = [-60, 0, -30, -200, 3]
let barras: [Double] = [0, 1, 0.5, 0, 1]
ok(llenos.map { R.barra($0) } == barras, "la barra del medidor va de −60 a 0")

let niveles: [Double] = [-70, -2, -5, -9, -30]
let palabras: [String] = ["Silencio.", "Muy fuerte: aléjate un poco.", "Un poco fuerte.", "Buen nivel.", "Un poco bajo: acércate al micrófono."]
ok(niveles.map { R.textoNivel($0) } == palabras, "el nivel también se dice con palabras")

/// Pasa por ParaSola trozos de 1/8 de segundo: (segundos, dB). Devuelve en qué segundo paró (nil: no paró).
func parar(_ trozos: [(Double, Double)], sala: Double? = -68) -> Double? {
    var p = R.ParaSola(ruidoSala: sala), t = 0.0
    for (dura, nivel) in trozos {
        for _ in 0..<Int((dura * 8).rounded()) {
            t += 0.125
            if p.sumar(db: nivel, dt: 0.125) { return t }
        }
    }
    return nil
}
ok(parar([(0.5, -68), (4, -20), (3, -68)]) == 6, "después de leer, 1,4 s callado y la toma se para sola")
ok(parar([(0.5, -68), (2, -20), (0.75, -68), (2, -20), (1, -68)]) == nil, "una pausa de 0,75 s entre palabras no la para")
ok(parar([(20, -68)]) == nil, "sin voz no se para antes del tope")
ok(parar([(40, -68)]) == 30, "al llegar al tope de 30 s se para aunque nadie hable")
ok(parar([(1, -68), (0.25, -20), (5, -68)]) == nil, "un ruido corto (0,25 s) no cuenta como haber leído")
let suave: [(Double, Double)] = [(0.5, -60), (4, -35), (3, -60)]
ok(parar(suave, sala: -45) == nil, "una voz suave en un cuarto ruidoso no se distingue del ruido")
ok(parar(suave, sala: -58) == 6, "la misma voz en un cuarto callado sí cuenta")
var espera = R.ParaSola(ruidoSala: nil)
ok(!espera.puedeLeer, "al empezar todavía no dice «Lee ahora»")
for _ in 0..<5 { _ = espera.sumar(db: -70, dt: 0.125) }
ok(espera.puedeLeer, "pasados 0,6 s dice «Lee ahora»")

// MARK: - El guion

ok(R.frases.count == 5, "la primera grabación son 5 frases")
func sinDatos(_ f: String) -> Bool { !f.contains("@") && !f.unicodeScalars.contains { (48...57).contains($0.value) } }
ok(R.frases.allSatisfy { $0.count >= 40 && $0.count <= 100 }, "frases de una línea")
ok(R.frases.allSatisfy(sinDatos) && !sinDatos("Llama al 5550100"), "sin números ni datos de nadie")
ok(Set(R.frases).count == R.frases.count, "ninguna frase se repite")
ok(R.frases.allSatisfy { R.esperado($0) >= 3 && R.esperado($0) <= 7 }, "cada frase tiene los segundos que debería durar")
ok(R.esperado("Sí") == 2, "lo esperado nunca baja de 2 s")

// MARK: - El Archivo de voz

func id(_ n: Int) -> String { String(format: "00000000-0000-4000-8000-%012d", n) }
func toma(_ n: Int, frase: Int, _ e: R.Semaforo, voz: Double = 4, guion: String = R.guionPrimera) -> R.Toma {
    R.Toma(id: id(n), guion: guion, frase: frase, cuando: Date(timeIntervalSince1970: 1_800_000_000 + Double(n)), estado: e, voz: voz, dur: voz + 1.1, hz: 48000, pico: -9, snr: 55)
}
let luces: [R.Semaforo] = [.verde, .amarillo, .rojo]
ok(luces.sorted() == [.rojo, .amarillo, .verde] && R.Semaforo.amarillo >= .amarillo, "el orden del semáforo: rojo, amarillo, verde")
ok(R.entra(.verde) && R.entra(.amarillo) && !R.entra(.rojo), "verde y amarillo entran al archivo; rojo no")

var a = R.Archivo()
let primera = R.guionPrimera
ok(R.resumen(a) == "Tu Archivo de voz está vacío.", "un archivo vacío lo dice")
ok(R.segundosLimpios(a) == 0 && R.siguiente(a, guion: primera, de: 5) == 0, "un archivo vacío: nada guardado y toca la frase 1")
let g1 = R.poner(toma(1, frase: 0, .verde), en: &a)
ok(g1 == .nueva && a.tomas.count == 1, "una toma verde entra")
let g2 = R.poner(toma(2, frase: 1, .rojo), en: &a)
ok(g2 == .noEntra && a.tomas.count == 1, "una toma roja no entra")
let g3 = R.poner(toma(3, frase: 1, .amarillo, voz: 3), en: &a)
ok(g3 == .nueva, "una toma amarilla entra")
ok(R.segundosLimpios(a) == 4 && R.segundosPorMejorar(a) == 3, "segundos limpios: solo la voz de las verdes; las amarillas se cuentan aparte")
ok(R.resumen(a) == "4 s limpios guardados · 3 s que sirven, pero se pueden mejorar", "el resumen dice las dos cuentas")
let g4 = R.poner(toma(4, frase: 1, .verde, voz: 5), en: &a)
ok(g4 == .reemplaza(id(3)) && a.tomas.count == 2, "repetir una frase y que salga mejor reemplaza a la anterior")
ok(R.toma(a, guion: primera, frase: 1)?.id == id(4), "en el archivo queda la nueva")
let g5 = R.poner(toma(5, frase: 1, .amarillo), en: &a)
ok(g5 == .quedaAnterior, "repetirla y que salga peor deja la anterior")
ok(R.toma(a, guion: primera, frase: 1)?.id == id(4), "la anterior sigue en el archivo")
let g6 = R.poner(toma(6, frase: 1, .verde, voz: 6), en: &a)
ok(g6 == .reemplaza(id(4)), "con el mismo semáforo se queda la más nueva")
ok(R.segundosLimpios(a) == 10, "los segundos limpios cambian con la toma que quedó")
ok(R.resumen(a) == "10 s limpios guardados", "sin amarillas, el resumen solo dice los limpios")
let g7 = R.poner(toma(7, frase: 1, .verde, guion: "otro"), en: &a)
ok(g7 == .nueva && a.tomas.count == 3, "la misma frase de otro guion es otra toma")
ok(R.hechas(a, guion: primera, de: 5) == 2 && R.siguiente(a, guion: primera, de: 5) == 2, "van 2 de 5 y toca la frase 3")
var mala = toma(8, frase: 3, .verde)
mala.id = "../../Documents/otra"
let g8 = R.poner(mala, en: &a)
ok(g8 == .noEntra && !R.idValido(mala.id), "el nombre del audio nunca puede ser una ruta")
ok(R.idValido(id(1)) && R.idValido(UUID().uuidString) && !R.idValido(""), "el nombre del audio es un UUID")
let q1 = R.quitar(id(1), de: &a), q2 = R.quitar(id(1), de: &a)
ok(q1 && !q2 && a.tomas.count == 2, "borrar una toma la saca del archivo (una sola vez)")
ok(R.siguiente(a, guion: primera, de: 5) == 0, "y esa frase vuelve a tocar")
for i in 0..<5 { _ = R.poner(toma(20 + i, frase: i, .verde), en: &a) }
ok(R.siguiente(a, guion: primera, de: 5) == nil && R.hechas(a, guion: primera, de: 5) == 5, "con las 5 frases guardadas, la primera grabación está completa")

var lleno = R.Archivo()
for i in 0..<R.topeTomas { _ = R.poner(toma(100 + i, frase: i, .verde), en: &lleno) }
let l1 = R.poner(toma(999, frase: 999, .verde), en: &lleno)
ok(l1 == .lleno && lleno.tomas.count == R.topeTomas, "el archivo tiene tope: lleno, no entra otra")
let l2 = R.poner(toma(998, frase: 0, .verde), en: &lleno)
ok(l2 == .reemplaza(id(100)), "lleno, repetir una frase todavía la reemplaza")

// Lo que se le dice de la toma: «Guardada» solo si entró.
let guardados: [R.Guardado] = [.nueva, .reemplaza(id(1)), .quedaAnterior, .noEntra, .lleno]
ok(guardados.map(\.entro) == [true, true, false, false, false] && R.Guardado.reemplaza(id(1)).anterior == id(1) && R.Guardado.nueva.anterior == nil, "solo una toma nueva o que reemplaza quedó en el archivo")
ok(guardados.allSatisfy { R.textoGuardado($0).hasPrefix("Guardada") == $0.entro } && !R.textoGuardado(nil).hasPrefix("Guardada"), "«Guardada» se dice solo cuando la toma quedó en el archivo")
ok(Set(guardados.map { R.textoGuardado($0) } + [R.textoGuardado(nil)]).count == 6, "cada caso tiene su texto")

// El índice y la carpeta dicen lo mismo.
var b = R.Archivo()
_ = R.poner(toma(1, frase: 0, .verde), en: &b); _ = R.poner(toma(2, frase: 1, .verde), en: &b)
let c = R.conciliar(b, archivos: [id(1) + ".wav", id(9) + ".wav", "indice.json"])
ok(c.archivo.tomas.map(\.id) == [id(1)], "una toma sin su audio sale del índice")
ok(c.sobran == [id(9) + ".wav"], "un audio que no está en el índice sobra (y el índice nunca se borra)")
var d = b; d.tomas[0].id = "x/../y"
ok(R.conciliar(d, archivos: ["x/../y.wav", id(2) + ".wav"]).archivo.tomas.map(\.id) == [id(2)], "un índice con una ruta en vez de un UUID no se sigue")
if let datos = try? JSONEncoder().encode(b), let vuelta = try? JSONDecoder().decode(R.Archivo.self, from: datos) {
    ok(vuelta == b, "el índice se guarda y se lee igual")
    let texto = String(data: datos, encoding: .utf8) ?? ""
    ok(!R.frases.contains { texto.contains($0) }, "en el índice no va el texto de las frases")
} else { ok(false, "el índice se guarda y se lee igual") }

let segundos: [Double] = [42.4, 65, 0]
ok(segundos.map { R.textoSegundos($0) } == ["42 s", "1 min 5 s", "0 s"], "los segundos se leen fácil")
ok(R.linea(toma(1, frase: 1, .verde)) == "Frase 2 · Verde · sirve · 4 s", "cada toma del archivo se lee en una línea")
let numeros: [String] = [R.num(-12.34), R.num(-12.0), R.num(35.4, 0), R.num(-0.01)]
ok(numeros == ["−12,3", "−12", "35", "0"], "los números se escriben con coma y sin ceros de más")
ok(Set(luces.map { R.titulo($0) }).count == 3 && luces.allSatisfy { !R.titulo($0).isEmpty }, "el semáforo también se dice con palabras")

// MARK: - El audio que se guarda (WAV de 24 bit, mono, sin compresión)

let w = [UInt8](R.wav24([0, 1, -1, 0.5, -0.5], hz: 48000))
ok(w.count == 44 + 5 * 3, "el WAV pesa 44 bytes de cabecera y 3 por muestra")
ok(String(bytes: w[0..<4], encoding: .ascii) == "RIFF" && String(bytes: w[8..<16], encoding: .ascii) == "WAVEfmt " && String(bytes: w[36..<40], encoding: .ascii) == "data", "la cabecera es de un WAV")
ok(Array(w[20..<44]) == [1, 0, 1, 0, 128, 187, 0, 0, 128, 50, 2, 0, 3, 0, 24, 0, 100, 97, 116, 97, 15, 0, 0, 0], "PCM, mono, 48 kHz, 24 bit")
ok(Array(w[44...]) == [0, 0, 0, 255, 255, 127, 0, 0, 128, 0, 0, 64, 0, 0, 192], "las muestras se guardan tal cual (0, 1, −1, 0,5, −0,5)")
ok([UInt8](R.wav24([2, -3, .nan], hz: 48000))[44...].elementsEqual([255, 255, 127, 0, 0, 128, 0, 0, 0]), "lo que se sale de −1 a 1 se topa y un valor roto queda en silencio")
ok(R.wav24([], hz: 48000).count == 44, "una toma vacía es solo la cabecera")

// MARK: - Borrar: «Listo» solo cuando ya no está en el aparato

ok(R.textoBorrada(audioFuera: true, listaAlDia: true) == "Listo: borré esa toma de este aparato.", "borrar una toma: «Listo» con el audio fuera y la lista al día")
ok(!R.textoBorrada(audioFuera: false, listaAlDia: false).contains("Listo") && R.textoBorrada(audioFuera: false, listaAlDia: false).contains("sigue en este aparato"),
   "si el audio sigue en el aparato, no dice «Listo»: dice que sigue ahí")
ok(!R.textoBorrada(audioFuera: false, listaAlDia: true).contains("Listo"), "con el audio todavía ahí nunca dice «Listo»")
ok(!R.textoBorrada(audioFuera: true, listaAlDia: false).contains("Listo") && R.textoBorrada(audioFuera: true, listaAlDia: false).contains("lista"),
   "si el audio se fue pero la lista no se guardó, lo dice")
ok(R.textoBorradoTodo(true) == "Listo: borré tu Archivo de voz de este aparato.", "borrar todo: «Listo» cuando la carpeta ya no está")
ok(!R.textoBorradoTodo(false).contains("Listo") && R.textoBorradoTodo(false).contains("sigue en este aparato"), "si la carpeta sigue ahí, lo dice")

if fallos > 0 { print("::error::Mi voz: \(fallos) pruebas fallaron"); exit(1) }
print("Mi voz: todo bien")
