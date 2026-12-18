// Pruebas de Una pieza por cosa (Alma/Piezas/PiezasReglas.swift; Hub Decisión 136): Los 4 de la pieza son los de siempre, la
// escala común crece en orden, los 6 estados se ven como dice piezas.json (en cola: más chico, tenue y con aro punteado) y la
// roca entra a la escala con sus tamaños de siempre (RocaTokens.Tam).
//   swiftc Alma/Piezas/PiezasTokens.swift Alma/Piezas/PiezasReglas.swift Alma/SesionesReglas.swift Alma/RocaTokens.swift Pruebas/Piezas/main.swift -o /tmp/piezas && /tmp/piezas
// Las corre el robot en cada PR (testflight.yml, «Probar las piezas»).
import CoreGraphics
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
typealias P = PiezasReglas
typealias T = PiezasTokens

// 1 · Los 4 de la pieza son los de siempre (SesionesReglas.Rol, la fuente de la app)
let roles = SesionesReglas.Rol.allCases
revisa(roles.map { $0.rawValue } == T.orden, "Los 4 en el mismo orden que el Hub")
revisa(roles.enumerated().allSatisfy { i, r in T.roles[i] == [r.nucleoHex, r.luzHex, r.haloHex, r.colorHex] }, "núcleo, luz, halo y punto: los de SesionesReglas.Rol")
revisa(roles.enumerated().allSatisfy { i, r in T.claros[i] == r.claroHex }, "su borde en claro: el de SesionesReglas.Rol.claroHex")
revisa(roles.enumerated().allSatisfy { i, r in P.rol(deColor: r.colorHex) == i } && P.rol(deColor: 0x123456) == nil, "quién es por su color de punto (la Actividad en vivo); otro color no es de Los 4")

// 2 · la escala común
revisa(P.Tam.pequeno.lado < P.Tam.mediano.lado && P.Tam.mediano.lado < P.Tam.grande.lado && P.Tam.grande.lado >= 44, "pequeño < mediano < grande (44 o más)")
revisa(P.Pildora.alto == 36 && P.Pildora.toque == 44 && P.Pildora.lado == P.Tam.pequeno.lado && P.Pildora.texto == "Los 4", "la píldora de Los 4: 36 de alto, 44 de toque, los 4 en pequeño y «Los 4»")

// 3 · los estados
revisa(P.Estado.allCases.map { $0.rawValue } == ["descansa", "en_cola", "trabaja", "te_toca", "listo", "trabado"], "los 6 estados, con los nombres de la web")
revisa(P.Estado.allCases.allSatisfy { T.Estados.todos[$0.rawValue] == $0.tokens }, "cada estado lee sus números de piezas.json")
let cola = P.Estado.enCola.tokens, descansa = P.Estado.descansa.tokens
revisa(cola.escala < descansa.escala && cola.opacidad < 1 && cola.punteado && cola.aro == .propio, "en cola no es parado: más chico, tenue y con su aro punteado")
revisa(P.Estado.trabaja.tokens.borde && !descansa.borde && P.aro(.descansa, rol: 0, claro: true) == nil, "solo trabajando enciende su borde; descansando, sin aro")
revisa(P.aro(.trabaja, rol: 2, claro: false) == 0x3D8BFF && P.aro(.trabaja, rol: 2, claro: true) == 0x1271FF && P.aro(.teToca, rol: 1, claro: true) == 0xE9826A && P.aro(.trabado, rol: 3, claro: false) == 0xE3A008,
       "el aro: su color (en claro, su tono hondo), te toca durazno, trabado ámbar")
revisa(P.Estado.de("trabajando") == .trabaja && P.Estado.de("toca") == .teToca && P.Estado.de("cola") == .enCola && P.Estado.de("apagado") == .trabado && P.Estado.de("en-cola") == .enCola && P.Estado.de(nil) == .descansa && P.Estado.de("raro") == .descansa,
       "lee los estados como los dicen las pantallas")
let l0 = P.latido(.teToca, t: 0.7, quieto: false), lq = P.latido(.teToca, t: 0.7, quieto: true), ln = P.latido(.trabaja, t: 0.7, quieto: false)
revisa(abs(l0.escala - 1.125) < 1e-9 && abs(l0.opacidad - 0.5) < 1e-9 && lq.escala == 1 && lq.opacidad == 1 && ln.escala == 1 && ln.opacidad == 1, "te toca late (1,4 s, crece hasta 1,25); con reducir movimiento y en los demás, quieto")
revisa(abs(P.aroDiametro(lado: 24) - 19.68) < 1e-9 && abs(P.aroAncho(lado: 24) - 2.4) < 1e-9 && P.aroAncho(lado: 8) == 1.2, "el aro: 0,82 de la caja y 0,1 de ancho (1,2 como mínimo)")

// 4 · la roca en la escala (su dibujo no cambia: sus tamaños de siempre)
revisa(P.rocaLado(.pequeno) == RocaTokens.Tam.chat && P.rocaLado(.mediano) == RocaTokens.Tam.bandeja && P.rocaLado(.mediano, uso: "boton") == RocaTokens.Tam.boton && P.rocaLado(.grande) == RocaTokens.Tam.llamada,
       "la roca: pequeño = chat, mediano = bandeja (o botón), grande = llamada (RocaTokens.Tam)")
revisa(P.rocaLado(.pequeno) < P.rocaLado(.mediano) && P.rocaLado(.mediano, uso: "boton") < P.rocaLado(.grande), "la roca crece con la escala")

if fallos > 0 { print("\(fallos) fallas"); exit(1) }
print("Las piezas: todo bien")
