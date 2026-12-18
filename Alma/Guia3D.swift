import CoreLocation
import QuartzCore
import SceneKit
import SwiftUI
import UIKit

/// La escena 3D de la Guía de camino (prototipo aprobado por Juan el 23-nov-2026): el panel del medio de verdad, estilo
/// carro moderno (sin logos): suelo gris rosado con neblina, calles con sus carriles blancos y sus aceras, edificios
/// claros, tu camino en azul, cajas grises de carros y camiones, personas cápsula y bicis; tu medio en blanco con la luz de
/// Alma debajo y la luz de rumbo de 90° hacia donde mira el teléfono; la cámara va detrás y gira suave en las esquinas.
///
/// Por qué SceneKit: corre en iOS 17 (la app pide 17.0; la vista 3D de RealityKit sin AR es de iOS 18), arma la escena en
/// código con geometría propia (las calles, las aceras y los edificios del mapa en pocas mallas = pocas llamadas a la GPU),
/// comparte la geometría entre los carros, las personas y las bicis (un clon de un nodo no copia su malla) y tiene neblina,
/// cámara y pausa sin nada extra. Meta: 60 cuadros por segundo (30 con «Reducir movimiento» o el modo de bajo consumo).
///
/// El mapa es real: las vías de OpenStreetMap alrededor de donde vas (CargaOSM: Overpass, sin llave, por zonas de ~1 km,
/// guardadas 14 días en el teléfono y con tope de pedidos). Mientras llegan (o si no llegan), una calle genérica sobre tu
/// ruta. Lo gris sale de la FuenteSimulada (FuenteObjetos.swift); la FuenteCamara queda lista para cuando haya detector.
///
/// Un solo motor para toda la app (MotorGuia3D.shared): la escena sigue viva aunque cambies de vista o gires el teléfono.
/// Hilos: la pantalla (SwiftUI) le pasa la ruta, la ubicación, el medio y el rumbo; SceneKit lo dibuja en su hilo
/// (renderer(_:updateAtTime:)); lo que comparten va con un candado.
final class MotorGuia3D: NSObject, ObservableObject, SCNSceneRendererDelegate {
    static let shared = MotorGuia3D()

    /// El límite de velocidad de la calle donde vas (OpenStreetMap), si se sabe.
    @Published private(set) var limite: Int?
    /// true cuando la escena ya es del mapa real (no la calle genérica).
    @Published private(set) var mapaReal = false

    let escena = SCNScene()
    let camaraNodo = SCNNode()

    // Lo que llega de la pantalla (con candado).
    private let candado = NSLock()
    private var proy: Proyeccion?
    private var lineaClave = ""
    private var medio: GuiaPantalla.Medio3D = .carro
    private var seguidor = SeguidorRuta()
    private var rumboTel: Double?
    private var pendiente: Paquete?
    private var version = 0
    private var reduce = false

    // Lo que solo toca el hilo de SceneKit.
    private var paquete: Paquete?
    private var yo = YoEnMapa(x: 0, y: 0, rumbo: .pi / 2, v: 0, pista: nil, u: 0, largo: 4.6)
    private var camH = Double.pi / 2
    private var camPos = SIMD3<Float>(0, 10, 10)
    private var camMira = SIMD3<Float>(0, 0, 0)
    private var camLista = false
    private var antes: TimeInterval = 0
    private var reloj: Double = 0
    private var cadaMedio: Double = 0
    private var cadaSemaforo: Double = 0
    private var fase: Double = 0
    private var recorte = -1
    private var foto = Foto()

    // La base, OpenStreetMap y lo que se arma en segundo plano.
    private let fondo = DispatchQueue(label: "guia3d.mapa", qos: .userInitiated)
    let carga = CargaOSM()
    private var base: [P2] = []

    // Nodos fijos de la escena.
    private let ciudad = SCNNode()
    private let suelo = Guia3DMallas.suelo()
    private let rutaNodo = SCNNode()
    private let yoNodo = SCNNode()
    private let conoNodo = SCNNode()
    private var avatares: [GuiaPantalla.Medio3D: SCNNode] = [:]
    private var pedales: [SCNNode] = []
    private var piscinas: [ObjetoVisto.Tipo: [SCNNode]] = [:]
    private var moldes: [ObjetoVisto.Tipo: SCNNode] = [:]
    private var postes: [SCNNode] = []
    private var focos: [SCNNode] = []
    private var focoGeo: [Semaforo: SCNGeometry] = [:]
    // Las luces (bajan con la fase del día) y cuándo se revisó la fase por última vez (hilo principal).
    private let ambNodo = SCNNode()
    private let solNodo = SCNNode()
    private var ultimoChequeo: Date?
    private var faseAplicada: FaseDia?

