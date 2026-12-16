// Pruebas de Alma en la isla (Alma/AlmaEnIslaReglas.swift; Hub Decisión 059): escucha pequeñita, acompaña un poco más
// ancha, siempre de una línea, la roca nunca encima de la cámara y los mismos números que la isla del Hub.
//   swiftc Alma/AlmaEnIslaReglas.swift Pruebas/AlmaEnIsla/main.swift -o /tmp/almaenisla && /tmp/almaenisla
// Las corre el robot en cada PR (testflight.yml, «Probar Alma en la isla»).
import CoreGraphics
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
typealias A = AlmaEnIslaReglas
func cerca(_ a: CGFloat, _ b: CGFloat) -> Bool { abs(a - b) < 0.01 }

// 1 · dónde vive (la misma regla que AlmaIslaReglas.aparato)
let tel = A.aparato(ancho: 393, alto: 852, arriba: 59), pro = A.aparato(ancho: 402, alto: 874, arriba: 62)
revisa(tel != nil && tel!.ipad == false && cerca(tel!.isla.minX, 133.5) && tel!.isla.minY == 11, "iPhone 15: la isla de 126 pt al centro, 11 pt abajo")
revisa(pro != nil && pro!.isla.minY == 14, "iPhone Pro de zona 62: la isla 14 pt abajo")
revisa(A.aparato(ancho: 390, alto: 844, arriba: 47) == nil, "iPhone con muesca: sin isla (la roca de siempre)")
revisa(A.aparato(ancho: 852, alto: 393, arriba: 0) == nil, "iPhone acostado: sin isla")
let padH = A.aparato(ancho: 1180, alto: 820, arriba: 24), padV = A.aparato(ancho: 820, alto: 1180, arriba: 24)
revisa(padH?.ipad == true && padV?.ipad == true && padH!.isla.width == 64 && padH!.isla.height == 18 && padH!.isla.minY == 3, "iPad: la isla propia de 64 × 18 al centro de la barra de estado")

// 1b · lo que Alma dice por su cuenta cabe entero (nunca cortado)
revisa(A.cabe(texto: 62, tel!) && A.cabe(texto: 91, tel!) && !A.cabe(texto: 93, tel!) && !A.cabe(texto: 140, tel!), "iPhone: en acompaña cabe una línea de hasta 92 pt (la isla crece poco)")
revisa(A.cabe(texto: 91, pro!) && !A.cabe(texto: 93, pro!), "igual en el iPhone Pro")
revisa(A.cabe(texto: 120, padH!) && A.cabe(texto: 203, padV!) && !A.cabe(texto: 206, padH!), "iPad: hasta 204 pt")
revisa(!A.cabe(texto: .nan, tel!) && !A.cabe(texto: -1, tel!) && A.cabe(texto: 0, tel!), "una medida rota no cabe")

// 2 · cuándo y de qué tamaño
revisa(A.modo(enInicio: true, propia: true, conferencia: true, llamada: true, pantallaLlamada: false) == nil, "en el inicio no: la pinta la página")
revisa(A.modo(enInicio: false, propia: false, conferencia: true, llamada: false, pantallaLlamada: false) == .escucha, "modo conferencia (una reunión): escucha")
revisa(A.modo(enInicio: false, propia: false, conferencia: false, llamada: true, pantallaLlamada: false) == .escucha, "la llamada con su pantalla abajo (minimizada): escucha")
revisa(A.modo(enInicio: false, propia: true, conferencia: false, llamada: true, pantallaLlamada: false) == .escucha, "minimizada también escucha en una pantalla propia (la Cocina)")
revisa(A.modo(enInicio: false, propia: false, conferencia: false, llamada: true, pantallaLlamada: true) == .acompana, "con la pantalla de la llamada arriba, la página sigue acompañada detrás")
revisa(A.modo(enInicio: false, propia: false, conferencia: false, llamada: false, pantallaLlamada: false) == .acompana, "leyendo una página de fuera: acompaña")
revisa(A.modo(enInicio: false, propia: true, conferencia: false, llamada: false, pantallaLlamada: false) == nil, "una pantalla propia sin llamada: su roca de siempre")

