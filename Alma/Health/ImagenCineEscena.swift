import SceneKit

#if os(macOS)
private typealias ColorCine = NSColor
#else
private typealias ColorCine = UIColor
#endif

/// Las medidas del cuerpo dentro de su escena: cuánto mide de alto, a qué altura pisa y dónde está parado.
struct ImagenCineMedida {
    var unidad: Float = 1, piso: Float = 0, x: Float = 0, z: Float = 0

    /// Las de un modelo que llega como venga (el escaneo): salen de su caja.
    static func de(_ raiz: SCNNode) -> ImagenCineMedida {
        let c = raiz.boundingBox, alto = Float(c.max.y - c.min.y)
        guard alto.isFinite, alto > 0.001 else { return ImagenCineMedida() }
        return ImagenCineMedida(unidad: alto, piso: Float(c.min.y), x: Float(c.min.x + c.max.x) / 2, z: Float(c.min.z + c.max.z) / 2)
    }
}

/// Pone la imagen de cine en una escena de cuerpo (Juan, 30-dic-2026): la misma receta para la portada de Health, la figura del
/// coach y el modelo con su piel. Las cuentas son de ImagenCineReglas; aquí solo se arman con lo que trae SceneKit: el cielo que
/// alumbra, la luz principal con su plantilla y su sombra, el piso y la pared con material físico, la sombra de contacto, la
/// neblina, el HDR con exposición fija, el brillo y el suavizado. Baja de nivel sola con el ahorro de batería o con el calor.
/// No abre ni guarda archivos, no usa la red y no saca imágenes de la escena: todo lo que dibuja lo hace por código.
///   · Decisión 247 del Hub (docs/decisiones/247-silueta-de-health.md): en Health no se toca el material del cuerpo, sus luces
///     quedan solo para él y la luz principal, con su plantilla, alumbra solo el piso y la pared.
/// Prueba, en la Mac: Pruebas/ImagenCineEscena.
final class ImagenCineMontaje {
    /// Quién recibe cada luz: el cuerpo o el escenario (piso, pared y sombra de contacto).
    static let cuerpo = 1, escenario = 2
    /// El color del papel de Health (Tinta.papel): el del piso, la pared, el fondo y la neblina.
    static let papel: (r: Double, g: Double, b: Double) = (0.969, 0.949, 0.925)

    let lugar: ImagenCineLugar
    /// La cámara de la escena. Si la escena no traía una (el modelo con su piel), la pone el montaje.
    let ojo: SCNNode
    private(set) var nivel: ImagenCineNivel
    private(set) var receta: ImagenCineReceta
    private let escena: SCNScene, medida: ImagenCineMedida
    private let foco = SCNNode(), luz = SCNLight(), relleno = SCNLight(), mancha = SCNNode()
    private var piso: SCNFloor?, pared: SCNMaterial?
    private var quieto: Bool, distancia = 2.0
    private let fijo: ImagenCineNivel?
    private var avisos: [NSObjectProtocol] = []
    private let vistas = NSHashTable<SCNView>.weakObjects()