    /// Lo que se arma junto (en segundo plano) y se cambia de una vez en la escena.
    struct Paquete {
        var mapa: MapaLocal
        var sim: FuenteSimulada
        var ruta: RutaLocal
        var ciudad: SCNNode
        var rutaNodo: SCNNode
        var mini: DibujoMini
        var medio: GuiaPantalla.Medio3D
    }

    /// El minimapa: las calles (por ancho) y la ruta, en metros locales.
    struct DibujoMini {
        var calles: [(Path, CGFloat)] = []
        var ruta = Path()
    }

    /// Lo que lee el minimapa en cada cuadro.
    struct Foto {
        var x = 0.0, y = 0.0, camH = Double.pi / 2, rumbo = Double.pi / 2, hayRumbo = false
        var medio: GuiaPantalla.Medio3D = .carro
        var mini = DibujoMini()
        var listo = false
    }

    private override init() {
        super.init()
        armarEscena()
        carga.listo = { [weak self] in self?.reconstruir() }
    }

    // MARK: - Lo que pasa la pantalla (hilo principal)

    /// La ruta (lat/lng), tu ubicación, el medio y el rumbo del teléfono (grados) si hay.
    func datos(linea: [GuiaPunto], posicion: CLLocation?, medio m: String, rumbo: Double?, reducir: Bool) {
        let nuevoMedio = GuiaPantalla.medio3D(m)
        let clave = "\(linea.count)|\(linea.first.map { "\($0.lat),\($0.lng)" } ?? "")|\(linea.last.map { "\($0.lat),\($0.lng)" } ?? "")"
        var rehacer = false
        candado.lock()
        reduce = reducir
        rumboTel = rumbo
        if proy == nil, let o = linea.first ?? posicion.map({ GuiaPunto(lat: $0.coordinate.latitude, lng: $0.coordinate.longitude) }) {
            proy = Proyeccion(origen: o)
        }
        if clave != lineaClave || nuevoMedio != medio { lineaClave = clave; medio = nuevoMedio; rehacer = true }
        let pr = proy
        candado.unlock()
        // La fase del día (Decisión 113 del Hub): una vez por minuto, con el sol del lugar donde estás; si cambió, el cielo,
        // la niebla y la luz cambian ya y la ciudad se rearma con los colores nuevos.
        let ahora = Date()
        if ultimoChequeo.map({ ahora.timeIntervalSince($0) >= 60 }) ?? true {
            ultimoChequeo = ahora
            EstiloMapa.refrescar(ahora, lat: posicion?.coordinate.latitude, lon: posicion?.coordinate.longitude)
            let f = EstiloMapa.fase
            if f != faseAplicada {
                let antes = faseAplicada
                faseAplicada = f
                NSLog("EstiloMapa fase=%@", f.rawValue)
                aplicarFase()
                if antes != nil, !rehacer { reconstruir() }
            }
        }
        guard let pr else { return }
        if rehacer {
            base = linea.map { pr.metros($0) }
            reconstruir()
        }
        if let p = posicion {
            let g = GuiaPunto(lat: p.coordinate.latitude, lng: p.coordinate.longitude)
            carga.pedir(cerca: g)
            gps(pr.metros(g), v: p.speed)
        }
    }

    /// Termina el viaje: la próxima guía empieza de cero.
    func reiniciar() {
        candado.lock()
        proy = nil; lineaClave = ""; seguidor = SeguidorRuta(); pendiente = nil; version += 1
        foto = Foto()
        candado.unlock()
        base = []
        carga.reiniciar()
        DispatchQueue.main.async { self.limite = nil; self.mapaReal = false }
    }

    private func gps(_ p: P2, v: Double) {
        candado.lock()
        let r = pendiente?.ruta ?? rutaActual
        let medido = r.proyectar(p, cerca: seguidor.s).s
        seguidor.gps(s: medido, v: v, t: CACurrentMediaTime())
        candado.unlock()
    }

