import Foundation

// La cámara baja a Health: el resorte es el mismo aquí y en la página, no se pasa, no salta al cambiar de rumbo y llega.
var fallas = 0
func vale(_ si: Bool, _ que: String) { print((si ? "✓ " : "✗ ") + que); if !si { fallas += 1 } }
typealias R = EscenaSaludReglas

// 1 · La misma tabla que revisa el Hub (.github/salud-escena.js): si una de las dos fórmulas cambia, una de las dos pruebas falla.
struct Fila: Decodable { let s0, v0, g0, meta, t, s, v: Double }
struct Tabla: Decodable { let w0, tarda: Double; let filas: [Fila] }
let tabla = try JSONDecoder().decode(Tabla.self, from: Data(contentsOf: URL(fileURLWithPath: "Pruebas/EscenaSalud/tabla.json")))
vale(tabla.w0 == R.w0 && tabla.tarda == R.tarda && tabla.filas.count >= 20, "la tabla es de este resorte")
vale(tabla.filas.allSatisfy { f in
    let p = R.Tramo(de: R.Punto(s: f.s0, v: f.v0, g: f.g0), meta: f.meta, empieza: 0, n: 1).punto(f.t)
    return abs(p.s - f.s) < 1e-6 && abs(p.v - f.v) < 1e-6
}, "cada lugar y cada velocidad salen iguales que en la tabla")

// 2 · La fórmula es la del movimiento: contra el mismo resorte dado a pasos chiquitos.
var x = R.Punto(), peor = 0.0
let ida = R.Tramo(meta: 1, empieza: 0, n: 1), h = 0.00002
for i in 1...100_000 {
    x.g += (1 - x.g) * R.tarda * h; x.v += (R.w0 * R.w0 * (x.g - x.s) - 2 * R.w0 * x.v) * h; x.s += x.v * h
    if i % 500 == 0 { peor = max(peor, abs(x.s - ida.punto(Double(i) * h).s)) }
}
vale(peor < 0.0005, "la forma cerrada es el mismo resorte")

// 3 · Cómo se mueve
let cuadros = stride(from: 0.0, through: 3, by: 1.0 / 120).map { ida.punto($0).s }
vale(zip(cuadros, cuadros.dropFirst()).allSatisfy { $1 >= $0 } && cuadros.allSatisfy { $0 >= 0 && $0 <= 1 }, "baja derecho: nunca se devuelve ni se pasa")
vale(cuadros[2] < 0.002 && ida.punto(0).v == 0, "arranca suave")
vale(ida.punto(1.6).s > 0.97 && ida.llego(2.6) && !ida.llego(0.5) && !ida.llego(-1), "tarda cerca de 1,6 s y sí llega")

// 4 · Cambiar de rumbo en cualquier momento: sigue del mismo lugar y a la misma velocidad, y nunca sale de 0 a 1.
var suerte = SystemRandomNumberGenerator(), salto = 0.0, afuera = 0.0
for _ in 0..<400 {
    var t = R.sigue(R.Tramo(), meta: 1, ahora: 0, reducido: false), ahora = 0.0
    for _ in 0..<6 {
        ahora += Double.random(in: 0.02...1.4, using: &suerte)
        let sig = R.sigue(t, meta: t.meta == 1 ? 0 : 1, ahora: ahora, reducido: false)
        let a = t.punto(sig.empieza), b = sig.punto(sig.empieza)
        salto = max(salto, abs(a.s - b.s), abs(a.v - b.v) / 10)
        for k in 0..<60 { let s = sig.punto(sig.empieza + Double(k) / 30).s; afuera = max(afuera, -s, s - 1) }
        vale0(sig.n == t.n + 1)
        t = sig
    }
}
func vale0(_ si: Bool) { if !si { fallas += 1; print("✗ el número de orden siempre sube") } }
vale(salto < 0.002, "a medio camino cambia de rumbo sin saltar")
vale(afuera < 1e-9, "por más que cambie de rumbo, nunca se pasa de la escena")

// 5 · Reducir movimiento: sin viaje, un cruce corto
let calma = R.sigue(R.Tramo(), meta: 1, ahora: 0, reducido: true)
vale(calma.llego(calma.empieza + R.cruce) && abs(calma.punto(calma.empieza + R.cruce / 2).s - 0.5) < 1e-9, "con Reducir movimiento es un cruce de 260 ms")
vale(R.falta(0.2, reducido: true) == 0 && R.seVe(0.2, reducido: true) == 0.2 && R.seVe(0.2, reducido: false) == 1, "y nada sube: solo aparece")

// 6 · Lo que cuelga de s
vale(R.falta(0, reducido: false) == 1 + R.neblina && R.falta(1, reducido: false) == 0, "la figura sube de abajo hasta su lugar, y al empezar no se ve ni su neblina")
vale((0...5).allSatisfy { R.llega($0, 0.8, reducido: false) == 0 && R.llega($0, 1, reducido: false) == 1 }, "los datos llegan al final, y llegan todos")
vale((0..<5).allSatisfy { R.llega($0, 0.92, reducido: false) >= R.llega($0 + 1, 0.92, reducido: false) }, "uno tras otro")
vale((0...5).allSatisfy { R.llega($0, ida.punto(1.8).s, reducido: false) == 1 } && R.falta(0.86, reducido: false) < 0.23, "llegan con la figura casi en su lugar, y a los 1,8 s ya están todos")
vale((0...100).allSatisfy { let q = Double($0) / 100; return R.velo(q, reducido: false) <= R.velo && R.velo(q, reducido: false) >= min(R.velo, R.falta(q, reducido: false)) } && R.velo(1, reducido: false) == 0 && R.velo(0.4, reducido: true) == 0,
     "la neblina cubre donde empieza el cuarto en todo el viaje, y con la cámara quieta no tapa nada")

// 7 · Lo que manda la página
vale(R.meta(0) == 0 && R.meta(2) == 2 && R.meta(3) == nil && R.meta(-1) == nil && R.meta(0.5) == nil && R.meta("1") == nil && R.meta(Double.nan) == nil && R.meta(nil) == nil, "solo tres lugares; lo demás no se atiende")
vale(R.banda(120, largo: 844) == 120 && R.banda(5000, largo: 844) == 96 && R.banda(-1, largo: 844) == 96 && R.banda(nil, largo: 844) == 96 && R.banda(Double.infinity, largo: 844) == 96, "el menú nunca se queda con la pantalla")
let m = ida.paraPagina
vale(JSONSerialization.isValidJSONObject(m) && Set(m.keys) == ["s0", "v0", "g0", "meta", "t0", "n", "reducido"], "a la página van solo los números del viaje")

print(fallas == 0 ? "Escena de Health: todo bien" : "Escena de Health: \(fallas) fallas")
exit(fallas == 0 ? 0 : 1)
