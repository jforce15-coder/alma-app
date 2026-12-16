// Pruebas de «Moments te dice qué grabar» (Alma/MomentsConsejoReglas.swift; Moments v3, T6, Juan 16-dic-2026): Alma mira 2
// cuadros por segundo y nunca mientras se graba; de lo visto sale una frase corta de una lista fija, que cabe en la línea de
// la isla; una cada 6 s o más y nunca la misma seguida; la luz y el movimiento salen de una rejilla de números.
//   swiftc Alma/MomentsConsejoReglas.swift Alma/AlmaEnIslaReglas.swift Pruebas/MomentsConsejo/main.swift -o /tmp/momentsconsejo && /tmp/momentsconsejo
// Las corre el robot en cada PR (testflight.yml, «Probar Moments te dice qué grabar»).
import CoreGraphics
import Foundation
#if canImport(AppKit)
import AppKit
#endif

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
func cerca(_ a: Double, _ b: Double, _ e: Double = 0.0001) -> Bool { abs(a - b) < e }
typealias C = MomentsConsejoReglas
typealias A = AlmaEnIslaReglas

// MARK: - 1 · Alma mira 2 cuadros por segundo y nunca mientras se graba

revisa(C.tocaMirar(ahora: 10, ultimo: nil, activo: true, grabando: false), "el primer cuadro se mira")
revisa(!C.tocaMirar(ahora: 10.1, ultimo: 10, activo: true, grabando: false) && C.tocaMirar(ahora: 10.5, ultimo: 10, activo: true, grabando: false), "después, uno cada medio segundo")
revisa(!C.tocaMirar(ahora: 20, ultimo: nil, activo: true, grabando: true) && !C.tocaMirar(ahora: 20, ultimo: 10, activo: true, grabando: true), "mientras se graba no se mira ningún cuadro")
revisa(!C.tocaMirar(ahora: 20, ultimo: nil, activo: false, grabando: false), "sin Alma en la isla a la vista tampoco")
var mirados = 0
var ultimo: Double? = nil
for k in 0 ..< 720 {   // 3 s a 240 cuadros por segundo
    let t = 100 + Double(k) / 240
    if C.tocaMirar(ahora: t, ultimo: ultimo, activo: true, grabando: false) { mirados += 1; ultimo = t }
}
revisa(mirados >= 6 && mirados <= 7, "de 720 cuadros (3 s a 240) se miran 6 o 7; los demás se sueltan")

// MARK: - 2 · La lista fija de frases

let todas = C.Tema.allCases.flatMap { C.frases($0) }
revisa(C.Tema.allCases.allSatisfy { C.frases($0).count >= 2 }, "cada tema trae al menos dos frases (nunca hace falta repetir)")
revisa(Set(todas).count == todas.count, "ninguna frase está dos veces")
revisa(todas.allSatisfy { !$0.isEmpty && $0.count <= C.maxLetras }, "todas son cortas (hasta \(C.maxLetras) letras)")
revisa(todas.allSatisfy { !$0.contains("\n") && !$0.hasSuffix(".") && $0 == $0.trimmingCharacters(in: .whitespaces) }, "una línea, sin punto final ni espacios de sobra")
revisa(todas.allSatisfy { A.linea(titulo: $0) == $0 }, "la isla las muestra tal cual (AlmaEnIslaReglas.linea)")
revisa(C.etiquetasDe.keys.allSatisfy { !C.frases($0).isEmpty } && C.etiquetasDe.values.allSatisfy { !$0.isEmpty }, "cada grupo de etiquetas de Vision tiene su tema")
#if canImport(AppKit)
// En la Mac del PR se mide el ancho de verdad con la letra de la isla (11 pt, seminegrita): cada frase cabe entera a la derecha
// de la cámara, en los iPhone con isla.
let letra = NSFont.systemFont(ofSize: A.Tam.letra, weight: .semibold)
for (ancho, alto, arriba) in [(393.0, 852.0, 59.0), (402.0, 874.0, 62.0), (430.0, 932.0, 59.0)] {
    guard let ap = A.aparato(ancho: CGFloat(ancho), alto: CGFloat(alto), arriba: CGFloat(arriba)) else { revisa(false, "iPhone \(Int(ancho)): tiene isla"); continue }
    var largas: [String] = []
    for f in todas {
        let mide = (f as NSString).size(withAttributes: [.font: letra]).width
        if A.derecha(A.forma(.acompana, ap, texto: mide), ap).ancho < mide { largas.append("\(f) (\(Int(mide.rounded())) pt)") }
    }
    revisa(largas.isEmpty, "iPhone \(Int(ancho)): cada frase cabe entera en la línea de la isla" + (largas.isEmpty ? "" : ": no caben " + largas.joined(separator: ", ")))
}
#endif