    /// La ruta que está en la escena (la lee el hilo principal con el candado puesto).
    private var rutaActual = RutaLocal()

    /// Arma en segundo plano el mapa (real si ya llegó, si no la calle genérica), la ruta corrida a tu carril, la
    /// simulación y las mallas; luego la escena los cambia de una vez.
    private func reconstruir() {
        let b = base
        candado.lock()
        let m = medio, pr = proy
        version += 1
        let v = version
        candado.unlock()
        guard b.count >= 2, let pr else { return }
        let crudos = carga.crudosAhora()
        fondo.async { [weak self] in
            guard let self else { return }
            let osm = CargaOSM.unir(crudos, proy: pr)
            let mapa = osm.vias.isEmpty ? MapaLocal.generico(ruta: b) : MapaLocal(vias: osm.vias, edificios: osm.edificios, real: true)
            let ls = b.map { p -> Double in GuiaPantalla.desplazamiento(m, calle: mapa.calleCercana(p).map { mapa.calles[$0] }) }
            let ruta = RutaLocal(b, desplazamiento: ls)
            let sim = FuenteSimulada(mapa: mapa)
            sim.calentar(segundos: 25)
            let p = Paquete(mapa: mapa, sim: sim, ruta: ruta, ciudad: Guia3DMallas.ciudad(mapa), rutaNodo: Guia3DMallas.ruta(ruta, medio: m),
                            mini: Guia3DMallas.mini(mapa, ruta), medio: m)
            self.candado.lock()
            if v == self.version { self.pendiente = p }
            self.candado.unlock()
            let real = mapa.real
            DispatchQueue.main.async { if self.mapaReal != real { self.mapaReal = real } }
        }
    }

    /// Lo que dibuja el minimapa ahora.
    func instantanea() -> Foto {
        candado.lock(); defer { candado.unlock() }
        return foto
    }

    // MARK: - La escena fija

    /// El cielo (degradado de la Barra de arriba de esa fase), la niebla del horizonte, el suelo y la luz de la fase vigente.
    private func aplicarFase() {
        escena.background.contents = Guia3DMallas.cieloImagen()
        escena.fogColor = Guia3DMallas.colorFondo
        suelo.geometry?.firstMaterial?.diffuse.contents = Guia3DMallas.suelo_
        ambNodo.light?.intensity = CGFloat(720 * EstiloMapa.luzEscena)
        solNodo.light?.intensity = CGFloat(620 * EstiloMapa.luzEscena)
    }

    private func armarEscena() {
        EstiloMapa.refrescar()
        escena.fogStartDistance = 70
        escena.fogEndDistance = 300
        let cam = SCNCamera()
        cam.zNear = 0.4; cam.zFar = 900; cam.fieldOfView = 55
        camaraNodo.camera = cam
        escena.rootNode.addChildNode(camaraNodo)
        let amb = ambNodo; amb.light = SCNLight(); amb.light?.type = .ambient; amb.light?.color = EstiloMapa.luz.ui
        let sol = solNodo; sol.light = SCNLight(); sol.light?.type = .directional
        sol.eulerAngles = SCNVector3(-1.05, -0.6, 0)
        escena.rootNode.addChildNode(amb); escena.rootNode.addChildNode(sol)
        aplicarFase()
        escena.rootNode.addChildNode(suelo)
        escena.rootNode.addChildNode(ciudad)
        escena.rootNode.addChildNode(rutaNodo)

        // Tú: los cuatro medios (uno a la vista), la luz de Alma debajo y la luz de rumbo. Alma va contigo (Juan, 18-dic-2026):
        // a pie es su roca (en vez de la persona blanca); en carro, bus y bici flota encima del vehículo (el techo + 0,6).
        let carro = Guia3DMallas.carroTuyo(), bus = Guia3DMallas.busTuyo()
        let (bici, pd) = Guia3DMallas.biciTuya()
        let pie = SCNNode(); pie.addChildNode(Guia3DMallas.almaRoca())
        carro.addChildNode(Guia3DMallas.almaRoca(altura: 2.0))
        bus.addChildNode(Guia3DMallas.almaRoca(altura: 3.7))
        bici.addChildNode(Guia3DMallas.almaRoca(altura: 2.3))
        avatares = [.carro: carro, .bus: bus, .bici: bici, .pie: pie]
        pedales = pd
        for (_, n) in avatares { n.isHidden = true; yoNodo.addChildNode(n) }
        yoNodo.addChildNode(Guia3DMallas.brillo())
        escena.rootNode.addChildNode(yoNodo)
        conoNodo.addChildNode(Guia3DMallas.cono())
        escena.rootNode.addChildNode(conoNodo)

        // Lo gris: un molde por tipo; los demás son clones (comparten la malla).
        moldes = [.carro: Guia3DMallas.carroGris(), .camion: Guia3DMallas.camionGris(), .persona: Guia3DMallas.personaGris(), .bici: Guia3DMallas.biciGris()]
        for t in [ObjetoVisto.Tipo.carro, .camion, .persona, .bici] { piscinas[t] = [] }

        // Semáforos: postes y focos de los cruces más cercanos (se mueven a los que tienes adelante).
        for s in [Semaforo.verde, .ambar, .rojo] { focoGeo[s] = Guia3DMallas.foco(s) }
        let poste = Guia3DMallas.poste()
        for _ in 0..<40 {
            let p = poste.clone(); p.isHidden = true; escena.rootNode.addChildNode(p); postes.append(p)
            let f = SCNNode(geometry: focoGeo[.verde]); f.isHidden = true; escena.rootNode.addChildNode(f); focos.append(f)
        }
    }