    /// `nivel` fijo solo para la prueba; sin él, sale del aparato y cambia solo.
    init(_ escena: SCNScene, lugar: ImagenCineLugar, ojo: SCNNode? = nil, medida: ImagenCineMedida? = nil, quieto: Bool, nivel fijo: ImagenCineNivel? = nil) {
        self.escena = escena
        self.lugar = lugar
        self.quieto = quieto
        self.fijo = fijo
        let m = medida ?? ImagenCineMedida.de(escena.rootNode)
        self.medida = m
        nivel = fijo ?? ImagenCineReglas.nivel(Self.aparato())
        receta = ImagenCineReglas.receta(lugar, nivel, quieto: quieto)
        let u = m.unidad, pie = SIMD3<Float>(m.x, m.piso, m.z)
        func lugarDe(_ p: SIMD3<Double>) -> SIMD3<Float> { pie + SIMD3<Float>(Float(p.x), Float(p.y), Float(p.z)) * u }

        // Antes de poner nada: lo que ya traía la escena.
        if lugar.silueta {
            // Las luces de la silueta quedan solo para el cuerpo; su material no se toca.
            escena.rootNode.enumerateHierarchy { n, _ in n.light?.categoryBitMask = Self.cuerpo }
        } else {
            // Todo material del cuerpo pasa a ser físico; el que ya lo era conserva sus mapas.
            escena.rootNode.enumerateHierarchy { n, _ in
                for mat in n.geometry?.materials ?? [] where mat.lightingModel != .physicallyBased {
                    mat.lightingModel = .physicallyBased
                    mat.roughness.contents = 0.6
                    mat.metalness.contents = 0.0
                }
            }
        }
        if let ojo { self.ojo = ojo } else {
            // De frente, con el cuerpo entero y aire alrededor.
            let c = SCNCamera(), n = SCNNode()
            c.fieldOfView = 30
            c.zNear = Double(0.05 * u); c.zFar = Double(60 * u)
            n.camera = c
            n.simdPosition = lugarDe(SIMD3(0, 0.56, 2.5))
            escena.rootNode.addChildNode(n)
            n.simdLook(at: lugarDe(SIMD3(0, 0.5, 0)))
            self.ojo = n
            distancia = 2.5
        }

        // La luz principal: un foco tibio, de arriba y de un lado, con su plantilla delante.
        let f = ImagenCineReglas.foco(lugar)
        luz.type = .spot
        luz.categoryBitMask = lugar.silueta ? Self.escenario : -1
        luz.zNear = CGFloat(0.4 * u); luz.zFar = CGFloat(14 * u)
        luz.shadowBias = 2
        foco.light = luz
        foco.simdPosition = lugarDe(f.desde)
        escena.rootNode.addChildNode(foco)
        foco.simdLook(at: lugarDe(f.hacia))
        // El relleno parejo, para que nada quede negro (en Health no: ahí el cuerpo va en sombra).
        relleno.type = .ambient
        let nodoRelleno = SCNNode()
        nodoRelleno.light = relleno
        escena.rootNode.addChildNode(nodoRelleno)

        let relieve = Self.guardada("relieve") { Self.imagen(ImagenCineReglas.relieve(lado: 128), ancho: 128, alto: 128) }
        func fisico(_ repite: Float) -> SCNMaterial {
            let mat = SCNMaterial()
            mat.lightingModel = .physicallyBased
            mat.diffuse.contents = ColorCine(red: CGFloat(Self.papel.r), green: CGFloat(Self.papel.g), blue: CGFloat(Self.papel.b), alpha: 1)
            mat.metalness.contents = 0.0
            mat.normal.contents = relieve
            mat.normal.wrapS = .repeat; mat.normal.wrapT = .repeat
            mat.normal.contentsTransform = SCNMatrix4MakeScale(SCNFloat(repite), SCNFloat(repite), 1)
            return mat
        }
        if lugar.escenario {
            // El escenario: piso y pared redonda, claros, de material físico con su relieve fino.
            let suelo = SCNFloor()
            suelo.reflectionFalloffEnd = CGFloat(1.2 * u)
            suelo.reflectionResolutionScaleFactor = 0.5
            suelo.reflectionCategoryBitMask = Self.cuerpo
            suelo.materials = [fisico(6 / u)]
            let nodoSuelo = SCNNode(geometry: suelo)
            nodoSuelo.simdPosition = pie
            nodoSuelo.categoryBitMask = Self.escenario
            nodoSuelo.castsShadow = false
            escena.rootNode.addChildNode(nodoSuelo)
            piso = suelo
            let p = ImagenCineReglas.pared()
            let muro = SCNGeometry(sources: [Self.fuente(p.puntos, .vertex, 3), Self.fuente(p.normales, .normal, 3), Self.fuente(p.textura, .texcoord, 2)],
                                   elements: [SCNGeometryElement(indices: p.indices, primitiveType: .triangles)])
            let mat = fisico(1)
            muro.materials = [mat]
            pared = mat
            let nodoMuro = SCNNode(geometry: muro)
            nodoMuro.simdPosition = pie
            nodoMuro.simdScale = SIMD3<Float>(repeating: u)
            nodoMuro.categoryBitMask = Self.escenario
            nodoMuro.castsShadow = false
            escena.rootNode.addChildNode(nodoMuro)
            let fondo = ColorCine(red: CGFloat(Self.papel.r), green: CGFloat(Self.papel.g), blue: CGFloat(Self.papel.b), alpha: 1)
            escena.background.contents = fondo
            escena.fogColor = fondo
            escena.fogDensityExponent = 1
        } else if lugar == .coach {
            // Sobre fondo transparente: un piso que no se ve y solo recibe la sombra.
            let plano = SCNPlane(width: CGFloat(6 * u), height: CGFloat(6 * u)), mat = SCNMaterial()
            mat.lightingModel = .shadowOnly
            plano.materials = [mat]
            let n = SCNNode(geometry: plano)
            n.simdPosition = pie
            n.simdEulerAngles = SIMD3<Float>(-.pi / 2, 0, 0)
            n.categoryBitMask = Self.escenario
            n.castsShadow = false
            escena.rootNode.addChildNode(n)
        }
        // La sombra de contacto: una mancha suave bajo los pies. Es un dibujo: sale igual en todos los niveles.
        let plano = SCNPlane(width: CGFloat(0.8 * u), height: CGFloat(0.46 * u)), mat = SCNMaterial()
        mat.lightingModel = .constant
        mat.diffuse.contents = Self.guardada("mancha") { Self.imagen(ImagenCineReglas.mancha(lado: 64), ancho: 64, alto: 64, alfa: true) }
        mat.writesToDepthBuffer = false
        plano.materials = [mat]
        mancha.geometry = plano
        mancha.simdPosition = pie + SIMD3<Float>(0, 0.004 * u, 0)
        mancha.simdEulerAngles = SIMD3<Float>(-.pi / 2, 0, 0)
        mancha.categoryBitMask = Self.escenario
        mancha.castsShadow = false
        mancha.renderingOrder = 10
        escena.rootNode.addChildNode(mancha)

        aplica()
        neblina(camara: distancia)
        if fijo == nil {
            for n in [ProcessInfo.thermalStateDidChangeNotification, Notification.Name.NSProcessInfoPowerStateDidChange] {
                avisos.append(NotificationCenter.default.addObserver(forName: n, object: nil, queue: .main) { [weak self] _ in self?.mide() })
            }
        }
    }

