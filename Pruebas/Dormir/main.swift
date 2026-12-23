// Prueba de lógica de las pestañas dormidas (Alma/DormirReglas.swift). Sin iOS ni red.
import Foundation
typealias R = DormirReglas
var fallos = 0
func revisa(_ ok: Bool, _ que: String) { print((ok ? "✓ " : "✗ ") + que); if !ok { fallos += 1 } }
func con(_ f: (inout R.Afuera) -> Void) -> R.Afuera { var a = R.Afuera(hace: 100_000); f(&a); return a }
func dentro(_ f: (inout R.Adentro) -> Void) -> R.Adentro { var a = R.Adentro(); f(&a); return a }

// El tiempo
revisa(R.espera(ahorro: false, memoriaGB: 8) == 1800 && R.espera(ahorro: true, memoriaGB: 8) == 600 && R.espera(ahorro: false, memoriaGB: 3) == 600, "media hora; diez minutos con bajo consumo o poca memoria")
revisa(R.porqueNo(con { $0.hace = 1799 }, espera: 1800, aprieto: false) == .reciente && R.porqueNo(con { $0.hace = 1800 }, espera: 1800, aprieto: false) == nil, "a la media hora, y no antes")
revisa(R.porqueNo(con { $0.hace = 1 }, espera: 1800, aprieto: true) == nil, "si iOS pide memoria, ya no se espera")

// Lo que nunca se duerme, ni con la memoria apretada
let nunca: [(R.Afuera, R.Porque)] = [
    (con { $0.deAlma = true }, .deAlma), (con { $0.aLaVista = true }, .aLaVista), (con { $0.enLlamada = true }, .enLlamada),
    (con { $0.macro = true }, .macro), (con { $0.cargando = true }, .cargando), (con { $0.envio = true }, .envio), (con { $0.escribioEnMarco = true }, .escrito)]
for (a, p) in nunca { for ap in [false, true] { revisa(R.porqueNo(a, espera: 1800, aprieto: ap) == p, "se queda despierta: \(p.rawValue)\(ap ? " (con poca memoria)" : "")") } }
let paginas: [(R.Adentro, R.Porque)] = [
    (dentro { $0.privada = true }, .privada), (dentro { $0.escrito = true }, .escrito), (dentro { $0.sonido = .sonando }, .sonando), (dentro { $0.sesionGrande = true }, .sesionGrande)]
for (d, p) in paginas { for ap in [false, true] { revisa(R.porqueNo(d, hace: 100_000, aprieto: ap) == p, "la página la deja despierta: \(p.rawValue)\(ap ? " (con poca memoria)" : "")") } }
revisa(R.porqueNo(R.Adentro(), hace: 1800, aprieto: false) == nil, "una página quieta y vacía duerme")

// Un video en pausa espera dos horas
let pausa = dentro { $0.sonido = .enPausa }
revisa(R.porqueNo(pausa, hace: 7199, aprieto: false) == .enPausa && R.porqueNo(pausa, hace: 7200, aprieto: false) == nil && R.porqueNo(pausa, hace: 10, aprieto: true) == nil, "un video en pausa espera dos horas, salvo que falte memoria")

// La respuesta de un formulario enviado
let p1 = URL(string: "https://x.example/pago")!, p1a = URL(string: "https://x.example/pago#abajo")!, p2 = URL(string: "https://x.example/otra")!
func sale(_ e: R.Envio, _ m: String?, _ desde: URL?, _ hacia: URL, reenvio: Bool = false) -> R.Envio { var x = e; x.sale(metodo: m, reenvio: reenvio, desde: desde, hacia: hacia); return x }
func entra(_ e: R.Envio) -> R.Envio { var x = e; x.entra(); return x }
func descarta(_ e: R.Envio) -> R.Envio { var x = e; x.descarta(); return x }
let limpia = entra(sale(R.Envio(), "GET", nil, p2)), enviada = entra(sale(limpia, "POST", p2, p1))
revisa(!limpia.pagina && enviada.pagina, "un envío se anota cuando su página entra")
revisa(!sale(limpia, "POST", p2, p1).pagina && !descarta(sale(limpia, "POST", p2, p1)).pagina, "un envío que falla, se cancela o es una descarga no marca la página que sigue")
revisa(descarta(sale(enviada, "GET", p1, p2)).pagina, "si se quiso salir de un envío y no se pudo, sigue siendo el envío")
revisa(sale(enviada, "GET", p1, p1a) == enviada, "moverse a un ancla no cambia nada")
revisa(entra(sale(sale(limpia, "POST", p2, p1), "GET", p1, p1a)).pagina, "ni tapa un envío que va en camino")
revisa(!entra(sale(sale(limpia, "POST", p2, p1), "GET", p2, p2)).pagina, "un envío que redirige a una página normal queda limpio")
revisa(!entra(sale(enviada, nil, p1, p1)).pagina && entra(sale(limpia, "GET", p2, p1, reenvio: true)).pagina, "volver a pedirla sin enviar, limpia; reenviar, no")
revisa(entra(descarta(limpia)).pagina, "si no se supo de dónde salió la página, se queda despierta")

// Despertar sin internet
revisa(R.ofrecerOtraVez(dominio: NSURLErrorDomain, codigo: NSURLErrorNotConnectedToInternet) && R.ofrecerOtraVez(dominio: NSURLErrorDomain, codigo: NSURLErrorTimedOut), "sin internet, se ofrece abrirla otra vez")
revisa(!R.ofrecerOtraVez(dominio: NSURLErrorDomain, codigo: NSURLErrorCancelled) && !R.ofrecerOtraVez(dominio: "WebKitErrorDomain", codigo: 102), "si se canceló o era una descarga, no")
let m = R.medida(desperto: true, entro: 0.2504, fin: 1.2, vivas: 2, dormidas: 6)
revisa(m == "despertar · empieza a verse 250 ms · completa 1200 ms · vivas 2 · dormidas 6", "lo que se mide: tiempos y cuántas; ningún sitio")

// La sesión de pestaña
let s = #"["https://x.example",[["a","1"],["b","</script>\"x"]]]"#
revisa(R.jsDevolver(s)?.contains("location.origin!==d[0]||sessionStorage.length") == true, "vuelve solo al mismo sitio y si está vacía")
for malo in [nil, "", "x", "[]", #"["a"]"#, #"["a",[1]]"#, #"{"a":1}"#, #"["a",[["b","c"]]];alert(1)"#] { revisa(R.jsDevolver(malo) == nil, "no se devuelve «\(malo ?? "nada")»") }
revisa(R.jsDevolver(#"["a",[["b",""# + String(repeating: "x", count: R.sesionTope + 300) + #""]]]"#) == nil, "ni una más grande que el tope")

print(fallos == 0 ? "OK: Pestañas dormidas" : "FALLARON \(fallos)")
exit(fallos == 0 ? 0 : 1)