    // MARK: - Cada cuadro (hilo de SceneKit)

    func renderer(_ renderer: SCNSceneRenderer, updateAtTime time: TimeInterval) {
        let dt0 = antes == 0 ? 1.0 / 60 : time - antes
        antes = time
        let dt = min(max(dt0, 0), 0.1)
        reloj += dt

        candado.lock()
        if let p = pendiente { pendiente = nil; poner(p) }
        let q = reduce
        let rumbo = rumboTel
        let medio = self.medio
        candado.unlock()
        guard let pq = paquete else { return }

        // Tú sobre la ruta.
        candado.lock()
        let s = seguidor.avanzar(dt: dt, t: CACurrentMediaTime(), total: pq.ruta.total)
        let v = seguidor.v
        candado.unlock()
        let pose = pq.ruta.pose(s)
        let adelante = pq.ruta.pose(s + 1.5)
        let hObj = atan2(adelante.p.y - pose.p.y, adelante.p.x - pose.p.x)
        yo.x = pose.p.x; yo.y = pose.p.y; yo.v = v
        yo.rumbo += Guia3DMallas.dif(hObj, yo.rumbo) * min(1, dt * 8)
        yo.largo = medio == .bus ? 11 : (medio == .carro ? 4.6 : (medio == .bici ? 1.8 : 0.6))
        fase += v * dt * (medio == .pie ? 2.6 : 2.0)

        // Tu carril (dos veces por segundo) y el límite de la calle (una vez por segundo).
        cadaMedio += dt
        if cadaMedio > 0.5 {
            cadaMedio = 0
            if medio == .carro || medio == .bus, let c = pq.mapa.pistaCercana(P2(yo.x, yo.y), rumbo: yo.rumbo, tipo: .auto) {
                yo.pista = c.pista; yo.u = c.u
            } else { yo.pista = nil }
            let lim = pq.mapa.real ? pq.mapa.calleCercana(P2(yo.x, yo.y), radio: 10).map { Int(pq.mapa.calles[$0].maxKmh.rounded()) } : nil
            let mostrar = medio == .carro || medio == .bus ? lim : nil
            DispatchQueue.main.async { if self.limite != mostrar { self.limite = mostrar } }
        } else if let pi = yo.pista {
            yo.u = min(yo.u + v * dt, pq.mapa.pistas[pi].largo)
        }

        // Lo gris.
        let fuente: FuenteObjetos = pq.sim
        fuente.avanzar(dt: dt * (q ? 0.6 : 1), t: reloj, yo: yo)
        dibujar(fuente.objetos(yo: yo, t: reloj, radio: 190), quieto: q)
        cadaSemaforo += dt
        if cadaSemaforo > 0.25 { cadaSemaforo = 0; semaforos(pq.mapa) }

        // Tu medio, la luz de Alma y la de rumbo (hacia donde mira el teléfono; sin brújula, hacia donde vas).
        suelo.position = SCNVector3(Float(yo.x), 0, Float(-yo.y))   // el suelo te sigue (viajes largos)
        yoNodo.position = SCNVector3(Float(yo.x), medio == .pie ? 0.14 : 0.04, Float(-yo.y))
        yoNodo.eulerAngles.y = Float(yo.rumbo)
        animarTuyo(medio, v: v, quieto: q)
        let haciaCono = rumbo.map { (90 - $0) * .pi / 180 } ?? yo.rumbo
        conoNodo.position = SCNVector3(Float(yo.x), 0.22, Float(-yo.y))
        conoNodo.eulerAngles.y = Float(haciaCono)
        let rc: Float = medio == .carro || medio == .bus ? 1 : (medio == .bici ? 0.55 : 0.4)
        conoNodo.scale = SCNVector3(rc, 1, rc)

        // Tu camino en azul: solo lo que falta.
        let seg = pq.ruta.segmento(s)
        if seg != recorte { recorte = seg; Guia3DMallas.recortar(rutaNodo, desde: seg, segmentos: pq.ruta.puntos.count - 1) }

        camara(dt: dt, ruta: pq.ruta, s: s, medio: medio, quieto: q, aspecto: renderer)

        candado.lock()
        foto.x = yo.x; foto.y = yo.y; foto.camH = camH; foto.medio = medio
        foto.rumbo = haciaCono; foto.hayRumbo = rumbo != nil; foto.listo = true
        candado.unlock()
    }

