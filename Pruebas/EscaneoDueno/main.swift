import Foundation

// De quién es un escaneo: cada cuenta su carpeta, y lo guardado antes de que hubiera dueños no se pierde. Todo inventado.
var fallas = 0
func vale(_ c: Bool, _ q: String) { print((c ? "✓ " : "✗ ") + q); if !c { fallas += 1 } }
typealias D = EscaneoDuenoReglas
let f = FileManager.default, base = f.temporaryDirectory.appendingPathComponent("dueno-" + UUID().uuidString, isDirectory: true)
let ana = String(repeating: "a1", count: 32), beto = String(repeating: "b2", count: 32)
func raiz(_ n: String) -> URL { let u = base.appendingPathComponent(n, isDirectory: true); try? f.createDirectory(at: u, withIntermediateDirectories: true); return u }
func pon(_ r: URL, _ ruta: String, _ t: String) {
    let u = r.appendingPathComponent(ruta)
    try? f.createDirectory(at: u.deletingLastPathComponent(), withIntermediateDirectories: true)
    _ = f.createFile(atPath: u.path, contents: Data(t.utf8))
}
func lee(_ r: URL, _ ruta: String) -> String? { f.contents(atPath: r.appendingPathComponent(ruta).path).flatMap { String(data: $0, encoding: .utf8) } }
func deAntes(_ r: URL) { pon(r, "cara/modelo.usdz", "cara"); pon(r, "cuerpo/modelo.usdz", "cuerpo"); pon(r, "figura/modelo.obj", "figura"); pon(r, "figura-anterior/modelo.obj", "anterior"); pon(r, "cuerpo-nuevo/Fotos/1.heic", "foto"); pon(r, "estandar", "mujer") }

vale(D.carpeta(ana) != D.carpeta(beto) && D.carpeta(ana).hasSuffix(ana), "cada cuenta tiene su carpeta")
vale([nil, "", "ana@prueba.test", "../" + String(ana.dropFirst(3)), ana.uppercased()].allSatisfy { D.carpeta($0) == D.nadie }, "sin cuenta, o con algo que no es una huella, no hay carpeta que leer")
vale(![D.deAntes, D.nadie].contains(D.carpeta(ana)) && D.deAntes != D.nadie, "lo apartado no es la carpeta de nadie")

// El 3D de antes siempre pregunta de quién es
let a = raiz("a"); deAntes(a)
vale(D.aparta(a) && D.sueltas(a).isEmpty, "lo de antes se aparta, haya o no una cuenta abierta")
vale(lee(a, D.deAntes + "/cara/modelo.usdz") == "cara" && lee(a, D.deAntes + "/cuerpo/modelo.usdz") == "cuerpo" && lee(a, D.deAntes + "/figura/modelo.obj") == "figura" && lee(a, D.deAntes + "/figura-anterior/modelo.obj") == "anterior", "llega entero: la cara, el cuerpo, la figura y la anterior")
vale([ana, beto].allSatisfy { !f.fileExists(atPath: a.appendingPathComponent(D.carpeta($0)).path) }, "ninguna cuenta lo recibe sola")
vale(lee(a, "estandar") == "mujer" && !f.fileExists(atPath: a.appendingPathComponent(D.deAntes + "/cuerpo-nuevo").path), "el avatar estándar no es de nadie y se queda; las fotos a medias no se mudan")
vale(!D.aparta(a) && D.porTomar(a, huella: ana).count == 4 && D.porTomar(a, huella: nil).isEmpty && !D.toma(a, huella: nil), "se ofrece a quien tiene cuenta; sin cuenta no se ofrece ni se toma")
vale(D.toma(a, huella: ana) && lee(a, D.carpeta(ana) + "/cara/modelo.usdz") == "cara" && lee(a, D.carpeta(ana) + "/figura-anterior/modelo.obj") == "anterior", "si dice que es suyo, pasa entero a su cuenta")
vale(D.porTomar(a, huella: beto).isEmpty && !D.toma(a, huella: beto) && D.porBorrar(a).isEmpty && lee(a, D.carpeta(ana) + "/cara/modelo.usdz") == "cara", "y deja de estar apartado: a nadie más se le ofrece")

