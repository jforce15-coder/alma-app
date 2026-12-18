import SceneKit
import SwiftUI
import UIKit

/// Las mallas de la Guía de camino 3D (Guia3D.swift). Los colores y el brillo salen de EstiloMapaReglas (Juan, 7-dic-2026:
/// la ciudad de un solo color, negro mate con brillo suave, como plastilina; tu camino en azul y tu medio en blanco con el
/// coral de Alma). Aquí no va ningún color suelto (lo revisa testflight.yml). Todo lo del mapa va en pocas mallas (una por material) para que la
/// GPU dibuje la ciudad en un puñado de llamadas; lo que se repite (carros, personas, bicis) comparte su malla.
/// Coordenadas: el mapa (x al este, y al norte) en SceneKit es (X, arriba, −Z).
enum Guia3DMallas {
    static var colorFondo: UIColor { EstiloMapa.fondo.ui }
    static var suelo_: UIColor { EstiloMapa.suelo.ui }
    static var calle: UIColor { EstiloMapa.calle.ui }
    static var acera: UIColor { EstiloMapa.acera.ui }
    static var linea: UIColor { EstiloMapa.linea.ui }
    static var ciclo: UIColor { EstiloMapa.ciclo.ui }
    static var edificio: UIColor { EstiloMapa.edificio.ui }
    static var gris: UIColor { EstiloMapa.gris.ui }
    static var camion: UIColor { EstiloMapa.camion.ui }
    static var persona: UIColor { EstiloMapa.persona.ui }
    static let azul = EstiloMapa.azul.ui
    static let coral = EstiloMapa.coral.ui
    static let blanco = EstiloMapa.blanco.ui
    static var vidrio: UIColor { EstiloMapa.vidrio.ui }

    /// El cielo de la fase del día vigente (Decisión 118 del Hub): un degradado vertical con las paradas de EstiloMapa.cielo
    /// (arriba el cielo, abajo el horizonte del color de la niebla). Para escena.background.
    static func cieloImagen(alto: CGFloat = 256) -> UIImage {
        let paradas = EstiloMapa.cielo
        let tam = CGSize(width: 4, height: alto)
        return UIGraphicsImageRenderer(size: tam).image { ctx in
            let colores = paradas.map { $0.0.ui.cgColor } as CFArray
            var pos = paradas.map { CGFloat($0.1) }
            guard let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colores, locations: &pos) else { return }
            ctx.cgContext.drawLinearGradient(g, start: .zero, end: CGPoint(x: 0, y: alto), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        }
    }

    /// La diferencia más corta de b hacia a (rad, −π…π).
    static func dif(_ a: Double, _ b: Double) -> Double {
        var d = (a - b).truncatingRemainder(dividingBy: 2 * .pi)
        if d > .pi { d -= 2 * .pi }
        if d < -.pi { d += 2 * .pi }
        return d
    }

    // MARK: - Materiales

    /// El material de la ciudad: mate con el brillo suave del banco (EstiloMapa.brillo): un reflejo chico (Blinn con
    /// specular y dureza) y la luz de la orilla (rim, shader de fragmento). `brilla: false` para lo que no es de plastilina
    /// (tu ruta, los focos del semáforo).
    static func material(_ c: UIColor, plano: Bool = false, orden: Int = 0, brilla: Bool = true) -> SCNMaterial {
        let m = SCNMaterial()
        m.diffuse.contents = c
        m.lightingModel = plano ? .constant : .blinn
        m.isDoubleSided = true
        if plano {
            // Lo plano del suelo se pinta en orden (suelo, calle, ciclovía, líneas, aceras, ruta) sin pelear por la
            // profundidad: así no tiembla a lo lejos.
            m.readsFromDepthBuffer = false
        }
        if brilla {
            if !plano {
                m.specular.contents = EstiloMapa.especular.ui
                m.shininess = CGFloat(EstiloMapa.dureza)
            }
            m.shaderModifiers = [.fragment: EstiloMapa.rimShader]
        } else if !plano {
            m.specular.contents = ColorMapa.negro.ui
        }
        return m
    }

