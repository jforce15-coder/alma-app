// Pruebas de la Portada con título (Alma/PortadaSeccionReglas.swift): la tabla completa, colores que se leen, la palabra dentro
// de la pantalla, ninguna letra tapada más de un cuarto y, acostado, la foto entera al lado. Corren solas, sin iOS:
//   swiftc Alma/PortadaSeccionReglas.swift Pruebas/PortadaSeccion/main.swift -o /tmp/portada-seccion && /tmp/portada-seccion
// Las corre el robot en cada PR (testflight.yml, «Probar la portada con título»).
import Foundation

var fallas = 0
func vale(_ c: Bool, _ q: String) { print((c ? "✓ " : "✗ ") + q); if !c { fallas += 1 } }
let R = PortadaSeccionReglas.self

vale(R.Seccion.allCases.allSatisfy { R.tabla[$0] != nil }, "cada sección tiene su renglón")
vale(R.tabla[.body]?.palabra == "Fuerza" && R.tabla[.mindfulness]?.palabra == "Calma" && R.tabla[.closet]?.palabra == "Estilo", "las palabras que Juan vio")

func luz(_ h: UInt32) -> Double {
    let v = [16, 8, 0].map { (n: UInt32) -> Double in let x = Double((h >> n) & 0xFF) / 255; return x <= 0.03928 ? x / 12.92 : pow((x + 0.055) / 1.055, 2.4) }
    return 0.2126 * v[0] + 0.7152 * v[1] + 0.0722 * v[2]
}
for (s, d) in R.tabla {
    vale((luz(0xF7F2EC) + 0.05) / (luz(d.color) + 0.05) >= 4.4, "\(s.rawValue): el color se lee sobre el papel (4.4:1)")
    vale(d.palabra.uppercased().allSatisfy { "ABCDEFGHIJKLMNOPQRSTUVWXYZÁÉÍÓÚÜÑ ".contains($0) }, "\(s.rawValue): la letra trae todos sus signos")
    vale(d.foto.pie.sube > 0 && (d.foto.pie.sube <= R.tapaMax || d.foto.pie.abre > 0), "\(s.rawValue): Alma no tapa de más la palabra, o la palabra se abre para ella")
}
vale(abs(R.letraSola(em: 3.583, ancho: 342) * 3.583 - 342) < 0.001 && R.letraSola(em: 0, ancho: 342) == 0, "sola, la palabra llena el ancho justo")

// Con foto, en los cuatro tamaños y en el teléfono más chico
for d in R.Seccion.allCases.compactMap({ R.tabla[$0] }) {
    let f = d.foto
    for (w, h) in [(375.0, 667.0), (390, 844), (844, 390), (820, 1180), (1180, 820)] {
        let m = R.medidas(d, ancho: w, pantalla: h), q = "\(d.palabra) en \(Int(w)) × \(Int(h))"
        let alto = m.fotoAncho * R.r, cima = m.fotoY + alto * f.cima, cap = m.letra * R.mayuscula
        vale(m.palabraX >= 8.9 && m.palabraX + m.letra * (d.em + m.abre) <= w - 8.9 && m.base - cap >= 50 && m.base < m.alto, q + ": la palabra cabe y no toca la orilla ni los botones")
        if w > h {
            vale(cima >= 0 && m.fotoY + alto >= m.alto && m.palabraX + m.letra * d.em <= m.fotoX + m.fotoAncho * f.acostado.lado + w * 0.013, q + ": acostado, Alma al lado, con la cabeza a la vista")
        } else {
            vale(m.base - cima <= cap * f.pie.sube + 0.001 && m.fotoX <= 0.001 && m.fotoX + m.fotoAncho >= w - 0.001 && m.fotoY + alto >= m.alto - 0.001, q + ": de pie, la foto llena el ancho y no tapa de más")
        }
    }
}
vale(R.medidas(R.tabla[.body]!, ancho: 0, pantalla: 0) == R.Medidas(), "sin tamaño todavía, no falla")
exit(fallas == 0 ? 0 : 1)
