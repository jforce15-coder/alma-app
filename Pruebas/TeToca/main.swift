// Pruebas de «Te toca a ti» (Alma/TeTocaReglas.swift; Juan, 13-dic-2026): cuándo sale la ventanita, cuál va primero, qué
// dice, cuándo vuelve a salir si Juan la cierra y dónde se acomoda. Corren solas, sin iOS, desde la raíz del repo:
//   swiftc Alma/TeTocaReglas.swift Alma/EnfoqueReglas.swift Pruebas/TeToca/main.swift -o /tmp/tetoca && /tmp/tetoca
// Las corre el robot en cada PR (testflight.yml, «Probar Te toca a ti»).
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
typealias T = TeTocaReglas

func nav(_ estado: String = "durmiendo", espera: String = "", pausa: String? = nil, local: String? = nil, pide: String? = nil, sitio: String = "airbnb.com") -> T.Agente {
    T.Agente(rol: "navegador", nombre: "Navegador", estado: estado, espera: espera, sitio: sitio, pausa: pausa, privadaLocal: local, pide: pide)
}

// Cuándo hay aviso
do {
    revisa(T.aviso(nav(pausa: "clave"))?.que == .clave, "el Hub dice pantalla privada (entrar): aviso")
    revisa(T.aviso(nav("trabajando", local: "captcha"))?.que == .captcha, "la pestaña ve un captcha con un encargo abierto: aviso")
    revisa(T.aviso(nav("libre", local: "clave")) == nil && T.aviso(nav("terminado", local: "clave")) == nil, "una pestaña olvidada en una página de entrar no avisa si el agente descansa")
    revisa(T.aviso(nav(espera: "pago"))?.que == .pago, "llegó al pago: aviso «Aprobar pago»")
    revisa(T.aviso(nav(pide: "Borrar 3 fotos viejas"))?.que == .permiso, "pidió permiso para borrar: aviso")
    revisa(T.aviso(nav(espera: "pagina")) == nil && T.aviso(nav("trabajando")) == nil, "trabajando o esperando su página no molesta a Juan")
    revisa(T.aviso(nav(pausa: "otra cosa")) == nil && T.aviso(nav(pausa: "safari")) == nil, "un motivo raro no inventa un aviso")
    var saf = nav(espera: "pagina"); saf.esperaSafari = true
    revisa(T.aviso(saf)?.que == .safari && T.aviso(saf)?.frase == "Navegador · Espera el Safari", "duerme esperando el Safari: aviso con «Listo, sigue»")
    revisa(T.primero([saf, nav(pausa: "clave")])?.que == .clave, "la espera del Safari va después de lo demás")
    // Modo enfoque (13-dic-2026): el pago y dar acceso que ve la página también son de Juan
    revisa(T.aviso(nav(pausa: "acceso"))?.que == .acceso && T.Que.acceso.conListo, "el Hub dice «dar acceso»: aviso con «Listo, sigue»")
    revisa(T.aviso(nav("trabajando", local: "pago"))?.que == .pago, "la pestaña ve el pago con un encargo abierto: aviso")
    revisa(T.aviso(nav("libre", local: "pago")) == nil, "un pago a la vista con Los 4 descansando no avisa")
}

// Tocar Los 4 abre la página grande de una vez solo si Juan tiene algo que hacer dentro de ella
revisa([T.Que.clave, .codigo, .tarjeta, .captcha, .llave, .acceso].allSatisfy { $0.abreGrande }, "entrar, un código, un captcha o dar acceso: directo a la página grande")
revisa([T.Que.permiso, .pago, .safari, .boton].allSatisfy { !$0.abreGrande }, "un permiso, un pago, el Safari o un botón: como siempre")

// Qué dice (corto, con el nombre del agente)
do {
    revisa(T.aviso(nav(pausa: "clave"))?.frase == "Navegador · Inicia sesión en airbnb.com", "«Navegador · Inicia sesión en airbnb.com» (la frase del modo enfoque)")
    revisa(T.aviso(nav(pausa: "codigo", sitio: ""))?.frase == "Navegador · Escribe el código de la página", "sin sitio dice «la página»")
    revisa(T.aviso(nav(pausa: "clave"))?.mas.contains("te llevan") == true && T.aviso(nav(pausa: "clave"))?.mas.contains("Listo, sigue") == true, "al abrir la instrucción de entrar: siguen solos, y el botón si no")
    revisa(T.aviso(nav(pausa: "clave"))?.ayuda.contains("Listo, sigue") == true, "la pantalla privada dice cómo seguir: «Listo, sigue»")
    revisa(T.aviso(nav(espera: "pago"))?.ayuda.contains("nunca pagan") == true, "el pago lo hace Juan, nunca los agentes")
    revisa(T.Que.clave.conListo && T.Que.captcha.conListo && T.Que.safari.conListo && !T.Que.permiso.conListo && !T.Que.pago.conListo, "«Listo, sigue» en las pantallas privadas y en la espera del Safari")
}

