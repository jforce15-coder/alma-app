// Pruebas de la portada de Health (Alma/Health/SaludPortadaReglas.swift): los signos junto a la silueta, en qué orden, cómo
// se leen y si caben al lado o van abajo. Corren solas, sin iOS:
//   swiftc Alma/Health/SaludPortadaReglas.swift Pruebas/SaludPortada/main.swift -o /tmp/salud-portada && /tmp/salud-portada
// Las corre el robot en cada PR (testflight.yml, «Probar la portada de Health»). Los números de aquí son de ejemplo, de nadie.
import Foundation

var fallas = 0
func vale(_ c: Bool, _ q: String) { print((c ? "✓ " : "✗ ") + q); if !c { fallas += 1 } }

let S = SaludPortadaReglas.self
typealias D = SaludPortadaReglas.Dato

// Qué datos salen y en qué orden: los seis, siempre, cada uno en su lugar (Juan, 31-dic-2026).
let todo: [D: Double] = [.ritmo: 62, .oxigeno: 98, .sueno: 425, .pasos: 8432, .hrv: 45, .temperatura: 36.5]
vale(S.cuantos == 6 && S.datos({ $0 }).count == S.cuantos, "siempre los seis")
vale(S.datos({ $0 }) == [.ritmo, .oxigeno, .sueno, .pasos, .hrv, .temperatura], "primero pulso, oxígeno y sueño; después pasos, variabilidad y temperatura")
vale(Set(S.orden) == Set(D.allCases) && S.orden.count == D.allCases.count, "todos los datos tienen su lugar en el orden, una sola vez")
vale(S.filas(S.orden).map(\.count) == [3, 3] && S.filas(S.orden).flatMap { $0 } == S.orden, "van en dos filas de tres, sin perder ninguno")
vale(S.filas([Int]()).isEmpty && S.filas([1, 2, 3, 4]).map(\.count) == [3, 1], "las filas aguantan cualquier cantidad")

// Nunca un cero ni un dato roto
let rotos: [Double] = [0, -1, -72, 0.2, .nan, .infinity, -.infinity, 1e12]
let sinCeros = D.allCases.allSatisfy { d in rotos.allSatisfy { v in S.cifra(d, v) == nil || (d == .temperatura && v == 0.2) || (d == .sueno && v == 0.2) } }
vale(sinCeros, "un dato en cero, negativo o roto no sale")
vale(S.cifra(.sueno, 0.2) == nil && S.cifra(.ritmo, 0.4) == nil && S.cifra(.pasos, 0.49) == nil && S.cifra(.temperatura, 0.04) == nil, "lo que al redondear queda en cero tampoco sale")
var ningunCero = true
for d in D.allCases {
    for v in stride(from: 0.0, through: 3.0, by: 0.01) {
        if let c = S.cifra(d, v), ["0", "0.0", "0 h 00", ""].contains(c.valor) { ningunCero = false }
    }
}
vale(ningunCero, "la cifra que se pinta nunca es un cero")

// Cómo se leen
func c(_ d: D, _ v: Double) -> SaludPortadaReglas.Cifra { S.cifra(d, v) ?? SaludPortadaReglas.Cifra(dato: d, nombre: "", valor: "", unidad: "", voz: "") }
vale(c(.ritmo, 61.6).valor == "62" && c(.ritmo, 62).unidad == "lpm" && c(.ritmo, 62).nombre == "Pulso", "el pulso, entero y en lpm")
vale(c(.oxigeno, 97.5).valor == "98" && c(.oxigeno, 98).unidad == "%" && c(.oxigeno, 98).nombre == "Oxígeno", "el oxígeno, entero y en por ciento")
vale(c(.sueno, 425).valor == "7 h 05" && c(.sueno, 480).valor == "8 h 00" && c(.sueno, 45).valor == "0 h 45" && c(.sueno, 425).unidad.isEmpty, "el sueño, en horas y minutos")
vale(c(.pasos, 8432).valor == "8 432" && c(.pasos, 950).valor == "950" && c(.pasos, 12000).valor == "12 000", "los pasos, con su espacio de miles")
vale(c(.hrv, 45.2).valor == "45" && c(.hrv, 45).unidad == "ms", "la variabilidad, entera y en ms")
vale(c(.temperatura, 36.54).valor == "36.5" && c(.temperatura, 36.5).unidad == "°", "la temperatura, con un decimal")
vale(S.miles(0) == "0" && S.miles(999) == "999" && S.miles(1000) == "1 000" && S.miles(1234567) == "1 234 567" && S.miles(-5) == "0", "los miles se separan de tres en tres")
vale(D.allCases.allSatisfy { d in !c(d, todo[d] ?? 1).nombre.isEmpty && c(d, todo[d] ?? 1).valor.count <= 7 }, "cada dato tiene nombre y una cifra corta, que cabe grande")