// MARK: - 3 · De lo visto a la frase

func visto(_ etiquetas: [String: Double] = [:], personas: Int = 0, luz: Double = 0.5, luzLado: Double = 0, mov: Double = 0, movLado: Double = 0, camara: Bool = false) -> C.Visto {
    C.Visto(etiquetas: etiquetas, personas: personas, luz: luz, luzLado: luzLado, movimiento: mov, movLado: movLado, camaraSeMueve: camara)
}
func primera(_ v: C.Visto) -> String { C.candidatas(v).first ?? "" }

revisa(primera(visto(["candle": 0.8], luz: 0.08)) == "Ve a la llama", "una vela: «Ve a la llama»")
revisa(!C.temas(visto(["candle": 0.8], luz: 0.08)).contains(.pocaLuz), "a la luz de una vela no se pide más luz")
revisa(primera(visto(["candle": 0.1])) != "Ve a la llama", "una etiqueta con poca confianza no cuenta")
revisa(primera(visto(personas: 1)) == "Espera el salto", "alguien quieto: «Espera el salto»")
revisa(primera(visto(["people": 0.9])) == "Espera el salto", "y también si lo dice la etiqueta de Vision")
revisa(primera(visto(personas: 1, mov: 0.1)) == "Graba ya", "alguien que se mueve: «Graba ya»")
revisa(primera(visto(mov: 0.08, movLado: -0.6)) == "A tu izquierda", "algo se mueve a la izquierda: «A tu izquierda»")
revisa(primera(visto(mov: 0.08, movLado: 0.6)) == "A tu derecha", "algo se mueve a la derecha: «A tu derecha»")
revisa(primera(visto(mov: 0.08)) == "Algo se mueve", "algo se mueve al centro: «Algo se mueve»")
revisa(primera(visto(mov: 0.02, movLado: -0.9)) == "Luz de lado", "un movimiento mínimo no cuenta; con la luz pareja: «Luz de lado»")
revisa(primera(visto(personas: 1, mov: 0.8, movLado: -0.7, camara: true)) == "Sostén firme", "si lo que se mueve es la cámara: «Sostén firme» (y no un lado)")
revisa(primera(visto(luz: 0.05)) == "Busca más luz", "casi a oscuras: «Busca más luz»")
revisa(primera(visto(luzLado: 0.4)) == "Linda luz", "con la luz de lado: «Linda luz»")
let porEtiqueta: [(String, String)] = [("dog", "Espera su salto"), ("fountain", "Espera la gota"), ("coffee", "Capta el vapor"), ("flower", "Espera la brisa"), ("sunset_sunrise", "Busca siluetas")]
for (etiqueta, frase) in porEtiqueta {
    revisa(primera(visto([etiqueta: 0.6])) == frase, "Vision ve «\(etiqueta)»: «\(frase)»")
}
let velaYGente: [C.Tema] = Array(C.temas(visto(["candle": 0.9, "people": 0.9], personas: 2, luz: 0.3)).prefix(2))
revisa(velaYGente == [C.Tema.llama, C.Tema.persona], "con vela y gente, primero la llama")
let ultimoTema: C.Tema? = C.temas(visto()).last
let ultimoTemaLleno: C.Tema? = C.temas(visto(["candle": 0.9], personas: 3, luz: 0.01, mov: 1, camara: true)).last
revisa(ultimoTema == C.Tema.nada && ultimoTemaLleno == C.Tema.nada, "lo general va siempre al final")
// Siempre hay de sobra para no repetir.
var pocas = 0
for luz in [0.02, 0.5] { for lado in [0.0, 0.5] { for mov in [0.0, 0.2] { for ml in [-0.8, 0.0, 0.8] { for cam in [false, true] { for p in [0, 2] {
    for et in [[:], ["candle": 0.9], ["dog": 0.9, "water": 0.9, "food": 0.9, "plant": 0.9, "sky": 0.9]] as [[String: Double]] {
        let c = C.candidatas(visto(et, personas: p, luz: luz, luzLado: lado, mov: mov, movLado: ml, camara: cam))
        if c.count <= C.memoria || Set(c).count != c.count { pocas += 1 }
    }
} } } } } }
revisa(pocas == 0, "vea lo que vea, hay más frases que memoria (\(C.memoria)) y ninguna repetida")

