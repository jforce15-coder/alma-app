// Pruebas de los controles profesionales de la Cámara (Alma/ControlesProReglas.swift; Juan, 24-dic-2026, opción C · Imagen).
//   swiftc Moments/CamaraReglas.swift Alma/CapturaReglas.swift Moments/MomentsReglas.swift Alma/ControlesProReglas.swift Pruebas/ControlesPro/main.swift -o /tmp/controlespro && /tmp/controlespro
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
func cerca(_ a: Double, _ b: Double, _ e: Double = 1e-6) -> Bool { abs(a - b) <= e }
typealias R = ControlesProReglas
typealias C = CamaraReglas

let lente = R.Limites(isoMin: 55, isoMax: 7680, obtMin: 1.0 / 71000, obtMax: 1, evMin: -8, evMax: 8, cuadros: [24, 30, 60], formatos: [.normal, .maximo])
func pasos(_ c: R.Control, _ t: R.Tipo = .video, _ l: R.Limites = lente, fps: Double = 30) -> [Double] { R.pasos(c, t, l, fps: fps) }

// MARK: - Los controles de cada tipo

revisa(R.controles(.video) == R.Control.allCases, "Video los tiene todos")
revisa(!R.controles(.foto).contains(.cuadros) && R.controles(.foto).contains(.obt), "Foto: sin cuadros, con obturación")
revisa(R.controles(.moments).allSatisfy { ![.obt, .iso, .cuadros, .formato].contains($0) }, "Moments: lo que manda el motor del lento no se ofrece")
revisa(R.elegido(.obt, .moments) == .ev && R.elegido(.cuadros, .foto) == .obt && R.elegido(.blancos, .moments) == .blancos, "al cambiar de tipo, el elegido existe")

// MARK: - Las escalas y los límites reales

revisa(pasos(.obt).first == 1.0 / 30 && pasos(.obt).last == 1.0 / 8000, "obturación en video a 30: de 1/30 a 1/8000")
revisa(pasos(.obt, fps: 60).first == 1.0 / 60 && pasos(.obt, fps: 24).first == 1.0 / 24, "la obturación nunca es más lenta que un cuadro")
revisa(pasos(.obt, .foto).first == 1, "en foto llega a 1 s si el lente lo da")
var corto = lente; corto.obtMax = 1.0 / 3; corto.obtMin = 1.0 / 1000
revisa(pasos(.obt, .foto, corto).first == 0.25 && pasos(.obt, .foto, corto).last == 1.0 / 1000, "y si no, hasta donde el lente llega")
revisa(pasos(.iso).first == 55 && pasos(.iso).last == 7680 && pasos(.iso)[1] == 64, "ISO: los extremos de verdad del lente")
var tele = lente; tele.isoMin = 24; tele.isoMax = 2016
revisa(pasos(.iso, .video, tele).allSatisfy { $0 >= 24 && $0 <= 2016 }, "otro lente, otros límites")
revisa(zip(pasos(.iso), pasos(.iso).dropFirst()).allSatisfy { $0 < $1 }, "ISO en orden y sin repetir")
var pocaLuz = lente; pocaLuz.evMin = -2; pocaLuz.evMax = 2
revisa(pasos(.ev).count == 19 && pasos(.ev, .video, pocaLuz).count == 13, "exposición de −3 a +3 en tercios, o lo que deje el lente")
revisa(pasos(.cuadros) == [24, 30, 60] && pasos(.formato).count == 2 && pasos(.look).count == C.Look.allCases.count, "cuadros, formatos y looks: los que hay")
var vacio = lente; vacio.cuadros = []
revisa(pasos(.cuadros, .video, vacio) == [0], "una escala nunca queda vacía")
for c in R.Control.allCases {
    let v = pasos(c)
    revisa(v.indices.allSatisfy { R.indice(v[$0], c, en: v) == $0 }, "\(c.nombre): cada paso se encuentra a sí mismo")
}
revisa(R.indice(1.0 / 47, .obt, en: pasos(.obt)) == pasos(.obt).firstIndex(of: 1.0 / 48), "un valor automático cae en el paso más cercano")