    // MARK: - Un armador de mallas

    final class Malla {
        var v: [SCNVector3] = []
        var n: [SCNVector3] = []
        var i: [UInt32] = []
        var vacia: Bool { i.isEmpty }

        func w(_ p: P2, _ h: Double) -> SCNVector3 { SCNVector3(Float(p.x), Float(h), Float(-p.y)) }

        /// Un cuadrilátero a, b, c, d con su normal.
        func cuadro(_ a: SCNVector3, _ b: SCNVector3, _ c: SCNVector3, _ d: SCNVector3, normal: SCNVector3) {
            let o = UInt32(v.count)
            v += [a, b, c, d]; n += [normal, normal, normal, normal]
            i += [o, o + 1, o + 2, o, o + 2, o + 3]
        }

        /// Una franja plana entre dos polilíneas (de igual largo), a la altura `h`.
        func franja(_ izq: [P2], _ der: [P2], h: Double) {
            guard izq.count >= 2, izq.count == der.count else { return }
            let arriba = SCNVector3(0, 1, 0)
            for k in 0..<(izq.count - 1) {
                cuadro(w(izq[k], h), w(der[k], h), w(der[k + 1], h), w(izq[k + 1], h), normal: arriba)
            }
        }

        /// La franja de una polilínea entre los desplazamientos l0 y l1 (a la derecha).
        func tira(_ p: [P2], _ l0: Double, _ l1: Double, h: Double) {
            franja(Polilinea.desplazar(p, l0), Polilinea.desplazar(p, l1), h: h)
        }

        /// Un rectángulo plano centrado en `c`, con su largo a lo largo de `dir` (unitario).
        func rect(_ c: P2, dir: P2, largo: Double, ancho: Double, h: Double) {
            let a = dir * (largo / 2), b = P2(dir.y, -dir.x) * (ancho / 2)
            cuadro(w(c - a - b, h), w(c + a - b, h), w(c + a + b, h), w(c - a + b, h), normal: SCNVector3(0, 1, 0))
        }

        /// Una caja (para los carros y las bicis): centro y medidas en X (largo), Y (alto), Z (ancho).
        func caja(_ cx: Float, _ cy: Float, _ cz: Float, _ sx: Float, _ sy: Float, _ sz: Float) {
            let x0 = cx - sx / 2, x1 = cx + sx / 2, y0 = cy - sy / 2, y1 = cy + sy / 2, z0 = cz - sz / 2, z1 = cz + sz / 2
            func p(_ x: Float, _ y: Float, _ z: Float) -> SCNVector3 { SCNVector3(x, y, z) }
            cuadro(p(x0, y1, z0), p(x1, y1, z0), p(x1, y1, z1), p(x0, y1, z1), normal: SCNVector3(0, 1, 0))
            cuadro(p(x0, y0, z1), p(x1, y0, z1), p(x1, y1, z1), p(x0, y1, z1), normal: SCNVector3(0, 0, 1))
            cuadro(p(x1, y0, z0), p(x0, y0, z0), p(x0, y1, z0), p(x1, y1, z0), normal: SCNVector3(0, 0, -1))
            cuadro(p(x1, y0, z1), p(x1, y0, z0), p(x1, y1, z0), p(x1, y1, z1), normal: SCNVector3(1, 0, 0))
            cuadro(p(x0, y0, z0), p(x0, y0, z1), p(x0, y1, z1), p(x0, y1, z0), normal: SCNVector3(-1, 0, 0))
        }