    deinit { for a in avisos { NotificationCenter.default.removeObserver(a) } }

    /// La memoria, los núcleos, el ahorro de batería y el calor de este aparato, ahora.
    static func aparato() -> ImagenCineAparato {
        let p = ProcessInfo.processInfo
        return ImagenCineAparato(memoria: Double(p.physicalMemory) / 1_073_741_824, nucleos: p.activeProcessorCount, ahorro: p.isLowPowerModeEnabled, calor: p.thermalState.rawValue)
    }

    /// La vista que dibuja esta escena: lleva el suavizado del nivel. Una escena puede tener varias (el coach, grande y chico).
    func viste(_ v: SCNView) {
        vistas.add(v)
        if lugar == .body {
            // El modelo con su piel se gira con los dedos alrededor de su centro, sin bajar del piso.
            v.pointOfView = ojo
            let u = medida.unidad
            v.defaultCameraController.target = SCNVector3(SIMD3<Float>(medida.x, medida.piso + 0.5 * u, medida.z))
            v.defaultCameraController.minimumVerticalAngle = 2
            v.defaultCameraController.maximumVerticalAngle = 55
        }
        suaviza(v)
    }
    private func suaviza(_ v: SCNView) {
        v.antialiasingMode = receta.muestras >= 4 ? .multisampling4X : (receta.muestras >= 2 ? .multisampling2X : .none)
        v.isTemporalAntialiasingEnabled = receta.temporal
    }

