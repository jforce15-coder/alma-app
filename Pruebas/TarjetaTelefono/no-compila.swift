// Lo que NO se puede escribir (Hub Decisión 071). Sin banderas compila: es el control. Con cada una, el compilador lo niega.
// Lo corre testflight.yml, «Probar tu tarjeta en este iPhone»: no-compila.sh
import Foundation

func prueba(_ p: TarjetaReglas.Permiso, _ campos: [TarjetaReglas.Pista]) {
    #if SI_SIN_HOJA
    _ = TarjetaTelefonoReglas.SiLlenar(p, Date())   // un sí sin que Juan toque «Llenar»
    #elseif FICHA_SIN_MIRAR
    _ = TarjetaReglas.Lista(p)   // una compra sin mirar si se usó, si hay tarjeta y si están los campos
    #elseif HOJA_SIN_FICHA
    _ = TarjetaTelefonoReglas.Pregunta(p, TarjetaTelefonoReglas.Descanso())   // la hoja con una compra sin mirar
    #elseif GRABANDO_SIN_MIRAR
    _ = TarjetaReglas.noPuede(p, url: nil)   // el permiso sin decir si la pantalla se graba
    #else
    guard let l = TarjetaReglas.lista(p, campos, sirve: true).ficha, var hoja = TarjetaTelefonoReglas.Pregunta(l, TarjetaTelefonoReglas.Descanso()) else { return }
    if case .si(let si)? = hoja.toca(.llenar) { _ = si.gastar() }
    _ = TarjetaReglas.noPuede(p, url: nil, grabando: false)
    #endif
}
