// Pruebas de la pantalla de Los 4 (Alma/Los4PantallaReglas.swift; Juan, 17-dic-2026): el aviso de arriba (un pago siempre
// dice su trámite y lleva a una pestaña que existe; compra: null no es un pago), el chip de cada uno, las miniaturas (una por
// sitio, nunca de una pantalla privada), el resumen del Coordinador, la barra de direcciones y la voz.
//   swiftc Alma/Los4AyudaReglas.swift Alma/Los4PantallaReglas.swift Pruebas/Los4Pantalla/main.swift -o /tmp/los4pantalla && /tmp/los4pantalla
// Las corre el robot en cada PR (testflight.yml, «Probar la pantalla de Los 4»).
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
typealias P = Los4PantallaReglas
let secreto = Los4AyudaReglas.pareceSecreto

func ag(_ rol: String, _ estado: String = "libre", _ extra: [String: Any] = [:]) -> [String: Any] {
    var d: [String: Any] = ["rol": rol, "estado": estado, "compra": NSNull(), "pide": NSNull(), "pausa": NSNull(), "sitio": ""]
    for (k, v) in extra { d[k] = v }
    return d
}
let compra: [String: Any] = ["que": "Lámpara de escritorio.", "sitio": "tienda.test", "monto": 14, "moneda": "USD"]

// 1 · el error del aviso: compra: null (NSNull) no es un pago
let quietos: [String: Any] = ["agentes": ["coordinador", "buscador", "navegador", "revisor"].map { ag($0) }]
revisa(P.primero(quietos) == nil, "con compra: null en los cuatro, nadie pide pagar (antes salían los cuatro)")
revisa(P.pago(ag("coordinador")) == nil && P.chip(ag("coordinador")).texto == "LIBRE", "el Coordinador libre dice LIBRE, no «necesita tu sí»")

// 2 · un pago dice su trámite y lleva a una pestaña que existe
let v1: [String: Any] = ["agentes": [ag("coordinador", "trabajando"), ag("navegador", "durmiendo", ["compra": compra, "espera": "pago", "sitio": "tienda.test"])],
                         "mapa": ["objetivo": "Comprar una lámpara"]]
let a1 = P.primero(v1)
revisa(a1?.tipo == .pago && a1?.rol == "navegador", "el pago del Navegador sale arriba")
revisa(a1?.detalle == "Lámpara de escritorio · US$ 14 · en tienda.test", "dice qué se paga, cuánto y dónde")
revisa(a1?.destino == "navegador" && a1?.boton == "Abrir su pestaña", "y lleva a la pestaña del Navegador")
// La prueba que Juan pidió: ningún aviso de pago sin trámite o sin destino.
let raros: [[String: Any]] = [
    ["que": "", "sitio": "tienda.test", "monto": 3],         // sin trámite
    ["sitio": "tienda.test"],                                // sin qué
    ["que": "Café", "sitio": "", "monto": 0],                // sin sitio ni monto
    ["que": "Hotel", "sitio": "hotel.test", "monto": 120.5, "moneda": "EUR"],
]
for rol in P.roles {
    for c in raros {
        let v: [String: Any] = ["agentes": [ag(rol, "durmiendo", ["compra": c, "espera": "pago"])]]
        if let a = P.aviso(v, rol: rol), a.tipo == .pago {
            revisa(!(a.pago?.que ?? "").isEmpty && !a.detalle.isEmpty, "\(rol): el aviso de pago trae su trámite (\(a.detalle))")
            revisa(P.conPestana.contains(a.destino), "\(rol): el aviso de pago lleva a una pestaña que existe (\(a.destino))")
        }
    }
}
revisa(P.aviso(["agentes": [ag("navegador", "durmiendo", ["compra": ["sitio": "x.test", "monto": 2]])]], rol: "navegador") == nil,
       "una compra sin qué se paga no sale como pago")
let vc: [String: Any] = ["agentes": [ag("coordinador", "durmiendo", ["compra": compra]), ag("buscador", "trabajando", ["sitio": "tienda.test"])]]
revisa(P.aviso(vc, rol: "coordinador")?.destino == "buscador", "un pago del Coordinador lleva a la pestaña que está en ese sitio")
revisa(P.aviso(["agentes": [ag("coordinador", "durmiendo", ["compra": compra])]], rol: "coordinador")?.destino == "navegador", "y si nadie está ahí, a la del Navegador")
revisa(P.detallePago(P.Pago(que: "Hotel", sitio: "", monto: P.monto(120.5, moneda: "EUR"), tarjeta: false)) == "Hotel · EUR 120.50", "otra moneda, con sus centavos")

// 3 · el orden y los demás avisos
let v2: [String: Any] = ["agentes": [ag("buscador", "trabado", ["paso": "No encuentro la tienda."]),
                                     ag("revisor", "durmiendo", ["pausa": ["aviso": "Inicia sesión en banco.test"]]),
                                     ag("navegador", "trabajando", ["pide": ["que": "Borrar 2 fotos", "anuncio": "Casa"]])],
                         "mapa": ["objetivo": "Subir fotos"]]
