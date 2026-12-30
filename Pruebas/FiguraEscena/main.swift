import Foundation
import SceneKit

// Prueba de FiguraEscena (en la Mac, porque usa SceneKit): los avatares estándar que vienen con la app se arman y pasan la misma
// cuenta que la portada, y un USDZ hecho por Apple pasa la revisión del archivo y se lee igual.
var fallas = 0
func vale(_ si: Bool, _ que: String) { print(si ? "✓ \(que)" : "✗ \(que)"); if !si { fallas += 1 } }

func abre(_ e: FiguraEstandar) throws -> FiguraMalla { try Data(contentsOf: URL(fileURLWithPath: "Alma/Recursos/Salud/\(e.recurso).malla")).withUnsafeBytes { try FiguraReglas.malla($0) } }
let deMujer = SCNNode(), malla = try abre(.hombre)
deMujer.addChildNode(FiguraEscena.nodo(try abre(.mujer)))
vale(FiguraReglas.cuerpoEntero(FiguraEscena.puntos(deMujer), enMetros: true), "el avatar de mujer es un cuerpo entero y de pie")
let nodo = FiguraEscena.nodo(malla), raiz = SCNNode()
raiz.addChildNode(nodo)
vale(FiguraEscena.triangulos(raiz) == malla.indices.count / 3, "cuenta los triángulos de la escena")
let puntos = FiguraEscena.puntos(raiz)
vale(puntos.count == malla.puntos.count && FiguraReglas.cuerpoEntero(puntos, enMetros: true), "el avatar de hombre es un cuerpo entero y de pie")
vale(FiguraEscena.puntos(raiz, muestra: 1000).count <= 1200, "de una malla grande toma una muestra")
nodo.simdScale = SIMD3<Float>(repeating: 2)
let dobles = FiguraEscena.puntos(raiz)
vale(abs((dobles.map(\.y).max() ?? 0) - 2 * (puntos.map(\.y).max() ?? 0)) < 0.001, "los puntos salen en su lugar, con el tamaño del nodo")
nodo.simdScale = SIMD3<Float>(repeating: 1)

let escena = SCNScene(), u = FileManager.default.temporaryDirectory.appendingPathComponent("figura-prueba.usdz")
escena.rootNode.addChildNode(nodo)
try? FileManager.default.removeItem(at: u)
vale(escena.write(to: u, options: nil, delegate: nil, progressHandler: nil), "Apple escribe el USDZ de prueba")
let d = [UInt8](try Data(contentsOf: u))
vale(FiguraReglas.tipo(nombre: u.lastPathComponent, cabeza: Array(d.prefix(512))) == .usdz, "se reconoce como USDZ")
vale(FiguraReglas.usdzSano(tamano: d.count) { a, n in a >= 0 && n >= 0 && a + n <= d.count ? Array(d[a..<(a + n)]) : nil }, "un USDZ de Apple pasa la revisión")
let otra = try SCNScene(url: u, options: nil), leidos = FiguraEscena.puntos(otra.rootNode)
vale(!leidos.isEmpty && FiguraReglas.cuerpoEntero(leidos, enMetros: false), "al abrirlo, sus puntos se leen y es un cuerpo entero")
print(fallas == 0 ? "FiguraEscena: todo bien" : "FiguraEscena: \(fallas) fallas")
exit(fallas == 0 ? 0 : 1)