    /// Con «Reducir movimiento»: sin desenfoque por movimiento y con la plantilla quieta.
    func pon(quieto q: Bool) {
        guard q != quieto else { return }
        quieto = q
        receta = ImagenCineReglas.receta(lugar, nivel, quieto: q)
        aplica()
    }

    /// La cámara se acercó o se alejó (en alturas del cuerpo): la neblina sigue empezando detrás del cuerpo.
    func neblina(camara d: Double) {
        distancia = d
        guard lugar.escenario else { return }
        let n = ImagenCineReglas.neblina(camara: d), u = CGFloat(medida.unidad)
        escena.fogStartDistance = receta.neblina ? CGFloat(n.desde) * u : 0
        escena.fogEndDistance = receta.neblina ? CGFloat(n.hasta) * u : 0
    }

    /// Al salir de la pantalla: deja de escuchar al aparato y de mecer la plantilla.
    func suelta() {
        for a in avisos { NotificationCenter.default.removeObserver(a) }
        avisos = []
        foco.removeAllActions()
        vistas.removeAllObjects()
    }

    /// Cambió el ahorro de batería o el calor: si toca otro nivel, se pone ahí mismo.
    private func mide() {
        let n = ImagenCineReglas.nivel(Self.aparato())
        guard n != nivel else { return }
        nivel = n
        receta = ImagenCineReglas.receta(lugar, n, quieto: quieto)
        aplica()
        neblina(camara: distancia)
    }

