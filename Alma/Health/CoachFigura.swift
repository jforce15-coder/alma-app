import SceneKit
import SwiftUI

/// La figura 3D de Alma que hace el ejercicio (Juan, 29-dic-2026). Va dentro de la app (Alma/Recursos/Coach/coach-alma.usdz)
/// y se usa si se puede leer y sirve (CoachMuestraQue.sirve: sus huesos, su cuerpo con piel y un alto que se mida); si no,
/// sale el video o la silueta. El movimiento no vive aquí: viene de CoachMovimiento como direcciones, y cada hueso gira de su
/// pose inicial (brazos en T o en A) hacia la suya.
///   · Lo que necesita el modelo: derecho sobre el eje Y, mirando hacia +Z, los pies en el piso y el esqueleto con su piel.
///     La escala no importa: se lleva a la misma altura que la silueta.
///   · La ropa es la textura de color (CoachRopa). La figura trae pintada la templada; coach-ropa-calor y coach-ropa-frio van
///     sueltas a su lado. Cambia solo en el material «ropa» del modelo (o, si ninguno se llama así, en el de la malla más
///     grande); si una textura no se puede leer, se queda con la que trae (CoachVestir). La Λ del pecho va pintada en las tres.
final class CoachFigura {
    let escena = SCNScene()
    private struct Hueso { let nodo: SCNNode, que: CoachHueso, papa: Int?, columna: Int, reposo: simd_quatf, hacia: simd_float3 }
    private let cuerpo = SCNNode()
    private var huesos: [Hueso] = []
    private var telas: [SCNMaterial] = [], deFabrica: [Any?] = [], puesta = CoachVestir.deLaFigura
    private var pelvis: SCNNode?, pies: [SCNNode] = [], piso = simd_float3(), columnas = 0
    /// Lo que miden sus piernas, ya a su tamaño: con ellas el esqueleto sabe cómo plantar sus pies.
    private(set) var piernas = CoachPiernas()
    /// La imagen de cine de la figura (ImagenCineReglas, lugar `.coach`): la misma receta de luz de las escenas de cuerpo.
    private(set) var cine: ImagenCineMontaje?

    /// Se lee fuera del hilo principal. nil: no está en la app, no se puede leer o le faltan huesos.
    static func carga() -> CoachFigura? {
        guard let u = Bundle.main.url(forResource: CoachMuestraQue.archivoFigura, withExtension: "usdz"), let s = try? SCNScene(url: u, options: nil) else { return nil }
        return CoachFigura(s.rootNode)
    }

