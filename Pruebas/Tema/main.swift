// Pruebas del tema insignia (Alma/TemaReglas.swift; Juan, 15-dic-2026: avisos de Los 4 negros con letra negra): toda letra
// sobre un fondo que cambia se lee (contraste WCAG ≥ 4,5; títulos ≥ 3), también a través del vidrio y en la pantalla
// bloqueada, y la escala de letra es la del Hub (ds/tokens/typography.css).
//   swiftc Alma/TemaReglas.swift Pruebas/Tema/main.swift -o /tmp/tema && /tmp/tema
// Las corre el robot en cada PR (testflight.yml, «Probar Tema»).
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
typealias T = TemaReglas
func hex(_ c: UInt32) -> String { String(format: "%06X", c) }
func r2(_ x: Double) -> String { String(format: "%.2f", x) }

// 1 · la fórmula WCAG (los valores que cita el Hub en ds/tokens/colors.css)
revisa(abs(T.contraste(T.negro, T.blanco) - 21) < 0.01 && abs(T.contraste(T.blanco, T.blanco) - 1) < 0.001, "negro sobre blanco 21:1, igual sobre igual 1:1")
revisa(abs(T.contraste(T.tinta, T.alabastro) - 10.1) < 0.1, "la tinta sobre alabastro da 10,1:1 (Hub --color-ink)")
revisa(abs(T.contraste(T.coral, T.alabastro) - 2.56) < 0.05 && T.contraste(T.coral, T.blanco) < T.minimoTexto, "el coral no es letra sobre claro (Hub: 2,56:1 sobre alabastro)")
revisa(abs(T.contraste(T.coralLetra, T.alabastro) - 4.93) < 0.05, "el coral de letra da 4,93:1 sobre alabastro (Hub --color-attention-text)")
revisa(T.mezcla(T.negro, sobre: T.blanco, alfa: 0.5) == 0x808080 && T.mezcla(T.coral, sobre: T.negro, alfa: 1) == T.coral, "la mezcla de un color con transparencia")

// 2 · la tabla: cada fondo con su letra, su letra suave y el coral; cada acento como título en la isla
for p in T.parejas {
    let c = T.contraste(p.fondo, p.tinta)
    revisa(c >= p.minimo, "\(p.nombre): #\(hex(p.tinta)) sobre #\(hex(p.fondo)) = \(r2(c)) (mínimo \(r2(p.minimo)))")
}
revisa(T.parejas.count >= 3 * T.fondosConLetra.count, "la tabla tiene letra, suave y coral para cada fondo")

// 3 · lo de Juan: nunca letra oscura sobre oscuro, ni coral sobre claro
revisa(T.tintaSobre(T.avisoOscuro) == T.blanco && T.tintaSobre(T.isla) == T.blanco, "sobre el vidrio oscuro y la isla, letra blanca (antes, tinta fija: negro sobre negro)")
revisa(T.tintaSobre(T.avisoClaro) == T.tinta && T.tintaSobre(T.alabastro) == T.tinta, "sobre claro, la tinta de Alma (la identidad no cambia)")
revisa(T.acentoSobre(T.coral, T.avisoClaro) == T.coralLetra && T.acentoSobre(T.coral, T.isla) == T.coral, "«Te toca a ti»: coral sobre la isla, coral de letra sobre claro")
revisa(T.acentoSobre(0x202020, T.isla) == T.blanco && T.acentoSobre(0x000000, T.isla) == T.blanco, "un acento oscuro (o sin color) sobre la isla pasa a letra blanca: nunca negro sobre negro")
revisa(T.rellenoConLetra(T.coral) == T.coralLetra && T.tintaSobre(T.coralLetra) == T.blanco, "un botón coral con letra va en coral de letra con letra blanca (5,2:1)")
for r in [SesionesReglas.Rol.coordinador, .navegador] {
    let letra = T.tintaSobre(r.colorHex)
    revisa((letra == T.negro || letra == T.tinta) && T.contraste(letra, r.colorHex) >= T.minimoTexto, "el botón del \(r.nombre) en la isla, con letra oscura (en neón el peach orange ya lleva la tinta de Alma): #\(hex(letra)), \(r2(T.contraste(letra, r.colorHex)))")
}
revisa(SesionesReglas.Rol.allCases.allSatisfy { r in T.fondosConLetra.contains { $0.nombre == r.nombre && $0.color == r.colorHex } }, "los colores de Los 4 en la tabla son los de su fuente (SesionesReglas.Rol.colorHex, en neón)")
revisa(T.contraste(T.tintaSobre(SesionesReglas.Rol.revisor.colorHex), SesionesReglas.Rol.revisor.colorHex) >= T.minimoTexto, "el Revisor amarillo, con letra legible")

