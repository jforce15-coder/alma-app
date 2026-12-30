import AppKit
import Metal
import SceneKit

// Solo en la rama desechable: dibuja las escenas de cuerpo con un avatar estándar, antes y después, para afinar la receta.
let salida = CommandLine.arguments[1]
guard let aparato = MTLCreateSystemDefaultDevice() else { print("SIN METAL: no hay con qué dibujar"); exit(0) }
print("Metal:", aparato.name)
let malla = try Data(contentsOf: URL(fileURLWithPath: "Alma/Recursos/Salud/cuerpo-mujer.malla")).withUnsafeBytes { try FiguraReglas.malla($0) }

func guarda(_ e: SCNScene, _ ojo: SCNNode, _ nombre: String, ancho: Int = 660, alto: Int = 1434, t: Double = 0) {
    let r = SCNRenderer(device: aparato, options: nil)
    r.scene = e; r.pointOfView = ojo
    let i = r.snapshot(atTime: t, with: CGSize(width: ancho, height: alto), antialiasingMode: .multisampling4X)
    guard let tiff = i.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff), let png = rep.representation(using: .png, properties: [:]) else { print("no salió", nombre); return }
    try? png.write(to: URL(fileURLWithPath: "\(salida)/\(nombre).png"))
    let c = rep.colorAt(x: 4, y: 4), m = rep.colorAt(x: ancho / 2, y: alto / 3)
    print(nombre, "esquina:", c.map { "\($0.redComponent) \($0.greenComponent) \($0.blueComponent) a\($0.alphaComponent)" } ?? "-", "centro:", m.map { "\($0.redComponent) \($0.greenComponent) \($0.blueComponent) a\($0.alphaComponent)" } ?? "-")
}

/// La escena de Health como la arma Avatar3D: silueta, luz pareja, dos de contra y cámara.
func deHealth(forma: Double, lejos: Bool) -> (SCNScene, SCNNode, Double) {
    let e = SCNScene(), cuerpo = FiguraEscena.nodo(malla), sombra = SCNMaterial(), ojo = SCNNode(), giro = SCNNode()
    sombra.lightingModel = .lambert
    sombra.diffuse.contents = NSColor(white: CGFloat(AvatarReglas.silueta), alpha: 1)
    cuerpo.geometry?.materials = [sombra]
    let caja = cuerpo.boundingBox, k = Float(1 / (caja.max.y - caja.min.y))
    cuerpo.simdScale = SIMD3<Float>(repeating: k)
    cuerpo.simdPosition = SIMD3<Float>(-Float(caja.min.x + caja.max.x) / 2 * k, -Float(caja.min.y) * k, -Float(caja.min.z + caja.max.z) / 2 * k)
    giro.addChildNode(cuerpo)
    giro.eulerAngles.y = CGFloat(AvatarReglas.giroInicial(ancho: Double(caja.max.x - caja.min.x), fondo: Double(caja.max.z - caja.min.z)))
    e.rootNode.addChildNode(giro)
    let pareja = SCNLight(), np = SCNNode()
    pareja.type = .ambient; pareja.intensity = 1000
    np.light = pareja; e.rootNode.addChildNode(np)
    for lado in [Float(-2), Float(2)] {
        let luz = SCNLight(), n = SCNNode()
        luz.type = .directional; luz.intensity = CGFloat(1000 * AvatarReglas.contra)
        n.light = luz; n.simdPosition = SIMD3<Float>(lado, 1.2, -2)
        e.rootNode.addChildNode(n)
        n.simdLook(at: SIMD3<Float>(0, 0.6, 0))
    }
    let c = SCNCamera()
    c.fieldOfView = CGFloat(AvatarReglas.lente); c.zNear = 0.05; c.zFar = 30
    ojo.camera = c
    let d = lejos ? AvatarReglas.lejos(.cuerpo, forma: forma) : AvatarReglas.distanciaInicial(.cuerpo, forma: forma)
    ojo.simdPosition = SIMD3<Float>(0, Float(AvatarReglas.altura(.cuerpo, distancia: d, forma: forma)), Float(d))
    e.rootNode.addChildNode(ojo)
    return (e, ojo, d)
}