    /// Cambia el mapa, la ruta y la simulación de una vez (en el hilo de SceneKit, con el candado puesto).
    private func poner(_ p: Paquete) {
        ciudad.childNodes.forEach { $0.removeFromParentNode() }
        ciudad.addChildNode(p.ciudad)
        rutaNodo.childNodes.forEach { $0.removeFromParentNode() }
        rutaNodo.addChildNode(p.rutaNodo)
        if paquete == nil || paquete?.medio != p.medio { camLista = false }
        paquete = p
        recorte = -1
        rutaActual = p.ruta
        foto.mini = p.mini
        escena.fogStartDistance = p.medio == .pie ? 40 : 70
        escena.fogEndDistance = p.medio == .pie ? 200 : 300
        for (m, n) in avatares { n.isHidden = m != p.medio }
        yo.pista = nil
    }

    private func dibujar(_ lista: [ObjetoVisto], quieto: Bool) {
        var usados: [ObjetoVisto.Tipo: Int] = [:]
        let tope: [ObjetoVisto.Tipo: Int] = [.carro: 90, .camion: 16, .persona: 140, .bici: 30]
        for o in lista {
            // Solo lo que está adelante o a los lados (lo de atrás no se ve).
            guard o.y > -40 else { continue }
            let n = usados[o.tipo, default: 0]
            guard n < tope[o.tipo, default: 0] else { continue }
            usados[o.tipo] = n + 1
            let nodo = nodoDe(o.tipo, n)
            let w = FuenteSimulada.absoluto(P2(o.x, o.y), rumbo: yo.rumbo)
            var alto: Float = 0.04
            if o.tipo == .persona { alto = 0.14 + (quieto ? 0 : Float(abs(sin(o.fase))) * 0.035) }
            nodo.position = SCNVector3(Float(yo.x + w.x), alto, Float(-(yo.y + w.y)))
            nodo.eulerAngles.y = Float(yo.rumbo + o.rumbo)
            nodo.isHidden = false
        }
        for (t, lista) in piscinas {
            let n = usados[t, default: 0]
            if n < lista.count { for i in n..<lista.count where !lista[i].isHidden { lista[i].isHidden = true } }
        }
    }

    private func nodoDe(_ t: ObjetoVisto.Tipo, _ i: Int) -> SCNNode {
        if let l = piscinas[t], i < l.count { return l[i] }
        let n = moldes[t]!.clone()
        escena.rootNode.addChildNode(n)
        piscinas[t, default: []].append(n)
        return n
    }

