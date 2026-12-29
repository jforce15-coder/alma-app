// Pruebas del navegador con Alma en la isla (NavegadorIslaReglas, PrestamoReglas): qué es lo escrito, las sugerencias por tipo
// de página, la frase que se va, la barra que se encoge, las medidas y la pestaña prestada.
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
typealias N = NavegadorIslaReglas
typealias P = PrestamoReglas

// 1 · lo escrito: abre, busca o se lo pide a Alma
for t in ["airbnb.com", "https://www.seg-social.es/", "es.wikipedia.org/wiki/Roma"] { revisa(N.que(t) == .ir, "dirección: " + t) }
for t in ["hoteles en Madrid", "clima mañana", "receta de tortilla", "ponche navideño", "sacacorchos"] { revisa(N.que(t) == .buscar, "búsqueda: " + t) }
for t in ["cambia mi teléfono al 5555", "Actualiza el número", "responde el mensaje de la cuna", "resume esta página", "cámbiame el idioma", "ponlo en español",
          "escribe un saludo", "revisa mis avisos", "quiero cambiar mi correo"] { revisa(N.que(t) == .alma, "pedido: " + t) }
revisa(N.que("   ") == .nada && N.lecturas("").isEmpty, "vacío: nada")
revisa(N.que("mi contraseña es 1234") == .secreto && N.lecturas("mi contraseña es 1234").isEmpty, "una clave no va a ningún lado")
revisa(N.lecturas("hoteles en Madrid") == [.buscar, .alma] && N.lecturas("cambia mi foto") == [.alma, .buscar] && N.lecturas("airbnb.com") == [.ir, .buscar], "siempre queda a la vista la otra lectura")

// 1b · un encargo largo, pegado con sus renglones: es un pedido, entero, y no se toma por secreto
let largo = """
En esta reserva escríbele a la persona que viene el viernes y dile que la esperamos desde las tres.
Que cuando llegue pida en recepción el código del estacionamiento y que si tiene dudas llame al +34 600 000 000, a cualquier hora.
Antes de mandarlo enséñame el mensaje completo, revisa que el nombre esté bien escrito y dime si falta algún dato en la reserva.
"""
revisa(largo.split(whereSeparator: \.isWhitespace).count >= 60 && largo.count > 280, "el ejemplo tiene 60 palabras o más y pasa de 280 letras")
revisa(!Los4AyudaReglas.pareceSecreto(largo) && N.lecturas(largo) == [.alma, .buscar], "un encargo largo con teléfono y «código» va a Alma, no a buscar ni a secreto")
let limpioLargo = largo.trimmingCharacters(in: .whitespacesAndNewlines)
revisa(Los4AyudaReglas.pedido(N.opcion("trabajar"), url: "https://x.ejemplo/", titulo: "", texto: largo)?["que"] as? String == limpioLargo, "llega entero, sin cortar")
revisa(Los4ToqueReglas.queMax == Los4AyudaReglas.queMax && N.cabe(largo) && !N.cabe(String(repeating: "a", count: N.fraseLargo.count + Los4ToqueReglas.queMax)), "un solo tope, y pasarse se dice")
revisa(N.que("https://a.es/x mira esta página y dime si la reserva sigue en pie") != .ir && N.que("hoteles\nMadrid") == .buscar, "una dirección con texto detrás no se abre; dos renglones cortos se buscan")
for t in ["4111 1111\n1111 1111", "4111\t1111\t1111\t1111", "4111  1111  1111  1111", "paga con\n4111.1111.1111.1111", "4111\u{00A0}1111\u{200B}\n1111 1111 12/28",
          "el código de\nverificación es 998", "contra\u{200B}seña 12"] {
    revisa(N.que(t) == .secreto && N.lecturas(t).isEmpty, "un secreto partido o con espacios raros no sale: " + t.debugDescription)
}
for t in ["llama a estos dos números\n5555 1234\n5555 4320", "cambia mi teléfono al +502 2490 1700\ny quita el 5555 1234"] {
    revisa(!Los4AyudaReglas.pareceSecreto(t), "dos teléfonos en dos renglones no son una tarjeta: " + t.debugDescription)
}
let conSesion = "https://banco.example/cuenta?sid=9f8a7b6c5d"
revisa(N.escrito(conSesion, puesto: conSesion).isEmpty, "la dirección puesta sin cambiar no es algo escrito")
revisa(N.escrito(conSesion + " resume esto", puesto: conSesion) == "resume esto" && N.escrito("resume esto " + conSesion, puesto: conSesion) == "resume esto", "con la dirección puesta al lado, solo vale lo demás")
revisa(N.escrito(conSesion + "&x=1", puesto: conSesion) == conSesion + "&x=1", "agregarle algo a la dirección la deja entera: se abre")
revisa(N.mismoSitio(alAbrir: "a.com", ahora: "a.com") && !N.mismoSitio(alAbrir: "a.com", ahora: "b.com"), "si el sitio cambió mientras escribía, se avisa antes de pedir")
revisa(N.que("mi contraseña es 1234 " + largo) == .secreto, "un encargo largo con una clave sigue sin mandarse")
// «Ir» del teclado
revisa(N.esIr(antes: "hola", ahora: "hola\n") && N.esIr(antes: "hola", ahora: "ho\nla") && N.esIr(antes: "https://a.es/", ahora: "\n") && N.esIr(antes: "a\nb", ahora: "a\nb\n"), "un salto de renglón escrito es «Ir»")
revisa(!N.esIr(antes: "", ahora: "\n") && !N.esIr(antes: "", ahora: largo) && !N.esIr(antes: "hola", ahora: "holas") && !N.esIr(antes: "hola\n", ahora: "hola") && !N.esIr(antes: "ab", ahora: "a\nc"), "un texto pegado no se manda solo")
// el cuadro de abajo pone la dirección para reemplazarla
revisa(N.escrito("https://a.es/x", puesto: "https://a.es/x").isEmpty && N.escrito("roma", puesto: "https://a.es/x") == "roma" && N.escrito("roma", puesto: "") == "roma", "la dirección que ya estaba no cuenta como escrita")

