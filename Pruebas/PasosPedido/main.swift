// Pruebas de los Pasos del pedido (PasosPedidoReglas): de dónde sale cada paso, C y B con su reloj, los 30 s, a dónde se puede
// volver, qué se fotografía y las medidas de la página.
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
typealias P = PasosPedidoReglas
typealias L = P.Linea
let U = "https://www.casaclara.ejemplo"
func nueva() -> L { L(pedido: "p1", sitio: "casaclara.ejemplo", destino: "Cambia mi teléfono al que termina en 21.") }
func vista(_ faltan: [String] = [], pedido: String? = "p1", cerrados: [[String: Any]]? = [], partes: [[String: Any]] = []) -> [String: Any] {
    var v: [String: Any] = ["agentes": [["rol": "buscador", "faltan": ["no es suyo"]], ["rol": "navegador", "faltan": faltan]]]
    if let pedido { v["mapa"] = ["pedido": pedido, "partes": partes] } else { v["mapa"] = NSNull() }
    if let cerrados { v["cerrados"] = cerrados }
    return v
}
func da(_ l: inout L, _ n: String, _ a: String = "abrir", ok: Bool = true, url: String? = U + "/cuenta", envio: Bool = false) {
    l.corre(dice: n, accion: a); l.corrio(ok: ok, url: url, envio: envio)
}
func son(_ l: L) -> [String] { l.nodos.map { $0.nombre + "|\($0.estado)" } }

// 1 · los pasos salen de lo que pasó, nunca de más
var a = nueva()
revisa(a.destino == "Cambia mi teléfono al que termina en 21" && son(a) == ["Leer tu pedido|ahora"], "empieza con el destino y lo que hacen ahora")
da(&a, "Abrir tu cuenta."); da(&a, "Abrir tus datos", url: U + "/datos"); a.corre(dice: "Escribir el número", accion: "escribir")
a.pon(vista(["Escribir el numero", "Guardar", "Guardar"], partes: [["que": "Comprobar el cambio", "estado": "libre"], ["que": "Cambiar el teléfono", "estado": "tomada"]]))
revisa(son(a) == ["Abrir tu cuenta|hecho", "Abrir tus datos|hecho", "Escribir el número|ahora", "Guardar|falta", "Comprobar el cambio|falta"] && a.actual == 2, "hechos, el de ahora y lo que falta (del agente y del plan), sin repetir")
var b = nueva(); da(&b, "Abrir tu cuenta"); da(&b, "Tocar Editar", "tocar", ok: false); da(&b, "Tocar el lápiz", "tocar")
revisa(b.pasos.map(\.nombre) == ["Abrir tu cuenta", "Tocar el lápiz"], "uno que no salió no se cuenta como dado")
b.corre(dice: "Leer la página", accion: "leer")
revisa(b.pasos.count == 2 && son(b).last == "Leer la página|ahora", "mirar no es un paso: solo se ve mientras pasa")
b.corrio(ok: true, url: nil, envio: false); revisa(b.pasos[1].url == U + "/cuenta", "y no le cambia la página al anterior")
da(&b, "Tocar el lápiz", "tocar", url: U + "/editar"); revisa(b.pasos.count == 2 && b.pasos[1].url == U + "/editar", "el mismo paso otra vez no se repite en la línea")
b.pon(vista(["a", "Uno", "Dos", "Tres", "Cuatro", "Cinco", "Seis", "Siete"])); revisa(b.faltan.count == P.faltanTope, "lo que falta tiene tope")
b.pon(vista([])); revisa(b.faltan.isEmpty, "si el agente ya no sabe qué falta, no se inventa")
revisa(P.nombre(dice: "", accion: "tocar") == "Tocar un botón" && P.nombre(dice: "Escribir la contraseña Perro1234", accion: "escribir") == "Escribir", "sin nombre, o con un secreto, solo la acción")

