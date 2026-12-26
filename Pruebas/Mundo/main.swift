// Pruebas de Un solo orden (Alma/MundoReglas.swift; Juan, 26-dic-2026): Mundo › Carpeta para todo lo de la persona.
//   swiftc Alma/NavegadorReglas.swift Alma/DireccionReglas.swift Alma/LlavesReglas.swift Alma/MundoReglas.swift Alma/TemaReglas.swift Pruebas/Mundo/main.swift -o /tmp/mundo && /tmp/mundo
// Las corre el robot en cada PR (testflight.yml, «Probar un solo orden»). Nombres y sitios inventados.
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
typealias M = MundoReglas
let t0 = Date(timeIntervalSince1970: 1_798_000_000)
func en(_ s: Double) -> Date { t0.addingTimeInterval(s) }

// MARK: - Quién la abrió

var r = M.Rastro()
revisa(r.sello(.enlace, prestada: false, ahora: t0) == nil, "sin prueba de la persona no hay sello")
r.toco(t0)
revisa(r.sello(.enlace, prestada: false, ahora: en(0.3)) != nil, "un enlace que tocó con el dedo es suyo")
revisa(r.sello(.otra, prestada: false, ahora: en(1)) != nil, "una página que abre su enlace con código, también")
revisa(r.sello(.enlace, prestada: true, ahora: en(0.3)) == nil, "en la pestaña prestada a Los 4, nunca")
revisa(r.sello(.vuelta, prestada: false, ahora: en(0.3)) == nil, "volver o recargar no es abrir algo nuevo")
revisa(r.sello(.otra, prestada: false, ahora: en(30)) == nil, "lo que la página abre sola después, no")
revisa(r.sello(.formulario, prestada: false, ahora: en(60)) != nil, "un formulario que tardó en llenar es suyo")
revisa(r.sello(.formulario, prestada: false, ahora: en(600)) == nil, "un formulario mucho después, no")
r.actuoAgente(en(2))
revisa(r.sello(.enlace, prestada: false, ahora: en(2.5)) == nil, "si un agente actuó después del dedo, no")
r.toco(en(4))
revisa(r.sello(.enlace, prestada: false, ahora: en(5)) == nil, "un dedo pegado a lo que hizo un agente no alcanza")
r.toco(en(20))
revisa(r.sello(.enlace, prestada: false, ahora: en(20.5)) != nil, "cuando el agente ya terminó, el dedo vuelve a valer")

var barra = M.Rastro()
barra.actuoAgente(t0); barra.escribio(en(1))
revisa(barra.sello(.otra, prestada: false, ahora: en(1.1)) != nil, "lo que escribió en la barra es suyo aunque un agente acabara de actuar")
barra.actuoAgente(en(2))
revisa(barra.sello(.otra, prestada: false, ahora: en(2.1)) == nil, "y si el agente actúa después, deja de serlo")
var llega = M.Rastro()
llega.llego(t0)
revisa(llega.sello(.otra, prestada: false, ahora: en(0.2)) != nil, "un enlace que tocó en otra app es suyo")
var delAgente = M.Rastro()
delAgente.actuoAgente(t0); delAgente.llego(en(1))
revisa(delAgente.sello(.otra, prestada: false, ahora: en(1.2)) == nil, "un enlace que pudo abrir un agente, no")
for o in ["tocar", "tocar_nueva", "tocar_texto", "tocar_tarjeta", "escribir", "ir", "dejar", "adjuntar", "una_orden_nueva"] {
    revisa(!M.soloMiran.contains(o), "la orden «\(o)» cuenta como del agente")
}

var prestada = M.Rastro()
prestada.toco(t0)
revisa(prestada.heredado(prestada: false, ahora: en(0.2)).sello(.otra, prestada: false, ahora: en(0.4)) != nil, "la pestaña que nace de un toque suyo es suya")
let nacida = prestada.heredado(prestada: true, ahora: en(0.2))
revisa(nacida.sello(.otra, prestada: false, ahora: en(0.4)) == nil && nacida.sello(.enlace, prestada: false, ahora: en(4)) == nil, "la que nace de la pestaña que tienen Los 4, no")
var despues = nacida
despues.toco(en(30))
revisa(despues.sello(.enlace, prestada: false, ahora: en(30.5)) != nil, "y cuando ella la usa después, lo que abre ya es suyo")