    private init?(_ raiz: SCNNode) {
        var nodos: [(SCNNode, CoachHueso)] = [], vistos = Set<CoachHueso>()
        // De la pelvis hacia afuera: el papá siempre va antes que el hijo.
        func baja(_ n: SCNNode) {
            n.removeAllAnimations()
            if let q = n.name.flatMap(CoachHueso.de), q == .columna || vistos.insert(q).inserted { nodos.append((n, q)) }
            n.childNodes.forEach(baja)
        }
        baja(raiz)
        telas = Self.telas(raiz)
        deFabrica = telas.map { $0.diffuse.contents }
        func donde(_ q: CoachHueso) -> simd_float3? { nodos.first { $0.1 == q }?.0.simdWorldPosition }
        // Antes de tocar nada: ¿se puede enseñar? Sin huesos, sin cuerpo, sin piel o sin alto, sale lo que había.
        var caras = 0, conPiel = false
        raiz.enumerateHierarchy { n, _ in
            caras += n.geometry?.elements.reduce(0) { $0 + $1.primitiveCount } ?? 0
            if let k = n.skinner { conPiel = conPiel || k.bones.contains { h in nodos.contains { $0.0 === h } } }
        }
        let alto = Double((donde(.segmento(.cabeza))?.y ?? 0) - (donde(.pie(.derecha))?.y ?? 0))
        guard CoachMuestraQue.sirve(huesos: nodos.compactMap(\.0.name), caras: caras, conPiel: conPiel, alto: alto) else { return nil }
        for h in raiz.childNodes { cuerpo.addChildNode(h) }
        escena.rootNode.addChildNode(cuerpo)
        // El tamaño sale del propio esqueleto: del tobillo al cuello mide lo mismo que la silueta.
        let dePie = CoachEsqueleto([:]).uniones
        guard let cuello = donde(.segmento(.cabeza)), let tobillo = donde(.pie(.derecha)), let arriba = dePie[.cuello], let abajo = dePie[.tobilloDerecho],
              cuello.y - tobillo.y > 1e-3 else { return nil }
        cuerpo.simdScale = simd_float3(repeating: Float(arriba.y - abajo.y) / (cuello.y - tobillo.y))
        if let c = donde(.segmento(.musloDerecho)), let r = donde(.segmento(.piernaDerecha)), let t = donde(.pie(.derecha)), simd_distance(c, r) > 0.1, simd_distance(r, t) > 0.1 {
            piernas = CoachPiernas(muslo: Double(simd_distance(c, r)), pierna: Double(simd_distance(r, t)))
        }
        let sigue: [CoachSegmento: CoachHueso] = [.brazoDerecho: .segmento(.antebrazoDerecho), .brazoIzquierdo: .segmento(.antebrazoIzquierdo),
                                                  .musloDerecho: .segmento(.piernaDerecha), .musloIzquierdo: .segmento(.piernaIzquierda),
                                                  .piernaDerecha: .pie(.derecha), .piernaIzquierda: .pie(.izquierda)]
        for (n, q) in nodos {
            // El tronco y la cabeza se inclinan desde como están; brazos y piernas van de su dirección de reposo a la nueva.
            var hacia = simd_float3(0, 1, 0)
            if case .segmento(let s) = q {
                let aqui = n.simdWorldPosition
                var punta = sigue[s].flatMap(donde)
                if s == .antebrazoDerecho || s == .antebrazoIzquierdo {
                    punta = n.childNodes.map(\.simdWorldPosition).max { simd_distance($0, aqui) < simd_distance($1, aqui) }
                }
                if let p = punta, simd_distance(p, aqui) > 1e-4 { hacia = simd_normalize(p - aqui) }
                if s == .pelvis { pelvis = n }
            }
            if case .pie = q { pies.append(n) }
            // Su papá: el hueso con movimiento más cercano hacia arriba.
            var arriba = n.parent, papa: Int?
            while let a = arriba, papa == nil { papa = huesos.firstIndex { $0.nodo === a }; arriba = a.parent }
            huesos.append(Hueso(nodo: n, que: q, papa: papa, columna: columnas, reposo: n.simdWorldOrientation, hacia: hacia))
            if q == .columna { columnas += 1 }
        }
        piso = pies.map(\.simdWorldPosition).reduce(.zero, +) / Float(max(1, pies.count))
        piso.y = Float(abajo.y)   // los tobillos, a la altura de los de la silueta: las suelas quedan en el piso

        let c = SCNCamera(), camara = SCNNode()
        c.usesOrthographicProjection = true
        c.orthographicScale = CoachEsqueleto.alto / 2
        c.zNear = 0.1; c.zFar = 20
        camara.camera = c
        camara.position = SCNVector3(0, Float(CoachEsqueleto.alto * (CoachEsqueleto.piso - 0.5)), 8)
        escena.rootNode.addChildNode(camara)
        // La luz ya no se arma aquí: el cielo, la luz principal con su plantilla, su sombra y el HDR son de la receta.
        // El piso está en 0 y la figura mide lo que la silueta, del tobillo al cuello.
        cine = ImagenCineMontaje(escena, lugar: .coach, ojo: camara, medida: ImagenCineMedida(unidad: Float(arriba.y - abajo.y) * 1.25), quieto: UIAccessibility.isReduceMotionEnabled)
    }

    private static func telas(_ raiz: SCNNode) -> [SCNMaterial] {
        var todas: [SCNMaterial] = [], mayor: (material: SCNMaterial, caras: Int)?
        raiz.enumerateHierarchy { n, _ in
            guard let g = n.geometry, !g.materials.isEmpty else { return }
            todas += g.materials
            for (i, e) in g.elements.enumerated() where e.primitiveCount > (mayor?.caras ?? 0) { mayor = (g.materials[i % g.materials.count], e.primitiveCount) }
        }
        let ropa = todas.filter { $0.name?.lowercased().contains("ropa") ?? false }
        return ropa.isEmpty ? mayor.map { [$0.material] } ?? [] : ropa
    }