// 2 · le toca a Juan
var c = nueva(); da(&c, "Abrir tus datos", url: U + "/datos"); c.corre(dice: "Guardar el número", accion: "tocar"); c.leToca("Guardar")
revisa(c.fase == .toca("Guardar") && c.nodos.last?.estado == .toca && P.detalle(c, 1, aqui: false).contains("«Guardar»"), "«Te toca a ti» dice cuál botón")
if case .no(let p) = P.volver(c, 0) { revisa(p.contains("Listo"), "mientras le toca, no se vuelve: se perdería") } else { revisa(false, "mientras le toca, no se vuelve") }
c.dijoListo(); revisa(c.fase == .trabaja && c.pasos[1].hecho && c.pasos[1].cambio && P.avisa(c, 0), "con su «Listo» sigue, y volver avisa que no lo deshace")
var c2 = nueva(); c2.dijoListo(); revisa(c2.fase == .trabaja && c2.pasos.isEmpty, "un «Listo» que nadie esperaba no hace nada")
c2.corre(dice: "Abrir la página", accion: "abrir"); c2.leToca(""); revisa(c2.fase == .toca("") && c2.pasos.map(\.nombre) == [P.tuParte] && P.detalle(c2, 0, aqui: false).contains("Listo"), "una pantalla privada también le toca")

// 3 · cómo termina lo dice el Hub
var d = a; d.pon(vista(pedido: nil, cerrados: [["id": "p1", "estado": "hecho"]]))
revisa(d.fase == .llego && d.faltan.isEmpty && d.nodos.allSatisfy { $0.estado == .hecho } && d.actual == d.nodos.count, "hecho: llegó, y no queda nada a medias")
d.corre(dice: "Otro", accion: "abrir"); d.pon(vista(["x y z"])); revisa(d.fase == .llego && d.pasos.count == 2, "después de llegar nada la mueve")
for (e, falla) in [("trabado", true), ("tope", true), ("cancelado", false), ("pendiente", false), ("", false)] {
    var x = a; x.cierra(e)
    if falla { if case .falla = x.fase { revisa(x.nodos.contains { $0.estado == .falla }, e + ": falló") } else { revisa(false, e + ": falló") } }
    else { if case .termino = x.fase { revisa(!x.nodos.contains { $0.estado == .ahora }, e + ": terminó, sin decir que llegó") } else { revisa(false, e + ": terminó") } }
}
var v = a; v.pon(vista(pedido: "p9")); revisa(v.fase == .trabaja, "otro pedido delante no lo cierra")
v = nueva(); v.pon(vista(pedido: nil, cerrados: nil)); revisa(v.fase == .trabaja, "Hub de antes: sin haberlo visto, no ha terminado")
v.pon(vista(cerrados: nil)); v.pon(vista(pedido: nil, cerrados: nil)); if case .termino = v.fase { revisa(true, "Hub de antes: terminó, sin decir que llegó") } else { revisa(false, "Hub de antes: terminó") }

// 4 · volver: solo pidiendo la página, del mismo sitio y que no haga nada
var w = nueva()
for (n, u, e) in [("Cuenta", U + "/cuenta", false), ("Resultado", U + "/resultado", true), ("Otro sitio", "https://otro.ejemplo/a", false), ("Salir", U + "/logout", false), ("Borrar", U + "/fotos/9/delete", false),
                  ("Sin cifrar", "http://www.casaclara.ejemplo/a", false), ("Datos", "https://casaclara.ejemplo/datos?vista=2", false)] { da(&w, n, url: u, envio: e) }
da(&w, "Sin página", url: nil); w.corre(dice: "Ahora", accion: "abrir")
revisa((0..<9).map { if case .si = P.volver(w, $0) { return true }; return false } == [true, false, false, false, false, false, true, false, false], "vuelve a lo que se abre pidiéndolo; a un formulario, otro sitio, salir, borrar o el de ahora, no")
if case .no(let p) = P.volver(w, 1) { revisa(p.contains("formulario"), "un formulario enviado nunca se repite, y lo dice") }
revisa(P.volver(w, 99) == .no("") && P.volver(w, -1) == .no(""), "un paso que no existe, no")
revisa(!P.avisa(w, 6) && P.avisa(w, 0) && P.detalle(w, 0, aqui: false) == P.noDeshace, "si después se envió algo, lo avisa")