    /// Los focos de los cruces que tienes cerca (adelante primero), con el color de quien llega por cada lado.
    private func semaforos(_ mapa: MapaLocal) {
        let c = cos(yo.rumbo), s = sin(yo.rumbo), aqui = P2(yo.x, yo.y)
        var cerca: [(Cruce, Double)] = []
        for cr in mapa.cruces {
            let d = cr.punto.dist(aqui), ade = (cr.punto.x - yo.x) * c + (cr.punto.y - yo.y) * s
            if d < 220 && ade > -25 { cerca.append((cr, d)) }
        }
        cerca.sort { $0.1 < $1.1 }
        var k = 0
        for (cr, _) in cerca.prefix(postes.count / 4) {
            let r = cr.medio + 0.8
            for (j, ang) in ([0, Double.pi / 2, Double.pi, 3 * Double.pi / 2] as [Double]).enumerated() {
                let a = cr.eje + ang + .pi / 4
                let p = P2(cr.punto.x + cos(a) * r * 1.414, cr.punto.y + sin(a) * r * 1.414)
                postes[k].position = SCNVector3(Float(p.x), 0.14, Float(-p.y)); postes[k].isHidden = false
                let luz = Semaforo.luz(cr, grupo: j % 2, t: reloj)
                focos[k].geometry = focoGeo[luz]
                focos[k].position = SCNVector3(Float(p.x), 3.55, Float(-p.y)); focos[k].isHidden = false
                k += 1
            }
        }
        while k < postes.count { postes[k].isHidden = true; focos[k].isHidden = true; k += 1 }
    }

    /// A pie ya no hay piernas que mover: Alma flota con su vaivén (Guia3DMallas.almaRoca). `v` queda para los demás medios.
    private func animarTuyo(_ m: GuiaPantalla.Medio3D, v: Double, quieto: Bool) {
        switch m {
        case .bici:
            for (k, p) in pedales.enumerated() {
                let a = quieto ? Double(k) * .pi : fase + Double(k) * .pi
                p.eulerAngles.z = Float(sin(a) * 0.5)
            }
        default: break
        }
    }

    /// La cámara de persecución: detrás y arriba, mirando adelante; gira suave en las esquinas.
    private func camara(dt: Double, ruta: RutaLocal, s: Double, medio: GuiaPantalla.Medio3D, quieto: Bool, aspecto renderer: SCNSceneRenderer) {
        let vp = renderer.currentViewport
        let vertical = vp.width <= 0 || vp.width < vp.height * 1.25
        let tm = GuiaPantalla.toma(medio, vertical: vertical)
        let ade = ruta.pose(s + (medio == .carro || medio == .bus ? 9 : 4))
        let hObj = ruta.vacia ? yo.rumbo : atan2(ade.p.y - yo.y, ade.p.x - yo.x)
        camH += Guia3DMallas.dif(hObj, camH) * min(1, dt * (quieto ? 1.2 : 2.6))
        let cx = cos(camH), cy = sin(camH)
        let pos = SIMD3<Float>(Float(yo.x - cx * tm.atras), Float(tm.alto), Float(-(yo.y - cy * tm.atras)))
        let mira = SIMD3<Float>(Float(yo.x + cx * tm.mira), 0, Float(-(yo.y + cy * tm.mira)))
        if !camLista { camPos = pos; camMira = mira; camLista = true; camH = hObj }
        let k = Float(min(1, dt * (quieto ? 2.5 : 6)))
        camPos += (pos - camPos) * k
        camMira += (mira - camMira) * k
        camaraNodo.simdPosition = camPos
        camaraNodo.simdLook(at: camMira)
        if let cam = camaraNodo.camera, abs(cam.fieldOfView - CGFloat(tm.apertura)) > 0.05 {
            cam.fieldOfView += (CGFloat(tm.apertura) - cam.fieldOfView) * CGFloat(min(1, dt * 4))
        }
    }
}

// MARK: - OpenStreetMap: pedir, guardar y topar

/// Las vías de OpenStreetMap por zonas: primero lo guardado en el teléfono (14 días); si no, Overpass (sin llave), uno a
/// la vez y con el tope de LimiteOSM. Vive en el hilo principal.
final class CargaOSM {
    var listo: () -> Void = {}
    private var limite = LimiteOSM()
    private var crudos: [String: Data] = [:]
    private var pidiendo: Set<String> = []
    private var fallidas: [String: Double] = [:]

    private var carpeta: URL? {
        guard let c = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first else { return nil }
        let u = c.appendingPathComponent("osm", isDirectory: true)
        try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
        return u
    }