// MARK: - Cómo se lee

revisa(R.texto(.obt, 1.0 / 48, .video) == "1/48" && R.texto(.obt, 0.5, .foto) == "1/2" && R.texto(.obt, 1, .foto) == "1 s", "1/48, 1/2, 1 s")
revisa(R.texto(.ev, 0, .foto) == "0" && R.texto(.ev, 1.0 / 3, .foto) == "+0,3" && R.texto(.ev, -2, .foto) == "−2" && R.texto(.ev, -0.01, .foto) == "0", "exposición con signo")
revisa(R.texto(.blancos, 5049, .video) == "5000 K" && R.texto(.foco, 0, .video) == "Cerca" && R.texto(.foco, 1, .video) == "Lejos", "blancos y enfoque")
revisa(R.texto(.formato, 1, .foto) == "RAW" && R.texto(.formato, 1, .video) == "ProRes" && R.texto(.formato, 0, .video) == "HEVC", "el formato según el tipo")
revisa(R.texto(.color, -0.35, .video) == "−35" && R.texto(.look, 0, .video) == "Cine" && R.texto(.iso, .nan, .video) == "—", "color, look y sin dato")

// MARK: - A mano y automático

revisa(R.poner([:], .ev, 0, .video).isEmpty && R.poner([:], .cuadros, 30, .video).isEmpty && R.poner([:], .formato, 0, .video).isEmpty, "volver al valor de fábrica es automático")
let dos: R.Mano = [.obt: 1.0 / 100, .iso: 400]
let conLuz = R.poner(dos, .ev, 1, .video)
revisa(conLuz[.iso] == nil && conLuz[.obt] == 1.0 / 100 && conLuz[.ev] == 1, "más luz con los dos fijos: el ISO se suelta y compensa")
revisa(R.poner([.obt: 1.0 / 24], .cuadros, 60, .video)[.obt] == 1.0 / 60, "a 60 cuadros, una obturación de 1/24 pasa a 1/60")
revisa(R.poner([.obt: 0.5], .iso, 100, .foto)[.obt] == 0.5, "en foto la obturación lenta se queda")
let aMoments = R.cambiarTipo([.obt: 0.01, .iso: 100, .cuadros: 60, .blancos: 4000, .ev: 1], a: .moments)
revisa(aMoments == [.blancos: 4000, .ev: 1], "a Moments solo pasa lo que no rompe el lento")
revisa(R.cambiarTipo([.obt: 0.5, .formato: 1], a: .video) == [.obt: 1.0 / 30], "de foto a video la obturación cabe en un cuadro y el formato vuelve al suyo")
revisa(R.todoAuto([.obt: 0.01, .cuadros: 60, .formato: 1, .foco: 0.2], grabando: false).isEmpty, "AUTO devuelve todo")
revisa(R.todoAuto([.obt: 0.01, .cuadros: 60, .formato: 1], grabando: true) == [.cuadros: 60, .formato: 1], "AUTO grabando no corta el video")
revisa(!R.pideLente([:], .foto) && !R.pideLente([.ev: 1, .cuadros: 60], .video) && R.pideLente([.foco: 0.5], .moments), "sin tocar nada, la cámara de siempre")
revisa(R.pideLente([.formato: 1], .foto) && !R.pideLente([.formato: 1], .video), "el RAW pide un lente suelto; el ProRes no")

revisa(R.impide(.cuadros, grabando: true, enLente: true, lente) != nil && R.impide(.formato, grabando: true, enLente: true, lente) != nil, "cuadros y formato, antes de grabar")
revisa(R.impide(.iso, grabando: true, enLente: false, lente) != nil && R.impide(.iso, grabando: true, enLente: true, lente) == nil, "grabando no se cambia de lente; si ya está, sí se mueve")
revisa(R.impide(.ev, grabando: true, enLente: false, lente) == nil && R.impide(.color, grabando: true, enLente: false, lente) == nil, "la luz y el color, siempre")
var sinFoco = lente; sinFoco.foco = false
revisa(R.impide(.foco, grabando: false, enLente: false, sinFoco) != nil && R.impide(.obt, grabando: false, enLente: false, sinFoco) == nil, "lo que el lente no da, se dice")