// MARK: - Qué páginas entran

var mio = M.Rastro()
mio.toco(t0)
let sello = mio.sello(.enlace, prestada: false, ahora: t0)!
func pagina(_ url: String, _ titulo: String = "Una página", buscador: Bool = false, _ fecha: Date = t0) -> M.Pieza? {
    M.pagina(url, titulo: titulo, buscador: buscador, fecha: fecha, sello: sello)
}
revisa(pagina("https://ejemplo.com/a?codigo=123#clave")?.ref == "https://ejemplo.com/a", "la dirección va sin ? ni #")
revisa(pagina("https://ejemplo.com/watch?v=abc") == nil, "si lo del ? es la página misma (un video), no entra: guardada no abriría")
revisa(pagina("https://ejemplo.com/a?utm_source=x") != nil, "un ? de publicidad no estorba")
revisa(pagina("https://ana:secreta@ejemplo.com/a")?.ref == "https://ejemplo.com/a", "y sin usuario ni contraseña")
for u in ["https://www.bancoejemplo.com/", "https://mibanca.ejemplo.com/", "https://www.paypal.com/myaccount", "https://ejemplo.bank/",
          "https://login.ejemplo.com/", "https://ejemplo.com/login", "https://ejemplo.com/reset/abc123", "https://tienda.ejemplo.com/checkout/2",
          "https://mail.ejemplo.com/u/0", "https://hub.spacioam.com/alma/", "http://192.168.1.1/", "http://localhost/", "javascript:alert(1)", "about:blank"] {
    revisa(pagina(u) == nil, "nunca entra \(u)")
}
for t in ["Iniciar sesión · Ejemplo", "Log in to Ejemplo", "Tu contraseña", "Banca en línea", "Método de pago"] {
    revisa(pagina("https://ejemplo.com/x", t) == nil, "nunca entra «\(t)»")
}
for u in ["https://ejemplo.com/recetas/pan", "https://noticias.ejemplo.co.id/hoy", "https://identidad.ejemplo.com/historia"] {
    revisa(pagina(u) != nil, "sí entra \(u)")
}
revisa(pagina("https://www.google.com/search?q=algo", "algo - Buscar", buscador: true) == nil, "los resultados del buscador no entran")
revisa(pagina("https://www.google.com/", "Google", buscador: true) == nil, "ni su portada")
revisa(pagina("https://docs.google.com/document/d/abc", "Plan", buscador: true) != nil, "un documento de Google sí")
revisa(pagina("https://ejemplo.com/a", "Hola ana@prueba.test · +502 5555 0100")?.titulo == "Hola", "el título va sin correos ni teléfonos")
revisa(pagina("https://www.ejemplo.com/a", "")?.titulo == "ejemplo.com", "sin título, el sitio")