        /// Un edificio: paredes y techo (la planta en triángulos).
        func edificio(_ e: OSMEdificio) {
            let p = e.puntos, n0 = p.count
            guard n0 >= 3 else { return }
            for k in 0..<n0 {
                let a = p[k], b = p[(k + 1) % n0], d = b - a, l = d.largo
                guard l > 0.01 else { continue }
                let nr = SCNVector3(Float(d.y / l), 0, Float(d.x / l))
                cuadro(w(a, 0), w(b, 0), w(b, e.alto), w(a, e.alto), normal: nr)
            }
            let t = Planta.triangulos(p)
            guard !t.isEmpty else { return }
            let o = UInt32(v.count)
            for q in p { v.append(w(q, e.alto)); n.append(SCNVector3(0, 1, 0)) }
            i += t.map { o + UInt32($0) }
        }

        func geometria(_ m: SCNMaterial) -> SCNGeometry {
            let g = SCNGeometry(sources: [SCNGeometrySource(vertices: v), SCNGeometrySource(normals: n)],
                                elements: [SCNGeometryElement(indices: i, primitiveType: .triangles)])
            g.materials = [m]
            return g
        }

        func nodo(_ m: SCNMaterial, orden: Int = 0) -> SCNNode {
            let nd = SCNNode(geometry: geometria(m))
            nd.renderingOrder = orden
            return nd
        }
    }

    // MARK: - El suelo y la ciudad

    static func suelo() -> SCNNode {
        let p = SCNPlane(width: 6000, height: 6000)
        p.materials = [material(suelo_, plano: true)]
        let n = SCNNode(geometry: p)
        n.eulerAngles.x = -.pi / 2
        n.renderingOrder = -20
        return n
    }

    /// Las calles, aceras, ciclovías, líneas, pasos de cebra y edificios del mapa: una malla por material.
    static func ciudad(_ mapa: MapaLocal) -> SCNNode {
        let calles = Malla(), aceras = Malla(), lineas = Malla(), ciclos = Malla(), edificios = Malla()
        let c = MedidaCalle.self
        for k in mapa.calles {
            let p = k.puntos
            switch k.clase {
            case .peatonal:
                aceras.tira(p, -k.medio, k.medio, h: 0.12)
                continue
            case .ciclovia:
                ciclos.tira(p, -k.medio, k.medio, h: 0.06)
                continue
            case .autos: break
            }
            calles.tira(p, -k.medio, k.medio, h: 0.04)
            if k.aceraDerecha { aceras.tira(p, k.medio, k.medio + c.acera, h: 0.14) }
            if k.aceraIzquierda { aceras.tira(p, -k.medio - c.acera, -k.medio, h: 0.14) }
            if k.bici {
                ciclos.tira(p, k.medioAuto + 0.1, k.medio - 0.05, h: 0.06)
                if k.vuelta > 0 { ciclos.tira(p, -k.medio + 0.05, -k.medioAuto - 0.1, h: 0.06) }
            }
            // Orillas de los carriles de autos (continuas).
            lineas.tira(p, k.medioAuto - 0.16, k.medioAuto, h: 0.08)
            lineas.tira(p, -k.medioAuto, -k.medioAuto + 0.16, h: 0.08)
            // El centro: doble continua en las principales, punteada en las demás. Los carriles del mismo sentido, punteados.
            let total = Polilinea.largo(p)
            if k.vuelta > 0 {
                let centro = k.carril(ida: true, 0) - c.carril / 2
                if k.principal {
                    lineas.tira(p, centro - 0.28, centro - 0.13, h: 0.08)
                    lineas.tira(p, centro + 0.13, centro + 0.28, h: 0.08)
                } else {
                    punteada(lineas, p, centro, total)
                }
            }
            for j in 1..<max(1, k.ida) { punteada(lineas, p, k.carril(ida: true, j) - c.carril / 2, total) }
            for j in 1..<max(1, k.vuelta) { punteada(lineas, p, k.carril(ida: false, j) + c.carril / 2, total) }
        }
        // Pasos de cebra: en cada cruce, sobre cada calle que llega, del lado donde sigue.
        var dondeNodo: [Int64: [(Int, Int)]] = [:]
        for (ci, k) in mapa.calles.enumerated() where k.clase == .autos { for (j, n) in k.nodos.enumerated() { dondeNodo[n, default: []].append((ci, j)) } }
        for cr in mapa.cruces {
            for (ci, j) in dondeNodo[cr.nodo] ?? [] {
                let k = mapa.calles[ci], p = k.puntos
                for lado in [-1, 1] {
                    let j2 = j + lado
                    guard j2 >= 0, j2 < p.count else { continue }
                    let dir = Polilinea.unidad(p[j2] - p[j], o: P2(1, 0))
                    let centro = p[j] + dir * (cr.medio + c.acera / 2)
                    let nrm = P2(dir.y, -dir.x)
                    var l = -k.medio + 0.4
                    while l < k.medio - 0.3 {
                        lineas.rect(centro + nrm * (l + 0.275), dir: dir, largo: c.acera - 0.8, ancho: 0.55, h: 0.085)
                        l += 1.1
                    }
                }
            }
        }
        for e in mapa.edificios { edificios.edificio(e) }
        let g = SCNNode()
        if !calles.vacia { g.addChildNode(calles.nodo(material(calle, plano: true), orden: -19)) }
        if !ciclos.vacia { g.addChildNode(ciclos.nodo(material(ciclo, plano: true), orden: -18)) }
        if !lineas.vacia { g.addChildNode(lineas.nodo(material(linea, plano: true), orden: -17)) }
        if !aceras.vacia { g.addChildNode(aceras.nodo(material(acera, plano: true), orden: -16)) }
        if !edificios.vacia { g.addChildNode(edificios.nodo(material(edificio))) }
        return g
    }