// Cómo los dice VoiceOver
vale(c(.ritmo, 62).voz == "Pulso: 62 latidos por minuto" && c(.ritmo, 1).voz == "Pulso: 1 latido por minuto", "VoiceOver dice el pulso completo")
vale(c(.oxigeno, 98).voz == "Oxígeno en sangre: 98 por ciento", "VoiceOver dice el oxígeno completo")
vale(c(.sueno, 425).voz == "Sueño: 7 horas y 5 minutos" && c(.sueno, 480).voz == "Sueño: 8 horas" && c(.sueno, 45).voz == "Sueño: 45 minutos" && c(.sueno, 61).voz == "Sueño: 1 hora y 1 minuto", "VoiceOver dice el sueño en horas y minutos")
vale(c(.pasos, 8432).voz == "Pasos: 8432" && c(.hrv, 45).voz == "Variabilidad del pulso: 45 milisegundos" && c(.temperatura, 36.5).voz == "Temperatura: 36.5 grados", "VoiceOver dice los demás con su unidad en palabras")
vale(D.allCases.allSatisfy { d in let x = c(d, todo[d] ?? 1); return x.voz.hasPrefix(x.nombre) || d == .oxigeno || d == .hrv }, "la frase empieza por el nombre del dato")

// Dónde van: al lado de la silueta o abajo
vale(!S.alLado(ancho: 393, alto: 852, orilla: 0, arriba: 59, abajo: 34, cuantos: 3), "iPhone de pie: abajo, sobre la neblina")
vale(S.alLado(ancho: 852, alto: 393, orilla: 59, arriba: 0, abajo: 21, cuantos: 3), "iPhone acostado: al lado de la silueta")
vale(S.alLado(ancho: 812, alto: 375, orilla: 50, arriba: 0, abajo: 21, cuantos: 3) && S.alLado(ancho: 667, alto: 375, orilla: 0, cuantos: 3), "iPhone chico acostado: al lado")
vale(!S.alLado(ancho: 820, alto: 1180, orilla: 0, arriba: 24, abajo: 20, cuantos: 3), "iPad de pie: abajo")
vale(S.alLado(ancho: 1180, alto: 820, orilla: 0, arriba: 24, abajo: 20, cuantos: 3) && S.alLado(ancho: 1366, alto: 1024, orilla: 0, arriba: 24, abajo: 20, cuantos: 3), "iPad acostado: al lado")
vale(!S.alLado(ancho: 590, alto: 820, orilla: 0, arriba: 24, abajo: 20, cuantos: 3) && !S.alLado(ancho: 900, alto: 820, orilla: 0, cuantos: 3), "ventana partida o casi cuadrada: abajo")
vale(!S.alLado(ancho: 852, alto: 393, orilla: 59, cuantos: 0), "sin datos no hay columna")
// En la escena, acostado: al ancho se le quita el menú de la página (con la orilla del teléfono) y queda la orla de 40.
for (w, h, menu, orilla) in [(667.0, 375.0, 126.0, 40.0), (844, 390, 169, 47), (956, 440, 172, 62), (1180, 820, 158, 40)] {
    vale(S.alLado(ancho: w - menu, alto: h, orilla: orilla, abajo: 21, silueta: S.siluetaEscena), "escena acostada de \(Int(w)) × \(Int(h)): los datos al lado, con la cara libre")
}
vale(!S.alLado(ancho: 500, alto: 390, orilla: 59, abajo: 21, silueta: S.siluetaEscena), "si ni así caben, abajo")
vale(!S.alLado(ancho: .nan, alto: 393, orilla: 0, cuantos: 3) && !S.alLado(ancho: 852, alto: 0, orilla: 0, cuantos: 3) && !S.alLado(ancho: 852, alto: 393, orilla: .infinity, cuantos: 3) && !S.alLado(ancho: -852, alto: 393, orilla: 0, cuantos: 3), "con medidas rotas, abajo")
vale(!S.alLado(ancho: 1000, alto: 330, orilla: 0, cuantos: 3) && S.alLado(ancho: 1000, alto: 330, orilla: 0, cuantos: 2), "en una ventana baja la columna solo va al lado si cabe entera")
vale(S.altoColumna(0) == 0 && S.altoColumna(1) == S.altoDato && S.altoColumna(3) == 3 * S.altoDato + 2 * S.hueco && S.altoColumna(9) == S.altoColumna(3), "la columna mide sus datos y los huecos entre ellos")
var nuncaSePisan = true
for ancho in stride(from: 300.0, through: 1400.0, by: 25) {
    for alto in stride(from: 300.0, through: 1400.0, by: 25) {
        for orilla in [0.0, 47, 59] {
            for n in 1...3 where S.alLado(ancho: ancho, alto: alto, orilla: orilla, arriba: 24, abajo: 21, cuantos: n) {
                let silueta: Double = alto * S.silueta, sitio: Double = (ancho - silueta) / 2 - orilla
                let aLoAlto: Double = alto - 24 - S.firma - max(S.pie, 21)
                if sitio < S.columna + S.margen || S.altoColumna(n) > aLoAlto || ancho <= alto { nuncaSePisan = false }
            }
        }
    }
}
vale(nuncaSePisan, "en cualquier pantalla, si van al lado la columna no toca la silueta ni se corta")
vale(S.silueta > 0.5 && S.silueta < 1 && S.columna >= 140 && S.margen >= 16 && S.altoDato >= 80, "los datos son grandes y dejan aire")

print(fallas == 0 ? "Portada de Health: todo bien" : "Portada de Health: \(fallas) fallas")
exit(fallas == 0 ? 0 : 1)