for u in ["https://www.gytcontinental.com.gt/", "https://www.bam.com.gt/personas", "https://www.ficohsa.com/gt", "https://www.promerica.com.gt/", "https://www.bi.com.gt/",
          "https://www.barclays.co.uk/", "https://www.schwab.com/", "https://www.fidelity.com/", "https://www.discover.com/", "https://www.td.com/us", "https://www.usaa.com/",
          "https://www.scotiabank.com/", "https://www.micoopegt.com/", "https://www.chn.com.gt/", "https://nu.com.mx/",
          "https://ejemplo.com/checkouts/cn/1", "https://ejemplo.com/restablecer", "https://ejemplo.com/acceso", "https://ejemplo.com/session/nueva",
          "https://ejemplo.com/magiclink", "https://ejemplo.com/callback", "https://ejemplo.com/sesion"] {
    revisa(pagina(u) == nil, "nunca entra \(u)")
}
for t in ["Pago · Ejemplo", "Mis pagos", "Pagar", "Payment", "Payments", "Billing"] { revisa(pagina("https://ejemplo.com/x", t) == nil, "nunca entra «\(t)»") }
for u in ["https://ejemplo.com/d/1aB2cD3eF4gH5iJ6kL7mN8oP9qR0sT", "https://ejemplo.com/perfil/ana@prueba.test", "https://ejemplo.com/ir/eyJhbGciOiJIUzI1NiJ9"] {
    revisa(pagina(u) == nil, "con algo en la ruta que parece una llave o un dato de alguien, no entra: \(u)")
}
for u in ["https://ejemplo.com/buscar/zapatos", "https://ejemplo.com/s?k=zapatos", "https://www.youtube.com/results?search_query=algo"] {
    revisa(pagina(u) == nil, "buscar dentro de un sitio no entra: \(u)")
}
for (u, t) in [("https://ejemplo.com/recetas/pan-de-banano", "Pan de banano"), ("https://es.wikipedia.org/wiki/Antigua_Guatemala", "Antigua Guatemala"),
               ("https://noticias.ejemplo.com.gt/2026/12/26/el-clima-de-hoy", "El clima de hoy"), ("https://www.ejemplo.co.uk/garden/roses", "Garden roses"),
               ("https://novascotia.ejemplo.ca/parques", "Parques"), ("https://github.com/apple/swift", "swift"), ("https://youtu.be/dQw4w9WgXcQ", "Un video"),
               ("https://ejemplo.com/producto/lampara-de-lino-123456", "Lámpara de lino")] {
    revisa(pagina(u, t)?.ref == u, "sí entra \(u)")
}
revisa(pagina("https://www.youtube.com/watch?v=dQw4w9WgXcQ&list=PL1&t=30s")?.ref == "https://www.youtube.com/watch?v=dQw4w9WgXcQ", "de un video de YouTube, solo su número")
revisa(pagina("https://www.youtube.com/watch?v=otra-cosa-que-no-es") == nil, "y si no parece su número, no entra")
revisa(M.raiz("www.tienda.com.gt") == "tienda.com.gt" && M.raiz("a.b.tienda.com") == "tienda.com" && M.raiz("ana.github.io") == "ana.github.io", "de qué sitio es una dirección")

// MARK: - A dónde va

revisa(M.Estado().permiso == .sinPreguntar && M.meter(pagina("https://ejemplo.com/a")!, en: M.Estado()) == M.Estado(), "empieza sin guardar nada: primero pregunta")
var nuevo = M.Estado()
nuevo.permiso = .si
revisa(M.visibles(nuevo).isEmpty, "de fábrica no se enseña ningún mundo vacío")
let vuelo = pagina("https://ejemplo.com/vuelos", "Hotel y vuelo a la playa")!
var e = M.meter(vuelo, en: nuevo)
revisa(e.piezas[vuelo.id]?.lugar == .mundo("viajes"), "varias palabras claras: a su mundo")
revisa(M.visibles(e).map { $0.id } == ["viajes"], "y ese mundo ya se enseña")
let duda = pagina("https://ejemplo.com/x1", "La playa")!
e = M.meter(duda, en: e)
revisa(e.piezas[duda.id]?.lugar == .mundo(M.porOrdenar.id) && e.piezas[duda.id]?.sugerido == .mundo("viajes"), "una sola palabra: por ordenar, con su sugerencia")
revisa(M.porConfirmar(e).map { $0.pieza.id } == [duda.id], "y queda por confirmar")
let nada = M.clasificar(pagina("https://ejemplo.com/zzz", "Zzz")!, en: e)
revisa(nada.lugar == .mundo(M.porOrdenar.id) && nada.sugerido == nil && nada.confianza == 0, "sin pistas no inventa")
let dos = M.clasificar(pagina("https://ejemplo.com/q", "Hotel y vuelo: receta de cocina")!, en: e)
revisa(dos.lugar == .mundo(M.porOrdenar.id) && dos.confianza < M.umbral, "dos mundos igual de claros: pregunta")

e = try M.aplicar(.nuevoMundo(id: "u1", nombre: "Taller Nube"), a: e)
revisa(M.clasificar(pagina("https://ejemplo.com/n", "Fotos del taller nube")!, en: e).lugar == .mundo("u1"), "el nombre de un mundo suyo manda")
revisa(M.clasificar(pagina("https://ejemplo.com/n", "Una nube")!, en: e).lugar != .mundo("u1"), "con medio nombre, no")
revisa(M.visibles(e).first?.id == "u1", "los suyos van primero, aunque estén vacíos")
func rechaza(_ c: M.Cambio, _ x: M.Rechazo, _ que: String) {
    do { _ = try M.aplicar(c, a: e); revisa(false, que) } catch { revisa(error as? M.Rechazo == x, que) }
}
rechaza(.nuevoMundo(id: "u2", nombre: " taller NUBE "), .repetido, "dos mundos con el mismo nombre no")
rechaza(.nuevoMundo(id: "u2", nombre: "  "), .sinNombre, "sin nombre no")
rechaza(.renombrarMundo(M.porOrdenar.id, nombre: "Cosas"), .noExiste, "«Por ordenar» no se renombra")
rechaza(.mover(pieza: duda.id, a: .mundo("no")), .noExiste, "a un mundo que no existe no")

