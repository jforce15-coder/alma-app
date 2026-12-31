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

let a = raiz("a"); deAntes(a)
vale(D.reparte(a, huella: ana), "con la cuenta abierta, lo de antes pasa a ella")
vale(lee(a, D.carpeta(ana) + "/cara/modelo.usdz") == "cara" && lee(a, D.carpeta(ana) + "/cuerpo/modelo.usdz") == "cuerpo" && lee(a, D.carpeta(ana) + "/figura/modelo.obj") == "figura" && lee(a, D.carpeta(ana) + "/figura-anterior/modelo.obj") == "anterior", "llega entero: la cara, el cuerpo, la figura y la anterior")
vale(lee(a, "estandar") == "mujer" && !f.fileExists(atPath: a.appendingPathComponent(D.carpeta(ana) + "/cuerpo-nuevo").path), "el avatar estándar no es de nadie y se queda; las fotos a medias no se mudan")
vale(!D.reparte(a, huella: beto) && D.porTomar(a, huella: beto).isEmpty && lee(a, D.carpeta(beto) + "/cara/modelo.usdz") == nil, "otra cuenta que entra después no lo recibe ni se le ofrece")
vale(!D.reparte(a, huella: nil) && lee(a, D.carpeta(ana) + "/cara/modelo.usdz") == "cara", "salir de la cuenta no mueve ni borra lo suyo")

let b = raiz("b"); deAntes(b)
vale(D.reparte(b, huella: nil) && lee(b, D.deAntes + "/cara/modelo.usdz") == "cara" && D.sueltas(b).isEmpty, "sin cuenta abierta, se aparta sin perderse")
vale(!D.reparte(b, huella: beto) && lee(b, D.carpeta(beto) + "/cara/modelo.usdz") == nil, "la próxima cuenta que entra no lo recibe sola")
vale(D.porTomar(b, huella: nil).isEmpty && !D.toma(b, huella: nil), "sin cuenta no se ofrece ni se toma")
pon(b, D.carpeta(ana) + "/cara/modelo.cara", "la nueva")
vale(D.porTomar(b, huella: ana) == ["cuerpo", "figura", "figura-anterior"] && D.toma(b, huella: ana), "si dice que es suyo, pasa a su cuenta")
vale(lee(b, D.carpeta(ana) + "/cuerpo/modelo.usdz") == "cuerpo" && lee(b, D.carpeta(ana) + "/cara/modelo.cara") == "la nueva" && lee(b, D.deAntes + "/cara/modelo.usdz") == "cara", "nunca encima de lo que ya tenía: lo que choca sigue guardado")
vale(D.porTomar(b, huella: ana).isEmpty && !D.toma(b, huella: ana), "y no se ofrece otra vez")

// Se cortó a la mitad: la cara ya se había mudado y lo demás no.
let c = raiz("c"); deAntes(c)
try? f.createDirectory(at: c.appendingPathComponent(D.carpeta(ana)), withIntermediateDirectories: true)
try? f.moveItem(at: c.appendingPathComponent("cara"), to: c.appendingPathComponent(D.carpeta(ana) + "/cara"))
vale(D.reparte(c, huella: ana) && D.sueltas(c).isEmpty && lee(c, D.carpeta(ana) + "/cara/modelo.usdz") == "cara" && lee(c, D.carpeta(ana) + "/figura/modelo.obj") == "figura", "si se cortó a la mitad, la próxima vez termina")
vale(Set(D.deTodos(b).map(\.lastPathComponent)) == [D.carpeta(ana), D.deAntes] && D.deTodos(raiz("vacia")).isEmpty && !D.reparte(raiz("vacia"), huella: ana), "encuentra las carpetas de todos, y sin nada guardado no hace nada")

try? f.removeItem(at: base)
print(fallas == 0 ? "De quién es el escaneo: todo bien" : "De quién es el escaneo: \(fallas) fallas")
exit(fallas == 0 ? 0 : 1)