// Un botón que toca Juan con su dedo
do {
    var b = nav("trabajando"); b.boton = "Eliminar · Ana"
    let a = T.aviso(b)
    revisa(a?.que == .boton && a?.frase == "Navegador · Eliminar · Ana" && a?.ayuda.contains("Eliminar · Ana") == true && a?.ayuda.contains("Los agentes no lo tocan") == true, "dice cuál es el botón y que lo toca él")
    var pedido = nav(pausa: "boton"); pedido.boton = "Copia «App ID»"; pedido.explica = "Está en Settings › API keys and IDs. No es la Organization ID."
    let p = T.aviso(pedido)
    revisa(p?.accion == "Copia «App ID»" && p?.mas.contains("No es la Organization ID") == true && p?.mas.contains("Listo, sigue") == true, "un pedido específico: la acción corta y, al abrirla, dónde está y qué no tocar")
    revisa(p?.clave.contains("Organization") == false, "el detalle no cambia qué aviso es")
    revisa(T.Que.boton.conListo, "sigue solo o con «Listo, sigue»")
    var c = b; c.boton = "Eliminar · Luz"; revisa(T.aviso(c)?.clave != a?.clave, "otro botón es otro aviso")
    b.boton = ""; revisa(T.aviso(b)?.frase == "Navegador · Toca tú el botón en airbnb.com", "sin saber cuál, dice el sitio")
    b.estado = "libre"; revisa(T.aviso(b) == nil, "con el agente descansando no avisa")
}

// Uno a la vez: lo más urgente primero
do {
    let busc = T.Agente(rol: "buscador", nombre: "Buscador", estado: "trabajando", sitio: "google.com", pausa: "clave")
    revisa(T.primero([busc, nav(espera: "pago")])?.rol == "navegador", "el pago va antes que entrar")
    revisa(T.primero([busc, nav(pausa: "captcha")])?.que == .captcha, "el captcha va antes que entrar")
    let rev = T.Agente(rol: "revisor", nombre: "Revisor", estado: "trabajando", pausa: "clave")
    revisa(T.primero([busc, rev])?.rol == "buscador", "con dos iguales, en el orden de Los 4")
    revisa(T.primero([nav("libre")]) == nil, "nadie trabado: sin aviso")
}

// Cerrar y volver a avisar (cada 10 min como mucho)
do {
    let a = T.aviso(nav(pausa: "clave"))!
    let t0 = Date(timeIntervalSince1970: 1_000_000)
    revisa(T.mostrar(a, cerrado: [:], ahora: t0, panelAbierto: false), "trabado: sale la ventanita")
    revisa(!T.mostrar(a, cerrado: [:], ahora: t0, panelAbierto: true), "con la pantalla de Los 4 abierta no sale (ahí ya está en la tarjeta)")
    revisa(!T.mostrar(a, cerrado: [a.clave: t0], ahora: t0.addingTimeInterval(300), panelAbierto: false), "la cerró hace 5 min: no vuelve")
    revisa(T.mostrar(a, cerrado: [a.clave: t0], ahora: t0.addingTimeInterval(601), panelAbierto: false), "pasados 10 min y sigue trabado: vuelve")
    var otro = a; otro.que = .captcha
    revisa(T.mostrar(otro, cerrado: [a.clave: t0], ahora: t0.addingTimeInterval(60), panelAbierto: false), "otro motivo: avisa enseguida")
    revisa(T.olvidar([a.clave: t0, "x": t0], vigente: a.clave).count == 1 && T.olvidar([a.clave: t0], vigente: nil).isEmpty, "lo cerrado se olvida cuando ya no está trabado")
    revisa(T.notificar(a, ultima: nil, ahora: t0) && !T.notificar(a, ultima: t0, ahora: t0.addingTimeInterval(120)) && T.notificar(a, ultima: t0, ahora: t0.addingTimeInterval(600)), "en segundo plano: una notificación, otra pasados 10 min")
}

// La ventanita: se pega al borde y no se sale
do {
    let area = (x0: 16.0, y0: 60.0, x1: 1014.0, y1: 1300.0)
    let d = T.acomodar(x: 700, y: 500, ancho: 300, alto: 236, area: area)
    revisa(d.x == 714 && d.y == 500, "suelta a la derecha: se pega al borde derecho")
    let i = T.acomodar(x: 100, y: -50, ancho: 300, alto: 236, area: area)
    revisa(i.x == 16 && i.y == 60, "suelta arriba a la izquierda: borde izquierdo y dentro del área")
    let b = T.acomodar(x: 600, y: 5000, ancho: 300, alto: 236, area: area)
    revisa(b.y == 1064, "abajo del todo: queda dentro")
    revisa(T.tamano(esPad: true).ancho > T.tamano(esPad: false).ancho, "en el iPad es un poco más grande")
}

print(fallos == 0 ? "OK: Te toca a ti" : "FALLARON \(fallos)")
exit(fallos == 0 ? 0 : 1)