// MARK: - 4 · El ritmo: la primera a los 2 s, luego cada 6 s, nunca la misma seguida

let elige1: String? = C.elegir(["a", "b", "c"], dichas: ["a"])
let elige2: String? = C.elegir(["a", "b"], dichas: ["b", "a"])
let elige3: String? = C.elegir(["a"], dichas: ["a"])
let elige4: String? = C.elegir([], dichas: [])
revisa(elige1 == "b" && elige2 == "b", "elegir: la primera que no se dijo hace poco; si todas se dijeron, la que no sea la última")
revisa(elige3 == nil && elige4 == nil, "elegir: sin otra frase, ninguna (nunca la misma seguida)")
var e = C.Estado()
let vela = visto(["candle": 0.8], luz: 0.08)
e = C.paso(e, visto: vela, ahora: 50, grabando: false)
revisa(e.frase == nil && e.desde == 50, "al abrir, Alma mira primero (todavía no dice nada)")
e = C.paso(e, visto: vela, ahora: 51.5, grabando: false)
revisa(e.frase == nil, "antes de \(Int(C.primero)) s no hay consejo")
e = C.paso(e, visto: vela, ahora: 52, grabando: false)
revisa(e.frase == "Ve a la llama" && e.ultima == 52, "a los \(Int(C.primero)) s, el primer consejo")
e = C.paso(e, visto: visto(personas: 1, mov: 0.2), ahora: 57.5, grabando: false)
revisa(e.frase == "Ve a la llama", "antes de \(Int(C.cada)) s el consejo no cambia, aunque cambie la escena")
e = C.paso(e, visto: visto(personas: 1, mov: 0.2), ahora: 58, grabando: false)
revisa(e.frase == "Graba ya", "a los \(Int(C.cada)) s, el consejo de lo que se ve ahora")

// La misma escena mucho rato: nunca la misma seguida ni una de las últimas.
var f = C.Estado()
var dichas: [String] = []
var t = 0.0
while t <= 300 {
    f = C.paso(f, visto: vela, ahora: t, grabando: false)
    if f.ultima == t, let n = f.frase { dichas.append(n) }
    t += 0.5
}
revisa(dichas.count == 50, "en 5 minutos, 50 consejos: el primero a los 2 s y uno cada 6 s (salieron \(dichas.count))")
revisa(zip(dichas, dichas.dropFirst()).allSatisfy { $0 != $1 }, "nunca el mismo consejo seguido")
revisa((0 ..< max(0, dichas.count - C.memoria)).allSatisfy { !dichas[$0 + 1 ... $0 + C.memoria].contains(dichas[$0]) }, "ni uno de los últimos \(C.memoria)")
revisa(Set(dichas).count >= 4 && dichas.contains("Acércate más"), "con la misma escena van rotando las frases de sus temas")
revisa(f.dichas.count == C.memoria, "la memoria tiene tope")

// Grabando, Alma calla; al soltar vuelve a mirar y no repite lo último.
var g = C.paso(C.paso(C.Estado(), visto: vela, ahora: 0, grabando: false), visto: vela, ahora: 2, grabando: false)
let antesDeGrabar = g.frase
g = C.paso(g, visto: vela, ahora: 3, grabando: true)
revisa(antesDeGrabar != nil && g.frase == nil && g.desde == nil && g.ultima == nil, "mientras se graba, Alma calla")
revisa(!C.tocaConsejo(g, ahora: 100), "y callada no le toca aconsejar")
g = C.paso(g, visto: vela, ahora: 8, grabando: false)
g = C.paso(g, visto: vela, ahora: 9.5, grabando: false)
revisa(g.frase == nil, "al soltar, mira otra vez antes de hablar")
g = C.paso(g, visto: vela, ahora: 10, grabando: false)
revisa(g.frase != nil && g.frase != antesDeGrabar, "y vuelve con un consejo que no es el de antes de grabar")
revisa(C.mirar(C.Estado(desde: 100, ultima: 105, dichas: [], frase: "x"), ahora: 5).desde == 5, "si el reloj vuelve atrás, empieza a contar de nuevo")
revisa(C.etiqueta("Graba ya") == "Alma te aconseja: Graba ya", "VoiceOver dice que es un consejo de Alma")

// MARK: - 5 · La luz y el movimiento, de la rejilla