    /// Lleva la receta a la escena. Se puede llamar las veces que haga falta.
    private func aplica() {
        let r = receta, u = CGFloat(medida.unidad)
        SCNTransaction.begin()
        SCNTransaction.animationDuration = 0
        // El cielo alumbra por todos lados.
        escena.lightingEnvironment.contents = Self.guardada("cielo-\(r.cielo)") { Self.imagen(ImagenCineReglas.cielo(ancho: r.cielo), ancho: max(8, r.cielo - r.cielo % 2), alto: max(8, r.cielo - r.cielo % 2) / 2) }
        escena.lightingEnvironment.intensity = CGFloat(r.ambiente)
        relleno.intensity = CGFloat(1000 * r.relleno)
        relleno.categoryBitMask = lugar.silueta ? Self.escenario : -1
        // La luz principal, su sombra y su plantilla.
        foco.isHidden = r.principal <= 0
        luz.intensity = CGFloat(1000 * r.principal)
        luz.temperature = CGFloat(r.calidez)
        luz.spotOuterAngle = CGFloat(r.cono)
        luz.spotInnerAngle = CGFloat(r.cono * 0.72)
        luz.castsShadow = r.sombra
        luz.shadowMapSize = CGSize(width: r.sombraMapa, height: r.sombraMapa)
        luz.shadowSampleCount = r.sombraMuestras
        luz.shadowRadius = CGFloat(r.sombraRadio)
        luz.shadowColor = ColorCine(white: 0, alpha: CGFloat(r.sombraFuerza))
        if let p = r.plantilla, r.plantillaFuerza > 0 {
            let lado = max(2, r.plantillaLado)
            luz.gobo?.contents = Self.guardada("plantilla-\(p)-\(lado)-\(Int(r.plantillaFuerza * 100))") {
                Self.imagen(ImagenCineReglas.plantilla(p, lado: lado, fuerza: r.plantillaFuerza).flatMap { [$0, $0, $0, 255] }, ancho: lado, alto: lado)
            }
            luz.gobo?.intensity = 1
        } else {
            luz.gobo?.contents = nil
        }
        foco.removeAction(forKey: "brisa")
        if r.brisa {
            let b = ImagenCineReglas.brisa, ida = SCNAction.rotateBy(x: 0, y: CGFloat(b.giro * 0.6), z: CGFloat(b.giro), duration: b.vaiven / 2)
            ida.timingMode = .easeInEaseOut
            foco.runAction(.repeatForever(.sequence([ida, ida.reversed()])), forKey: "brisa")
        }
        // El piso y la pared.
        for mat in (piso?.materials ?? []) + (pared.map { [$0] } ?? []) {
            mat.roughness.contents = r.rugosidad
            mat.normal.intensity = CGFloat(r.relieve)
        }
        piso?.reflectivity = CGFloat(r.reflejo)
        mancha.opacity = CGFloat(r.contacto)
        // La cámara: HDR con exposición fija, brillo, viñeta, oclusión y desenfoque por movimiento. Sin desenfoque de fondo.
        if let c = ojo.camera {
            c.wantsHDR = r.hdr
            c.wantsExposureAdaptation = false
            c.exposureOffset = CGFloat(r.exposicion)
            c.whitePoint = CGFloat(r.puntoBlanco)
            c.contrast = CGFloat(r.contraste)
            c.saturation = CGFloat(r.saturacion)
            c.bloomIntensity = CGFloat(r.brillo)
            c.bloomThreshold = CGFloat(r.brilloUmbral)
            c.bloomBlurRadius = CGFloat(r.brilloRadio)
            c.vignettingIntensity = CGFloat(r.vineta)
            c.vignettingPower = 1
            c.screenSpaceAmbientOcclusionIntensity = CGFloat(r.oclusion)
            c.screenSpaceAmbientOcclusionRadius = CGFloat(r.oclusionRadio) * u
            c.screenSpaceAmbientOcclusionBias = 0.03 * u
            c.screenSpaceAmbientOcclusionDepthThreshold = 0.2 * u
            c.motionBlurIntensity = CGFloat(r.movimiento)
            c.wantsDepthOfField = false
        }
        SCNTransaction.commit()
        for v in vistas.allObjects { suaviza(v) }
    }

    // MARK: Lo que se dibuja por código

    private static let candado = NSLock()
    private static var guardadas: [String: CGImage] = [:]
    /// Cada imagen se hace una vez y se guarda: abrir la pantalla otra vez no la vuelve a calcular.
    private static func guardada(_ llave: String, _ hace: () -> CGImage?) -> CGImage? {
        candado.lock(); defer { candado.unlock() }
        if let i = guardadas[llave] { return i }
        let i = hace()
        guardadas[llave] = i
        return i
    }
    /// Una imagen RGBA a partir de sus números. Con `alfa`, el cuarto número es su transparencia; sin él, se ignora.
    private static func imagen(_ b: [UInt8], ancho: Int, alto: Int, alfa: Bool = false) -> CGImage? {
        guard ancho > 0, alto > 0, b.count == ancho * alto * 4, let p = CGDataProvider(data: Data(b) as CFData) else { return nil }
        let info = CGBitmapInfo(rawValue: (alfa ? CGImageAlphaInfo.premultipliedLast : CGImageAlphaInfo.noneSkipLast).rawValue)
        return CGImage(width: ancho, height: alto, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: ancho * 4, space: CGColorSpaceCreateDeviceRGB(),
                       bitmapInfo: info, provider: p, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }
    private static func fuente(_ v: [Float], _ que: SCNGeometrySource.Semantic, _ n: Int) -> SCNGeometrySource {
        SCNGeometrySource(data: v.withUnsafeBytes { Data($0) }, semantic: que, vectorCount: v.count / n, usesFloatComponents: true, componentsPerVector: n,
                          bytesPerComponent: 4, dataOffset: 0, dataStride: 4 * n)
    }
}
