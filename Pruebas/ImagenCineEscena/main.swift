import Foundation
import SceneKit

// Prueba de ImagenCineMontaje (en la Mac, porque usa SceneKit): arma las escenas de cuerpo con un avatar estándar (no es el
// cuerpo de nadie), les pone la imagen de cine y mira lo que quedó en la escena: en Health el cuerpo sigue en sombra y la luz
// principal no lo toca; en cada nivel va lo que dice la receta; con «Reducir movimiento» nada se mece.
var fallas = 0
func vale(_ si: Bool, _ que: String) { print(si ? "✓ \(que)" : "✗ \(que)"); if !si { fallas += 1 } }

let malla = try Data(contentsOf: URL(fileURLWithPath: "Alma/Recursos/Salud/cuerpo-mujer.malla")).withUnsafeBytes { try FiguraReglas.malla($0) }

/// Una escena como la que arma Health: el cuerpo en sombra, su luz pareja, sus dos luces de contra y su cámara.
func deHealth() -> (escena: SCNScene, cuerpo: SCNNode, sombra: SCNMaterial, ojo: SCNNode, luces: [SCNLight]) {
    let e = SCNScene(), cuerpo = FiguraEscena.nodo(malla), sombra = SCNMaterial(), ojo = SCNNode()
    sombra.lightingModel = .lambert
    sombra.diffuse.contents = CGColor(gray: 0.07, alpha: 1)
    cuerpo.geometry?.materials = [sombra]
    cuerpo.simdScale = SIMD3<Float>(repeating: 1 / 1.7)
    e.rootNode.addChildNode(cuerpo)
    var luces: [SCNLight] = []
    for tipo in [SCNLight.LightType.ambient, .directional, .directional] {
        let l = SCNLight(), n = SCNNode()
        l.type = tipo
        n.light = l
        e.rootNode.addChildNode(n)
        luces.append(l)
    }
    ojo.camera = SCNCamera()
    ojo.simdPosition = SIMD3<Float>(0, 0.8, 1.3)
    e.rootNode.addChildNode(ojo)
    return (e, cuerpo, sombra, ojo, luces)
}
func nodos(_ e: SCNScene, donde si: (SCNNode) -> Bool) -> [SCNNode] {
    var n: [SCNNode] = []
    e.rootNode.enumerateHierarchy { x, _ in if si(x) { n.append(x) } }
    return n
}
func foco(_ e: SCNScene) -> SCNNode? { nodos(e) { $0.light?.type == .spot }.first }

// La portada de Health, en alto.
let h = deHealth()
let cine = ImagenCineMontaje(h.escena, lugar: .health, ojo: h.ojo, medida: ImagenCineMedida(), quieto: false, nivel: .alto)
vale(h.cuerpo.geometry?.materials.count == 1 && h.cuerpo.geometry?.firstMaterial === h.sombra && h.sombra.lightingModel == .lambert, "Health: el cuerpo conserva su único material, la sombra")
vale(h.luces.allSatisfy { $0.categoryBitMask == ImagenCineMontaje.cuerpo } && h.cuerpo.categoryBitMask == ImagenCineMontaje.cuerpo, "Health: las luces de la silueta quedan solo para el cuerpo")
let luzH = foco(h.escena)?.light
vale(luzH != nil && luzH?.categoryBitMask == ImagenCineMontaje.escenario && (luzH?.categoryBitMask ?? 1) & h.cuerpo.categoryBitMask == 0, "Health: la luz principal alumbra el escenario y nunca el cuerpo")
vale(luzH?.gobo?.contents != nil && luzH?.castsShadow == true && luzH?.shadowMapSize.width == 2048, "Health en alto: la luz principal lleva su plantilla y su sombra")
vale(foco(h.escena)?.action(forKey: "brisa") != nil, "Health en alto: la plantilla se mece")
let escenario = nodos(h.escena) { $0.geometry != nil && $0 !== h.cuerpo }
vale(escenario.count == 3 && escenario.allSatisfy { $0.categoryBitMask == ImagenCineMontaje.escenario && !$0.castsShadow }, "Health: piso, pared y sombra de contacto son del escenario")
vale(escenario.filter { $0.geometry?.firstMaterial?.lightingModel == .physicallyBased && $0.geometry?.firstMaterial?.normal.contents != nil }.count == 2, "el piso y la pared son de material físico, con relieve")
vale(h.escena.lightingEnvironment.contents != nil && h.escena.background.contents != nil, "el cielo alumbra la escena y el fondo es propio")
vale(h.escena.fogEndDistance > h.escena.fogStartDistance && h.escena.fogStartDistance > 0, "hay neblina con profundidad")
let c = h.ojo.camera!
vale(c.wantsHDR && !c.wantsExposureAdaptation && c.bloomIntensity > 0 && c.screenSpaceAmbientOcclusionIntensity > 0 && c.motionBlurIntensity > 0 && !c.wantsDepthOfField,
     "la cámara: HDR con exposición fija, brillo, oclusión y desenfoque por movimiento; sin desenfoque de fondo")