// 4 · a través del vidrio: con lo peor detrás (negro bajo el aviso claro, blanco bajo el oscuro) la letra sigue ≥ 4,5
for oscuro in [false, true] {
    let f = T.fondoAviso(oscuro: oscuro), detras = oscuro ? T.blanco : T.negro
    let visto = T.mezcla(f, sobre: detras, alfa: T.velo)
    let c = T.contraste(T.tintaSobre(f), visto)
    revisa(c >= T.minimoTexto, "aviso \(oscuro ? "oscuro" : "claro") con #\(hex(detras)) detrás del vidrio: \(r2(c))")
}
let bloqueada = T.mezcla(T.isla, sobre: T.blanco, alfa: T.islaVelo)
revisa(T.contraste(T.tintaSobre(T.isla), bloqueada) >= T.minimoTexto && T.contraste(T.suaveSobre(T.isla), bloqueada) >= T.minimoTexto,
       "pantalla bloqueada con fondo de pantalla blanco: la letra y la suave de la isla se leen")

// 5 · cualquier fondo: tintaSobre siempre llega a 4,5 (barrido de 4 096 colores)
var peor = 21.0, peorFondo: UInt32 = 0
for r in stride(from: 0, through: 255, by: 16) { for g in stride(from: 0, through: 255, by: 16) { for b in stride(from: 0, through: 255, by: 16) {
    let f = UInt32(r) << 16 | UInt32(g) << 8 | UInt32(b)
    let c = T.contraste(T.tintaSobre(f), f)
    if c < peor { peor = c; peorFondo = f }
    let s = T.contraste(T.suaveSobre(f), f), a = T.contraste(T.acentoSobre(T.coral, f), f)
    if s < T.minimoTexto || a < T.minimoTexto { peor = min(peor, s, a); peorFondo = f }
}}}
revisa(peor >= T.minimoTexto, "en todo el barrido la letra, la suave y el coral pasan 4,5 (el peor: #\(hex(peorFondo)), \(r2(peor)))")

// 6 · la escala del Hub (ds/tokens/typography.css): título 22, subtítulo 18, cuerpo 15, nota 12, etiqueta 11
revisa(T.escala.map { $0.tam } == [22, 18, 15, 12, 11], "la escala: 22 · 18 · 15 · 12 · 11 (--t-h3, --t-h4, --t-body, --t-small, --t-eyebrow)")
revisa(T.titulo.familia == .titulos && T.escala.dropFirst().allSatisfy { $0.familia == .texto }, "el título con la letra de los títulos; el resto con la del texto")
revisa(zip(T.escala, T.escala.dropFirst()).allSatisfy { $0.0.tam > $0.1.tam }, "de mayor a menor, sin dos iguales")
revisa(T.fuente(.titulos) == T.aDeTitulos.rawValue && T.fuente(.texto) == "Montserrat", "los títulos con la letra del logo (\(T.fuente(.titulos))) y el texto en Montserrat")
revisa(T.aDeTitulos == .enMayusculas && T.A.allCases == [.normal, .enMayusculas], "la Λ solo en los rótulos: no hay una opción de «toda A»")
revisa(T.fuente(.rotulos) == "Alma Rotulos" && T.A.normal.rawValue == T.letraTexto, "los rótulos con la letra que trae la Λ; la A normal es la de Montserrat")
revisa(T.rotulo.familia == .rotulos && T.rotulo.peso == .medio && T.tam(T.rotulo) == T.etiqueta.tam, "un rótulo en 500 y del tamaño de siempre")
revisa(T.pesoTitulo == .medio && T.pesoNumero == .regular, "títulos en 500 y números en 400")

// 6b · el ajuste de tamaño: Montserrat mide 1,34 veces el ancho de la letra de antes
let ancho = 1.34
revisa((40...190).allSatisfy { T.tamTitulo(Double($0)) * ancho <= Double($0) * 1.02 }, "de 40 puntos en adelante un título ocupa el ancho de antes: no se corta")
revisa((12...190).allSatisfy { T.tamTitulo(Double($0)) * ancho <= Double($0) * 1.18 }, "ninguno crece más de 18 %")
revisa((12..<190).allSatisfy { T.tamTitulo(Double($0)) < T.tamTitulo(Double($0) + 1) }, "un título mayor nunca queda más chico que uno menor")
revisa(T.tam(T.titulo) > T.tam(T.subtitulo) && T.tam(T.cuerpo) == 15, "ya ajustado, el título sigue mayor que el subtítulo y el texto no cambia")

// 7 · la píldora de título: una línea, al centro, se encoge antes de cortar
revisa(T.pildoraLineas == 1 && T.pildoraReduce >= 0.7 && T.pildoraReduce < 1, "la píldora: una línea, se encoge hasta el 75 % y luego «…»")
revisa(T.pildoraTexto("  Volver a\nJam   Studio ") == "Volver a Jam Studio", "el texto de la píldora sin saltos ni espacios dobles")
let minPildora = T.escala.map { $0.tam * T.pildoraReduce }.min() ?? 0
revisa(minPildora >= 8, "ni la letra más chica de una píldora encogida baja de 8 pt (\(r2(minPildora)))")

print(fallos == 0 ? "OK: el tema se lee" : "FALLAN \(fallos)")
exit(fallos == 0 ? 0 : 1)
