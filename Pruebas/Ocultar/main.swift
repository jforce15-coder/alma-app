// Prueba de lógica de «Ocultar algo de esta página» (Alma/OcultarReglas.swift). Sin iOS ni red.
import Foundation
typealias R = OcultarReglas
var fallos = 0
func revisa(_ ok: Bool, _ que: String) { print((ok ? "✓ " : "✗ ") + que); if !ok { fallos += 1 } }

// Dónde sí y dónde no
revisa(R.sitio("https://www.sitio.example/a?b=1#c") == "sitio.example" && R.sitio("http://m.sitio.example") == "m.sitio.example", "cada sitio, sin «www.»; un subdominio va aparte")
for h in ["hub", "mi", "epi", "hola", "grow", "docs"] { revisa(R.sitio("https://\(h).spacioam.com/x") == nil, "en \(h).spacioam.com no se toca nada") }
revisa(R.sitio("https://spacioam.com/") == nil && R.sitio("about:blank") == nil && R.sitio("") == nil && R.sitio("file:///a") == nil, "ni en Spacio AM, ni en una página en blanco o un archivo")
revisa(R.sitio("https://spacioam.com.example/") == "spacioam.com.example", "un sitio que solo se le parece no es de Spacio AM")

// Lo que manda la página
let texto = "Hola Persona Inventada"
let c = R.leer(["selector": "#aviso-cookies", "tipo": "aviso", "nombre": texto, "huella": ["a1", "", "<b>", "b2"]])
revisa(c == R.Cosa(selector: "#aviso-cookies", tipo: .aviso, huella: ["a1", "b2"]), "se limpia la huella")
let guardado = String(data: try! JSONEncoder().encode(R.ocultar(c!, en: "x.example", [])), encoding: .utf8)!
revisa(!guardado.contains("Inventada") && !guardado.contains("nombre"), "aunque la página mande texto, no se guarda: solo tipo y número")
revisa(R.leer(["selector": "#a", "tipo": texto, "huella": ["a"]])?.tipo == .recuadro, "un tipo que no existe es «Recuadro»")
revisa(R.leer(["selector": "#a", "tipo": "aviso"]) == nil, "sin huella no se guarda: no se podría reconocer")
for malo in ["", "html", "BODY", "*", "a{color:red}", "a,b", "a;b", "a/*x*/", "</style>", String(repeating: "a", count: 601)] {
    revisa(R.leer(["selector": malo, "huella": ["a"]]) == nil, "no se guarda el selector «\(malo.prefix(14))»")
}
revisa(R.leer(["huella": ["a"]]) == nil, "sin selector no sirve")
revisa(R.leer(["selector": "#a", "huella": (0..<60).map { "h\($0)" }])?.huella.count == 24, "huella con tope")

// Guardar, deshacer y mostrar
let a = R.Cosa(selector: "#a", tipo: .aviso, numero: 1, huella: ["x"]), b = R.Cosa(selector: "#b", tipo: .aviso, numero: 2, huella: ["y"])
let nueva = { (s: String, t: R.Tipo) in R.Cosa(selector: s, tipo: t, huella: ["x"]) }
var l = R.ocultar(R.Cosa(selector: "#b", tipo: .aviso, huella: ["y"]), en: "x.example", R.ocultar(nueva("#a", .aviso), en: "x.example", []))
revisa(b.nombre == "Aviso 2" && R.cosas(R.ocultar(nueva("#m", .menu), en: "x.example", l), "x.example").last?.nombre == "Menú 1", "cada tipo lleva su cuenta en cada sitio")
revisa(R.cosas(l, "x.example") == [a, b] && R.ultima(l, "x.example") == "#b", "quedan en orden y la última es la que se deshace")
revisa(R.cosas(R.ocultar(a, en: "x.example", l), "x.example") == [b, a], "ocultar otra vez la misma no la repite")
revisa(R.cosas(l, "y.example").isEmpty && R.cosas(l, nil).isEmpty, "lo de un sitio no pasa a otro")
revisa(R.cosas(R.mostrar("#b", en: "x.example", l), "x.example") == [a], "mostrar una deja las demás")
revisa(R.mostrar("#b", en: "y.example", l) == l, "mostrar en otro sitio no cambia nada")
revisa(R.mostrar("#a", en: "x.example", R.mostrar("#b", en: "x.example", l)).isEmpty && R.mostrarTodo(en: "x.example", l).isEmpty, "sin nada oculto, el sitio sale de la lista")
for i in 0..<60 { l = R.ocultar(nueva("#n\(i)", .recuadro), en: "x.example", l) }
revisa(R.cosas(l, "x.example").count == R.porSitio && R.ultima(l, "x.example") == "#n59", "tope por sitio: salen las más viejas")
for i in 0..<200 { l = R.ocultar(a, en: "s\(i).example", l) }
revisa(l.count == R.sitiosTope && l.last?.sitio == "s199.example" && R.cosas(l, "x.example").isEmpty, "tope de sitios: salen los más viejos")
revisa((try? JSONDecoder().decode([R.Sitio].self, from: JSONEncoder().encode(l))) == l, "se guarda y se lee igual")

// Lo que va a la página
let raro = R.Cosa(selector: "#a\\:b\"c", tipo: .aviso, huella: ["z"])
let j = try! JSONSerialization.jsonObject(with: Data(R.json([raro]).utf8)) as! [[String: Any]]
revisa(j[0]["s"] as? String == raro.selector && j[0]["h"] as? [String] == ["z"] && j[0]["tipo"] == nil, "a la página va solo cómo encontrarla")
revisa(R.jsPoner([a], aviso: "Oculto: «x\"y»\u{2028}").contains(#"\"y"#), "el aviso va escapado")
let peso = R.script((0..<R.sitiosTope).map { n in R.Sitio(sitio: "s\(n).example", cosas: (0..<8).map { R.Cosa(selector: "#x\($0) > div:nth-of-type(3)", tipo: .aviso, huella: (0..<24).map { "h\($0)abcd" }) }) }, sal: "s").utf8.count
revisa(peso < 400_000, "con 120 sitios de 8 cosas, el script pesa \(peso / 1024) KB")

revisa(R.script([], sal: "ab\");x(\"12").hasSuffix("({},\"abx12\");"), "la sal va sin nada que cierre el script")
revisa(R.porqueNo("ok") == nil && R.porqueNo("privado")!.contains("algo privado") && R.porqueNo(nil) == R.porqueNo("") && R.porqueNo("")!.contains("termine de cargar"), "si no se puede señalar, dice por qué")

print(fallos == 0 ? "OK: Ocultar" : "FALLARON \(fallos)")
exit(fallos == 0 ? 0 : 1)