cine.neblina(camara: 3)
vale(abs(Double(h.escena.fogStartDistance) - ImagenCineReglas.neblina(camara: 3).desde) < 1e-6, "al alejar la cámara la neblina se corre con ella")
cine.pon(quieto: true)
vale(foco(h.escena)?.action(forKey: "brisa") == nil && c.motionBlurIntensity == 0 && luzH?.gobo?.contents != nil, "con «Reducir movimiento»: la plantilla queda quieta y no hay desenfoque por movimiento")
cine.suelta()

// La misma escena en cada nivel.
for n in ImagenCineNivel.allCases {
    let x = deHealth(), m = ImagenCineMontaje(x.escena, lugar: .health, ojo: x.ojo, medida: ImagenCineMedida(), quieto: false, nivel: n), r = m.receta, l = foco(x.escena)?.light
    vale(r == ImagenCineReglas.receta(.health, n, quieto: false), "\(n): lleva la receta de su nivel")
    vale(l?.castsShadow == r.sombra && (l?.gobo?.contents != nil) == (r.plantilla != nil) && abs(Double(x.ojo.camera?.bloomIntensity ?? -1) - r.brillo) < 1e-5, "\(n): sombra, plantilla y brillo como dice la receta")
    vale(x.ojo.camera?.wantsHDR == true && x.escena.lightingEnvironment.contents != nil, "\(n): HDR y cielo")
}

// Los cubos chicos de Health: sin escenario y sin luz principal.
let ch = deHealth()
_ = ImagenCineMontaje(ch.escena, lugar: .healthChico, ojo: ch.ojo, medida: ImagenCineMedida(), quieto: false, nivel: .alto)
vale(ch.escena.background.contents == nil && ch.escena.fogEndDistance == 0, "cubo chico: el fondo sigue transparente y sin neblina")
func limpia(_ c: SCNCamera?) -> Bool { c.map { !$0.wantsHDR && $0.bloomIntensity == 0 && $0.vignettingIntensity == 0 && $0.screenSpaceAmbientOcclusionIntensity == 0 && $0.motionBlurIntensity == 0 && !$0.wantsDepthOfField } ?? false }
vale(limpia(ch.ojo.camera), "cubo chico: sin HDR ni nada que pinte el fondo de negro (va sobre la página)")
vale(foco(ch.escena)?.isHidden == true && nodos(ch.escena) { $0.geometry != nil && $0 !== ch.cuerpo }.count == 1, "cubo chico: solo se suma la sombra de contacto")
vale(ch.cuerpo.geometry?.firstMaterial === ch.sombra && ch.luces.allSatisfy { $0.categoryBitMask == ImagenCineMontaje.cuerpo }, "cubo chico: el cuerpo sigue en sombra")

// El coach: fondo transparente y material físico.
let k = SCNScene(), figura = FiguraEscena.nodo(malla), ojoCoach = SCNNode()
ojoCoach.camera = SCNCamera()
figura.geometry?.materials = [SCNMaterial()]   // como llega un modelo cualquiera: con un material que no es físico
k.rootNode.addChildNode(figura); k.rootNode.addChildNode(ojoCoach)
_ = ImagenCineMontaje(k, lugar: .coach, ojo: ojoCoach, medida: ImagenCineMedida(unidad: 1.7), quieto: false, nivel: .alto)
vale(figura.geometry?.firstMaterial?.lightingModel == .physicallyBased, "coach: el material de la figura pasa a ser físico")
vale(k.background.contents == nil && k.fogEndDistance == 0 && limpia(ojoCoach.camera), "coach: fondo transparente, sin neblina, HDR ni nada que pinte el fondo de negro (va sobre la cámara)")
vale(nodos(k) { $0.geometry != nil && $0 !== figura }.isEmpty, "coach: no se suma piso ni pared: se mira de frente, sobre la página o la cámara")
vale(foco(k)?.light?.categoryBitMask == -1 && foco(k)?.light?.gobo?.contents != nil, "coach: la luz principal y su plantilla sí caen en la figura")

// El modelo con su piel: sin cámara propia, el montaje la pone y mide el cuerpo.
let b = SCNScene(), modelo = FiguraEscena.nodo(malla), yaFisico = SCNMaterial()
yaFisico.lightingModel = .physicallyBased
yaFisico.roughness.contents = 0.31
modelo.geometry?.materials = [yaFisico]
b.rootNode.addChildNode(modelo)
let deBody = ImagenCineMontaje(b, lugar: .body, quieto: true, nivel: .medio)
vale(deBody.ojo.camera != nil && deBody.ojo.parent === b.rootNode && deBody.ojo.simdPosition.z > 2, "Body: el montaje pone la cámara, de frente y a distancia")
vale((yaFisico.roughness.contents as? Double) == 0.31, "Body: un material que ya era físico conserva lo suyo")
vale(foco(b)?.light?.categoryBitMask == -1 && foco(b)?.action(forKey: "brisa") == nil, "Body con «Reducir movimiento»: la luz cae en el cuerpo y no se mece")
vale(nodos(b) { $0.geometry is SCNPlane }.allSatisfy { abs($0.simdPosition.y - Float(modelo.boundingBox.min.y)) < 0.02 } && nodos(b) { $0.geometry is SCNPlane }.count == 2, "Body: el piso y la sombra de contacto quedan donde pisa el modelo")

print(fallas == 0 ? "ImagenCineEscena: todo bien" : "ImagenCineEscena: \(fallas) fallas")
exit(fallas == 0 ? 0 : 1)
