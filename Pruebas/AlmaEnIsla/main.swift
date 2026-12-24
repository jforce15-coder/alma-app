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
revisa(padH?.ipad == true && padV?.ipad == true && padH!.isla.width == 64 && padH!.isla.height == 24 && padH!.isla.minY == 0, "iPad: la isla propia de 64 × 24, del alto exacto de la barra de estado y pegada arriba (Hub Decisión 087)")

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
// Chats (Juan, 17-dic-2026): en la Bandeja Alma vive en la isla y no tapa la flecha ni la foto del encabezado
revisa(A.modo(enInicio: false, propia: true, conferencia: false, llamada: false, pantallaLlamada: false, chat: true) == .acompana, "un chat del Hub: Alma en la isla")
revisa(A.modo(enInicio: false, propia: true, conferencia: false, llamada: true, pantallaLlamada: false, chat: true) == .escucha, "un chat con la llamada minimizada: escucha")
revisa(A.modo(enInicio: true, propia: true, conferencia: false, llamada: false, pantallaLlamada: false, chat: true) == nil, "el inicio sigue siendo de la página")

// 2b · el navegador (navega): en toda página de fuera, también con la llamada abajo; nunca tapa la hora ni la batería
revisa(A.modo(enInicio: false, propia: false, conferencia: false, llamada: false, pantallaLlamada: false, navega: true) == .navega, "en el navegador: navega")
revisa(A.modo(enInicio: false, propia: false, conferencia: true, llamada: true, pantallaLlamada: false, navega: true) == .navega, "con la llamada abajo, el campo y salir siguen a la mano")
revisa(A.modo(enInicio: true, propia: true, conferencia: false, llamada: false, pantallaLlamada: false, navega: true) == nil, "en el inicio, no")
revisa(!A.ocultaHora(.navega, tel) && !A.ocultaHora(.navega, padV), "navega no esconde la hora")
do {
    let muesca = A.isla(ancho: 390, alto: 844, arriba: 47, pantalla: CGSize(width: 390, height: 844))!, mini = A.isla(ancho: 375, alto: 812, arriba: 50, pantalla: CGSize(width: 375, height: 812))!
    let boton = A.isla(ancho: 375, alto: 667, arriba: 20, pantalla: CGSize(width: 375, height: 667))!, chico = A.isla(ancho: 320, alto: 568, arriba: 20, pantalla: CGSize(width: 320, height: 568))!
    let lado = A.isla(ancho: 844, alto: 390, arriba: 0, pantalla: CGSize(width: 390, height: 844))!
    let perdida = A.siempre(nil, ancho: 393, arriba: 59)
    let todos: [(String, A.Aparato)] = [("iPhone 15", tel!), ("iPhone Pro", pro!), ("muesca 390", muesca), ("muesca 375", mini), ("botón 375", boton), ("botón 320", chico),
                                        ("de lado", lado), ("iPad acostado", padH!), ("iPad de pie", padV!), ("sin saber", perdida)]
    for (n, ap) in todos {
        for dice in [false, true] {
            let f = A.formaNavega(ap, frase: dice), r = A.rocaNavega(f, ap), c = A.derechaNavega(f, ap), t = A.textoNavega(f, ap), z = A.toqueNavega(f, ap, frase: dice)
            let g = A.globoNavega(ap)?.rect ?? f.rect
            revisa(f.rect.minX >= 8 && f.rect.maxX <= ap.ancho - 8 && f.rect.minY >= 0, n + ": dentro de la pantalla")
            revisa(f.rect.contains(CGRect(x: r.centro.x - r.diametro / 2, y: r.centro.y - r.diametro / 2, width: r.diametro, height: r.diametro)), n + ": la roca, adentro")
            revisa(c.x + 9 <= f.rect.maxX && c.x > r.centro.x, n + ": la flecha, adentro y al otro lado")
            revisa(z.height >= 44 && z.minY >= 0 && z.contains(CGPoint(x: f.rect.midX, y: f.rect.midY)), n + ": se toca en 44 o más")
            if !dice { revisa(z.maxY <= ap.arriba + A.bandaNavega(ap) + 0.01, n + ": en reposo no le quita toques a la página") }
            if dice || A.fraseAdentro(ap) { revisa(t.width >= 140 && t.height >= 18 && t.minX >= g.minX && t.maxX <= g.maxX && t.minY >= g.minY && t.maxY <= g.maxY + 0.01, n + ": cabe la frase") }
            if !ap.ipad, ap.ancho < 500, ap.arriba >= 40 { revisa(f.rect.minX >= 80 && f.rect.maxX <= ap.ancho - 80, n + ": deja libres la hora y la batería (80 a cada lado)") }
            if let q = A.globoNavega(ap) {
                revisa(f.rect.minX >= ap.isla.minX - A.Navega.horaLibre && f.rect.maxX <= ap.isla.maxX + A.Navega.senalLibre, n + ": no llega a la hora ni a la señal de dos líneas, también cuando habla")
                revisa(q.rect.minY >= 40 && q.rect.maxX <= ap.ancho - 8, n + ": la frase empieza debajo de la hora y la señal")
                if !dice { revisa(z.minY == 0 && z.maxY == ap.arriba, n + ": se toca desde el borde hasta donde empieza la página") }
            }
        }
    }
    let q = A.formaNavega(tel!, frase: false), d = A.formaNavega(tel!, frase: true)
    revisa(q == d && A.globoNavega(tel!)!.rect.maxY == q.rect.maxY + 32 && A.bandaNavega(tel!) == 0, "con isla de verdad la frase sale solo hacia abajo y la página no baja")
    // la captura de Juan (24-dic-2026): 430 de ancho, dos líneas; la hora con su dibujito acaba en 110 y la señal empieza en 306
    let dos = A.aparato(ancho: 430, alto: 932, arriba: 59)!, fd = A.formaNavega(dos, frase: true).rect
    revisa(fd.minX > 110 && fd.maxX < 306, "en el iPhone de la captura, ni la hora ni la señal quedan tapadas")
    revisa(![true, false].map { A.senalNavega(segura: $0) }.contains { $0.hasPrefix("lock") } && A.senalNavega(segura: true) != A.senalNavega(segura: false), "ningún candado: una flecha invita y una página sin cifrar avisa")
    revisa(A.etiqueta(.navega, linea: "a.es", segura: false).contains("no segura") && !A.etiqueta(.navega, linea: "a.es").contains("no segura"), "VoiceOver avisa de una página no segura")
    revisa(A.abreArriba(enTope: true, hace: 5, ocupado: false) && !A.abreArriba(enTope: false, hace: 5, ocupado: false) && !A.abreArriba(enTope: true, hace: 0.3, ocupado: false) && !A.abreArriba(enTope: true, hace: 5, ocupado: true), "un toque arriba: con la página arriba abre; si no, sube; ni el segundo toque de quien sube ni con el campo ya abierto")
    revisa(A.puertaArriba(tel!) && !A.puertaArriba(muesca) && !A.puertaArriba(padV!), "la puerta de arriba, solo con isla de verdad")
    revisa(A.rocaNavega(d, tel!).centro.x + 9 <= tel!.isla.minX && A.derechaNavega(d, tel!).x - 9 >= tel!.isla.maxX, "nada encima de la cámara")
    revisa(A.rocaNavega(A.formaNavega(muesca, frase: false), muesca).centro.y > 47, "con muesca, la roca debajo de ella")
    revisa(A.formaNavega(boton, frase: true).rect.minY >= 20, "con botón de inicio, debajo de la hora del centro")
}
revisa(A.paginaChat("https://hub.spacioam.com/alma/bandeja.html?p=1"), "la Bandeja es un chat")
revisa(A.paginaChat("https://hub.spacioam.com/alma/conversaciones.html"), "Conversaciones es un chat")
revisa(!A.paginaChat("https://hub.spacioam.com/alma/inicio.html"), "el inicio no es un chat")
revisa(!A.paginaChat("https://otro.com/alma/bandeja.html"), "solo el Hub")