// 5 · las fotos
revisa(P.foto(url: U + "/cuenta", titulo: "Casa", delicada: false, guardaSesion: true, cargando: false), "una página cualquiera, sí")
revisa(!P.foto(url: U, titulo: "Casa", delicada: true, guardaSesion: true, cargando: false) && !P.foto(url: U, titulo: "Casa", delicada: false, guardaSesion: false, cargando: false) && !P.foto(url: U, titulo: "Casa", delicada: false, guardaSesion: true, cargando: true)
    && !P.foto(url: U + "/checkout", titulo: "Casa", delicada: false, guardaSesion: true, cargando: false) && !P.foto(url: U + "/pagar/3", titulo: "Casa", delicada: false, guardaSesion: true, cargando: false) && !P.foto(url: "http://x.ejemplo", titulo: "Casa", delicada: false, guardaSesion: true, cargando: false),
    "contraseña o pago a la vista, pestaña privada, a medio cargar, dirección de pago o sin cifrar: un dibujo")

for (u, ti) in [("https://www.bbva.es/", ""), ("https://online.bi.com.gt/x", ""), ("https://www.mibanco.ejemplo/", ""), (U + "/account/payouts", ""), (U + "/a", "Tu saldo · Casa Clara"), (U + "/a", "Estado de cuenta"),
                (U + "/a?tab=transacciones", ""), (U + "/#/BillingHistory", ""), (U + "/a", "Facturación")] { revisa(P.deDinero(url: u, titulo: ti) && !P.foto(url: u, titulo: ti, delicada: false, guardaSesion: true, cargando: false), "de dinero, un dibujo: " + u + " " + ti) }
for (u, ti) in [(U + "/datos", "Datos personales"), ("https://www.airbnb.com/hosting", "Tus anuncios"), (U + "/bancales", "Huerto")] { revisa(!P.deDinero(url: u, titulo: ti), "con foto: " + u) }
revisa(BloqueoReglas.esDeTrabajo("www.bbva.es") && BloqueoReglas.esDeTrabajo("icloud.com") && !BloqueoReglas.bancos.contains("airbnb.com"), "los bancos siguen siendo sitios de trabajo")
revisa(!P.olvidaFotos(terminoHace: 60) && P.olvidaFotos(terminoHace: 180) && P.olvidaFotos(terminoHace: -1), "a los 3 min de terminar, las fotos se borran aunque la línea siga")

// 5b · formularios, reintentar y secretos
let u0 = URL(string: U + "/a")!, uB = URL(string: U + "/b?q=1")!
var fo = P.Formulario(); revisa(!fo.enviado, "sin formulario")
fo.sale(enviado: true, desde: u0, hacia: uB); revisa(fo.enviado && !fo.pagina, "uno en camino ya cuenta"); fo.entra(); revisa(fo.enviado, "y la página a la que llegó, también por GET")
fo.sale(enviado: false, desde: uB, hacia: URL(string: U + "/b?q=1#x")!); fo.descarta(); revisa(fo.enviado, "un ancla no la limpia")
fo.sale(enviado: false, desde: uB, hacia: u0); fo.entra(); revisa(!fo.enviado, "un enlace a otra página, sí")
fo.sale(enviado: true, desde: u0, hacia: uB); fo.descarta(); revisa(!fo.enviado, "si no entró, sigue la de antes"); fo.entra(); revisa(fo.enviado, "sin saber de dónde salió, cuenta como enviada")
fo.sale(enviado: false, recarga: true, desde: uB, hacia: uB); fo.entra(); revisa(fo.enviado, "recargar no borra la marca"); fo.sale(enviado: false, desde: uB, hacia: u0); fo.entra(); fo.sale(enviado: false, recarga: true, desde: u0, hacia: u0); fo.entra(); revisa(!fo.enviado, "recargar una página normal no la marca")
revisa(P.noReintenta(url: u0, sitio: "casaclara.ejemplo") == nil && P.noReintenta(url: URL(string: "https://otro.ejemplo/"), sitio: "casaclara.ejemplo")?.contains("casaclara.ejemplo") == true && P.noReintenta(url: nil, sitio: "casaclara.ejemplo") != nil, "Reintentar, solo en el sitio del pedido")
var sec = nueva(); sec.pon(vista(["Escribir la contraseña Perro1234", "Guardar"], partes: [["que": "Usar el token abc", "estado": "libre"], ["que": "Pagar con 4111 1111 1111 1111", "estado": "libre"], ["que": "Comprobar", "estado": "libre"]]))
revisa(sec.faltan == ["Guardar", "Comprobar"], "lo que falta y las partes del plan, sin nada que parezca un secreto")