revisa(P.primero(v2)?.tipo == .permiso && P.primero(v2)?.detalle == "Borrar 2 fotos · Casa", "el permiso va antes que «te toca» y que un trabado")
revisa(P.aviso(v2, rol: "revisor")?.titulo == "Te toca a ti" && P.aviso(v2, rol: "revisor")?.destino == "revisor", "«Te toca a ti» abre su pestaña")
revisa(P.aviso(v2, rol: "buscador")?.detalle == "No encuentro la tienda" && P.aviso(v2, rol: "buscador")?.titulo == "Se trabó", "un trabado dice dónde se quedó")
revisa(P.aviso(["agentes": [ag("coordinador", "trabado")], "mapa": ["objetivo": "Comprar"]], rol: "coordinador")?.boton == "Ver al Coordinador", "el Coordinador trabado lleva a su pantalla")
for v in [v1, v2, vc] { for r in P.roles { if let a = P.aviso(v, rol: r) { revisa(!a.destino.isEmpty && !a.titulo.isEmpty, "todo aviso dice qué y adónde lleva (\(r))") } } }

// 4 · el chip
revisa(P.chip(ag("buscador", "trabajando")) == P.Chip(texto: "EN CURSO", tono: .curso), "trabajando: EN CURSO")
revisa(P.chip(ag("buscador", "terminado")).texto == "LISTO" && P.chip(nil).texto == "LIBRE", "terminado: LISTO; sin datos: LIBRE")
revisa(P.chip(ag("navegador", "durmiendo", ["compra": compra])).tono == .espera && P.chip(ag("navegador", "trabajando", ["mano": true])).texto == "NAVEGAS TÚ",
       "te espera o navegas tú: el tono de Juan")

// 5 · las miniaturas
revisa(P.sumarFoto([], nueva: "a.test") == ["a.test"], "la primera foto")
revisa(P.sumarFoto(["b.test", "a.test"], nueva: "a.test") == ["a.test", "b.test"], "el mismo sitio reemplaza a su foto vieja y pasa adelante")
revisa(P.sumarFoto(["1", "2", "3", "4"], nueva: "5") == ["5", "1", "2", "3"], "como mucho 4")
revisa(P.sumarFoto(["a"], nueva: "") == ["a"], "sin sitio, nada")
revisa(P.puedeFotografiar(direccion: "https://www.tienda.test/lampara", privada: false, deJuan: false, cargando: false), "una página normal sí")
revisa(!P.puedeFotografiar(direccion: "https://banco.test/entrar", privada: true, deJuan: false, cargando: false), "una pantalla privada nunca")
revisa(!P.puedeFotografiar(direccion: "https://tienda.test/pagar", privada: false, deJuan: true, cargando: false), "la del pago nunca")
revisa(!P.puedeFotografiar(direccion: "https://www.tienda.test/lampara", privada: false, deJuan: false, cargando: false, enUso: true), "mientras Juan la usa, no")
revisa(!P.puedeFotografiar(direccion: "about:blank", privada: false, deJuan: false, cargando: false), "en blanco no")
revisa(P.sitio("https://www.tienda.test/x?y=1") == "tienda.test", "el sitio sin www")

// 6 · el Coordinador por dentro
let vm: [String: Any] = ["mapa": ["objetivo": "Comprar una lámpara.", "plan": "Buscar y comparar", "partes": [
    ["id": "1", "rol": "buscador", "que": "Buscar tres tiendas", "estado": "hecha"],
    ["id": "2", "rol": "navegador", "que": "Comparar precios", "estado": "tomada"]]]]
let r = P.resumen(vm)
revisa(r.tramite == "Comprar una lámpara" && r.reparte.count == 2 && r.junto.map(\.que) == ["Buscar tres tiendas"], "lo que reparte y lo que juntó")
revisa(r.reparte[1].trabaja && !r.vacio && P.resumen([:]).vacio, "la parte tomada trabaja; sin pedido, vacío")

// 7 · la barra de direcciones
revisa(P.direccion("tienda.test", pareceSecreto: secreto)?.absoluteString == "https://tienda.test", "una dirección se abre con https")
revisa(P.direccion("http://tienda.test/a", pareceSecreto: secreto)?.absoluteString == "https://tienda.test/a", "nunca http")
revisa(P.direccion("lámpara de escritorio", pareceSecreto: secreto)?.host == "www.google.com", "lo demás se busca")
revisa(P.direccion("   ", pareceSecreto: secreto) == nil && P.direccion("mi contraseña es hola", pareceSecreto: secreto) == nil, "vacío o una clave: nada")

// 8 · la voz
let z1 = P.voz("No la compres en esta tienda, métete a otratienda punto com", conPestana: true, pareceSecreto: secreto)
revisa(z1.corregir != nil && z1.ir?.absoluteString == "https://otratienda.com", "«métete a otratienda punto com»: va ahí y se lo dice al agente")
let z2 = P.voz("Busca la que tenga envío gratis", conPestana: true, pareceSecreto: secreto)
revisa(z2.corregir == "Busca la que tenga envío gratis" && z2.ir == nil, "sin sitio: solo la corrección")
revisa(P.voz("entra a Booking.com", conPestana: false, pareceSecreto: secreto).ir == nil, "el Coordinador no navega: solo la corrección")
revisa(P.voz("la tarjeta es 4111 1111 1111 1111", conPestana: true, pareceSecreto: secreto).secreto, "una tarjeta dicha no se manda")
revisa(P.voz("  ", conPestana: true, pareceSecreto: secreto) == P.Voz(corregir: nil, ir: nil, secreto: false), "nada dicho, nada")

print(fallos == 0 ? "OK: la pantalla de Los 4" : "FALLAN \(fallos)")
exit(fallos == 0 ? 0 : 1)
