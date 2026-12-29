// Pruebas de las Guías de cámara (Moments/GuiasCamaraReglas.swift; Juan, 18-dic-2026: «Permite poner grid en pantalla y algunos
// indicadores de cámaras profesionales»): la cuadrícula, el nivel, los datos, el histograma y lo que se guarda.
//   swiftc Moments/GuiasCamaraReglas.swift Pruebas/GuiasCamara/main.swift -o /tmp/guias && /tmp/guias
// Las corre el robot en cada PR (testflight.yml, «Probar las guías de la cámara»).
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
func cerca(_ a: Double, _ b: Double, _ e: Double = 0.0001) -> Bool { abs(a - b) < e }
typealias G = GuiasCamaraReglas

// Los datos
revisa(G.obturacion(1.0 / 240) == "1/240" && G.obturacion(1.0 / 120) == "1/120" && G.obturacion(0.0333) == "1/30", "la obturación como en las cámaras")
revisa(G.obturacion(0) == "—" && G.obturacion(1) == "1 s", "sin dato, una raya; largo, en segundos")
revisa(G.kelvin(4321) == "4300K" && G.kelvin(5650) == "5700K" && G.kelvin(0) == "—", "la temperatura, redondeada a 100")
revisa(G.datos(fps: 240, exposicion: 1.0 / 240, iso: 800, kelvin: 4321) == "240 CUADROS/S · 1/240 · ISO 800 · 4300K", "la línea de datos")
revisa(G.datos(fps: 30, exposicion: 1.0 / 60, iso: 64.4, kelvin: nil) == "30 CUADROS/S · 1/60 · ISO 64", "sin temperatura, sin ella")

// El nivel
revisa(G.nivel(gradosGiro: 0.6).nivelado && !G.nivel(gradosGiro: 3).nivelado, "nivelado hasta 1°")
let n91 = G.nivel(gradosGiro: 91)
revisa(cerca(n91.angulo, 1) && n91.nivelado, "de lado (91°) mide contra el horizonte de lado: 1°")
let n93 = G.nivel(gradosGiro: -93)
revisa(cerca(n93.angulo, -3) && !n93.nivelado, "−93° son −3°: no nivelado")
revisa(abs(G.nivel(gradosGiro: 44).angulo) <= 45 && abs(G.nivel(gradosGiro: 46).angulo) <= 45, "siempre entre −45 y 45")

// La cuadrícula
revisa(G.lineasTercios() == [1.0 / 3, 2.0 / 3], "los tercios")
let cine = G.marcoCine(ancho: 390, alto: 844)
revisa(cerca(844 - cine.arriba - cine.abajo, 390 / 2.39, 0.01) && cerca(cine.arriba, cine.abajo), "en vertical, la franja de adentro es 2,39:1 y centrada")
let ancho = G.marcoCine(ancho: 2390, alto: 1000)
revisa(cerca(ancho.arriba, 0) && cerca(ancho.abajo, 0), "si ya es 2,39 a lo ancho, nada que tapar")
revisa(G.Cuadricula.allCases.map(\.nombre) == ["Sin cuadrícula", "Tercios", "Cine 2,39"], "los nombres del menú")

// El histograma
let gris = [UInt8](repeating: 128, count: 64 * 64)
let h = gris.withUnsafeBytes { G.histograma($0, ancho: 64, alto: 64, fila: 64) }
revisa(h.count == 32 && h.filter { $0 > 0 }.count == 1 && h[16] == 1, "gris parejo: una sola barra, en 1")
let mitad: [UInt8] = (0 ..< 64 * 64).map { $0 % 64 < 32 ? 0 : 255 }
let h2 = mitad.withUnsafeBytes { G.histograma($0, ancho: 64, alto: 64, fila: 64) }
revisa(h2.first == 1 && h2.last == 1 && h2.dropFirst().dropLast().allSatisfy { $0 == 0 }, "negro y blanco: las dos puntas")
revisa([UInt8]().withUnsafeBytes { G.histograma($0, ancho: 64, alto: 64, fila: 64) }.isEmpty, "sin datos, vacío")

// Lo que se guarda
revisa(G.leer(nil) == G.Guias() && G.leer(Data()) == G.Guias() && G.leer(Data("x".utf8)) == G.Guias(), "sin nada guardado: de fábrica")
let de = G.Guias()
revisa(de.cuadricula == .tercios && de.nivel && de.datos && !de.histograma, "de fábrica: tercios, nivel y datos; histograma apagado")
let g = G.Guias(cuadricula: .cine, nivel: false, datos: true, histograma: true)
revisa(G.leer(G.guardar(g)) == g, "lo guardado se lee igual")

if fallos > 0 { print("\(fallos) fallaron"); exit(1) }
print("Todo bien")