// 3 · la forma: siempre una línea, escucha pequeñita, acompaña crece poco
for ap in [tel!, pro!] {
    let e = A.forma(.escucha, ap, texto: 900), a0 = A.forma(.acompana, ap, texto: 0), a1 = A.forma(.acompana, ap, texto: 90), a2 = A.forma(.acompana, ap, texto: 5000)
    revisa([e, a0, a1, a2].allSatisfy { $0.rect.height == ap.isla.height && $0.rect.minY == ap.isla.minY }, "iPhone \(Int(ap.ancho)): siempre del alto de la isla, por largo que sea el texto")
    revisa(e.rect.minX >= ap.isla.minX - A.Navega.horaLibre && e.rect.maxX <= ap.isla.maxX + A.Navega.senalLibre, "iPhone \(Int(ap.ancho)): escuchando no llega a la hora ni a la señal")
    revisa(A.forma(.presente, ap, texto: 900) == e, "iPhone \(Int(ap.ancho)): presente mide lo mismo que escucha, sin línea")
    revisa(cerca(a0.rect.width, 126 + 2 * 40) && a1.rect.width > e.rect.width && cerca(a2.rect.width, 126 + 2 * 108), "iPhone \(Int(ap.ancho)): acompaña crece poco hacia los lados, hasta 342")
    revisa([e, a2].allSatisfy { $0.rect.minX >= A.margen - 0.01 && $0.rect.maxX <= ap.ancho - A.margen + 0.01 }, "iPhone \(Int(ap.ancho)): nunca se sale de la pantalla")
    for m in [A.Modo.escucha, .presente, .acompana] {
        let f = A.forma(m, ap, texto: 40), r = A.rocaEn(f, ap, m), d = r.diametro / 2
        revisa(r.centro.x + d <= ap.isla.minX && r.centro.x - d >= f.rect.minX && cerca(r.centro.y, ap.isla.midY), "iPhone, \(m): la roca va a la izquierda de la cámara, dentro de la forma, nunca encima")
    }
    let pulso = A.derecha(e, ap, .escucha)
    revisa(pulso.x >= ap.isla.maxX && pulso.x + pulso.ancho <= e.rect.maxX, "iPhone: el punto de escucha va a la derecha de la cámara, adentro")
    let dd = A.derecha(a1, ap)
    revisa(dd.x >= ap.isla.maxX && dd.x + dd.ancho <= a1.rect.maxX, "iPhone: la línea va a la derecha de la cámara, nunca encima")
    revisa(!A.ocultaHora(.escucha, ap) && !A.ocultaHora(.presente, ap) && A.ocultaHora(.acompana, ap), "iPhone: escuchando o en un chat la hora se queda; acompañando se esconde")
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

// 4b · nada tapado ni cortado (Juan, 24-dic-2026: «tapan la señal… el texto no sale completo, se mira cortado»)
do {
    let muesca = A.isla(ancho: 390, alto: 844, arriba: 47, pantalla: CGSize(width: 390, height: 844))!, lado = A.isla(ancho: 844, alto: 390, arriba: 0, pantalla: CGSize(width: 390, height: 844))!
    let conIsla = A.pantallasConIsla.map { A.isla(ancho: $0.width, alto: $0.height, arriba: $0.height == 852 || $0.height == 932 ? 59 : 62, pantalla: $0)! }
    revisa((conIsla + [muesca]).allSatisfy { !A.conLinea($0) } && A.conLinea(lado) && A.conLinea(padV) && A.conLinea(nil), "de pie en el iPhone no hay lugar para una línea; acostado y en iPad, sí")
    for ap in conIsla + [muesca] {
        let m = A.modo(enInicio: false, propia: true, conferencia: false, llamada: false, pantallaLlamada: false, chat: true, conLinea: A.conLinea(ap))!
        let f = A.forma(m, ap, texto: 500)
        revisa(m == .presente && !A.ocultaHora(m, ap) && f.rect.minX >= 80 && f.rect.maxX <= ap.ancho - 80, "iPhone \(Int(ap.ancho)) en un chat: solo la roca, con la hora, la señal y la batería a la vista")
    }
    for m in [A.Modo.escucha, .presente] {
        let f = A.forma(m, muesca, texto: 0), r = A.rocaEn(f, muesca, m)
        revisa(r.centro.y - r.diametro / 2 >= 47 && f.rect.maxY <= 47 + A.banda(muesca, m), "muesca, \(m): la roca debajo de la cámara y la página le deja su lugar")
    }
    revisa(A.banda(muesca) == 0 && A.banda(lado, .escucha) == A.banda(lado), "la barrita sola no baja la página")
    let mide: (String) -> CGFloat = { CGFloat($0.count) * 6.2 }
    for ap in [padV!, padH!, lado] {
        for t in ["Inicio", "Bandeja", "Conversación con el equipo de limpieza de la tarde", "", String(repeating: "larga ", count: 40)] {
            let l = A.lineaQueCabe(titulo: t, ap, mide: mide)
            revisa(l.isEmpty || (A.cabe(texto: mide(l), ap) && !l.hasSuffix("…")), "\(Int(ap.ancho)): «\(l)» cabe entera")
        }
        revisa(A.lineaQueCabe(titulo: "Bandeja", ap, mide: mide) == "Bandeja" && A.lineaQueCabe(titulo: String(repeating: "larga ", count: 40), ap, mide: mide) == "Leyendo contigo", "el título si cabe; si no, «Leyendo contigo»")
    }
}

// 5 · la línea y los toques
revisa(A.linea(titulo: "  El País \n Noticias  ") == "El País Noticias" && A.linea(titulo: " ") == "Leyendo contigo", "la línea: el título en una línea, o «Leyendo contigo»")
revisa(A.linea(titulo: String(repeating: "a", count: 300)).count == 60, "la línea tiene tope")
revisa(A.toques(0) == 1 && A.toques(2) == 2 && A.toques(7) == 3, "los toques: 1, 2 o 3, como la roca")
revisa(A.jsEnIsla(true) == "window.SANav && SANav.enIsla && SANav.enIsla(true)", "la página del Hub esconde su botón roca con SANav.enIsla")
revisa(A.etiqueta(.escucha, linea: "") == "Alma te escucha. Toca para traerla", "VoiceOver dice qué es y qué hace")

// 6 · La Isla simulada (Hub Decisión 069): la misma regla que AlmaIslaReglas.isla, con los mismos números
let P = (tel: CGSize(width: 393, height: 852), mue: CGSize(width: 390, height: 844))
revisa(A.isla(ancho: 393, alto: 852, arriba: 59, pantalla: P.tel) == tel && tel!.simulada == false, "iPhone con Dynamic Island de pie: la de verdad")
revisa(padH!.simulada && !padH!.libre && A.isla(ancho: 1180, alto: 820, arriba: 24, pantalla: CGSize(width: 820, height: 1180)) == padH, "iPad con barra de estado: la simulada, en la franja")
let iMue = A.isla(ancho: 390, alto: 844, arriba: 47, pantalla: P.mue), iAco = A.isla(ancho: 844, alto: 390, arriba: 0, pantalla: P.mue)
let iAcoIsla = A.isla(ancho: 852, alto: 393, arriba: 0, pantalla: P.tel), iVent = A.isla(ancho: 1180, alto: 820, arriba: 0, pantalla: CGSize(width: 820, height: 1180))
revisa([iMue, iAco, iAcoIsla, iVent].allSatisfy { $0 != nil && $0!.simulada && $0!.libre && cerca($0!.isla.midX, $0!.ancho / 2) }, "muesca, acostado (con o sin Dynamic Island) e iPad en ventana: la simulada libre, arriba al centro")
revisa(iMue!.muesca && !iAco!.muesca && iMue!.isla.minY == 0 && iMue!.isla.height == 47 && iMue!.isla.width == 126 && iAco!.isla.minY == 0 && iAco!.isla.height == A.barraEstado && iAco!.isla.width == A.Simulada.ancha.width, "plegada vive en la barra de estado con su alto (con muesca, sale de ella); sin barra, el alto de la del iPad (Hub Decisión 087)")
revisa(A.isla(ancho: 393, alto: 793, arriba: 0, pantalla: P.tel) == nil, "nunca dos islas: con la Dynamic Island de pie, ninguna simulada")
revisa(A.banda(iAco) == A.barraEstado + A.Simulada.y && A.banda(iMue) == 0 && A.banda(padH) == 0 && A.banda(nil) == 0, "la banda: dentro de la barra de estado no empuja nada; sin barra, su alto y su aire (Hub Decisión 087)")
for ap in [iMue!, iAco!] {
    let e = A.forma(.escucha, ap, texto: 0), a = A.forma(.acompana, ap, texto: 5000), r = A.rocaEn(a, ap), dd = A.derecha(a, ap)
    revisa((ap.muesca ? e == A.formaNavega(ap, frase: false) : e.rect.height == ap.isla.height) && a.rect.height == ap.isla.height && cerca(e.rect.midX, ap.ancho / 2) && a.rect.width > e.rect.width, "simulada libre \(Int(ap.ancho)): una línea, centrada; acompaña crece poco")
    revisa(r.centro.x - r.diametro / 2 >= a.rect.minX && dd.x >= r.centro.x + r.diametro / 2 && A.ocultaHora(.acompana, ap) == ap.muesca && !A.ocultaHora(.escucha, ap), "simulada libre: la roca adentro a la izquierda, la línea a su derecha; la hora se esconde solo colgada de la muesca y acompañando")
}
revisa(A.barrita(iMue!).rect == iMue!.isla && A.barrita(padH!).radio == 12, "la barrita es la isla misma")
revisa(A.Elastica.ms == 1000 && A.Elastica.hz == 3.6 && A.Elastica.amort == 0.22 && A.Elastica.amortiguacion < 2 * A.Elastica.rigidez.squareRoot() * 0.36, "la elasticidad: los números del Hub, más blanda que la roca (0,22 < 0,36)")
revisa(A.paginaConIsla("https://hub.spacioam.com/alma/inicio.html") && A.paginaConIsla("https://hub.spacioam.com/sala/?s=abc-defg-hij") && A.paginaConIsla("https://hub.spacioam.com/pagar/")
       && !A.paginaConIsla("https://hub.spacioam.com/cocina/") && !A.paginaConIsla("https://www.google.com/sala/") && !A.paginaConIsla(""), "la app no pone la barrita donde la página pinta su isla (inicio, Sala, Pagar)")
revisa(A.golpe("aviso")?.firme == true && A.golpe("vuelve")?.firme == false && A.golpe("otro") == nil && A.golpe(nil) == nil, "el golpe háptico: aviso firme, vuelve suave")

if fallos > 0 { print("\(fallos) fallo(s)"); exit(1) }
print("Alma en la isla: todo bien")