    /// Una línea punteada (3 m pintados, 6 m sin pintar) corrida `l` a la derecha del eje.
    private static func punteada(_ m: Malla, _ p: [P2], _ l: Double, _ total: Double) {
        let eje = Polilinea.desplazar(p, l)
        var u = 1.0
        while u + 3 < total {
            let t = Polilinea.tramo(eje, desde: u, hasta: u + 3)
            m.tira(t, -0.07, 0.07, h: 0.08)
            u += 9
        }
    }

    // MARK: - Tu camino en azul

    /// En carro, las dos líneas de tu carril y un velo suave entre ellas; en bici y a pie, una línea con su velo. Cada
    /// tramo de la ruta son 2 triángulos, en orden: así se recorta lo ya andado sin rehacer la malla.
    static func ruta(_ r: RutaLocal, medio: GuiaPantalla.Medio3D) -> SCNNode {
        let g = SCNNode()
        guard !r.vacia else { return g }
        let p = r.puntos
        let ancho = medio == .carro || medio == .bus ? 1.55 : (medio == .bici ? 0.75 : 0.6)
        let h = medio == .pie ? 0.2 : 0.1
        func capa(_ l0: Double, _ l1: Double, _ m: SCNMaterial, _ orden: Int) {
            let mm = Malla()
            mm.tira(p, l0, l1, h: h)
            g.addChildNode(mm.nodo(m, orden: orden))
        }
        let velo = material(azul.withAlphaComponent(medio == .carro || medio == .bus ? 0.13 : 0.28), plano: true, brilla: false)
        velo.writesToDepthBuffer = false
        capa(-ancho, ancho, velo, -15)
        let lin = material(azul, plano: true, brilla: false)
        if medio == .carro || medio == .bus {
            capa(-ancho - 0.13, -ancho + 0.13, lin, -14)
            capa(ancho - 0.13, ancho + 0.13, lin, -14)
        } else {
            capa(-0.16, 0.16, lin, -14)
        }
        return g
    }

    /// Muestra la ruta solo desde el tramo `desde`.
    static func recortar(_ contenedor: SCNNode, desde i: Int, segmentos n: Int) {
        let r = NSRange(location: max(0, i) * 2, length: max(0, n - max(0, i)) * 2)
        for hijo in contenedor.childNodes {
            for nodo in hijo.childNodes { nodo.geometry?.elements.first?.primitiveRange = r }
        }
    }