let cols = C.columnas, fils = C.filas
func rejilla(_ valor: (_ columna: Int, _ fila: Int) -> Double) -> [Double] {
    (0 ..< cols * fils).map { valor($0 % cols, $0 / cols) }
}
let pareja = rejilla { _, _ in 0.4 }
let m0 = C.medir(pareja, anterior: nil, columnas: cols, angulo: 90)
revisa(cerca(m0.luz, 0.4) && cerca(m0.luzLado, 0) && m0.movimiento == 0 && !m0.camaraSeMueve, "una pared pareja: su luz, sin lado y sin movimiento")
// Con el teléfono de pie (90°), lo de arriba del cuadro acostado queda a la derecha de la pantalla.
let arribaClaro = rejilla { _, fila in fila < fils / 2 ? 0.6 : 0.2 }
revisa(C.medir(arribaClaro, anterior: nil, columnas: cols, angulo: 90).luzLado > 0.5, "de pie: más luz arriba del cuadro = luz a la derecha de la pantalla")
revisa(cerca(C.medir(arribaClaro, anterior: nil, columnas: cols, angulo: 0).luzLado, 0), "acostado, esa misma luz no viene de un lado")
let derechaClaro = rejilla { columna, _ in columna >= cols / 2 ? 0.6 : 0.2 }
revisa(C.medir(derechaClaro, anterior: nil, columnas: cols, angulo: 0).luzLado > 0.5 && C.medir(derechaClaro, anterior: nil, columnas: cols, angulo: 180).luzLado < -0.5, "acostado: la luz de un lado; con el teléfono al revés, del otro")
let enPantalla: [Double] = [0, 90, 180, 270].map { C.xEnPantalla(x: 0.2, y: 0.9, angulo: $0) }
revisa(cerca(enPantalla[0], 0.2) && cerca(enPantalla[1], 0.1) && cerca(enPantalla[2], 0.8) && cerca(enPantalla[3], 0.9), "dónde cae un punto del cuadro en la pantalla, según el giro")
// Algo se mueve abajo del cuadro acostado: de pie, eso es la izquierda de la pantalla.
let mueveAbajo = rejilla { columna, fila in fila >= fils - 2 && columna >= 4 && columna < 10 ? 0.7 : 0.4 }
let m1 = C.medir(mueveAbajo, anterior: pareja, columnas: cols, angulo: 90)
revisa(cerca(m1.movimiento, 12.0 / Double(cols * fils)) && m1.movLado < -C.movLadoMin && !m1.camaraSeMueve, "se mueven 12 celdas abajo del cuadro: de pie, a la izquierda de la pantalla")
revisa(primera(visto(luz: m1.luz, luzLado: m1.luzLado, mov: m1.movimiento, movLado: m1.movLado, camara: m1.camaraSeMueve)) == "A tu izquierda", "y Alma dice «A tu izquierda»")
revisa(C.medir(mueveAbajo, anterior: pareja, columnas: cols, angulo: 270).movLado > C.movLadoMin, "con el teléfono de cabeza, a la derecha")
// La exposición que se acomoda (todo un poco más claro) no es movimiento.
let masClara = rejilla { _, _ in 0.52 }
revisa(C.medir(masClara, anterior: pareja, columnas: cols, angulo: 90).movimiento == 0, "un cambio parejo de luz no es movimiento")
// Cambia casi todo: es la cámara.
let otra = rejilla { columna, fila in (columna + fila) % 2 == 0 ? 0.75 : 0.1 }
let m2 = C.medir(otra, anterior: pareja, columnas: cols, angulo: 90)
revisa(m2.camaraSeMueve && m2.movimiento > 0.9, "si cambia casi toda la imagen, lo que se mueve es la cámara")
let vacia: C.Medida = C.medir([], anterior: nil, columnas: cols, angulo: 90)
let coja: C.Medida = C.medir([0.1, 0.2, 0.3], anterior: nil, columnas: 2, angulo: 90)
let sinPareja: C.Medida = C.medir(pareja, anterior: [0.1], columnas: cols, angulo: 90)
revisa(vacia == C.Medida() && coja == C.Medida() && sinPareja.movimiento == 0, "una rejilla rara no rompe nada")
let giros: [Double] = [0, 90, 180, 270, -90, 450, Double.nan]
let orientaciones: [UInt32] = [1, 6, 3, 8, 8, 6, 6]
revisa(giros.map { C.orientacion($0) } == orientaciones, "la orientación para Vision sigue el giro (de pie: 6)")
revisa(C.columnas * C.filas <= 256 && C.muestras >= 4, "la rejilla es chica: solo números, nunca el cuadro")

if fallos > 0 { print("\(fallos) fallaron"); exit(1) }
print("Todo bien")
