// Pruebas de las reglas de la navegación por voz (Alma/NavegadorVozReglas.swift). Corren solas, sin iOS, desde la raíz:
//   swiftc Alma/NavegadorVozReglas.swift Pruebas/NavegadorVoz/main.swift -o /tmp/navegador-voz && /tmp/navegador-voz
// Las corre el robot en cada PR (testflight.yml, «Probar la navegación por voz»). La tabla y el «ir» del JS se prueban en un
// navegador de verdad: node Pruebas/NavegadorVoz/pagina.mjs.
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
typealias R = NavegadorVozReglas
typealias E = NavegadorVozReglas.Elemento

func id(_ d: R.Decision) -> String {
    switch d {
    case .ir(let e): return "ir " + e.id
    case .dudar(let ops): return "dudar " + ops.map(\.id).joined(separator: ",")
    case .ninguna: return "ninguna"
    }
}

// Palabras
do {
    revisa(R.llano("Facturación Electrónica") == "facturacion electronica", "sin acentos ni mayúsculas")
    revisa(R.llano("¿Dónde está el Ñandú?") == "donde esta el nandu", "sin signos; la ñ queda n")
    revisa(R.consulta("Llévame a la sección de precios, por favor") == "precios", "«llévame a la sección de precios» busca «precios»")
    revisa(R.palabras(R.consulta("¿Dónde está la facturación?")) == ["facturacion"], "«dónde está la facturación» busca «facturacion»")
    revisa(R.palabras(R.consulta("quiero ver mis pedidos")) == ["pedidos"], "«quiero ver mis pedidos» busca «pedidos»")
    revisa(R.coincide("factura", "facturacion"), "la misma raíz cuenta")
    revisa(R.coincide("precios", "pricing") && R.coincide("facturacion", "billing"), "sinónimos en inglés")
    revisa(!R.coincide("pagar", "precios"), "pagar no es precios")
}

// Atajos sin modelo
do {
    revisa(R.atajo("Atrás") == .atras && R.atajo("Alma, regresa") == .atras, "atrás y «Alma, regresa»")
    revisa(R.atajo("adelante") == .adelante, "adelante")
    revisa(R.atajo("Recarga la página") == .recargar, "recargar")
    revisa(R.atajo("baja") == .abajo && R.atajo("sube") == .arriba, "bajar y subir una pantalla")
    revisa(R.atajo("hasta arriba") == .principio && R.atajo("al final") == .final, "al principio y al final")
    revisa(R.atajo("busca en la página horarios") == .buscarEnPagina("horarios"), "buscar una palabra en la página")
    revisa(R.atajo("cancela") == .cancelar && R.atajo("olvídalo") == .cancelar, "cancelar")
    revisa(R.atajo("llévame a precios") == nil && R.atajo("atrás de la casa") == nil, "lo demás no es atajo")
}

let menu = [
    E(id: "1", rol: "enlace", nombre: "Inicio", zona: "nav", ruta: "/"),
    E(id: "2", rol: "enlace", nombre: "Tarifas", zona: "nav", ruta: "/tarifas"),
    E(id: "3", rol: "enlace", nombre: "Contacto", zona: "nav", ruta: "/contacto"),
    E(id: "4", rol: "botón", nombre: "Pagar ahora", riesgo: true),
    E(id: "5", rol: "campo", nombre: "Buscar en el sitio"),
    E(id: "6", rol: "contraseña", nombre: "Contraseña", sensible: true),
    E(id: "7", rol: "enlace", nombre: "Contacto", ruta: "/contacto"),   // el mismo del pie
]