// 2 · las sugerencias, por tipo de página
typealias S = Los4AyudaReglas.Senales
revisa(N.pagina(url: "", titulo: "", S()) == .nueva && N.pagina(url: "about:blank", titulo: "", S()) == .nueva && N.pagina(url: "https://www.google.com/", titulo: "Google", S()) == .nueva, "pestaña nueva")
revisa(N.pagina(url: "https://www.google.com/search?q=x", titulo: "", S(resultados: true)) == .resultados, "resultados de una búsqueda")
revisa(N.pagina(url: "https://www.airbnb.com/account-settings/personal-info", titulo: "", S(campos: 3)) == .perfil, "perfil")
revisa(N.pagina(url: "https://www.airbnb.com/hosting/reservations/details/1", titulo: "", S()) == .reserva, "reserva")
revisa(N.pagina(url: "https://tienda.ejemplo/p/1", titulo: "Lámpara", S(precios: 2, carrito: true)) == .tienda, "tienda")
revisa(N.pagina(url: "https://sede.ejemplo/cita", titulo: "Cita previa", S(campos: 5, pasos: true)) == .formulario, "formulario")
revisa(N.pagina(url: "https://diario.ejemplo/n/1", titulo: "La noticia", S(palabras: 900)) == .articulo, "artículo")
revisa(N.pagina(url: "https://diario.ejemplo/accountability", titulo: "", S(palabras: 900)) == .articulo, "las palabras de la ruta cuentan enteras")
revisa(N.pagina(url: "https://x.ejemplo/", titulo: "", S(palabras: 20)) == .otra, "otra")
for p in N.Pagina.allCases {
    let l = N.sugerencias(p)
    revisa(l.count == 3 && Set(l.map(\.texto)).count == 3, p.rawValue + ": tres distintas")
    for s in l {
        revisa(!Los4AyudaReglas.pareceSecreto(s.texto) && N.que(s.completa ? s.texto : s.texto + "algo más") == .alma, p.rawValue + ": «" + N.rotulo(s) + "» es un pedido")
        revisa(N.rotulo(s).count <= 36 && N.opcion(s.modo).modo == s.modo, p.rawValue + ": corta y con su modo")
        if s.completa { revisa(Los4AyudaReglas.pedido(N.opcion(s.modo), url: "https://x.ejemplo/", titulo: "", texto: s.texto) != nil, p.rawValue + ": se puede mandar tal cual") }
    }
    revisa(N.rotulo(l[0]).count <= 28, p.rawValue + ": la primera cabe en la isla")
}
revisa(N.opcion("inventado").modo == "trabajar", "un modo desconocido: trabajar")

