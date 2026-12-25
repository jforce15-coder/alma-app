// Pruebas del encabezado de Moments (Moments/EncabezadoMomentsReglas.swift; Juan, 16-dic-2026: «el encabezado debe de minimizarse
// para que se pueda ocultar… como un navigation bar invisible, para que… la imagen todavía se mire más hasta arriba»).
//   swiftc Moments/MomentsReglas.swift Moments/EncabezadoMomentsReglas.swift Pruebas/EncabezadoMoments/main.swift -o /tmp/encabezado && /tmp/encabezado
// Las corre el robot en cada PR (testflight.yml, «Probar el encabezado de Moments»).
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
typealias E = EncabezadoMomentsReglas

// MARK: - Solo en Moments

revisa(E.seEsconde(.moments) && !E.seEsconde(.foto) && !E.seEsconde(.video), "solo en Moments el encabezado flota y se esconde")
revisa(E.imagenSube(.moments, arriba: 59) == 59 && E.imagenSube(.foto, arriba: 59) == 0 && E.imagenSube(.moments, arriba: -3) == 0,
       "en Moments la imagen sube hasta el borde (bajo la isla); en Foto y Video, no")
revisa(E.avisosBajan(.moments) == E.franja && E.avisosBajan(.video) == 0, "los avisos de la imagen quedan debajo de la isla y de la franja")
let foto = E.Estado()
revisa(foto.seVe(.foto, grabando: false) && foto.seVe(.video, grabando: true), "en Foto y Video el encabezado se ve siempre, en su lugar")

// MARK: - Se esconde solo y vuelve con un toque o deslizando

var e = E.Estado()
revisa(!e.seVe(.moments, grabando: false), "antes de traerlo no se ve")
let v1 = e.traer(grabando: false)
revisa(v1 != nil && e.seVe(.moments, grabando: false), "al entrar se ve (para saber que existe)")
e.vencio(v1!)
revisa(!e.seVe(.moments, grabando: false), "y a los segundos se esconde solo")
revisa(E.seVe >= 2 && E.seVe <= 5, "se ve entre 2 y 5 s (\(E.seVe) s)")
let v2 = e.traer(grabando: false)!
let v3 = e.traer(grabando: false)!
e.vencio(v2)
revisa(e.seVe(.moments, grabando: false), "usarlo otra vez lo deja otro rato (la cuenta vieja no lo esconde)")
e.vencio(v3)
revisa(!e.seVe(.moments, grabando: false), "la cuenta nueva sí lo esconde")
let v4 = e.traer(grabando: false)!
e.esconder()
revisa(!e.seVe(.moments, grabando: false), "al grabar se esconde ya")
e.vencio(v4)
revisa(e.traer(grabando: true) == nil && !e.seVe(.moments, grabando: false), "grabando no se trae")
_ = e.traer(grabando: false)
revisa(!e.seVe(.moments, grabando: true), "y mientras graba nunca se ve")

// MARK: - La franja de arriba: un toque o deslizar hacia abajo

revisa(E.trae(dx: 0, dy: 0) && E.trae(dx: 4, dy: 3), "un toque en la franja de arriba lo trae")
revisa(E.trae(dx: 3, dy: 30), "deslizar hacia abajo desde el borde lo trae")
revisa(!E.trae(dx: 40, dy: 15), "deslizar de lado no lo trae")
revisa(!E.trae(dx: 0, dy: -30), "deslizar hacia arriba no lo trae")
revisa(E.franja >= 20 && E.franja <= 44, "la franja es chica: no tapa los avisos de la imagen")

if fallos > 0 { print("\(fallos) fallaron"); exit(1) }
print("Todo bien")