// Decidir
do {
    revisa(id(R.decidir("llévame a precios", menu)) == "ir 2", "«precios» encuentra «Tarifas»")
    revisa(id(R.decidir("contacto", menu)) == "ir 3", "el mismo enlace dos veces (menú y pie) no es duda: va el del menú")
    revisa(id(R.decidir("necesito ayuda", menu)) == "ir 3", "«ayuda» encuentra «Contacto»")
    revisa(id(R.decidir("horarios de atención", menu)) == "ninguna", "nada parecido: ninguna")
    revisa(id(R.decidir("busca", menu)) == "ninguna", "sin qué buscar: ninguna")
    if case .ir(let e) = R.decidir("pagar", menu) { revisa(e.riesgo, "«pagar» lo encuentra, pero marcado como riesgo (no se toca)") }
    else { revisa(false, "«pagar» encuentra el botón de pagar") }
    revisa(R.puntaje(["contrasena"], menu[5]) == 0, "un campo sensible nunca es candidato")
    revisa(R.puntaje(["sitio"], menu[4]) < R.puntaje(["sitio"], E(id: "z", rol: "enlace", nombre: "Buscar en el sitio")), "un campo pierde contra un enlace del mismo nombre")

    let cuentas = [E(id: "a", rol: "enlace", nombre: "Mi cuenta", zona: "nav", ruta: "/cuenta"),
                   E(id: "b", rol: "enlace", nombre: "Cuenta empresarial", zona: "nav", ruta: "/empresas/cuenta")]
    revisa(id(R.decidir("mi cuenta", cuentas)) == "dudar a,b", "dos parecidas: duda, primero la más cercana")
    let facturas = [E(id: "f", rol: "enlace", nombre: "Facturas", zona: "nav", ruta: "/facturas"),
                    E(id: "g", rol: "enlace", nombre: "Facturación electrónica", ruta: "/facturacion-electronica")]
    revisa(id(R.decidir("facturas", facturas)) == "ir f", "el nombre justo gana a uno más largo")
    let ingles = [E(id: "p", rol: "enlace", nombre: "Pricing", zona: "nav", ruta: "/pricing"),
                  E(id: "q", rol: "enlace", nombre: "Blog", zona: "nav", ruta: "/blog")]
    revisa(id(R.decidir("quiero ver los precios", ingles)) == "ir p", "un sitio en inglés: «precios» encuentra «Pricing»")
    let oculto = [E(id: "o", rol: "enlace", nombre: "Facturación", zona: "oculto", ruta: "/cuenta/facturacion")]
    revisa(id(R.decidir("facturación", oculto)) == "ir o", "un enlace de un menú cerrado también vale")
    let muchas = (1...8).map { E(id: "m\($0)", rol: "enlace", nombre: "Servicio \($0)", ruta: "/servicio-\($0)") }
    if case .dudar(let ops) = R.decidir("servicio", muchas) { revisa(ops.count == R.opcionesMax, "en la duda, como mucho \(R.opcionesMax) opciones") }
    else { revisa(false, "ocho iguales: duda") }
}