// 6 · C, luego B, y quién manda
typealias R = P.Reloj
func pasa(_ r: inout R, _ s: Int, _ f: P.Fase = .trabaja, abierto: Bool = false, volvio: Bool = false) -> Bool { var x = false; for _ in 0..<s { x = r.pasa(1, fase: f, abierto: abierto, volvio: volvio) }; return x }
var r = R(); _ = pasa(&r, 7); revisa(r.estilo == .fotos, "empieza en C"); _ = pasa(&r, 1); revisa(r.estilo == .carril, "a los 8 s, B")
r.cambia(); _ = pasa(&r, 600); revisa(r.estilo == .fotos && r.elegida, "si Juan vuelve a C, el reloj no se la quita")
r.cambia(); _ = pasa(&r, 60); revisa(r.estilo == .carril && !r.elegida, "si la encoge, se queda en B")
r = R(); _ = pasa(&r, 7); r.toco(); _ = pasa(&r, 7); revisa(r.estilo == .fotos, "tocarla empieza los 8 s otra vez")
r = R(); _ = pasa(&r, 7); _ = pasa(&r, 60, abierto: true); _ = pasa(&r, 60, .falla("x")); _ = pasa(&r, 60, .toca("")); _ = pasa(&r, 7); revisa(r.estilo == .fotos, "con un paso abierto, una falla o «Te toca a ti», no pasa sola")

// 7 · los 30 s
r = R(); revisa(!pasa(&r, 29, .llego) && pasa(&r, 1, .llego), "se va a los 30 s de llegar")
r = R(); _ = pasa(&r, 20, .llego); revisa(!pasa(&r, 90, .llego, abierto: true) && !pasa(&r, 90, .llego, volvio: true) && r.quedan == 10 && pasa(&r, 10, .llego), "la cuenta espera con un paso abierto o si volvió a una página, y sigue donde iba")
r = R(); revisa(!pasa(&r, 7200) && !pasa(&r, 300, .falla("x")) && !pasa(&r, 300, .toca("x")) && pasa(&r, 30, .termino("x")), "trabajando, con una falla o tocándole a Juan, no se va")
r = R(); revisa(r.pasa(45, fase: .llego, abierto: false, volvio: false), "con la app al fondo también cuenta")
r = R(); revisa(!r.pasa(-5, fase: .llego, abierto: false, volvio: false) && r.llego == 0, "un reloj que se atrasa no cuenta")

// 8 · la página cede el ancho, sin volver a acomodarse entre C y B
for (an, al) in [(320.0, 500.0), (390.0, 700.0), (430.0, 800.0), (844.0, 260.0), (820.0, 1000.0), (1180.0, 700.0)] {
    let f = P.ancho(.fotos, pantalla: an, alto: al), c = P.pagina(ancho: an, alto: al, linea: f), b = P.pagina(ancho: an, alto: al, linea: P.ancho(.carril, pantalla: an, alto: al))
    revisa(c.ancho == b.ancho && b.escala == 1 && c.escala >= 0.8 && abs(c.ancho * c.escala - (an - f)) < 0.01 && abs(c.alto * c.escala - al) < 0.01, "\(Int(an)) de ancho: el mismo acomodo en C y en B, y llena su lugar")
}
revisa(P.pagina(ancho: 390, alto: 700, linea: 0) == (390, 700, 1), "sin pedido, la página entera")
revisa(P.ancho(.fotos, pantalla: 820, alto: 1000) == 150 && P.ancho(.fotos, pantalla: 844, alto: 260) == 98 && P.Medida.carril >= P.Medida.tocar && P.Medida.tocar >= 44, "iPad, más ancha; todo se toca en 44")
var g = nueva(); for i in 1...8 { da(&g, "Paso número \(i)") }
revisa(P.juntos(g) == 6 && P.juntos(a) == 0, "en B, muchos pasos hechos se juntan")
revisa(P.voz(a, 1, aqui: false) == "Paso 2 de 5: Abrir tus datos, hecho" && P.voz(a, 5, aqui: false).hasPrefix("Destino: ") && P.voz(a, 0, aqui: true).hasSuffix("aquí estás"), "VoiceOver dice el paso, su estado y el destino")

if fallos > 0 { print("\n\(fallos) fallo(s)"); exit(1) }
print("\nTodo bien")