// Lo que choca con algo que ya había
let b = raiz("b"); deAntes(b); pon(b, D.carpeta(ana) + "/cara/modelo.cara", "la nueva")
vale(D.aparta(b) && D.sueltas(b).isEmpty && lee(b, D.deAntes + "/cara/modelo.usdz") == "cara" && lee(b, D.carpeta(ana) + "/cara/modelo.cara") == "la nueva", "si la cuenta ya tenía una cara, la de antes se aparta igual: nada queda suelto")
vale(D.porTomar(b, huella: ana) == ["cuerpo", "figura", "figura-anterior"] && D.toma(b, huella: ana) && lee(b, D.carpeta(ana) + "/cara/modelo.cara") == "la nueva" && lee(b, D.deAntes + "/cara/modelo.usdz") == "cara", "al tomarlo nunca se pisa lo suyo: lo que choca sigue apartado")
vale(D.porTomar(b, huella: ana).isEmpty && !D.toma(b, huella: ana), "y no se ofrece otra vez")
pon(b, "cara/modelo.usdz", "otra cara")
vale(D.aparta(b) && D.sueltas(b).isEmpty && lee(b, D.deAntes + "/cara/modelo.usdz") == "cara" && lee(b, D.deAntes + "-2/cara/modelo.usdz") == "otra cara", "si ya había una apartada, la otra va a su lado")
vale(D.toma(b, huella: beto) && lee(b, D.carpeta(beto) + "/cara/modelo.usdz") == "cara" && lee(b, D.deAntes + "-2/cara/modelo.usdz") == "otra cara", "se toma una y la otra se queda")

// Borrar también lo de antes
vale(D.porBorrar(b).map(\.lastPathComponent) == [D.deAntes + "-2"], "al borrar se encuentra todo lo apartado")
D.porBorrar(b).forEach { try? f.removeItem(at: $0) }
vale(D.porBorrar(b).isEmpty && lee(b, D.carpeta(ana) + "/cara/modelo.cara") == "la nueva" && lee(b, D.carpeta(beto) + "/cara/modelo.usdz") == "cara" && lee(b, "estandar") == "mujer", "y no toca lo de ninguna cuenta")
let conTodo = D.alBorrar(hayMio: true, hayDeAntes: true), soloMio = D.alBorrar(hayMio: true, hayDeAntes: false), soloAntes = D.alBorrar(hayMio: false, hayDeAntes: true)
vale(conTodo.contains(D.hayUno) && conTodo.contains("tu figura") && soloAntes.contains(D.hayUno) && !soloAntes.contains("tu figura") && !soloMio.contains(D.hayUno), "«Borrar mi 3D» dice si hay algo apartado, y solo entonces")
vale([conTodo, soloAntes, D.sinCodigo].allSatisfy { $0.contains("Face ID") } && D.botonDeAntes(hayMio: true) != D.botonDeAntes(hayMio: false), "y que hace falta Face ID o el código")

// Se cortó a la mitad: la cara ya se había apartado y lo demás no.
let c = raiz("c"); deAntes(c)
try? f.createDirectory(at: c.appendingPathComponent(D.deAntes), withIntermediateDirectories: true)
try? f.moveItem(at: c.appendingPathComponent("cara"), to: c.appendingPathComponent(D.deAntes + "/cara"))
vale(D.aparta(c) && D.sueltas(c).isEmpty && lee(c, D.deAntes + "/cara/modelo.usdz") == "cara" && lee(c, D.deAntes + "/figura/modelo.obj") == "figura", "si se cortó a la mitad, la próxima vez termina")
vale(Set(D.deTodos(b).map(\.lastPathComponent)).isSuperset(of: [D.carpeta(ana), D.carpeta(beto)]) && D.deTodos(raiz("vacia")).isEmpty && !D.aparta(raiz("vacia")) && D.porBorrar(raiz("vacia")).isEmpty, "encuentra las carpetas de todos, y sin nada guardado no hace nada")

try? f.removeItem(at: base)
print(fallas == 0 ? "De quién es el escaneo: todo bien" : "De quién es el escaneo: \(fallas) fallas")
exit(fallas == 0 ? 0 : 1)