// MARK: - La luz

let iso = R.compensa(otro: 80, antes: 1.0 / 48, ahora: 1.0 / 480, minimo: 55, maximo: 7680)
revisa(cerca(iso, 800), "obturación 10 veces más rápida: ISO 10 veces más alto")
revisa(R.compensa(otro: 80, antes: 1.0 / 48, ahora: 1.0 / 8000, minimo: 55, maximo: 1600) == 1600, "hasta el tope del lente")
revisa(R.compensa(otro: 0, antes: 0, ahora: 1, minimo: 55, maximo: 100) == 55, "sin lectura no se rompe")
revisa(R.seguir(200, desfase: 0.05, minimo: 55, maximo: 7680) == nil, "con la luz bien no tiembla")
revisa(R.seguir(200, desfase: -2, minimo: 55, maximo: 7680)! > 200 && R.seguir(200, desfase: -2, minimo: 55, maximo: 7680)! <= 200 * pow(2, 1.0 / 3) + 1e-6, "si falta luz sube, a lo más un tercio de paso")
revisa(R.seguir(7680, desfase: -3, minimo: 55, maximo: 7680) == nil && R.seguir(200, desfase: .nan, minimo: 55, maximo: 7680) == nil, "en el tope se queda")
var x = 100.0, vueltas = 0   // una escena que pide ISO 1600
while let n = R.seguir(x, desfase: log2(x / 1600), minimo: 55, maximo: 7680), vueltas < 60 { x = n; vueltas += 1 }
revisa(abs(log2(x / 1600)) <= R.calma && vueltas < 25, "llega a la luz pedida sin pasarse (\(vueltas) pasos)")

// MARK: - El lente

let pro = R.inicios(cambios: [2, 10], normal: 2)
revisa(pro == [0.5, 1, 5], "un iPhone Pro: ×0,5, ×1 y ×5")
revisa(R.lente(0.5, inicios: pro) == 0 && R.lente(0.9, inicios: pro) == 0 && R.lente(1, inicios: pro) == 1 && R.lente(4.9, inicios: pro) == 1 && R.lente(8, inicios: pro) == 2, "cada zoom en su lente")
revisa(R.lente(1, inicios: R.inicios(cambios: [], normal: 1)) == 0 && R.lente(0.2, inicios: pro) == 0, "con un solo lente, ese")

// MARK: - Deslizar

revisa(R.eje(dx: 4, dy: 5, .video) == nil, "menos de 9 puntos es un toque")
revisa(R.eje(dx: 2, dy: -20, .video) == .luz && R.eje(dx: -20, dy: 3, .video) == .control, "arriba la luz, a los lados el control")
revisa(R.eje(dx: 2, dy: -20, .moments) == .zoom && R.eje(dx: -20, dy: 3, .moments) == .control, "en Moments, arriba sigue siendo el zoom")
revisa(R.posicion(inicio: 9, dx: 0, dy: -32, eje: .luz, cuantos: 19, ancho: 390) == 11, "subir 32 puntos: dos tercios más de luz")
revisa(R.posicion(inicio: 3, dx: -108, dy: 0, eje: .control, cuantos: 3, ancho: 390) == 2.45, "la regla se detiene en el último paso")
revisa(R.posicion(inicio: 3, dx: 0, dy: 0, eje: .control, cuantos: 18, ancho: 390) == 3, "tomarla no la mueve")
revisa(R.puntosPorPaso(cuantos: 66, ancho: 390) == 9 && R.puntosPorPaso(cuantos: 2, ancho: 390) == 54, "ni tan fina ni tan dura")

// MARK: - Lo que se dice

revisa(R.explica(.iso, 100, [.iso: 100, .obt: 0.001], .video, desfase: -2) == "Falta luz: sube el ISO", "falta luz")
revisa(R.explica(.obt, 1.0 / 1000, [.obt: 0.001], .video, desfase: 0) == "Lo que se mueve se congela", "se congela")
revisa(R.explica(.ev, 1, [.ev: 1], .video, desfase: -2) == nil, "en automático no se regaña")