func muestras(_ rep: NSBitmapImageRep) -> String {
    var t = ""
    for x in [0.06, 0.5, 0.94] { for y in [0.08, 0.3, 0.5, 0.7, 0.92] {
        if let c = rep.colorAt(x: Int(Double(rep.pixelsWide) * x), y: Int(Double(rep.pixelsHigh) * y)) { t += String(format: " %.2f", (c.redComponent + c.greenComponent + c.blueComponent) / 3) }
    }; t += " |" }
    return t
}
func foto(_ e: SCNScene, _ ojo: SCNNode, _ nombre: String, ancho: Int = 660, alto: Int = 1434) {
    let r = SCNRenderer(device: aparato, options: nil)
    r.scene = e; r.pointOfView = ojo
    let i = r.snapshot(atTime: 0, with: CGSize(width: ancho, height: alto), antialiasingMode: .multisampling4X)
    guard let tiff = i.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff), let png = rep.representation(using: .png, properties: [:]) else { print("no salió", nombre); return }
    try? png.write(to: URL(fileURLWithPath: "\(salida)/\(nombre).png"))
    print(nombre, muestras(rep))
}
typealias Cambio = (inout ImagenCineReceta) -> Void
func h(_ papel: Double, _ amb: Double, _ pri: Double, _ fuerza: Double) -> Cambio { { $0.papel = papel; $0.ambiente = amb; $0.principal = pri; $0.plantillaFuerza = fuerza } }
let variantes: [(String, Cambio)] = [("A", { _ in })]
for (nombre, forma, lejos, w, hh) in [("iphone-lejos", 0.46, true, 660, 1434), ("iphone-cerca", 0.46, false, 660, 1434), ("ipad-cerca", 0.75, false, 1024, 1366), ("ipad-lejos", 0.75, true, 1024, 1366)] {
    let antes = deHealth(forma: forma, lejos: lejos)
    foto(antes.0, antes.1, "health-\(nombre)-0-antes", ancho: w, alto: hh)
    for (v, cambio) in (nombre == "iphone-lejos" ? variantes : Array(variantes[0...0])) {
        let x = deHealth(forma: forma, lejos: lejos)
        let m = ImagenCineMontaje(x.0, lugar: .health, ojo: x.1, medida: ImagenCineMedida(), quieto: true, nivel: .alto)
        cambio(&m.receta); m.aplica(); m.neblina(camara: x.2)
        foto(x.0, x.1, "health-\(nombre)-1-\(v)", ancho: w, alto: hh)
    }
}
for n in [ImagenCineNivel.medio, .bajo] {
    let x = deHealth(forma: 0.46, lejos: true)
    let m = ImagenCineMontaje(x.0, lugar: .health, ojo: x.1, medida: ImagenCineMedida(), quieto: true, nivel: n)
    m.neblina(camara: x.2)
    foto(x.0, x.1, "health-iphone-lejos-2-\(n)")
}
func deBody(_ escala: Float = 1) -> SCNScene {
    let e = SCNScene(), cuerpo = FiguraEscena.nodo(malla), barro = SCNMaterial()
    barro.diffuse.contents = NSColor(red: 0.62, green: 0.6, blue: 0.58, alpha: 1)
    cuerpo.geometry?.materials = [barro]
    cuerpo.simdScale = SIMD3<Float>(repeating: escala)
    e.rootNode.addChildNode(cuerpo)
    return e
}
do {
    let e = deBody(), ojo = SCNNode(), c = SCNCamera()
    c.fieldOfView = 30; ojo.camera = c; ojo.simdPosition = SIMD3<Float>(0, 0.95, 4.25); e.rootNode.addChildNode(ojo)
    let r = SCNRenderer(device: aparato, options: nil)
    r.scene = e; r.pointOfView = ojo; r.autoenablesDefaultLighting = true
    let i = r.snapshot(atTime: 0, with: CGSize(width: 660, height: 1434), antialiasingMode: .multisampling4X)
    if let t = i.tiffRepresentation, let rep = NSBitmapImageRep(data: t), let png = rep.representation(using: .png, properties: [:]) { try? png.write(to: URL(fileURLWithPath: "\(salida)/body-0-antes.png")) }
}
func b(_ amb: Double, _ pri: Double, _ fondo: Double = 0.08, _ piso: Double = 0.8) -> Cambio { { $0.ambiente = amb; $0.principal = pri; $0.fondo = fondo; $0.piso = piso } }
let deCuerpo: [(String, Cambio)] = [("A", { _ in })]
for (v, cambio) in deCuerpo {
    let e = deBody(), m = ImagenCineMontaje(e, lugar: .body, quieto: true, nivel: .alto)
    if v == "A" { print("medida de Body:", m.medida.unidad, m.medida.piso, m.medida.x, m.medida.z) }
    cambio(&m.receta); m.aplica()
    foto(e, m.ojo, "body-1-\(v)")
    if v == "A" {
        m.ojo.simdPosition = SIMD3<Float>(0.9, 1.45, 1.6); m.ojo.simdLook(at: SIMD3<Float>(0, 1.35, 0)); m.neblina(camara: 1.1)
        foto(e, m.ojo, "body-2-A-cerca")
    }
}
for n in [ImagenCineNivel.medio, .bajo] {
    let e = deBody(), m = ImagenCineMontaje(e, lugar: .body, quieto: true, nivel: n)
    foto(e, m.ojo, "body-3-\(n)")
}
do {   // El mismo cuerpo, tres veces más grande: si la luz se mide bien, sale igual.
    let e = deBody(3), m = ImagenCineMontaje(e, lugar: .body, quieto: true, nivel: .alto)
    print("medida de Body x3:", m.medida.unidad)
    foto(e, m.ojo, "body-4-A-grande")
}
func c(_ amb: Double, _ pri: Double) -> Cambio { { $0.ambiente = amb; $0.principal = pri } }
for (v, cambio) in [("A", { _ in })] as [(String, Cambio)] {
    let e = deBody(), ojo = SCNNode(), cam = SCNCamera()
    cam.usesOrthographicProjection = true; cam.orthographicScale = 1.125; cam.zNear = 0.1; cam.zFar = 20
    ojo.camera = cam; ojo.simdPosition = SIMD3<Float>(0, 0.99, 8); e.rootNode.addChildNode(ojo)
    if v == "A" {
        for (tipo, fuerza, g) in [(SCNLight.LightType.ambient, 550.0, SIMD3<Float>()), (.directional, 900.0, SIMD3<Float>(-0.6, 0.5, 0))] {
            let l = SCNLight(), nn = SCNNode(); l.type = tipo; l.intensity = CGFloat(fuerza); nn.light = l; nn.simdEulerAngles = g; nn.name = "vieja"; e.rootNode.addChildNode(nn)
        }
        foto(e, ojo, "coach-0-antes", ancho: 800, alto: 800)
        e.rootNode.childNodes.filter { $0.name == "vieja" }.forEach { $0.removeFromParentNode() }
    }
    let m = ImagenCineMontaje(e, lugar: .coach, ojo: ojo, medida: ImagenCineMedida(unidad: 1.7), quieto: true, nivel: .alto)
    cambio(&m.receta); m.aplica()
    foto(e, ojo, "coach-1-\(v)", ancho: 800, alto: 800)
}

do {   // Un cubo chico de Health, sin fondo: tiene que seguir transparente.
    let x = deHealth(forma: 0.46, lejos: true)
    _ = ImagenCineMontaje(x.0, lugar: .healthChico, ojo: x.1, medida: ImagenCineMedida(), quieto: true, nivel: .alto)
    foto(x.0, x.1, "health-chico-alto")
}