    // MARK: - El minimapa

    static func mini(_ mapa: MapaLocal, _ r: RutaLocal) -> MotorGuia3D.DibujoMini {
        // Solo las calles cerca de la ruta (a ~250 m): el minimapa muestra unos 300 m y así cada cuadro dibuja poco.
        let celda = 100.0
        func clave(_ p: P2) -> Int64 { Int64((p.x / celda).rounded(.down)) &* 1_000_003 &+ Int64((p.y / celda).rounded(.down)) }
        var cerca = Set<Int64>()
        var u = 0.0
        while u <= r.total {
            let p = r.pose(u).p
            for dx in -3...3 { for dy in -3...3 { cerca.insert(clave(P2(p.x + Double(dx) * celda, p.y + Double(dy) * celda))) } }
            u += 50
        }
        var porAncho: [Int: Path] = [:]
        for k in mapa.calles where k.puntos.count >= 2 && (cerca.isEmpty || k.puntos.contains { cerca.contains(clave($0)) }) {
            let ancho = Int((2 * (k.clase == .autos ? k.medio + MedidaCalle.acera * 0.5 : k.medio)).rounded())
            var p = porAncho[ancho] ?? Path()
            p.move(to: CGPoint(x: k.puntos[0].x, y: k.puntos[0].y))
            for q in k.puntos.dropFirst() { p.addLine(to: CGPoint(x: q.x, y: q.y)) }
            porAncho[ancho] = p
        }
        var d = MotorGuia3D.DibujoMini()
        d.calles = porAncho.keys.sorted(by: >).map { (porAncho[$0]!, CGFloat($0)) }
        var ruta = Path()
        if let a = r.puntos.first {
            ruta.move(to: CGPoint(x: a.x, y: a.y))
            for q in r.puntos.dropFirst() { ruta.addLine(to: CGPoint(x: q.x, y: q.y)) }
        }
        d.ruta = ruta
        return d
    }

    // MARK: - Texturas (dibujadas una vez)

    /// Un círculo que se desvanece del centro a la orilla (sombras y la luz de Alma), en anillos.
    static func mancha(_ c: UIColor, centro a0: CGFloat, medio a1: CGFloat) -> UIImage {
        let t: CGFloat = 128
        return UIGraphicsImageRenderer(size: CGSize(width: t, height: t)).image { ctx in
            let g = ctx.cgContext
            let pasos = 32
            for k in 0..<pasos {
                let f = 1 - CGFloat(k) / CGFloat(pasos)          // de afuera hacia adentro
                let a = f > 0.45 ? a1 * (1 - (f - 0.45) / 0.55) : a1 + (a0 - a1) * (0.45 - f) / 0.45
                g.setFillColor(c.withAlphaComponent(max(0, a) / CGFloat(pasos) * 3).cgColor)
                let r = t / 2 * f
                g.fillEllipse(in: CGRect(x: t / 2 - r, y: t / 2 - r, width: 2 * r, height: 2 * r))
            }
        }
    }

    /// La luz de rumbo en el piso: un abanico de 90° (los colores del halo de Alma: coral al centro, lavanda a la
    /// orilla), apuntando a la derecha de la imagen (+X), con el borde suave.
    static func abanico() -> UIImage {
        let t: CGFloat = 256
        return UIGraphicsImageRenderer(size: CGSize(width: t, height: t)).image { ctx in
            let g = ctx.cgContext
            let c = CGPoint(x: t / 2, y: t / 2)
            let coral = EstiloMapa.coral.ui, lavanda = EstiloMapa.lavanda.ui
            let anillos = 28
            for k in 0..<anillos {
                let f = 1 - CGFloat(k) / CGFloat(anillos)
                let r = t / 2 * f
                for (abre, alfa) in [(CGFloat.pi / 2, 0.05), (CGFloat.pi / 2.6, 0.06), (CGFloat.pi / 3.4, 0.07)] as [(CGFloat, CGFloat)] {
                    let col = f < 0.5 ? coral : lavanda
                    g.setFillColor(col.withAlphaComponent(alfa * (1.15 - f)).cgColor)
                    g.move(to: c)
                    g.addArc(center: c, radius: r, startAngle: -abre / 2, endAngle: abre / 2, clockwise: false)
                    g.closePath()
                    g.fillPath()
                }
            }
        }
    }