revisa(N.recien("") && N.recien("https://www.google.com/") && !N.recien("https://www.google.com/search?q=roma") && !N.recien("https://airbnb.com/"), "una pestaña nueva pide escribir; una búsqueda hecha, no")

// 3 · una frase, una sugerencia, y se va
let a = N.sigue(.nada), b = N.sigue(a.0), c = N.sigue(b.0)
revisa(a.0 == .invita && b.0 == .sugiere && c.0 == .nada && N.respiro + a.1 + b.1 < 8, "invita, sugiere y se va sola en menos de 8 s")
revisa(N.habla(sitio: "a.es", dichos: [], ocupado: false) && !N.habla(sitio: "a.es", dichos: ["a.es"], ocupado: false) && !N.habla(sitio: "a.es", dichos: [], ocupado: true) && !N.habla(sitio: "", dichos: [], ocupado: false), "una vez por sitio y nunca encima de otra cosa")

// 4 · la barra que se encoge
do {
    var e = N.Encoge()
    e.mueve(y: 20, alcance: 3000, dedo: true); revisa(!e.encogida, "arriba, entera")
    e.mueve(y: 90, alcance: 3000, dedo: true); revisa(e.encogida, "al bajar se encoge")
    e.mueve(y: 70, alcance: 3000, dedo: true); revisa(e.encogida, "un temblor no la trae")
    e.mueve(y: 40, alcance: 3000, dedo: true); revisa(!e.encogida, "al subir vuelve")
    e.reinicia(); e.mueve(y: 800, alcance: 3000, dedo: false); revisa(!e.encogida, "un salto de la página no la encoge")
    e.mueve(y: 810, alcance: 3000, dedo: true); revisa(!e.encogida, "cuenta desde donde saltó")
    e.mueve(y: .nan, alcance: 3000, dedo: true); revisa(!e.encogida, "una medida rota, entera")
    var f = N.Encoge(); f.mueve(y: 100, alcance: 120, dedo: true); revisa(!f.encogida, "página corta: siempre entera")
    // al encogerse, la página gana 28 puntos y su final sube: no se abre y se cierra sola
    // (con el cuadro son 80; con todo en un renglón, 28)
    for r in [false, true] {
    var g = N.Encoge(), cambios = 0
    let crece = N.alto(renglon: r) - N.linea
    for i in 0..<60 { let antes = g.encogida, tope = 170 - (g.encogida ? crece : 0); g.mueve(y: min(Double(i) * 8, tope), alcance: tope, dedo: true); if g.encogida != antes { cambios += 1 } }
    revisa(cambios == 1 && g.encogida, "al final de la página no parpadea")
    g.mueve(y: 170 - crece - 50, alcance: 170 - crece, dedo: true); revisa(!g.encogida, "y desde el final, subir la trae")
    // se encoge justo al final: la página crece y su final sube de golpe
    var h = N.Encoge(); h.reinicia(y: 500); h.mueve(y: 560, alcance: 560, dedo: true); h.mueve(y: 560 - crece, alcance: 560 - crece, dedo: true); h.mueve(y: 560 - crece, alcance: 560 - crece, dedo: true)
    revisa(h.encogida, "encogerse justo al final no la vuelve a abrir")
    }
}

