// Pruebas del arranque (Alma/ArranqueReglas.swift; Hub Decisión 103): el círculo del portal nace y termina en la roca del
// inicio (mismo centro y mismo diámetro, en el iPhone y el iPad, de pie y acostados), la roca sale de lo que dijo la página
// (guardada por tamaño de pantalla) y el color del fundido. Corren solas, sin iOS, desde la raíz del repo:
//   swiftc Alma/ArranqueReglas.swift Pruebas/Arranque/main.swift -o /tmp/arranque && /tmp/arranque
// Las corre el robot en cada PR (testflight.yml, «Probar el arranque»).
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
typealias A = ArranqueReglas

// Las rocas del inicio medidas en la página (alma/inicio.html, SANav.tapada) en cada pantalla.
let casos: [(String, Double, Double, A.Roca)] = [
    ("iPhone de pie", 390, 844, A.Roca(x: 195, y: 354.5, d: 257.4)),
    ("iPhone acostado", 844, 390, A.Roca(x: 273, y: 231, d: 209.6)),
    ("iPad de pie", 820, 1180, A.Roca(x: 410, y: 495.6, d: 270)),
    ("iPad acostado", 1180, 820, A.Roca(x: 590, y: 344.4, d: 270)),
]

for (nombre, W, H, roca) in casos {
    // al nacer y al aterrizar, el círculo ES la roca del inicio: el mismo centro y el mismo diámetro
    let nace = A.circulo(cubierto: false, roca: roca, ancho: W, alto: H, quieto: false)
    revisa(A.coincide(nace, roca), "\(nombre): el círculo nace y aterriza en la roca del inicio (centro \(Int(nace.x)),\(Int(nace.y)) y \(Int(nace.d)) pt)")
    // tapando, desde la roca llega a las cuatro esquinas
    let tapa = A.circulo(cubierto: true, roca: roca, ancho: W, alto: H, quieto: false)
    let esquinas = [(0.0, 0.0), (W, 0), (0, H), (W, H)]
    revisa(esquinas.allSatisfy { e in ((e.0 - tapa.x) * (e.0 - tapa.x) + (e.1 - tapa.y) * (e.1 - tapa.y)).squareRoot() < tapa.d / 2 },
           "\(nombre): tapando, el círculo cubre las cuatro esquinas")
    revisa(tapa.x == roca.x && tapa.y == roca.y, "\(nombre): tapando, el círculo sigue centrado en la roca (no salta al centro de la pantalla)")
    // con Reducir movimiento no se encoge (solo el fundido)
    let quieto = A.circulo(cubierto: false, roca: roca, ancho: W, alto: H, quieto: true)
    revisa(quieto.d == tapa.d, "\(nombre): con Reducir movimiento no crece ni se encoge, solo se desvanece")
}

do {
    // el número fijo de antes (abajo al centro, a 150 pt del borde) no es la roca del inicio: la prueba lo atrapa
    let roca = A.Roca(x: 195, y: 354.5, d: 257.4)
    let deAntes = A.circulo(cubierto: false, roca: A.Roca(x: 195, y: 844 - 150, d: 0), ancho: 390, alto: 844, quieto: false)
    revisa(!A.coincide(deAntes, roca), "el punto fijo de antes (abajo al centro) no coincide con la roca del inicio")
    // sin roca (solo un punto): nace de un punto
    revisa(A.circulo(cubierto: false, roca: A.Roca(x: 10, y: 10, d: 0), ancho: 390, alto: 844, quieto: false).d < 2, "sin roca, el círculo nace de un punto")
}

do {
    // lo que dijo la página: { x, y, d } con números de verdad
    let n = { (v: Double) in NSNumber(value: v) }
    revisa(A.roca(["x": n(195), "y": n(354.5), "d": n(257.4)]) == A.Roca(x: 195, y: 354.5, d: 257.4), "la roca de la página se lee")
    revisa(A.roca(["x": "195", "y": n(354), "d": n(257)]) == nil, "un texto no es un número")
    revisa(A.roca(["x": n(195), "y": n(354)]) == nil, "sin diámetro no hay roca")
    revisa(A.roca(["x": n(195), "y": n(354), "d": n(Double.nan)]) == nil && A.roca(["x": n(195), "y": n(354), "d": n(3)]) == nil, "un diámetro raro no vale")
    revisa(A.roca(nil) == nil && A.roca("basura") == nil, "lo que no se entiende no dice nada")
}

do {
    // se guarda por tamaño de pantalla: de pie y acostado son distintos; lo último que dijo gana
    var l: [String] = []
    l = A.guardar(l, ancho: 390, alto: 844, roca: A.Roca(x: 195, y: 354.5, d: 257.4))
    l = A.guardar(l, ancho: 844, alto: 390, roca: A.Roca(x: 273, y: 231, d: 209.6))
    revisa(A.buscar(l, ancho: 390, alto: 844) == A.Roca(x: 195, y: 354.5, d: 257.4), "de pie vuelve la roca de pie")
    revisa(A.buscar(l, ancho: 844, alto: 390) == A.Roca(x: 273, y: 231, d: 209.6), "acostado vuelve la roca acostada")
    revisa(A.buscar(l, ancho: 820, alto: 1180) == nil, "una pantalla nueva no inventa una roca")
    l = A.guardar(l, ancho: 390, alto: 844, roca: A.Roca(x: 195, y: 300, d: 250))
    revisa(A.buscar(l, ancho: 390, alto: 844) == A.Roca(x: 195, y: 300, d: 250) && l.count == 2, "lo último que dijo la página gana, sin duplicados")
    for i in 0..<30 { l = A.guardar(l, ancho: Double(300 + i), alto: 800, roca: A.Roca(x: 1, y: 1, d: 100)) }
    revisa(l.count == A.tope, "se recuerdan \(A.tope) tamaños como mucho")
    revisa(A.buscar(["390x844=basura"], ancho: 390, alto: 844) == nil, "una guardada rota no inventa una roca")
}

do {
    // el color del fundido
    revisa(A.color(.cielo, cielo: "#2B2F4A", oscuro: true) == 0x2B2F4A, "A · el cielo de la hora que dijo la página")
    revisa(A.color(.cielo, cielo: nil, oscuro: true) == 0x000000 && A.color(.cielo, cielo: "raro", oscuro: false) == 0xFFFFFF, "sin cielo, el tono del inicio")
    revisa(A.color(.negro, cielo: "#2B2F4A", oscuro: false) == 0x000000, "B · negro")
    revisa(A.color(.blanco, cielo: "#2B2F4A", oscuro: true) == 0xFFFFFF, "C · blanco")
    revisa(A.aterriza == 0.5, "aterriza en lo mismo que dura el fundido del inicio (apEntra .5s)")
}

if fallos > 0 { print("\(fallos) fallo(s)"); exit(1) }
print("Arranque: todo bien")