// MARK: - La imagen

let a = C.Look.cine.ajuste
revisa(R.enVivo(a, nil) == a && R.enVivo(a, C.Retoque()) == a, "sin tocar nada, la imagen de siempre")
revisa(R.enVivo(a, C.Retoque(color: 1)).saturacion > a.saturacion && R.enVivo(a, C.Retoque(luces: -1)).brillo < a.brillo, "color y luces se ven al moverlos")
let foto = R.marco(ancho: 393, alto: 852, foto: true, encabezado: 115), video = R.marco(ancho: 393, alto: 852, foto: false, encabezado: 115)
revisa(foto.y == 115 && cerca(foto.alto, 524) && foto.ancho == 393, "iPhone de pie, foto: 4:3 entera debajo del encabezado")
revisa(video.y == 0 && cerca(video.alto, 393 * 16 / 9.0) && video.x == 0, "video: 16:9 entero desde arriba")
for (w, h) in [(393.0, 852.0), (375, 667), (440, 956), (852, 393), (820, 1180), (1180, 820), (1376, 1032)] {
    for f in [true, false] {
        let m = R.marco(ancho: w, alto: h, foto: f, encabezado: 80), k = f ? 4.0 / 3 : 16.0 / 9
        let r = max(m.ancho, m.alto) / min(m.ancho, m.alto)
        revisa(cerca(r, k, 1e-6) && m.x >= -1e-6 && m.y >= -1e-6 && m.x + m.ancho <= w + 1e-6 && m.y + m.alto <= h + 1e-6, "\(Int(w))×\(Int(h)) \(f ? "foto" : "video"): cabe y no corta")
    }
}

// MARK: - En Moments, la tira y la regla no tapan los botones de tomas («Acercarte», «Medio giro»…)

/// x, y desde abajo a la izquierda de la imagen.
func chocan(_ a: (x: Double, y: Double, w: Double, h: Double), _ b: (x: Double, y: Double, w: Double, h: Double)) -> Bool {
    a.x < b.x + b.w && b.x < a.x + a.w && a.y < b.y + b.h && b.y < a.y + a.h
}
for (w, h) in [(375.0, 480.0), (393, 640), (440, 740), (680, 1080), (520, 350), (640, 365), (780, 410), (1040, 790)] {
    let acostado = w > h, s = R.sitio(abierta: true, tomas: true, acostado: acostado)
    let tira = (x: 0.0, y: R.orilla, w: w, h: R.altoTira)
    let regla = (x: s.reglaLado, y: s.reglaAbajo, w: w - 2 * s.reglaLado, h: R.altoRegla)
    // Acostado: la línea y hasta 3 botones de 44, al medio de lo que queda libre.
    let columna = 34 + 3 * 46.0
    let tomas = acostado ? (x: 12.0, y: s.tomasAbajo + (h - s.tomasAbajo - columna) / 2, w: R.anchoTomas - 12, h: columna)
        : (x: 0.0, y: s.tomasAbajo, w: w, h: R.altoTomas)
    let que = "\(Int(w))×\(Int(h)) \(acostado ? "acostado" : "de pie")"
    revisa(!chocan(tira, tomas) && !chocan(regla, tomas) && !chocan(tira, regla), que + ": tira, regla y tomas, cada una en su lugar")
    revisa(tomas.y >= s.tomasAbajo && tomas.y + tomas.h <= h && regla.y + regla.h <= h && regla.w >= 170, que + ": y todas caben")
}
revisa(R.sitio(abierta: false, tomas: true, acostado: false).tomasAbajo == 64 && R.sitio(abierta: false, tomas: true, acostado: true).tomasAbajo == 0, "con la tira cerrada, las tomas donde siempre")
revisa(R.sitio(abierta: true, tomas: false, acostado: false).reglaSube == 8, "sin tomas, la regla junto a la tira")

print(fallos == 0 ? "OK" : "\(fallos) fallos")
exit(fallos == 0 ? 0 : 1)