// 5 · las medidas: 320, 375, 390, de lado y iPad
for w in [320.0, 375, 390, 430, 844, 820, 1180] {
    let v = N.anchoVoz(ancho: w), c = N.anchoCuadro(ancho: w), r = N.enRenglon(ancho: w)
    revisa(v >= 130 && v <= 230 && v + (r ? c + 10 : 0) + 3 * 44 + 2 * 10 + 2 * 14 <= w, "\(Int(w)): los botones caben, con la casita de Inicio" + (r ? " con el cuadro en su renglón" : ""))
    revisa(c >= 240 && r == (w > 500) && N.alto(renglon: r) == (r ? 56 : 108), "\(Int(w)): el cuadro se lee y va " + (r ? "en el mismo renglón" : "encima de los botones"))
    revisa(N.anchoPanel(ancho: w, alto: w > 500 && w < 850 ? 390 : 1000) <= w - 16, "\(Int(w)): el panel cabe")
}
revisa(N.deLado(ancho: 844, alto: 390) && !N.deLado(ancho: 1180, alto: 820) && !N.deLado(ancho: 390, alto: 844), "de lado es el teléfono acostado")
for z in [0.0, 20, 21, 34] { revisa(N.altoLinea(abajo: z) + z >= 44, "la línea encogida se toca en 44 (abajo \(Int(z)))") }
revisa(N.Medida.tocar >= 44 && N.Medida.voz >= 44 && N.alto >= N.Medida.voz, "botones de 44 o más")

