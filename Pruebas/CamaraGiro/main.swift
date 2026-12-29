// Pruebas del giro de la Cámara en vivo (Moments/CamaraGiroReglas.swift; Juan, 14-dic-2026: la app se cerraba al girar el
// teléfono de horizontal a vertical con la cámara abierta): el coordinador de giro solo se rehace si cambia el lente, los
// ángulos que se ponen a la conexión, y el acomodo y las medidas cuando SwiftUI da un tamaño de paso durante el giro.
//   swiftc Moments/CamaraGiroReglas.swift Pruebas/CamaraGiro/main.swift -o /tmp/camaragiro && /tmp/camaragiro
// Las corre el robot en cada PR (testflight.yml, «Probar el giro de la Cámara»).
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
typealias G = CamaraGiroReglas

// MARK: - El coordinador de giro

revisa(!G.rehacerGiro(lenteAntes: "trasera", lenteAhora: "trasera", hayCoordinador: true, capaConectada: true),
       "girar el teléfono (mismo lente) no rehace el coordinador")
revisa(G.rehacerGiro(lenteAntes: "trasera", lenteAhora: "normal", hayCoordinador: true, capaConectada: true),
       "otro lente (el Moment con el lente normal solo) sí lo rehace")
revisa(G.rehacerGiro(lenteAntes: nil, lenteAhora: "trasera", hayCoordinador: false, capaConectada: true),
       "la primera vez, con la capa conectada, se arma")
revisa(!G.rehacerGiro(lenteAntes: nil, lenteAhora: "trasera", hayCoordinador: false, capaConectada: false),
       "sin conexión de la capa con la sesión, espera (no se arma sobre una capa suelta)")
revisa(!G.rehacerGiro(lenteAntes: "trasera", lenteAhora: nil, hayCoordinador: false, capaConectada: true),
       "sin lente todavía, espera")
revisa(G.rehacerGiro(lenteAntes: "trasera", lenteAhora: "trasera", hayCoordinador: false, capaConectada: true),
       "si se perdió el coordinador, se vuelve a armar")

// MARK: - Ángulos

revisa(G.angulo(0) == 0 && G.angulo(90) == 90 && G.angulo(180) == 180 && G.angulo(270) == 270, "los cuatro ángulos de siempre pasan igual")
revisa(G.angulo(360) == 0 && G.angulo(450) == 90 && G.angulo(-90) == 270, "fuera de 0 a 360, se lleva a su vuelta")
revisa(G.angulo(89.6) == 90 && G.angulo(181) == 180 && G.angulo(359) == 0, "casi derecho: al múltiplo de 90 más cercano")
revisa(G.angulo(.nan) == nil && G.angulo(.infinity) == nil && G.angulo(-Double.infinity) == nil, "un ángulo que no es número no se pone")
revisa(G.anguloCaptura(nil) == 90 && G.anguloCaptura(0) == 0 && G.anguloCaptura(Double.nan) == 90, "sin coordinador, la foto sale vertical")

// MARK: - Acomodo y medidas durante el giro

revisa(G.horizontal(ancho: 844, alto: 390, antes: false), "en horizontal, A · Placa clásica")
revisa(!G.horizontal(ancho: 390, alto: 844, antes: true), "en vertical, B · Perillas al pulgar")
revisa(G.horizontal(ancho: 0, alto: 0, antes: true) && !G.horizontal(ancho: 0, alto: 0, antes: false), "con 0 × 0 a medio giro, se queda el de antes")
revisa(G.horizontal(ancho: .nan, alto: 390, antes: true) && !G.horizontal(ancho: 844, alto: .infinity, antes: false), "con una medida que no es número, también")
revisa(!G.medidaValida(ancho: 1, alto: 500) && G.medidaValida(ancho: 2, alto: 2), "una medida de 1 punto no sirve para elegir")
revisa(G.medida(-8) == 0 && G.medida(.nan) == 0 && G.medida(.infinity) == 0 && G.medida(48) == 48, "un .frame nunca negativo ni infinito")

if fallos > 0 { print("\(fallos) fallaron"); exit(1) }
print("Todo bien")