    private static func plano(_ img: UIImage, ancho: CGFloat, largo: CGFloat, orden: Int) -> SCNNode {
        let p = SCNPlane(width: ancho, height: largo)
        let m = SCNMaterial()
        m.diffuse.contents = img
        m.lightingModel = .constant
        m.isDoubleSided = true
        m.writesToDepthBuffer = false
        m.readsFromDepthBuffer = false
        p.materials = [m]
        let n = SCNNode(geometry: p)
        n.eulerAngles.x = -.pi / 2
        n.renderingOrder = orden
        return n
    }

    static let texSombra = mancha(EstiloMapa.sombra.ui, centro: CGFloat(EstiloMapa.sombraCentro), medio: CGFloat(EstiloMapa.sombraMedio))
    static let texBrillo = mancha(EstiloMapa.coral.ui, centro: 0.55, medio: 0.22)

    /// La luz de Alma debajo de ti.
    static func brillo() -> SCNNode {
        let n = plano(texBrillo, ancho: 7.5, largo: 5.2, orden: -12)
        n.position.y = 0.2
        return n
    }

    /// La luz de rumbo (radio 14 m en carro; el motor la achica en bici y a pie).
    static func cono() -> SCNNode {
        let n = plano(abanico(), ancho: 28, largo: 28, orden: -13)
        return n
    }

    private static func sombra(largo: CGFloat, ancho: CGFloat) -> SCNNode {
        let n = plano(texSombra, ancho: largo, largo: ancho, orden: -11)
        n.position.y = 0.07
        return n
    }

    // MARK: - Lo gris (un molde por tipo; los clones comparten la malla)

    static func carroGris() -> SCNNode {
        let m = Malla()
        m.caja(0, 0.55, 0, 4.5, 0.72, 1.82)
        m.caja(-0.25, 1.12, 0, 2.5, 0.5, 1.56)
        let n = SCNNode(geometry: m.geometria(material(gris)))
        n.addChildNode(sombra(largo: 5.6, ancho: 2.9))
        return n
    }

    static func camionGris() -> SCNNode {
        let m = Malla()
        m.caja(4.6, 1.55, 0, 2.3, 2.6, 2.4)
        m.caja(-1.4, 2.1, 0, 9.0, 3.4, 2.5)
        m.caja(0, 0.45, 0, 11.5, 0.35, 2.2)
        let n = SCNNode(geometry: m.geometria(material(camion)))
        n.addChildNode(sombra(largo: 13.5, ancho: 3.6))
        return n
    }

    static func personaGris() -> SCNNode {
        let c = SCNCapsule(capRadius: 0.22, height: 1.72)
        c.radialSegmentCount = 10; c.capSegmentCount = 4
        c.materials = [material(persona)]
        let n = SCNNode()
        let cuerpo = SCNNode(geometry: c); cuerpo.position.y = 0.86
        n.addChildNode(cuerpo)
        n.addChildNode(sombra(largo: 0.9, ancho: 0.9))
        return n
    }

    static func biciGris() -> SCNNode {
        let m = Malla()
        m.caja(0.55, 0.36, 0, 0.7, 0.7, 0.06)
        m.caja(-0.55, 0.36, 0, 0.7, 0.7, 0.06)
        m.caja(0, 0.62, 0, 1.0, 0.06, 0.06)
        m.caja(0.05, 1.12, 0, 0.36, 0.7, 0.34)
        m.caja(0.3, 1.56, 0, 0.24, 0.24, 0.24)
        let n = SCNNode(geometry: m.geometria(material(gris)))
        n.addChildNode(sombra(largo: 2.0, ancho: 0.9))
        return n
    }