// 6 · la pestaña prestada
let hoy = Date(timeIntervalSince1970: 1_800_000_000)
let si: [String: Any] = ["ok": true, "pedido": "p1"]
let x = P.presta(hecho: si, quietos: true, sitio: "airbnb.com", ahora: hoy)!
revisa(P.presta(hecho: si, quietos: false, sitio: "airbnb.com", ahora: hoy) == nil, "con Los 4 ocupados no se presta")
for (k, v) in [("ya", true), ("en_cola", true), ("ok", false)] { revisa(P.presta(hecho: si.merging([k: v]) { $1 }, quietos: true, sitio: "airbnb.com", ahora: hoy) == nil, "no se presta: " + k) }
revisa(P.presta(hecho: ["ok": true], quietos: true, sitio: "airbnb.com", ahora: hoy) == nil && P.presta(hecho: si, quietos: true, sitio: "", ahora: hoy) == nil, "sin pedido o sin sitio, no")
func vista(_ p: String, _ rol: String = "navegador", _ e: String = "tomada") -> [String: Any] { ["mapa": ["pedido": p, "partes": [["id": "a", "rol": rol, "estado": e]]] as [String: Any]] }
revisa(P.autoriza(vista("p1"), pedido: "p1", x, ahora: hoy), "su pedido, con su parte tomada: sí")
revisa(!P.autoriza(vista("p2"), pedido: "p1", x, ahora: hoy) && !P.autoriza(vista("p1", "buscador"), pedido: "p1", x, ahora: hoy) && !P.autoriza(vista("p1", "navegador", "libre"), pedido: "p1", x, ahora: hoy) && !P.autoriza([:], pedido: "p1", x, ahora: hoy), "otro pedido, otro rol, sin tomar o sin saber: no")
revisa(!P.autoriza(vista("p1"), pedido: "p1", x, ahora: hoy.addingTimeInterval(P.dura)), "vencido: no")
revisa(P.sigue([:], x, ahora: hoy.addingTimeInterval(60)) == x && P.sigue([:], x, ahora: hoy.addingTimeInterval(P.espera + 1)) == nil, "espera un momento a que el Hub lo nombre")
let visto = P.sigue(vista("p1"), x, ahora: hoy)!
revisa(visto.visto && P.sigue([:], visto, ahora: hoy) == nil && P.sigue(vista("p2"), visto, ahora: hoy) == nil && P.sigue(vista("p1"), visto, ahora: hoy.addingTimeInterval(P.dura)) == nil, "al terminar, con otro pedido o al vencer, se devuelve")
let en = "https://www.airbnb.com/account"
revisa(P.enSitio(en, "airbnb.com") && P.enSitio("https://airbnb.com/", "airbnb.com") && !P.enSitio("https://es.airbnb.com/", "airbnb.com") && !P.enSitio("https://airbnb.com/", "es.airbnb.com") && !P.enSitio("https://airbnb.com.malo.es/", "airbnb.com") && !P.enSitio("https://malairbnb.com/", "airbnb.com") && !P.enSitio("http://airbnb.com/", "airbnb.com") && !P.enSitio("https://airbnb.com/", ""), "solo ese sitio, y cifrado")
revisa(P.paso("abrir", destino: en + "#datos", actual: en, x) == .yaEstas && P.paso("abrir", destino: "https://www.airbnb.com/otra", actual: en, x) == .hacer, "la misma página no se recarga")
revisa(P.paso("abrir", destino: "https://otro.es/", actual: en, x) == .no(P.fraseSitio("airbnb.com")) && P.paso("abrir", destino: nil, actual: en, x) == .no(P.fraseSitio("airbnb.com")), "no sale del sitio")
for p in ["leer", "tocar", "escribir", "bajar", "enlaces", "esperar"] { revisa(P.paso(p, destino: nil, actual: en, x) == .hacer && P.paso(p, destino: nil, actual: "https://otro.es/", x) != .hacer, p + ": solo en su sitio") }
// cada paso dice de qué pedido es
for v in [nil, "", "p2", "prueba-1"] as [String?] { revisa(!P.autoriza(vista("p1"), pedido: v, x, ahora: hoy), "un paso de " + (v ?? "nadie") + " no va en la pestaña de Juan aunque su pedido siga en marcha") }
// atrás: solo a una página del sitio
let previa = URL(string: "https://www.airbnb.com/hosting")
revisa(P.paso("atras", destino: nil, actual: "https://otro.es/", atras: previa, x) == .hacer && P.paso("atras", destino: nil, actual: en, atras: previa, x) == .hacer, "atrás, a una página del sitio: sí, también si se salió")
for u in ["https://otro.es/", "https://es.airbnb.com/", "http://airbnb.com/"] { revisa(P.paso("atras", destino: nil, actual: en, atras: URL(string: u), x) == .no(P.fraseAtras), "atrás a " + u + ": no") }
revisa(P.paso("atras", destino: nil, actual: en, atras: nil, x) == .no(P.fraseAtras), "sin página anterior: no")
// al contestar: lo leído fuera del sitio no sale
let dentro = URL(string: en), otra = URL(string: "https://otro.es/")
revisa(P.noSale(sitio: "airbnb.com", misma: true, fuera: false, actual: dentro) == nil, "en su sitio, contesta lo que pasó")
revisa(P.noSale(sitio: "airbnb.com", misma: true, fuera: false, actual: otra) == P.fraseSitio("airbnb.com") && P.noSale(sitio: "airbnb.com", misma: true, fuera: false, actual: nil) == P.fraseSitio("airbnb.com"), "la página salió a medio paso: solo la frase")
revisa(P.noSale(sitio: "airbnb.com", misma: true, fuera: true, actual: dentro) == P.fraseSitio("airbnb.com"), "la dirección ya dice el sitio pero la página abierta era otra: solo la frase")
revisa(P.noSale(sitio: "airbnb.com", misma: false, fuera: false, actual: dentro) == P.fraseTermino, "el préstamo terminó a medio paso: no sale nada")
revisa(P.fuera(["fuera": true]) && !P.fuera(["ok": true]) && !P.fuera(nil), "«fuera» lo dice la página")
revisa(P.conGuardia("f()", "a.es'+x+'") .contains("=== 'a.esx')"), "el sitio entra limpio en la pregunta a la página")
if CommandLine.arguments.contains("--guardia") { print("GUARDIA " + P.conGuardia("leer()", "airbnb.com")) }
// buscadores
for s in ["google.com", "google.es", "bing.com", "duckduckgo.com", "mail.google.com"] { revisa(!P.prestable(s) && P.presta(hecho: si, quietos: true, sitio: s, ahora: hoy) == nil, s + ": no se presta") }
revisa(P.prestable("airbnb.com") && !P.prestable(""), "un sitio cualquiera, sí")
// un sí es para la pregunta que Juan leyó, y vale una vez
let pag = URL(string: en), pag2 = URL(string: "https://www.airbnb.com/otra")
var bt = PermisoReglas()
bt.pidio(paso: "ps1", numero: "7", pagina: pag, sello: "qA")
revisa(bt.gastar(nil, de: "ps1", numero: "7", pagina: pag) == nil && bt.gastar("", de: "ps1", numero: "7", pagina: pag) == nil, "sin saber qué sí es, no")
revisa(bt.gastar("pm1", de: "ps1", numero: "8", pagina: pag) == nil, "otro botón: no")
revisa(bt.gastar("pm1", de: "ps1", numero: "7", pagina: pag2) == nil && bt.gastar("pm1", de: "ps1", numero: "7", pagina: nil) == nil, "otra página: no")
bt.pidio(paso: "ps2", numero: "8", pagina: pag, sello: "qB")
revisa(bt.gastar("pm1", de: "ps1", numero: "8", pagina: pag) == nil, "lo que se pide después no hereda el sí de antes")
revisa(bt.gastar("pm1", de: "ps1", numero: "7", pagina: pag) == "qA", "su botón: sí, con el sello de su pregunta")
revisa(bt.gastar("pm1", de: "ps1", numero: "7", pagina: pag) == nil, "un segundo toque: no")
bt.noToco("pm1"); revisa(bt.gastar("pm1", de: "ps1", numero: "7", pagina: pag) != nil, "si algo tapaba y no se tocó, el sí sigue")
bt.pidio(paso: "ps3", numero: "9", pagina: pag, sello: "qC")
revisa(bt.gastar("pm2", de: "ps2", numero: "9", pagina: pag) == nil && bt.gastar("pm2", de: "ps2", numero: "8", pagina: pag) == "qB", "el Hub dice qué pregunta contestó Juan: esa, aunque haya otra más nueva")
revisa(bt.gastar("pm3", de: "ps9", numero: "9", pagina: pag) == nil, "una pregunta que esta app no hizo: no")
var b2 = PermisoReglas(); b2.pidio(paso: "a", numero: "7", pagina: pag, sello: "q"); b2.olvidar()
revisa(b2.gastar("pm3", de: "a", numero: "7", pagina: pag) == nil, "al cambiar de pestaña se olvida")
var b3 = PermisoReglas(); revisa(b3.gastar("pm4", de: nil, numero: "7", pagina: pag) == nil, "un sí sin nada que lo pidiera: no")
b3.pidio(paso: "a", numero: "7", pagina: pag, sello: "q"); revisa(b3.gastar("pm4", de: nil, numero: "7", pagina: pag) == nil, "ni vale para el que lo pide después")
revisa(b3.gastar("pm5", de: nil, numero: "7", pagina: pag) == "q", "con un Hub que no dice la pregunta, vale la última")
b3.pidio(paso: "b", numero: "7", pagina: pag, sello: ""); revisa(b3.gastar("pm6", de: "b", numero: "7", pagina: pag) == nil, "sin sello, no")
// abrir una dirección que hace algo con solo abrirla: la lista única, con los mismos casos que Pruebas/Manos/pagina.mjs
let raiz = "https://www.airbnb.com"
let casos = (try? JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: "Pruebas/Manos/delicado.json")))) as? [String: [String]] ?? [:]
let piden = casos["rutas_piden"] ?? [], noPiden = casos["rutas_no"] ?? []
revisa(piden.count > 40 && noPiden.count > 15, "se leen los casos de Pruebas/Manos/delicado.json")
for u in piden {
    if case .toca = P.paso("abrir", destino: raiz + u, actual: en, x) {} else { revisa(false, "abrir " + u + ": le toca a Juan") }
    if let a = URL(string: raiz + u), a.absoluteString == raiz + u, case .hacer = P.paso("atras", destino: nil, actual: en, atras: a, x) { revisa(false, "volver a " + u + ": le toca a Juan") }
}
let antes = casos["antes_pedia"] ?? [], listaAntes = casos["lista_de_antes"]?.first ?? "nada"
revisa(antes.count > 25 && antes.allSatisfy { $0.range(of: listaAntes, options: [.regularExpression, .caseInsensitive]) != nil }, "los casos de la lista de antes salen de esa lista")
for u in antes { revisa(DelicadoReglas.enRuta(u.contains(":") ? u : raiz + (u.hasPrefix("#") ? "/a" : "") + u) != nil, "lo que ya pedía sigue pidiendo: " + u) }
for u in noPiden { revisa(P.paso("abrir", destino: raiz + u, actual: en, x) == .hacer, "se abre: " + (u.isEmpty ? "la portada" : u)) }
revisa(DelicadoReglas.enRuta("https://pagar.es/inicio") == nil, "el nombre del sitio no cuenta")
revisa(DelicadoReglas.voces("Cance\u{200B}lar") == "cancelar" && DelicadoReglas.voces("Elimin\u{0430}r") == "eliminar" && DelicadoReglas.voces("ＰＡＧＡＲ") == "pagar" && DelicadoReglas.voces("Año nuevo") == "ano nuevo", "letras que no se ven o de otro alfabeto: se lee lo que se ve")
let frase = P.fraseAbrir(raiz + "/users/" + String(repeating: "a", count: 90) + "/logout?token=abc", "logout")
revisa(P.fraseAbrir(raiz + "/users/logout?token=abc", "logout") == "Abrir www.airbnb.com/users/logout" && frase.hasSuffix("/logout") && frase.count < 120 && !frase.contains("token"), "le dice el sitio y la ruta, con su final, sin lo que va después de «?»")
revisa(P.paso("abrir", destino: raiz + "/cuenta?accion=borrar&t=abc", actual: en, x) == .toca(url: raiz + "/cuenta?accion=borrar&t=abc", que: "Abrir www.airbnb.com/cuenta («borrar»)"), "si lo delicado va después, dice solo esa palabra")
// después de un préstamo, o de un toque de Juan, el agente mira antes de tocar
for p in ["tocar", "escribir", "bajar", "atras", "adjuntar", "tarjeta"] { revisa(P.trasPrestamo(p) == (false, false), p + " tras un préstamo: primero mira") }
revisa(P.trasPrestamo("leer") == (true, true) && P.trasPrestamo("abrir") == (true, true) && P.trasPrestamo("enlaces") == (true, false), "mirar o abrir, sí")
revisa(P.yaMiro(["ok": true]) && !P.yaMiro(["ok": false, "error": "x"]) && !P.yaMiro([:]) && !P.yaMiro(["ok": true, "te_toca": ["motivo": "clave"]]), "si la lectura no salió bien, todavía no ha mirado")
for p in ["tarjeta", "adjuntar", "descargar", "bandeja", "otra"] { revisa(P.paso(p, destino: nil, actual: en, x) == .no(P.fraseNoAqui), p + ": en la pestaña de Juan, no") }

if fallos > 0 { print("\n\(fallos) fallo(s)"); exit(1) }
print("\nTodo bien")