// 3 · la forma: siempre una línea, escucha pequeñita, acompaña crece poco
for ap in [tel!, pro!] {
    let e = A.forma(.escucha, ap, texto: 900), a0 = A.forma(.acompana, ap, texto: 0), a1 = A.forma(.acompana, ap, texto: 90), a2 = A.forma(.acompana, ap, texto: 5000)
    revisa([e, a0, a1, a2].allSatisfy { $0.rect.height == ap.isla.height && $0.rect.minY == ap.isla.minY }, "iPhone \(Int(ap.ancho)): siempre del alto de la isla, por largo que sea el texto")
    revisa(cerca(e.rect.width, 126 + 2 * 40) && cerca(e.rect.midX, ap.ancho / 2), "iPhone \(Int(ap.ancho)): escucha mide la isla más la roca (206), centrada")
    revisa(cerca(a0.rect.width, e.rect.width) && a1.rect.width > e.rect.width && cerca(a2.rect.width, 126 + 2 * 108), "iPhone \(Int(ap.ancho)): acompaña crece poco hacia los lados, hasta 342")
    revisa([e, a2].allSatisfy { $0.rect.minX >= A.margen - 0.01 && $0.rect.maxX <= ap.ancho - A.margen + 0.01 }, "iPhone \(Int(ap.ancho)): nunca se sale de la pantalla")
    let r = A.rocaEn(e, ap)
    revisa(r.diametro == 24 && r.centro.x + 12 <= ap.isla.minX - A.pegado + 0.01 && r.centro.x - 12 >= e.rect.minX && cerca(r.centro.y, ap.isla.midY), "iPhone: la roca va a la izquierda de la cámara, dentro de la forma, nunca encima")
    let dd = A.derecha(a1, ap)
    revisa(dd.x >= ap.isla.maxX && dd.x + dd.ancho <= a1.rect.maxX, "iPhone: la línea va a la derecha de la cámara, nunca encima")
    revisa(!A.ocultaHora(.escucha, ap) && A.ocultaHora(.acompana, ap), "iPhone: escuchando la hora se queda; acompañando se esconde")
}
for ap in [padH!, padV!] {
    let e = A.forma(.escucha, ap, texto: 0), a = A.forma(.acompana, ap, texto: 5000), r = A.rocaEn(e, ap)
    revisa(e.rect.width == ap.isla.width && a.rect.width > e.rect.width && a.rect.width <= 240 && a.rect.height == ap.isla.height, "iPad \(Int(ap.ancho)): escucha es la isla misma; acompaña crece hasta 240, del mismo alto")
    revisa(a.rect.minX >= A.Ipad.izq - 0.01 && a.rect.maxX <= ap.ancho - A.Ipad.der + 0.01, "iPad \(Int(ap.ancho)): nunca tapa la hora ni la batería")
    revisa(r.diametro == 14 && r.diametro <= ap.isla.height && r.centro.x - 7 >= e.rect.minX && !A.ocultaHora(.acompana, ap), "iPad: la roca cabe en su isla y la hora nunca se esconde")
}

// 4 · los mismos números que el Hub (js/alma-isla-reglas.js: ALMA y su forma con 84 pt de línea)
revisa(A.Tam.escucha == 40 && A.Tam.acompana == 108 && A.Tam.ipadAcompana == 240 && A.Tam.rocaIphone == 24 && A.Tam.rocaIpad == 14, "los tamaños son los del Hub")
revisa(cerca(A.forma(.acompana, padH!, texto: 90.4).rect.width, 128), "iPad: acompaña con «Leyendo contigo» (90,4) mide 128, como en el Hub")

// 5 · la línea y los toques
revisa(A.linea(titulo: "  El País \n Noticias  ") == "El País Noticias" && A.linea(titulo: " ") == "Leyendo contigo", "la línea: el título en una línea, o «Leyendo contigo»")
revisa(A.linea(titulo: String(repeating: "a", count: 300)).count == 60, "la línea tiene tope")
revisa(A.toques(0) == 1 && A.toques(2) == 2 && A.toques(7) == 3, "los toques: 1, 2 o 3, como la roca")
revisa(A.jsEnIsla(true) == "window.SANav && SANav.enIsla && SANav.enIsla(true)", "la página del Hub esconde su botón roca con SANav.enIsla")
revisa(A.etiqueta(.escucha, linea: "") == "Alma te escucha. Toca para traerla", "VoiceOver dice qué es y qué hace")

if fallos > 0 { print("\(fallos) fallo(s)"); exit(1) }
print("Alma en la isla: todo bien")