    /// Le pone la ropa del clima. Si esa textura no está en la app o no se puede leer, vuelve a la que trae el modelo (CoachVestir).
    func viste(_ r: CoachRopa, fundido: Bool) {
        let t = ["heic", "png", "jpg"].lazy.compactMap { Bundle.main.url(forResource: r.textura, withExtension: $0) }.first.flatMap { UIImage(contentsOfFile: $0.path) }
        let toca = CoachVestir.toca(r, hay: t == nil ? [] : [r])
        guard toca != puesta else { return }
        puesta = toca
        SCNTransaction.begin()
        SCNTransaction.animationDuration = fundido ? 0.35 : 0
        for (i, tela) in telas.enumerated() {
            if let t, toca != .deLaFigura { tela.diffuse.contents = t } else { tela.diffuse.contents = deFabrica[i] }
        }
        SCNTransaction.commit()
    }

    /// Pone a la figura en una postura. Los pies se quedan donde pisan.
    func pon(_ e: CoachEsqueleto, giro: Double) {
        SCNTransaction.begin()
        SCNTransaction.disableActions = true
        let g = simd_quatf(angle: Float(giro * .pi / 180), axis: simd_float3(0, 1, 0))
        cuerpo.simdOrientation = g
        // Cada hueso parte de como quedó su papá y gira lo mínimo hasta su dirección: así ni el codo ni la rodilla se retuercen.
        var giros: [simd_quatf] = []
        for h in huesos {
            let papa = h.papa.map { giros[$0] } ?? Self.nada
            let q: simd_quatf
            switch h.que {
            case .segmento(let s): q = e.direcciones[s].map { Self.lleva(h.hacia, a: $0, desde: papa) } ?? papa
            case .columna: q = Self.lleva(h.hacia, a: CoachHueso.columna(h.columna, de: columnas, e.direcciones), desde: papa)
            case .clavicula(let l):
                let grados = Float(CoachHueso.alza(l, e.direcciones)) * (l == .izquierda ? 1 : -1)
                q = papa * simd_quatf(angle: grados * .pi / 180, axis: simd_float3(0, 0, 1))
            case .pie: q = Self.nada
            }
            giros.append(q)
            h.nodo.simdWorldOrientation = g * q * h.reposo
        }
        if let pelvis, !pies.isEmpty {
            let ahora = pies.map(\.simdWorldPosition).reduce(.zero, +) / Float(pies.count)
            pelvis.simdWorldPosition += g.act(piso) - ahora
        }
        SCNTransaction.commit()
    }
    private static let nada = simd_quatf(angle: 0, axis: simd_float3(0, 1, 0))
    private static func lleva(_ reposo: simd_float3, a d: CoachEspacio, desde papa: simd_quatf) -> simd_quatf {
        (simd_quatf(from: simd_normalize(papa.act(reposo)), to: v(d.unidad)) * papa).normalized
    }
    private static func v(_ e: CoachEspacio) -> simd_float3 { simd_float3(Float(e.x), Float(e.y), Float(e.z)) }
}

struct CoachFiguraVista: UIViewRepresentable {
    let figura: CoachFigura, postura: CoachPostura, giro: Double
    func makeUIView(context: Context) -> SCNView {
        let v = SCNView()
        v.scene = figura.escena
        v.backgroundColor = .clear
        v.isUserInteractionEnabled = false
        v.antialiasingMode = .multisampling2X
        v.preferredFramesPerSecond = 30
        figura.cine?.viste(v)
        figura.pon(CoachEsqueleto(postura, piernas: figura.piernas), giro: giro)
        return v
    }
    func updateUIView(_ v: SCNView, context: Context) {
        figura.cine?.pon(quieto: UIAccessibility.isReduceMotionEnabled)
        figura.pon(CoachEsqueleto(postura, piernas: figura.piernas), giro: giro)
    }
    static func dismantleUIView(_ v: SCNView, coordinator: ()) { v.scene = nil }
}