// MARK: - Lo que la persona corrige gana y se recuerda

let corregida = try M.aplicar(.mover(pieza: vuelo.id, a: .mundo("u1")), a: e)
let otraVez = M.meter(vuelo, en: corregida)
revisa(otraVez.piezas[vuelo.id]?.lugar == .mundo("u1") && otraVez.piezas[vuelo.id]?.motivo == .persona, "al volver a abrirla se queda donde ella dijo")
let parecida = pagina("https://www.ejemplo.com/zzz", "Zzz")!
revisa(M.clasificar(parecida, en: corregida).lugar == .mundo("u1"), "y enseña: lo del mismo sitio va ahí")
let cambio = try M.aplicar(.mover(pieza: vuelo.id, a: .mundo("casa")), a: corregida)
revisa(M.clasificar(parecida, en: cambio).lugar == .mundo("casa"), "si cambia de idea, manda lo último")
let mezcla = try M.aplicar(.mover(pieza: duda.id, a: .mundo("casa")), a: corregida)
revisa(M.clasificar(parecida, en: mezcla).confianza < M.umbral, "un sitio con cosas de dos mundos: pregunta")

// MARK: - Los álbumes y las carpetas se respetan

let album = M.Original(fuente: .fotos, ref: "A1", nombre: "Playa y Hotel 2025", clase: .album, cuantas: 40)
let raro = M.Original(fuente: .fotos, ref: "A2", nombre: "Paisajes raros", clase: .album, cuantas: 9)
var c = M.respetar([album, raro], en: e)
revisa(c.carpetas.map { $0.nombre } == ["Playa y Hotel 2025", "Paisajes raros"], "conservan su nombre tal cual")
revisa(c.carpetas[0].mundo == "viajes" && c.carpetas[1].mundo == M.porOrdenar.id, "ganan un lugar; sin pista, por ordenar")
let foto = M.Pieza(.foto, fuente: .fotos, ref: "F1", titulo: "receta de cocina", fecha: t0, dentroDe: album.idCarpeta, sello: sello)
c = M.meter(foto, en: c)
revisa(c.piezas[foto.id]?.lugar == .carpeta(album.idCarpeta), "lo de adentro no se separa, diga lo que diga")
revisa(M.ruta(.carpeta(album.idCarpeta), c) == "Viajes › Playa y Hotel 2025", "la ruta: Mundo › Carpeta")
c = try M.aplicar(.moverCarpeta(album.idCarpeta, aMundo: "u1"), a: c)
revisa(M.mundo(de: c.piezas[foto.id]!.lugar, c) == "u1", "si la carpeta cambia de mundo, lo de adentro va con ella")
var renombrado = album
renombrado.nombre = "Hotel, playa y vuelo"
c = M.respetar([renombrado], en: c)
revisa(c.carpetas.count == 2 && c.carpetas[0].nombre == "Hotel, playa y vuelo" && c.carpetas[0].mundo == "u1", "sigue su nombre de allá y el mundo que ella eligió")

// MARK: - Los mundos que se proponen