    // MARK: - Tu medio (blanco, con el coral de Alma)

    static func carroTuyo() -> SCNNode {
        let n = SCNNode()
        let cuerpo = SCNBox(width: 4.5, height: 0.74, length: 1.84, chamferRadius: 0.22)
        cuerpo.materials = [material(blanco)]
        let b = SCNNode(geometry: cuerpo); b.position.y = 0.56; n.addChildNode(b)
        let techo = SCNBox(width: 2.5, height: 0.52, length: 1.56, chamferRadius: 0.2)
        techo.materials = [material(vidrio)]
        let t = SCNNode(geometry: techo); t.position = SCNVector3(-0.25, 1.15, 0); n.addChildNode(t)
        let faro = SCNBox(width: 0.06, height: 0.1, length: 0.42, chamferRadius: 0.02)
        faro.materials = [material(coral, plano: false)]
        for z: Float in [-0.62, 0.62] { let f = SCNNode(geometry: faro); f.position = SCNVector3(-2.27, 0.72, z); n.addChildNode(f) }
        return n
    }

    static func busTuyo() -> SCNNode {
        let n = SCNNode()
        let cuerpo = SCNBox(width: 11, height: 2.8, length: 2.5, chamferRadius: 0.35)
        cuerpo.materials = [material(blanco)]
        let b = SCNNode(geometry: cuerpo); b.position.y = 1.7; n.addChildNode(b)
        let ventanas = SCNBox(width: 10.2, height: 0.9, length: 2.54, chamferRadius: 0.1)
        ventanas.materials = [material(vidrio)]
        let v = SCNNode(geometry: ventanas); v.position.y = 2.25; n.addChildNode(v)
        let faro = SCNBox(width: 0.06, height: 0.14, length: 0.5, chamferRadius: 0.02)
        faro.materials = [material(coral)]
        for z: Float in [-0.8, 0.8] { let f = SCNNode(geometry: faro); f.position = SCNVector3(-5.52, 0.8, z); n.addChildNode(f) }
        return n
    }

    private static func capsula(_ r: CGFloat, _ l: CGFloat, _ m: SCNMaterial) -> SCNNode {
        let c = SCNCapsule(capRadius: r, height: l + 2 * r)
        c.radialSegmentCount = 12; c.capSegmentCount = 4
        c.materials = [m]
        return SCNNode(geometry: c)
    }

    /// La bici con su ciclista; devuelve también las piernas (para pedalear).
    static func biciTuya() -> (SCNNode, [SCNNode]) {
        let n = SCNNode(), yo = material(blanco), metal = material(EstiloMapa.metal.ui), cuadro = material(coral)
        for x: Float in [0.55, -0.55] {
            let r = SCNTorus(ringRadius: 0.34, pipeRadius: 0.035)
            r.materials = [metal]
            let rn = SCNNode(geometry: r); rn.position = SCNVector3(x, 0.36, 0); rn.eulerAngles.x = .pi / 2
            n.addChildNode(rn)
        }
        let barra = SCNBox(width: 1.0, height: 0.05, length: 0.05, chamferRadius: 0)
        barra.materials = [cuadro]
        let bn = SCNNode(geometry: barra); bn.position = SCNVector3(0, 0.62, 0); n.addChildNode(bn)
        let manubrio = SCNBox(width: 0.05, height: 0.05, length: 0.55, chamferRadius: 0)
        manubrio.materials = [metal]
        let mn = SCNNode(geometry: manubrio); mn.position = SCNVector3(0.48, 1.02, 0); n.addChildNode(mn)
        let torso = capsula(0.19, 0.46, yo); torso.eulerAngles.z = -0.62; torso.position = SCNVector3(0.08, 1.18, 0); n.addChildNode(torso)
        let cabeza = SCNSphere(radius: 0.13); cabeza.materials = [yo]
        let cn = SCNNode(geometry: cabeza); cn.position = SCNVector3(0.36, 1.58, 0); n.addChildNode(cn)
        var piernas: [SCNNode] = []
        for z: Float in [-0.12, 0.12] {
            let cadera = SCNNode(); cadera.position = SCNVector3(-0.08, 0.95, z)
            let p = capsula(0.08, 0.42, yo); p.position.y = -0.3
            cadera.addChildNode(p); n.addChildNode(cadera); piernas.append(cadera)
        }
        return (n, piernas)
    }