// Sin página: buscar en la web y abrir el sitio (Juan, 17-dic-2026: «muéstrame seguridad social de España»)
do {
    revisa(R.sinPagina("") && R.sinPagina("about:blank") && R.sinPagina("https://www.google.com/"), "pestaña vacía o en blanco: sin página")
    revisa(R.sinPagina("https://www.google.com/search?q=hola"), "en los resultados del buscador: sin página")
    revisa(!R.sinPagina("https://www.seg-social.es/wps/portal"), "un sitio abierto sí es página")
    revisa(R.oficial("sede.seg-social.gob.es") && R.oficial("usa.gov") && R.oficial("www.gov.uk") && R.oficial("portal.sat.gob.gt"), "dominios oficiales")
    revisa(!R.oficial("seg-social.es") && !R.oficial("es.wikipedia.org") && !R.oficial("gobierno-falso.com"), "los que no lo son")
    let resultados = [
        E(id: "w1", rol: "enlace", nombre: "Seguridad social - Wikipedia, la enciclopedia libre", dominio: "es.wikipedia.org"),
        E(id: "w2", rol: "enlace", nombre: "Seguridad Social: Inicio", dominio: "seg-social.es"),
        E(id: "w3", rol: "enlace", nombre: "Sede Electrónica de la Seguridad Social", dominio: "sede.seg-social.gob.es"),
        E(id: "w4", rol: "enlace", nombre: "Iniciar sesión - Google", dominio: "accounts.google.com"),
        E(id: "w5", rol: "enlace", nombre: "Informe de vida laboral", dominio: "sede.seg-social.gob.es"),
    ]
    let dicho = "Muéstrame seguridad social de España"
    revisa(R.elegirSitio(dicho, resultados)?.id == "w3", "«seguridad social de España» abre el sitio oficial (.gob.es)")
    revisa(R.resto(dicho, sitio: resultados[2]).isEmpty, "y no queda nada que buscar adentro")
    revisa(R.elegirSitio("muéstrame la vida laboral de la seguridad social de España", resultados)?.id == "w5", "algo de adentro: el resultado que lo nombra")
    revisa(R.resto("muéstrame la vida laboral en la seguridad social de España", sitio: resultados[2]) == "vida laboral", "lo que falta buscar adentro del sitio")
    revisa(R.elegirSitio("muéstrame google", [resultados[3]]) == nil, "nunca elige una página del buscador")
    revisa(R.elegirSitio("muéstrame España", resultados) == nil, "solo el país no dice qué sitio")
    revisa(id(R.decidir(dicho, [])) == "ninguna", "sin tabla: ninguna (la app va a la web)")
    // Sin internet o con el aviso de cookies del buscador: no hay resultados (no se dice «no vi un sitio claro»)
    revisa(R.hayResultados(resultados) && !R.hayResultados([resultados[3]]) && !R.hayResultados([]), "resultados: solo enlaces a otros sitios")
    // Unos resultados que ya estaban abiertos: solo un sitio con todo lo pedido (y del país); si no, se busca de nuevo
    revisa(R.elegirSitio(dicho, resultados, todas: true)?.id == "w3", "resultados abiertos: el oficial con todo lo pedido")
    revisa(R.elegirSitio("muéstrame seguridad social de Guatemala", resultados, todas: true) == nil, "otro país: se busca de nuevo")
    revisa(R.elegirSitio("muéstrame el clima de mañana", resultados, todas: true) == nil, "otra cosa: se busca de nuevo")
    // Con la página ya abierta
    revisa(R.yaAqui(dicho, titulo: "Seguridad Social: Inicio", host: "www.seg-social.es"), "la misma petición con el sitio abierto: ya estás ahí")
    revisa(!R.yaAqui("muéstrame la vida laboral", titulo: "Seguridad Social: Inicio", host: "www.seg-social.es"), "algo de adentro: no está ahí todavía")
    revisa(!R.yaAqui(dicho, titulo: "Alquileres de vacaciones", host: "www.ejemplo.com"), "en otro sitio: no")
    revisa(R.enEsteSitio("busca horarios en esta página") && !R.enEsteSitio(dicho), "buscar en este sitio solo si se dice")
}

// La respuesta del Hub y lo que se le manda
do {
    let ops = [menu[1], menu[2]]
    revisa(R.elegido(2, de: ops)?.id == "3", "el Hub dice 2: la segunda")
    revisa(R.elegido(0, de: ops) == nil && R.elegido(9, de: ops) == nil && R.elegido(-1, de: ops) == nil, "0 o un número raro: ninguna")
    let h = R.paraHub([E(id: "x", rol: "enlace", nombre: String(repeating: "n", count: 200), ruta: "/r")], direccion: { $0 }, texto: { $0 })
    revisa(h.count == 1 && h[0]["id"] == nil && (h[0]["n"] as? Int) == 1, "al Hub va el número, nunca el id de la página")
    revisa((h[0]["nombre"] as? String)?.count == 70, "el nombre va recortado")
    // Se limpia antes de cortar: lo de después de la letra 80 también cuenta, y nunca va la ruta abierta de la pantalla.
    let larga = "/" + String(repeating: "a", count: 90) + "?token=ab%31234"
    var vio: [String] = []
    let k = R.paraHub([E(id: "x", rol: "enlace", nombre: String(repeating: "n", count: 60) + " https://x.example/?token=ab1234", ruta: "/a?token=ab1234", camino: larga)],
                      direccion: { vio.append($0); return $0.replacingOccurrences(of: "ab%31234", with: "X") }, texto: { vio.append($0); return $0.replacingOccurrences(of: "ab1234", with: "X") })
    revisa(vio.contains(larga) && vio.contains { $0.hasSuffix("ab1234") } && !"\(k)".contains("ab1"), "la ruta y el nombre se limpian enteros, antes de cortarlos")
    revisa(R.buscador(menu)?.id == "5", "el buscador del sitio")
    revisa(R.buscador([menu[5]]) == nil, "un campo sensible no es buscador")
}

