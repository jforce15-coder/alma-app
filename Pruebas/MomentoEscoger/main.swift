// Pruebas de escoger el Moment, mágico (Moments v3, T4; Juan, 16-dic-2026: «tiene que verse mágico… Tiene que intervenir Alma
// y los cuatro fantásticos»): lo que Alma dice desde la isla cabe entero en una línea de su isla (Alma/AlmaEnIslaReglas.swift,
// Hub Decisión 059: crece poco hacia los lados) y un recorrido completo del dedo (Moments/MomentsReglas.swift: tics, línea y brillo).
//   swiftc Alma/AlmaEnIslaReglas.swift Moments/MomentsReglas.swift Pruebas/MomentoEscoger/main.swift -o /tmp/momento-escoger && /tmp/momento-escoger
// Las corre el robot en cada PR (testflight.yml, «Probar escoger el Moment»).
import CoreGraphics
import Foundation
#if canImport(CoreText)
import CoreText
#endif

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
typealias A = AlmaEnIslaReglas
typealias M = MomentsReglas

/// Lo que mide una línea con la letra de la isla (11 pt), en puntos. Se mide en negrita, un poco más ancha que la seminegrita
/// con que se pinta: si así cabe, cabe. nil donde no hay con qué medir (fuera de una Mac).
func mide(_ s: String) -> CGFloat? {
    #if canImport(CoreText)
    guard let base = CTFontCreateUIFontForLanguage(.system, A.Tam.letra, nil) else { return nil }
    let letra = CTFontCreateCopyWithSymbolicTraits(base, A.Tam.letra, nil, .traitBold, .traitBold) ?? base
    let texto = NSAttributedString(string: s, attributes: [NSAttributedString.Key(kCTFontAttributeName as String): letra])
    return CGFloat(CTLineGetTypographicBounds(CTLineCreateWithAttributedString(texto as CFAttributedString), nil, nil, nil))
    #else
    return nil
    #endif
}

let fases: [M.FaseAlma] = [.reposo, .detenido, .soltado]

// 1 · la línea de Alma cabe entera en su isla (nunca cortada con «…»)
let telefonos = [(393.0, 852.0, 59.0), (402.0, 874.0, 62.0), (430.0, 932.0, 59.0), (440.0, 956.0, 62.0)].compactMap {
    A.aparato(ancho: CGFloat($0.0), alto: CGFloat($0.1), arriba: CGFloat($0.2))
}
let tabletas = [(820.0, 1180.0, 24.0), (1180.0, 820.0, 24.0), (1024.0, 1366.0, 24.0)].compactMap {
    A.aparato(ancho: CGFloat($0.0), alto: CGFloat($0.1), arriba: CGFloat($0.2))
}
revisa(telefonos.count == 4 && telefonos.allSatisfy { !$0.ipad } && tabletas.count == 3 && tabletas.allSatisfy { $0.ipad }, "los aparatos con isla: cuatro iPhone y tres iPad")
#if os(macOS)
revisa(mide("Mira…") != nil, "en la Mac del PR la línea se mide de verdad")
#endif
if let ancho = mide("Mira…") {
    revisa(ancho > 12 && ancho < 70, "la medida es de verdad (ni cero ni enorme): «Mira…» mide \(ancho) pt")
    for f in fases {
        let corta = M.lineaAlma(f, ancha: false), larga = M.lineaAlma(f, ancha: true)
        let c = mide(corta) ?? 9999, l = mide(larga) ?? 9999
        revisa(telefonos.allSatisfy { A.cabe(texto: c, $0) }, "iPhone: «\(corta)» (\(c) pt) cabe entera en la isla")
        revisa(tabletas.allSatisfy { A.cabe(texto: l, $0) }, "iPad: «\(larga)» (\(l) pt) cabe entera en la isla")
    }
} else {
    print("· aquí no hay con qué medir la letra: lo mide la Mac del PR")
}
for f in fases {
    for ancha in [false, true] {
        let l = M.lineaAlma(f, ancha: ancha)
        revisa(A.linea(titulo: l) == l, "«\(l)» pasa tal cual por la línea de la isla (una sola línea, sin tope)")
    }
}
revisa(Set(fases.map { M.lineaAlma($0, ancha: false) }).count == 3 && Set(fases.map { M.lineaAlma($0, ancha: true) }).count == 3, "cada momento tiene su línea: el dedo ve el cambio")

// 2 · un recorrido completo: el dedo toma el tramo, lo arrastra un segundo de la toma y lo suelta
var ancla = 1.9, antes = 1.9, tics = 0, brillos: [Double] = []
revisa(M.lineaAlma(.reposo, ancha: true) == "Escoge tu Moment" && M.brilloAlma(.reposo) == 0, "antes de tocar: Alma acompaña, tranquila")
revisa(M.brilloAlma(.detenido) > 0, "al tomar el tramo, Alma ya brilla un poco")
for k in 1 ... 60 {
    // Un aviso del dedo cada 1/60 s: primero despacio, luego rápido.
    let paso = k <= 30 ? 0.005 : 0.0283
    let ahora = antes + paso
    let r = M.ticks(antes: ancla, despues: ahora)
    tics += r.cuantos
    ancla = r.ancla
    brillos.append(M.brilloAlma(.detenido, velocidad: M.velocidadTramo(antes: antes, despues: ahora, segundos: 1.0 / 60)))
    antes = ahora
}
revisa(tics == 9, "un segundo de la toma arrastrado (de 1,9 a 2,9): nueve décimas cruzadas, nueve tics")
revisa(brillos[10] < brillos[45] && brillos[45] > 0.6 && brillos[10] < 0.5, "arrastrando despacio Alma brilla poco; rápido, mucho")
revisa(brillos.allSatisfy { $0 >= M.brilloQuieto && $0 <= 1 }, "mientras el dedo tiene el tiempo, el brillo va de su base a 1")
revisa(M.lineaAlma(.soltado, ancha: false) == "Mira…" && M.brilloAlma(.soltado) > M.brilloAlma(.reposo), "al soltar: «Mira…» y un destello")

if fallos > 0 { print("\(fallos) fallaron"); exit(1) }
print("Todo bien")