    func reiniciar() { crudos = [:]; fallidas = [:] }

    /// Pide lo que falta alrededor de `p` (nada si ya está o si el tope no deja).
    func pedir(cerca p: GuiaPunto) {
        let ahora = Date().timeIntervalSince1970
        for k in ZonaOSM.cerca(p) where crudos[k] == nil && !pidiendo.contains(k) {
            if let f = fallidas[k], ahora - f < 300 { continue }
            if let d = guardado(k, ahora) { crudos[k] = d; listo(); continue }
            guard limite.puede(ahora), let caja = ZonaOSM.caja(k), let url = URL(string: ZonaOSM.servidor) else { continue }
            limite.pedido(ahora)
            pidiendo.insert(k)
            var r = URLRequest(url: url, timeoutInterval: 30)
            r.httpMethod = "POST"
            r.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
            r.setValue("AlmaApp/1.0 (guia de camino)", forHTTPHeaderField: "User-Agent")
            var permitidos = CharacterSet.alphanumerics; permitidos.insert(charactersIn: "-._~")
            let q = ZonaOSM.consulta(caja).addingPercentEncoding(withAllowedCharacters: permitidos) ?? ""
            r.httpBody = Data(("data=" + q).utf8)
            URLSession.shared.dataTask(with: r) { [weak self] data, resp, _ in
                let codigo = (resp as? HTTPURLResponse)?.statusCode ?? 0
                DispatchQueue.main.async {
                    guard let self else { return }
                    let t = Date().timeIntervalSince1970
                    self.pidiendo.remove(k)
                    // Que sea la respuesta de Overpass (se lee entera después, en segundo plano).
                    let sirve = codigo == 200 && data.map { String(decoding: $0.prefix(400), as: UTF8.self).contains("\"elements\"") } == true
                    self.limite.listo(t, codigo: sirve ? 200 : (codigo == 200 ? 500 : codigo))
                    guard sirve, let d = data else { self.fallidas[k] = t; return }
                    self.crudos[k] = d
                    self.guardar(k, d, t)
                    self.listo()
                }
            }.resume()
            return   // uno a la vez
        }
    }

    /// Las respuestas guardadas de las zonas cargadas (se leen en segundo plano con `unir`).
    func crudosAhora() -> [String: Data] { crudos }

    /// Todas las vías y edificios de las zonas (sin repetir los que cruzan de una zona a otra). En segundo plano.
    static func unir(_ crudos: [String: Data], proy: Proyeccion) -> (vias: [OSMVia], edificios: [OSMEdificio]) {
        var vias: [Int64: OSMVia] = [:], eds: [OSMEdificio] = [], vistos: Set<String> = []
        for k in crudos.keys.sorted() {
            guard let d = crudos[k], let r = MapaLocal.leer(d, proy) else { continue }
            for v in r.vias where vias[v.id] == nil { vias[v.id] = v }
            for e in r.edificios {
                let f = e.puntos[0]
                let h = "\(Int(f.x * 10)),\(Int(f.y * 10))"
                if vistos.insert(h).inserted { eds.append(e) }
            }
        }
        let lista = vias.keys.sorted().compactMap { vias[$0] }
        return (lista, eds)
    }

    private func guardado(_ k: String, _ ahora: Double) -> Data? {
        guard let c = carpeta else { return nil }
        let u = c.appendingPathComponent(k + ".json")
        guard let a = try? FileManager.default.attributesOfItem(atPath: u.path), let f = a[.modificationDate] as? Date,
              ZonaOSM.vigente(guardado: f.timeIntervalSince1970, ahora: ahora) else { return nil }
        return try? Data(contentsOf: u)
    }

    private func guardar(_ k: String, _ d: Data, _ t: Double) {
        guard let c = carpeta else { return }
        try? d.write(to: c.appendingPathComponent(k + ".json"), options: .atomic)
    }
}

// MARK: - La vista (SwiftUI)

/// La 3D en la pantalla. Se pausa si la app no está a la vista o si `activa` es false (otra vista); con «Reducir
/// movimiento» o el modo de bajo consumo va a 30 cuadros por segundo.
struct Guia3DVista: UIViewRepresentable {
    var activa: Bool
    @Environment(\.accessibilityReduceMotion) private var quieto
    @Environment(\.scenePhase) private var faseApp