// El inicio de sesión
do {
    revisa(R.esLogin(clave: true, codigo: false, titulos: ""), "una contraseña a la vista es inicio de sesión")
    revisa(R.esLogin(clave: false, codigo: true, titulos: ""), "un código a la vista también")
    revisa(R.esLogin(clave: false, codigo: false, titulos: "Iniciar sesión | Banco"), "lo dice el título")
    revisa(R.esLogin(clave: false, codigo: false, titulos: "Sign in to your account"), "en inglés también")
    revisa(!R.esLogin(clave: false, codigo: false, titulos: "Precios y planes"), "una página normal no")
    revisa(R.pideLogin("llévame a iniciar sesión") && R.pideLogin("quiero entrar"), "pedir el inicio de sesión es llegar ahí")
    revisa(!R.pideLogin("precios"), "pedir precios no")
}

// El «sí» con la voz: a esa pregunta, en esa página y por poco rato
do {
    revisa(["Sí", "sí, por favor", "Tócalo", "dale"].allSatisfy { R.contesta($0) == true }, "un sí claro es un sí")
    revisa(["No", "cancelar", "mejor no"].allSatisfy { R.contesta($0) == false }, "un no es un no")
    revisa(["sí pero espera", "sitios de playa", "no sé", "abre reservas", ""].allSatisfy { R.contesta($0) == nil }, "lo demás no contesta")
    let ya = Date(), p = R.Pregunta(elemento: E(id: "1", rol: "botón", nombre: "Actualizar número"), que: "Tocar", direccion: "https://a.test/x", hasta: ya.addingTimeInterval(R.preguntaVale))
    revisa(R.sigueValiendo(p, direccion: "https://a.test/x", ahora: ya), "en la misma página vale")
    revisa(!R.sigueValiendo(p, direccion: "https://a.test/y", ahora: ya) && !R.sigueValiendo(p, direccion: "https://a.test/x", ahora: ya.addingTimeInterval(31)), "en otra página o pasados 30 segundos, no")
}

// Lo que dice y cómo se entra
do {
    revisa(R.fraseLogin == "Aquí está el inicio de sesión. Te toca a ti.", "la frase del inicio de sesión")
    revisa(R.corto(String(repeating: "a", count: 60)).count == 48, "las frases recortan los nombres largos")
    revisa(R.fraseNinguna("llévame a horarios").contains("«horarios»"), "«no encontré» dice lo que se buscó, sin la forma de pedirlo")
    revisa(R.fraseYaAqui("Seguridad Social") == "Ya estás en «Seguridad Social».", "ya estás ahí")
    // Toda frase se dice en voz alta: corta (cabe en la burbuja de 3 líneas) y termina en punto o en «…»
    let largo = String(repeating: "Nombre muy largo de una opción ", count: 4)
    let frases = [R.fraseLogin, R.fraseRiesgo(largo), R.frasePregunta(largo), R.fraseNoLoToco, R.fraseLlegada(nombre: largo, titulo: largo), R.fraseIgual(largo),
                  R.fraseNinguna(largo), R.fraseBuscador, R.fraseNoOi, R.fraseTapado, R.fraseYaAqui(largo), R.fraseBuscandoWeb,
                  R.fraseSinResultados, R.fraseSinSitio(largo), R.fraseSitioSinResto(sitio: largo, resto: largo), R.fraseMicOcupado,
                  R.fraseSinDictado, R.frasePermisos, R.fraseMicNo, R.fraseSinRespuesta, R.fraseCambio, R.fraseSinAtras,
                  R.fraseSinAdelante, R.fraseNoBusca]
    revisa(frases.allSatisfy { $0.count <= 110 }, "toda frase cabe en la burbuja (110 letras o menos)")
    revisa(frases.allSatisfy { $0.hasSuffix(".") || $0.hasSuffix("…") }, "toda frase termina en punto")
}

if fallos > 0 { print("\(fallos) pruebas fallaron"); exit(1) }
print("Todas las pruebas de la navegación por voz pasan.")