    /// Alma en la Guía 3D (Juan, 18-dic-2026: «donde hoy está "tú" debe aparecer Alma»): su roca de siempre (RocaAlma) como
    /// un cartel que siempre mira a la cámara, a 1 m del suelo, con un vaivén suave (±0,05 en 2,4 s; quieta con «Reducir
    /// movimiento»). A pie es el avatar; en carro, bus y bici flota sobre el vehículo (`altura`). La imagen se hace una vez.
    static func almaRoca(altura: Float = 1.0) -> SCNNode {
        let plano = SCNPlane(width: 0.9, height: 0.9)
        let m = SCNMaterial()
        m.diffuse.contents = imagenRoca
        m.lightingModel = .constant
        m.isDoubleSided = true
        m.transparencyMode = .aOne
        m.blendMode = .alpha
        m.writesToDepthBuffer = false
        plano.materials = [m]
        let n = SCNNode(geometry: plano)
        n.renderingOrder = 30
        n.constraints = [SCNBillboardConstraint()]
        n.position.y = altura
        if !UIAccessibility.isReduceMotionEnabled {
            let sube = SCNAction.moveBy(x: 0, y: 0.05, z: 0, duration: 0.6); sube.timingMode = .easeInEaseOut
            let baja = SCNAction.moveBy(x: 0, y: -0.1, z: 0, duration: 1.2); baja.timingMode = .easeInEaseOut
            let vuelve = SCNAction.moveBy(x: 0, y: 0.05, z: 0, duration: 0.6); vuelve.timingMode = .easeInEaseOut
            n.runAction(.repeatForever(.sequence([sube, baja, vuelve])), forKey: "vaiven")
        }
        return n
    }

    /// La roca de Alma hecha imagen (ImageRenderer, escala 2), una sola vez. ImageRenderer vive en el hilo principal.
    private static let imagenRoca: UIImage? = {
        let hacer = { () -> UIImage? in
            MainActor.assumeIsolated {
                let r = ImageRenderer(content: RocaAlma(diametro: 120, fija: true).frame(width: 150, height: 150))
                r.scale = 2
                r.isOpaque = false
                return r.uiImage
            }
        }
        return Thread.isMainThread ? hacer() : DispatchQueue.main.sync(execute: hacer)
    }()

    // MARK: - Semáforos

    static func poste() -> SCNNode {
        let c = SCNCylinder(radius: 0.07, height: 3.4)
        c.radialSegmentCount = 6
        c.materials = [material(EstiloMapa.poste.ui)]
        let p = SCNNode(geometry: c)
        p.pivot = SCNMatrix4MakeTranslation(0, -1.7, 0)
        return p
    }

    static func foco(_ s: Semaforo) -> SCNGeometry {
        let e = SCNSphere(radius: 0.22)
        e.segmentCount = 10
        let col: UIColor
        switch s {
        case .verde: col = EstiloMapa.verde.ui
        case .ambar: col = EstiloMapa.ambar.ui
        case .rojo: col = EstiloMapa.rojo.ui
        }
        e.materials = [material(col, plano: false, brilla: false)]
        e.firstMaterial?.lightingModel = .constant
        return e
    }
}