    func makeUIView(context: Context) -> SCNView {
        let v = SCNView(frame: .zero)
        v.scene = MotorGuia3D.shared.escena
        v.pointOfView = MotorGuia3D.shared.camaraNodo
        v.delegate = MotorGuia3D.shared
        v.backgroundColor = Guia3DMallas.colorFondo
        v.antialiasingMode = .multisampling2X
        v.isUserInteractionEnabled = false
        v.isAccessibilityElement = false
        ajustar(v)
        return v
    }

    func updateUIView(_ v: SCNView, context: Context) { ajustar(v) }

    static func dismantleUIView(_ v: SCNView, coordinator: ()) {
        v.isPlaying = false
        v.delegate = nil
    }

    private func ajustar(_ v: SCNView) {
        let corre = activa && faseApp == .active
        let lento = quieto || ProcessInfo.processInfo.isLowPowerModeEnabled
        v.preferredFramesPerSecond = lento ? 30 : 60
        if v.isPlaying != corre { v.isPlaying = corre }
        if v.rendersContinuously != corre { v.rendersContinuously = corre }
    }
}

/// El minimapa de la vista «3D + minimapa»: redondo, con los bordes difuminados, gira con tu rumbo y la roca va al centro
/// con su luz de rumbo. Las calles y la ruta salen del mismo mapa que la 3D (sin otro mapa de Google). Tocarlo abre Mapa.
struct MinimapaGuia3D: View {
    var tam: CGFloat
    var abrir: () -> Void
    @Environment(\.accessibilityReduceMotion) private var quieto
    @Environment(\.scenePhase) private var faseApp

    var body: some View {
        Button(action: abrir) {
            ZStack {
                TimelineView(.animation(minimumInterval: 1.0 / 20, paused: faseApp != .active)) { _ in
                    let f = MotorGuia3D.shared.instantanea()
                    Canvas { c, s in dibujar(c, s, f) }
                        .overlay {
                            ZStack {
                                LuzDeRumbo(radio: tam * 0.3)
                                    .rotationEffect(.radians(f.camH - f.rumbo))
                                RocaAlma(diametro: RocaTokens.Tam.minimapa)
                            }
                            .position(x: tam / 2, y: tam * 0.6)
                        }
                }
            }
            .frame(width: tam, height: tam)
            .mask {
                EllipticalGradient(stops: [
                    .init(color: .black, location: 0),
                    .init(color: .black, location: 0.64),
                    .init(color: .black.opacity(0.82), location: 0.76),
                    .init(color: .black.opacity(0.38), location: 0.88),
                    .init(color: .clear, location: 1),
                ], center: .center, startRadiusFraction: 0, endRadiusFraction: 0.5)
            }
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Minimapa. Toca para ver el mapa grande")
    }

    private func dibujar(_ c: GraphicsContext, _ s: CGSize, _ f: MotorGuia3D.Foto) {
        // Los colores de la ciudad (EstiloMapaReglas): el suelo, las calles apenas más claras y la ruta azul con su borde.
        c.fill(Path(CGRect(origin: .zero, size: s)), with: .color(EstiloMapa.miniFondo.color))
        guard f.listo else { return }
        let k = CGFloat(1 / GuiaPantalla.escalaMini(f.medio)) * (s.width / 184)
        var m = c
        // El mapa gira para que tu rumbo apunte arriba y la roca quede al centro, un poco abajo.
        m.translateBy(x: s.width / 2, y: s.height * 0.6)
        m.scaleBy(x: k, y: -k)
        m.rotate(by: .radians(.pi / 2 - f.camH))
        m.translateBy(x: -f.x, y: -f.y)
        for (p, ancho) in f.mini.calles {
            m.stroke(p, with: .color(EstiloMapa.miniCalle.color), style: StrokeStyle(lineWidth: ancho, lineCap: .butt, lineJoin: .round))
        }
        m.stroke(f.mini.ruta, with: .color(EstiloMapa.halo.color), style: StrokeStyle(lineWidth: 11 / k, lineCap: .round, lineJoin: .round))
        m.stroke(f.mini.ruta, with: .color(EstiloMapa.azul.color), style: StrokeStyle(lineWidth: 7 / k, lineCap: .round, lineJoin: .round))
    }
}