let originales = [
    M.Original(fuente: .fotos, ref: "1", nombre: "Finca Azul 2024", clase: .album, cuantas: 30),
    M.Original(fuente: .drive, ref: "2", nombre: "finca azul", clase: .carpeta, cuantas: 12),
    M.Original(fuente: .alma, ref: "3", nombre: "Libro de cuentos", clase: .proyecto, cuantas: 3),
    M.Original(fuente: .fotos, ref: "4", nombre: "Descargas", clase: .album, cuantas: 900),
    M.Original(fuente: .archivos, ref: "5", nombre: "Descargas", clase: .carpeta, cuantas: 900),
    M.Original(fuente: .fotos, ref: "6", nombre: "Cumple de Leo", clase: .album, cuantas: 80),
    M.Original(fuente: .fotos, ref: "7", nombre: "Taller nube", clase: .album, cuantas: 5),
    M.Original(fuente: .drive, ref: "8", nombre: "Taller Nube", clase: .carpeta, cuantas: 5)
]
let propuestas = M.proponer(originales, en: e)
revisa(propuestas == [M.Propuesta(nombre: "finca azul", fuentes: 2, cuantas: 42), M.Propuesta(nombre: "Libro de cuentos", fuentes: 1, cuantas: 3)],
       "propone lo que se repite en dos lugares y los proyectos; ni «Descargas», ni un álbum suelto, ni lo que ya es un mundo")
revisa(M.proponer([], en: nuevo).isEmpty, "sin nada suyo, no propone nada")

// MARK: - Lo guardado

let vieja = pagina("https://ejemplo.com/vieja", "Zzz", en(-200 * 86_400))!
var g = M.meter(vieja, en: nuevo)
g = M.meter(pagina("https://ejemplo.com/hoy")!, en: g)
revisa(g.piezas[vieja.id] == nil && g.piezas.count == 1, "una página sin tocar vence")
var suya = try M.aplicar(.mover(pieza: vieja.id, a: .mundo("casa")), a: M.meter(vieja, en: nuevo))
suya = M.meter(pagina("https://ejemplo.com/hoy")!, en: suya)
revisa(suya.piezas[vieja.id] != nil, "la que ella acomodó, no")
var llena = M.Estado()
for i in 0..<(M.topePaginas + 5) { let p = pagina("https://ejemplo.com/p\(i)", "Zzz", en(Double(i)))!; llena.piezas[p.id] = M.Ficha(pieza: p, lugar: .mundo(M.porOrdenar.id), sugerido: nil, confianza: 0, motivo: .nada) }
llena = M.podar(llena, hoy: en(5000))
revisa(llena.piezas.count == M.topePaginas && llena.piezas["pagina:https://ejemplo.com/p0"] == nil, "hay tope, y salen las más viejas")
revisa(M.olvidarPagina(vuelo.ref + "?a=1", en: corregida).piezas[vuelo.id] == nil, "una página que resultó privada sale, aunque la haya acomodado")
let datos = try JSONEncoder().encode(c)
revisa(try JSONDecoder().decode(M.Estado.self, from: datos) == c, "se guarda y se lee igual")
let ajeno = String(data: try JSONEncoder().encode(foto), encoding: .utf8)!.replacingOccurrences(of: "\"persona\"", with: "\"agente\"")
revisa((try? JSONDecoder().decode(M.Pieza.self, from: Data(ajeno.utf8))) == nil, "ni leyéndola de un archivo entra una pieza de un agente")

// MARK: - Cómo se ve (Juan, 26-dic-2026: carpetas de fábrica, y ella escoge)

revisa(M.Vista.guardada(nil) == .carpetas && M.Vista.guardada("otra cosa") == .carpetas, "de fábrica, carpetas")
revisa(M.Vista.allCases.map { $0.rawValue } == ["carpetas", "barra", "estantes"], "los valores guardados no se renombran")
revisa(M.Vista.allCases.allSatisfy { M.Vista.guardada($0.rawValue) == $0 }, "se recuerda la que eligió")
let tablero = M.Tablero(c)
revisa(tablero.mundos.map { $0.id } == M.visibles(c).map { $0.id } && tablero.todo("u1").map { $0.pieza.id } == [foto.id], "cada cosa en su mundo")
let suCarpeta = tablero.carpetas("u1").first { $0.id == album.idCarpeta }!
revisa(tablero.dentro(suCarpeta).count == 1 && tablero.sueltas("u1").isEmpty, "lo de una carpeta no sale también suelto")
revisa(M.visibles(c).reduce(0) { $0 + tablero.todo($1.id).count } == c.piezas.count, "ninguna cosa se queda sin enseñar")
revisa(tablero.buscar("COCIN").count == 1 && tablero.buscar("cocina avion").isEmpty && tablero.buscar(" ").isEmpty, "busca por el principio de cada palabra")
revisa((M.colores + [M.colorPorOrdenar]).allSatisfy { TemaReglas.contraste(0xFFFFFF, $0) >= TemaReglas.minimoTexto }, "la letra blanca se lee en todos los mundos")

// MARK: - Apagar y borrar

var apagada = g
apagada.permiso = .no
revisa(M.meter(pagina("https://ejemplo.com/otra")!, en: apagada) == apagada, "apagado, no entra ninguna página nueva")
revisa(!g.piezas.isEmpty && M.olvidarPaginas(g).piezas.isEmpty, "borrar mis páginas las quita todas")
revisa(M.olvidarPaginas(corregida).correcciones.isEmpty && M.olvidarPaginas(corregida).aprendido.isEmpty, "y no deja rastro de sus sitios")
revisa(M.olvidarPaginas(c).piezas[foto.id] != nil && M.olvidarPaginas(c).carpetas == c.carpetas, "las fotos, las carpetas y los mundos se quedan")

// MARK: - Algo privado a la vista: la segunda barrera

func senales(_ f: (inout NavegadorReglas.Senales) -> Void) -> NavegadorReglas.Senales { var s = NavegadorReglas.Senales(); f(&s); return s }
let t1 = pagina("https://tienda.ejemplo.com/uno", "Zzz")!, t2 = pagina("https://www.ejemplo.com/dos", "Zzz")!, ajena = pagina("https://otro.test/", "Zzz")!
var con = M.meter(ajena, en: M.meter(t2, en: M.meter(t1, en: nuevo)))
con = try M.aplicar(.mover(pieza: t2.id, a: .mundo("casa")), a: con)
let vista = M.aparecioPrivado(senales { $0.tarjeta = true }, url: "https://caja.ejemplo.com/x", titulo: "Caja", en: con)
revisa(vista.piezas[t1.id] == nil && vista.piezas[t2.id] != nil && vista.piezas[ajena.id] != nil, "con una tarjeta sale lo de ese sitio que ella no acomodó, y nada más")
revisa(M.meter(pagina("https://ejemplo.com/tres", "Zzz")!, en: vista) == vista, "y de ese sitio no vuelve a entrar nada")
revisa(M.aparecioPrivado(senales { $0.codigo = true }, url: "https://ejemplo.com/x", titulo: "", en: con).vetados == ["ejemplo.com"], "con un código, igual")
revisa(M.aparecioPrivado(senales { $0.clave = true }, url: "https://ejemplo.com/x", titulo: "Transferencias y saldo", en: con).vetados == ["ejemplo.com"], "con la clave de un banco, igual")
let comun = M.aparecioPrivado(senales { $0.clave = true }, url: t1.ref, titulo: "Entra a tu cuenta", en: con)
revisa(comun.vetados.isEmpty && comun.piezas[t1.id] == nil && comun.piezas[t2.id] != nil, "la clave de un sitio cualquiera solo quita esa página")
revisa(M.aparecioPrivado(senales { $0.captcha = true }, url: t1.ref, titulo: "", en: con) == con, "un captcha no es nada privado")
var sinPermiso = con
sinPermiso.permiso = .no
let quitada = M.aparecioPrivado(senales { $0.tarjeta = true }, url: t1.ref, titulo: "", en: sinPermiso)
revisa(quitada.vetados.isEmpty && quitada.piezas[t1.id] == nil, "apagado, quita lo que haya y no anota nada")

// MARK: - Olvidar también lo aprendido

revisa(!con.aprendido.isEmpty && M.olvidarPagina(t2.ref, en: con).aprendido.isEmpty, "al quitar una página se va lo que enseñó de su sitio")
let t3 = pagina("https://www.ejemplo.com/cuatro", "Zzz")!
let dosVeces = try M.aplicar(.mover(pieza: t3.id, a: .mundo("casa")), a: M.meter(t3, en: con))
revisa(M.olvidarPagina(t3.ref, en: dosVeces).aprendido == con.aprendido, "si otra página enseñó lo mismo, solo se descuenta")
revisa(M.olvidarPaginas(vista).vetados.isEmpty, "borrar mis páginas borra también esa lista de sitios")

print(fallos == 0 ? "Un solo orden: todo bien" : "Un solo orden: \(fallos) fallo(s)")
exit(fallos == 0 ? 0 : 1)
