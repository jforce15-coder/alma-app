import AVFoundation
import CoreImage
import SwiftUI
import UIKit

/// El Moment, de la toma grabada al rollo (Moments v3, T1; Juan, 16-dic-2026: «En moments solo se deben ver los momentos en
/// slow motion; el usuario no mira el video en tiempo real. Solo se reproduce y se guarda lo que se guarde como moment.
/// Debemos corregir el flickering del slomotion.»). Salió de CamaraEnVivo.swift para que la cámara en vivo y el Moment se
/// puedan trabajar por separado. Lógica pura en MomentsReglas (el plan) y MomentoImagenReglas (la luz).
///   · El Moment es **solo el tramo**, estirado en lento (×8 a 240) hasta durar siempre 5 s y a 30 cuadros fijos: se ve en
///     bucle al revisarlo y es lo único que se guarda. Si lo grabado es poco, se estira más lento; nunca se acelera. Llega
///     hasta donde se soltó el obturador (MomentPorRevisar.corte).
///   · Imagen propia (T7): el mismo videoComposition lo afila según el zoom con que se grabó (MomentPorRevisar.toma), quita ruido
///     en noche cerrada y le pone el look del rollo (ReveladoCamara) en la revisión. Al rollo va sin ese color, con la receta
///     al lado, y la grabación original recortada (Juan, 24-dic-2026: «para que todavía se pueda seguir editando»).
///   · Sin parpadeo: la luz de cada cuadro se empareja (MomentoImagen.composicion, en la revisión y al guardar); un solo
///     AVPlayerItem por armado; mientras el dedo tiene el tiempo, el cuadro quieto sale de una tira de cuadros chicos (nunca
///     se busca en el archivo de 240), y al soltar ese cuadro queda encima hasta que el Moment nuevo tiene su primer cuadro
///     listo (ReproductorCamara.cuadroListo): nunca se ve el negro del cambio de video.
///   · Escoger el Moment, mágico (T4): mientras el dedo tiene el tiempo, Los 4 sostienen el tramo, Alma interviene desde la
///     isla (AlmaEnRevisionMoment: su línea y su brillo siguen al dedo), el polvo dorado queda quieto sobre el cuadro
///     detenido (PolvoDelMoment) y la mano siente un tic por cada décima de segundo que cruza (DedoEnTramo). Esas capas viven
///     en MomentoEscoger.swift y son solo de la pantalla: el Moment se arma y se guarda sin ellas.

// MARK: - El Moment: movimiento, lento y archivo

/// Arma el Moment: mide dónde se mueve más la imagen (para el tramo por defecto), arma solo el tramo en lento con
/// AVMutableComposition y scaleTimeRange, con la luz pareja, y lo guarda en un archivo para el rollo. Sin sonido por ahora
/// (la cámara no lo graba).
enum MomentArmado {
    typealias M = MomentsReglas
    /// Cada cuánto se mira la imagen para medir el movimiento.
    static let paso = 0.1

    enum Falla: Error { case sinVideo, exportar(String) }

    /// Un Moment armado: la composición (solo el tramo, en lento), su imagen sin parpadeo a 30 cuadros y su plan.
    struct Armado {
        let comp: AVMutableComposition
        let imagen: AVVideoComposition
        /// La misma imagen sin el look encima: es la que se guarda en el rollo (el look queda como receta).
        let neutra: AVVideoComposition
        let plan: M.Plan

        /// El mismo Moment, sin color encima.
        var sinColor: Armado { Armado(comp: comp, imagen: neutra, neutra: neutra, plan: plan) }

        /// El AVPlayerItem de este armado (uno por armado: al tocar el tramo no se cambia de video).
        func item() -> AVPlayerItem {
            let i = AVPlayerItem(asset: comp)
            i.videoComposition = imagen
            return i
        }
    }

    /// Cuánto cambia la imagen cada 0,1 s (de 0 a 1) y lo que dura la toma.
    static func movimiento(_ u: URL) async -> (valores: [Double], duracion: Double) {
        let a = AVURLAsset(url: u)
        let dur = (try? await a.load(.duration).seconds) ?? 0
        guard dur.isFinite, dur > paso * 2 else { return ([], max(0, dur.isFinite ? dur : 0)) }
        let g = AVAssetImageGenerator(asset: a)
        g.maximumSize = CGSize(width: 48, height: 48)
        g.requestedTimeToleranceBefore = CMTime(value: 1, timescale: 60)
        g.requestedTimeToleranceAfter = CMTime(value: 1, timescale: 60)
        let n = Int((dur / paso).rounded(.down))
        var anterior: [UInt8]?
        var valores: [Double] = []
        for k in 0 ... n {
            if Task.isCancelled { break }
            let t = CMTime(seconds: min(dur - 0.01, Double(k) * paso), preferredTimescale: 600)
            let gris = (try? await g.image(at: t).image).map(Self.gris)
            if k > 0 { valores.append(anterior.flatMap { x in gris.map { M.diferencia(x, $0) } } ?? 0) }
            anterior = gris
        }
        return (valores, dur)
    }

    /// Un cuadro de 32 × 32 en gris (solo para comparar; no se guarda).
    static func gris(_ img: CGImage) -> [UInt8] {
        let w = 32, h = 32
        var px = [UInt8](repeating: 0, count: w * h)
        px.withUnsafeMutableBytes { buf in
            guard let ctx = CGContext(data: buf.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w,
                                      space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return }
            ctx.interpolationQuality = .low
            ctx.draw(img, in: CGRect(x: 0, y: 0, width: w, height: h))
        }
        return px
    }

    /// Solo el tramo, `factor` veces más lento, con la luz pareja, la imagen propia y a 30 cuadros. Los cuadros por segundo
    /// son los que pidió la cámara (MomentsReglas.fpsParejo) y el tramo empieza en medio de un cuadro grabado: cada cuadro del
    /// Moment es un cuadro grabado, sin repetir ni saltar (MomentsReglas.alinear). `revelado` es el look del rollo.
    /// `luces` es la luz de cada cuadro de la toma (MomentoImagen.luces);
    /// sin ella el Moment sale igual, sin corregir la luz. `toma` es el zoom y la luz con que se grabó (T7: nitidez y menos
    /// ruido).
    /// `hasta`: donde se soltó el obturador (ObturadorReglas.Sostener.Fin.corte): lo de después no entra aunque la cámara
    /// haya parado tarde.
    @MainActor
    static func armar(_ u: URL, tramo: M.Tramo, fps: Double, luces: MomentoImagen.Luces?, revelado: ReveladoCamara.Plan,
                      toma: MomentoImagenReglas.Toma, hasta: Double? = nil) async throws -> Armado {
        let a = AVURLAsset(url: u)
        guard let fuente = try await a.loadTracks(withMediaType: .video).first else { throw Falla.sinVideo }
        let (tf, rango, cuadros, tamano) = try await fuente.load(.preferredTransform, .timeRange, .nominalFrameRate, .naturalSize)
        let util = ObturadorReglas.largoUtil(archivo: rango.duration.seconds, corte: hasta)
        let p = M.plan(duracion: util, tramo: tramo, fps: M.fpsParejo(archivo: Double(cuadros), camara: fps), tiempos: luces?.tiempos ?? [])
        guard p.tramo.largo > 0.05 else { throw Falla.sinVideo }
        let comp = AVMutableComposition()
        guard let pista = comp.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid) else { throw Falla.sinVideo }
        let escala = CMTimeScale(M.escalaTiempo)
        pista.naturalTimeScale = escala
        // Solo el tramo (Juan, 16-dic-2026: «Solo se reproduce y se guarda lo que se guarde como moment»): lo de antes y lo
        // de después del tramo no entra al Moment.
        let soloElTramo = CMTimeRange(start: rango.start + CMTime(seconds: p.tramo.inicio, preferredTimescale: escala),
                                      duration: CMTime(seconds: p.tramo.largo, preferredTimescale: escala))
        try pista.insertTimeRange(soloElTramo, of: fuente, at: .zero)
        pista.preferredTransform = tf
        if p.factor > 1 {
            let lento = CMTimeRange(start: .zero, duration: pista.timeRange.duration)
            pista.scaleTimeRange(lento, toDuration: CMTime(seconds: p.lentoFinal, preferredTimescale: escala))
        }
        let giro = MomentoImagenReglas.Giro(a: Double(tf.a), b: Double(tf.b), c: Double(tf.c), d: Double(tf.d),
                                             ancho: Double(tamano.width), alto: Double(tamano.height))
        func composicion(_ acabado: @escaping @Sendable (CIImage, Int) -> CIImage) -> AVVideoComposition {
            MomentoImagen.composicion(comp, luces: luces, toma: toma, giro: giro) { M.tiempoGrabado(enFinal: $0, p) } acabado: { acabado($0, $1) }
        }
        return Armado(comp: comp, imagen: composicion { ReveladoCamara.aplicar($0, revelado, marco: $0.extent, cuadro: $1) },
                      neutra: composicion { i, _ in i }, plan: p)
    }

    /// El Moment armado en un archivo (.mov) de la carpeta temporal, con la misma imagen que se vio al revisarlo (la luz pareja,
    /// 30 cuadros); RollosCamara.agregar lo mueve al rollo. En HEVC, la mejor calidad del teléfono; `paraMandar` va en H.264, que
    /// se ve en cualquier aparato.
    @MainActor
    static func exportar(_ armado: Armado, paraMandar: Bool = false) async throws -> URL {
        let mejor = paraMandar ? nil : AVAssetExportSession(asset: armado.comp, presetName: AVAssetExportPresetHEVCHighestQuality)
        guard let s = mejor ?? AVAssetExportSession(asset: armado.comp, presetName: AVAssetExportPresetHighestQuality) else { throw Falla.exportar("el teléfono no deja exportar") }
        s.videoComposition = armado.imagen
        return try await correr(s, "camara-moment-")
    }

    /// Corre una exportación hasta un archivo (.mov) nuevo de la carpeta temporal. Si falla o se cancela la tarea, no deja un
    /// archivo a medias.
    @MainActor
    private static func correr(_ s: AVAssetExportSession, _ nombre: String) async throws -> URL {
        let salida = FileManager.default.temporaryDirectory.appendingPathComponent(nombre + UUID().uuidString + ".mov")
        do {
            if #available(iOS 18.0, *) {
                try await s.export(to: salida, as: .mov)
            } else {
                s.outputURL = salida
                s.outputFileType = .mov
                await withTaskCancellationHandler { await s.export() } onCancel: { s.cancelExport() }
                if s.status != .completed { throw s.error ?? Falla.exportar("se detuvo") }
            }
        } catch {
            try? FileManager.default.removeItem(at: salida)
            throw error
        }
        return salida
    }

    // MARK: Lo mismo para la revisión y para el que se guarda solo

    /// Lo que se mira de la toma antes de armar: su movimiento, su luz y el tramo que se sugiere.
    struct Medido {
        var movimiento: [Double]
        var duracion: Double
        var luces: MomentoImagen.Luces?
        var medida: CamaraReglas.MedidaLuz?
        var tramo: M.Tramo
    }

    static func medir(_ moment: MomentPorRevisar) async -> Medido {
        // El movimiento (para el tramo por defecto) y la luz de cada cuadro (para el Moment sin parpadeo), a la vez.
        async let mov = MomentArmado.movimiento(moment.url)
        async let luz = MomentoImagen.luces(moment.url)
        let (m, l) = await (mov, luz)
        let medida = await ReveladoCamara.medir(moment.url, tipo: .video, desde: 0, hasta: m.duracion)
        // Lo que sirve de la toma: hasta donde se soltó el obturador (aunque la cámara haya parado tarde).
        let util = ObturadorReglas.largoUtil(archivo: m.duracion, corte: moment.corte)
        let duracion = util > 0 ? util : M.segundos
        let movimiento = Array(m.valores.prefix(max(1, Int((duracion / paso).rounded(.down)))))
        // El tramo que da 5 s en lento (MomentsReglas.largoTramo). Con Marcador del Moment (Moments v3, T2), centrado en él; si
        // no, el de más movimiento.
        let largo = M.largoTramo(duracion: duracion, fps: moment.fps)
        let tramo = moment.marca.map { M.tramoPorMarcador(marca: $0, duracion: duracion, largo: largo) }
            ?? M.tramoPorDefecto(movimiento: movimiento, paso: paso, duracion: duracion, largo: largo)
        return Medido(movimiento: movimiento, duracion: duracion, luces: l, medida: medida, tramo: tramo)
    }

    /// El Moment ya exportado sin color (`u`) entra a su rollo, con su receta y su grabación base al lado. Lleva el id y la fecha
    /// de la grabación: si se intenta dos veces, no queda repetido. Termina bien solo si quedó escrito en el teléfono.
    @MainActor
    static func alRollo(_ u: URL, _ a: Armado, de moment: MomentPorRevisar, duracion: Double, medida: CamaraReglas.MedidaLuz?, rolloId: UUID) async throws {
        let base = await MomentArmado.base(moment.url, plan: a.plan, duracion: duracion, fps: moment.fps, toma: moment.toma)
        // Si lo cortaron a medias, se hace entero después, con su grabación base.
        if base == nil { try Task.checkCancellation() }
        let rollos = RollosCamara.shared
        guard rollos.revivir(rolloId, creado: moment.fecha, look: moment.look, retoque: moment.retoque) else {
            if let base { try? FileManager.default.removeItem(at: base.url) }
            throw Falla.exportar("rollo")
        }
        // Un intento que no quedó escrito pudo dejar su toma en el rollo: sale, y entra la de ahora (con el tramo de ahora). La
        // grabación apartada sigue en su lugar hasta que esta quede escrita (MomentsGuardado la quita después).
        if MomentsGuardadoReglas.deOtroIntento(moment.id, en: rollos.rollo(rolloId)) { rollos.borrarToma(rolloId, moment.id) }
        guard let t = await RollosCamara.shared.agregar(u, tipo: .video, momento: true, a: rolloId, id: moment.id, fecha: moment.fecha) else {
            if let base { try? FileManager.default.removeItem(at: base.url) }
            throw Falla.exportar("rollo")
        }
        RollosCamara.shared.neutro(rolloId, t.id, medida: medida, base: base)
        guard RollosCamara.shared.quedoEscrita(t.id, en: rolloId) else { throw Falla.exportar("no quedó escrito") }
    }

    /// El archivo de un Moment del rollo **como se ve**, para Fotos: con el look de su rollo, en la mejor calidad del teléfono. Los de
    /// antes ya llevan su color puesto: va su mismo archivo, sin volver a comprimir (`temporal` false: no se borra ni se mueve).
    @MainActor
    static func comoSeVe(_ r: CamaraReglas.Rollo, _ t: CamaraReglas.Toma) async throws -> (url: URL, temporal: Bool) {
        let u = RollosCamara.archivo(r, t.archivo)
        guard let p = ReveladoCamara.plan(r, t) else { return (u, false) }
        let a = AVURLAsset(url: u)
        guard let imagen = await ReveladoCamara.video(a, p) else { throw Falla.sinVideo }
        guard let s = AVAssetExportSession(asset: a, presetName: AVAssetExportPresetHEVCHighestQuality)
            ?? AVAssetExportSession(asset: a, presetName: AVAssetExportPresetHighestQuality) else { throw Falla.exportar("el teléfono no deja exportar") }
        s.videoComposition = imagen
        return (try await correr(s, temporalFotos), true)
    }

    /// Cómo empiezan los archivos temporales que van a Fotos (MomentsGuardado borra los que dejó un cierre de la app).
    static let temporalFotos = "camara-fotos-"
    /// El segundo nombre de una toma apartada que entra como video (MomentsGuardado.guardarSolo).
    static let temporalRescate = "camara-rescate-"

    /// La grabación base: la parte de la toma alrededor del Moment, tal como salió de la cámara (sin volver a comprimir), con
    /// todos sus cuadros. nil si no se pudo o si ya no cabe (CamaraReglas.cabeBase): el Moment se guarda igual.
    @MainActor
    static func base(_ u: URL, plan p: M.Plan, duracion: Double, fps: Double, toma: MomentoImagenReglas.Toma) async -> (url: URL, base: CamaraReglas.Base)? {
        let t = CamaraReglas.tramoBase(inicio: p.tramo.inicio, fin: p.tramo.fin, duracion: duracion)
        let pesa = (try? FileManager.default.attributesOfItem(atPath: u.path))?[.size] as? Int64 ?? 0
        guard duracion > 0, RollosCamara.cabeBase(Int64(Double(pesa) * min(1, (t.fin - t.inicio) / duracion))) else { return nil }
        let a = AVURLAsset(url: u)
        guard let s = AVAssetExportSession(asset: a, presetName: AVAssetExportPresetPassthrough) else { return nil }
        s.timeRange = CMTimeRange(start: CMTime(seconds: t.inicio, preferredTimescale: CMTimeScale(M.escalaTiempo)),
                                  end: CMTime(seconds: t.fin, preferredTimescale: CMTimeScale(M.escalaTiempo)))
        guard let salida = try? await correr(s, "camara-base-") else { return nil }
        return (salida, CamaraReglas.Base(archivo: "", inicio: p.tramo.inicio - t.inicio, fps: fps, zoom: toma.zoom,
                                          isoRelativo: toma.isoRelativo, escala: toma.escala))
    }
}

// MARK: - Revisar un Moment: solo el lento, en bucle, y el tramo en la barrita

struct RevisarMomentVista: View {
    typealias M = MomentsReglas
    typealias G = CamaraGiroReglas
    let rolloId: UUID
    let moment: MomentPorRevisar
    let listo: () -> Void
    @StateObject private var rep = ReproductorCamara()
    @State private var movimiento: [Double] = []
    @State private var duracion: Double = M.segundos
    @State private var tramo = M.tramoCentral(duracion: M.segundos)
    @State private var plan: M.Plan?
    @State private var armado: MomentArmado.Armado?
    /// La luz de cada cuadro de la toma (para el Moment sin parpadeo) y la tira de cuadros chicos (para el tiempo detenido).
    @State private var luces: MomentoImagen.Luces?
    /// La luz de la toma (CineReglas): con ella el Look Cine se adapta solo, y va con el Moment al rollo.
    @State private var medida: CamaraReglas.MedidaLuz?
    @State private var tira: [CGImage] = []
    /// Entre soltar el tramo y que el Moment nuevo esté puesto: el cuadro quieto se queda encima.
    @State private var armando = false
    /// Cada armado cuenta una vuelta: si el dedo soltó dos veces seguidas, solo cuenta el último.
    @State private var vuelta = 0
    @State private var guardando = false
    @State private var falla: String?
    @State private var tramoAlTocar: Double?
    /// El tiempo detenido bajo el dedo (MomentsReglas.cuadroQuieto): la toma queda quieta y Los 4 salen de la isla a sostener
    /// el tramo; al soltar vuelven a su casa y el Moment arranca en lento (Juan, 15-dic-2026: «que se sienta mágico»).
    @State private var detenido = false
    @State private var los4Salen: Date?
    @State private var los4Vuelven: Date?
    @State private var los4Desde: [LosCuatroIslaReglas.P] = []
    /// Dónde está la barrita y dónde empieza lo que no tapa iOS (puntos de la pantalla), para el viaje de Los 4.
    @State private var barritaEnPantalla: CGRect = .zero
    @State private var arriba: Double = 0
    /// Escoger el Moment, mágico (Moments v3, T4): lo que hace Alma desde la isla (su línea y su brillo, MomentsReglas), el
    /// polvo dorado sobre el cuadro detenido (desde que el dedo toma el tramo; al soltar gira y se va) y lo que el dedo lleva
    /// (los tics de la mano y los relojes cortos).
    @State private var faseAlma: M.FaseAlma = .reposo
    @State private var brilloAlma = 0.0
    @State private var polvoDesde: Date?
    @State private var polvoSoltado: Date?
    @State private var dedo = DedoEnTramo()
    @Environment(\.accessibilityReduceMotion) private var sinMovimiento

    var body: some View {
        VStack(spacing: 16) {
            HStack {
                Button { descartar() } label: {
                    Text("Otra vez").font(EstiloCamara.texto(15, .semibold)).foregroundStyle(EstiloCamara.tinta)
                        .padding(.horizontal, 16).frame(minHeight: 44).background(Capsule().fill(EstiloCamara.boton))
                }
                .buttonStyle(.plain)
                .disabled(guardando)
                Spacer()
                Text("MOMENT").font(EstiloCamara.mono(14)).foregroundStyle(EstiloCamara.tinta)
                Spacer()
                Color.clear.frame(width: 90, height: 1)
            }
            .padding(.horizontal, 16).padding(.top, 8)

            ZStack {
                RoundedRectangle(cornerRadius: 22, style: .continuous).fill(EstiloCamara.cuerpo)
                ZStack {
                    CapaVideo(player: rep.player, llenar: false, alCambiarListo: { rep.capaLista($0) })
                    // El cuadro quieto encima: mientras el dedo tiene el tiempo y hasta que el Moment nuevo tiene su primer
                    // cuadro listo (así nunca se ve el negro del cambio de video).
                    if let c = cuadroEncima {
                        Image(decorative: c, scale: 1).resizable().scaledToFit()
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .allowsHitTesting(false)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous)).padding(6)
                .saturation(detenido ? M.colorDetenido : 1)
                .scaleEffect(detenido && !sinMovimiento ? 0.97 : 1)
                .animation(.easeOut(duration: M.vuelveElTiempo), value: detenido)
                // El polvo dorado, quieto sobre el cuadro detenido; al soltar gira y se va. Va encima del color apagado (el
                // polvo no se apaga) y solo en la pantalla: no es parte del Moment.
                .overlay {
                    if let d = polvoDesde {
                        PolvoDelMoment(desde: d, soltado: polvoSoltado, proporcion: proporcionImagen)
                            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous)).padding(6)
                            .id(d)
                    }
                }
                if plan == nil || (!rep.cuadroListo && cuadroEncima == nil && !detenido) { ProgressView().tint(EstiloCamara.ambar) }
            }
            .frame(maxHeight: .infinity)
            .padding(.horizontal, 12)

            VStack(alignment: .leading, spacing: 8) {
                Text(detalle).font(EstiloCamara.mono(11)).foregroundStyle(EstiloCamara.gris)
                barrita.frame(height: 56)
                    .background(GeometryReader { g in
                        Color.clear
                            .onAppear { barritaEnPantalla = g.frame(in: .global) }
                            .onChange(of: g.frame(in: .global)) { _, r in barritaEnPantalla = r }
                    })
                Text(detenido ? "El tiempo se detiene… suelta y se ve en lento." : "Arrastra el tramo ámbar: eso es tu Moment, en lento.")
                    .font(EstiloCamara.texto(13)).foregroundStyle(detenido ? EstiloCamara.ambar : EstiloCamara.gris)
                if let falla { Text(falla).font(EstiloCamara.texto(13, .semibold)).foregroundStyle(EstiloCamara.rojo) }
            }
            .padding(.horizontal, 18)

            BotonPrincipalCamara(titulo: guardando ? "Guardando…" : "Guardar Moment", icono: "film", activo: plan != nil && !guardando) { guardar() }
                .padding(.horizontal, 18).padding(.bottom, PuertasAClubs.abierta == nil ? 10 : 0)
            // Clubs T5: «Compartir en un grupo», solo si la app tiene la Puerta a Clubs (MomentoEscoger.swift).
            CompartirEnUnGrupo(activo: plan != nil && !guardando) { guardar(enGrupo: $0) }
                .padding(.horizontal, 18).padding(.bottom, 10)
        }
        .background(GeometryReader { g in
            Color.clear
                .onAppear { arriba = Double(g.frame(in: .global).minY) }
                .onChange(of: g.frame(in: .global).minY) { _, y in arriba = Double(y) }
        })
        .overlay { los4.ignoresSafeArea().allowsHitTesting(false) }
        // Alma interviene desde la isla (una sola roca: la de AlmaEnIslaVista), encima de Los 4: ellos salen de debajo de la
        // isla y vuelven a ella.
        .overlay { AlmaEnRevisionMoment(fase: faseAlma, brillo: brilloAlma) }
        .statusBarHidden(AlmaEnRevisionMoment.ocultaHora)
        .background(EstiloCamara.negro.ignoresSafeArea())
        .preferredColorScheme(.dark)
        .interactiveDismissDisabled(true)
        .task {
            let m = await MomentArmado.medir(moment)
            luces = m.luces
            medida = m.medida
            duracion = m.duracion
            movimiento = m.movimiento
            tramo = m.tramo
            await rearmar()
            // La tira del tiempo detenido, después del primer lento (no lo atrasa).
            tira = await MomentoImagen.tira(moment.url, duracion: duracion)
        }
        .onAppear { MomentsGuardado.shared.revisando(moment.id) }
        .onDisappear {
            rep.pause()
            dedo.parar()
            // Se cerró sin escoger ni descartar (la Cámara se fue): se guarda solo (MomentsGuardado).
            MomentsGuardado.shared.soltar(moment.id)
        }
    }

    private var detalle: String {
        guard let p = plan else { return "MIDIENDO EL MOVIMIENTO…" }
        let fps = Int(moment.fps.rounded())
        var t: String = fps > 0 ? "\(fps) CUADROS/S · " : ""
        t += "LENTO ×\(Int(p.factor.rounded())) · DURA "
        t += CamaraReglas.segundos(p.duracionFinal).uppercased()
        return t
    }

    /// Lo grabado: la tira de cuadros de la toma (o, mientras llega, el movimiento en rayitas), la ventana ámbar del tramo lento
    /// (se arrastra entera: eso es lo que se ve, 5 s en cámara lenta) y la marca que corre.
    private var barrita: some View {
        GeometryReader { g in
            let w = max(1, g.size.width), h = CGFloat(G.medida(Double(g.size.height)))
            let d = max(0.01, duracion)
            let x0 = CGFloat(tramo.inicio / d) * w, x1 = CGFloat(tramo.fin / d) * w
            let tope = max(0.02, movimiento.max() ?? 0.02)
            let n = M.cuantasMiniaturas(ancho: Double(w))
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 10).fill(EstiloCamara.boton)
                if tira.isEmpty {
                    // Mientras llega la tira de cuadros: el movimiento en rayitas.
                    HStack(alignment: .bottom, spacing: 1) {
                        ForEach(Array(movimiento.enumerated()), id: \.offset) { _, v in
                            Capsule().fill(EstiloCamara.gris.opacity(0.45)).frame(height: max(2, CGFloat(v / tope) * (h - 16)))
                        }
                    }
                    .frame(width: max(1, w - 4), height: max(0, h - 8), alignment: .bottom)
                    .padding(.horizontal, 2)
                } else {
                    // Elegir el tramo: la tira de cuadros de la toma (MomentsReglas.tiemposMiniaturas, de la misma tira chica del
                    // tiempo detenido) y, fuera de la ventana ámbar, más oscuro.
                    HStack(spacing: 0) {
                        ForEach(Array(M.tiemposMiniaturas(cuantas: n, duracion: d).enumerated()), id: \.offset) { _, t in
                            if let i = M.cuadroDeTira(t, cuantos: tira.count) {
                                Image(decorative: tira[i], scale: 1).resizable().scaledToFill()
                                    .frame(width: w / CGFloat(max(1, n)), height: h).clipped()
                            }
                        }
                    }
                    .frame(width: w, height: h, alignment: .leading)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                    .allowsHitTesting(false)
                    Rectangle().fill(Color.black.opacity(0.5)).frame(width: max(0, x0), height: h).allowsHitTesting(false)
                    Rectangle().fill(Color.black.opacity(0.5)).frame(width: max(0, w - x1), height: h).offset(x: x1).allowsHitTesting(false)
                }
                RoundedRectangle(cornerRadius: 8).fill(EstiloCamara.ambar.opacity(tira.isEmpty ? 0.3 : 0.08))
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(EstiloCamara.ambar, lineWidth: 2.5))
                    .overlay(Text("LENTO").font(EstiloCamara.mono(10)).foregroundStyle(EstiloCamara.ambar))
                    .frame(width: max(18, x1 - x0), height: h)
                    .offset(x: x0)
                    .gesture(
                        DragGesture(minimumDistance: 0)
                            .onChanged { v in
                                let ini = tramoAlTocar ?? tramo.inicio
                                if tramoAlTocar == nil { tramoAlTocar = ini; detener() }
                                // La toma queda quieta en el cuadro que el dedo tiene (cuadroEncima, de la tira): sin buscar
                                // en el archivo de 240, que no alcanza a decodificar y hacía saltar la imagen.
                                tramo = M.moverTramo(inicio: ini + Double(v.translation.width / w) * d, largo: tramo.largo, duracion: d)
                                dedoMovio()
                            }
                            .onEnded { _ in
                                tramoAlTocar = nil
                                soltar()
                            }
                    )
                    .accessibilityElement()
                    .accessibilityLabel("Tramo lento")
                    .accessibilityValue("de " + CamaraReglas.segundos(tramo.inicio) + " a " + CamaraReglas.segundos(tramo.fin))
                    .accessibilityAdjustableAction { dir in
                        switch dir {
                        case .increment: tramo = M.moverTramo(inicio: tramo.inicio + 0.25, largo: tramo.largo, duracion: d)
                        case .decrement: tramo = M.moverTramo(inicio: tramo.inicio - 0.25, largo: tramo.largo, duracion: d)
                        default: break
                        }
                        Task { await rearmar() }
                    }
                if let p = plan {
                    let x = CGFloat(M.tiempoGrabado(enFinal: rep.tiempo, p) / d) * w
                    Rectangle().fill(EstiloCamara.crema).frame(width: 2, height: h + 6).offset(x: min(w - 2, max(0, x)))
                        .allowsHitTesting(false)
                }
            }
        }
    }

    // MARK: El tiempo detenido y Los 4

    /// El cuadro quieto que va encima del video, de la tira (nil si no hace falta o la tira no está todavía).
    private var cuadroEncima: CGImage? {
        guard detenido || armando || (armado != nil && !rep.cuadroListo) else { return nil }
        guard let i = M.cuadroDeTira(M.cuadroQuieto(tramo), cuantos: tira.count) else { return nil }
        return tira[i]
    }

    /// El dedo toma el tramo: el tiempo se detiene (el cuadro quieto de la tira encima; no se cambia de video ni se busca en
    /// el archivo) y Los 4 salen de la isla.
    private func detener() {
        UIImpactFeedbackGenerator(style: .soft).impactOccurred()
        rep.pause()
        detenido = true
        los4Vuelven = nil
        los4Salen = Date()
        // Alma, desde la isla, dice que el tiempo se detiene; el polvo dorado queda quieto sobre el cuadro.
        dedo.tomar(tramo.inicio)
        faseAlma = .detenido
        brilloAlma = M.brilloAlma(.detenido)
        polvoSoltado = nil
        polvoDesde = Date()
    }

    /// El dedo movió el tramo: un tic en la mano por cada décima de segundo que cruza (como una perilla) y el brillo de Alma
    /// sube con lo rápido que va; si el dedo se queda quieto, vuelve a su base.
    private func dedoMovio() {
        let velocidad = dedo.mover(a: tramo.inicio)
        brilloAlma = M.brilloAlma(.detenido, velocidad: velocidad)
        dedo.luego("brillo", M.brilloCalma) { brilloAlma = M.brilloAlma(faseAlma == .detenido ? .detenido : .reposo) }
    }

    /// El dedo suelta: el Moment se arma con el tramo nuevo y arranca justo en el lento; Los 4 vuelven a la isla.
    private func soltar() {
        UIImpactFeedbackGenerator(style: .rigid).impactOccurred(intensity: 0.7)
        los4Desde = (0 ..< LosCuatroIslaReglas.cuantos).map { puestoLos4($0) }
        los4Salen = nil
        los4Vuelven = Date()
        armando = true
        detenido = false
        // Alma dice «Mira…» con un destello corto y vuelve al reposo; el polvo gira, se va y su capa se quita (sin reloj).
        dedo.soltar()
        faseAlma = .soltado
        brilloAlma = M.brilloAlma(.soltado)
        polvoSoltado = Date()
        dedo.luego("brillo", M.brilloCalma * 2) { brilloAlma = M.brilloAlma(faseAlma == .detenido ? .detenido : .reposo) }
        dedo.luego("mira", M.miraDura) { if faseAlma == .soltado { faseAlma = .reposo } }
        dedo.luego("polvo", PolvoDelMoment.dura(reducir: sinMovimiento)) { if !detenido { polvoDesde = nil; polvoSoltado = nil } }
        Task { await rearmar(enElLento: true) }
    }

    /// La imagen del Moment, ancho entre alto (de la tira; nil si todavía no está): el polvo se centra en ella.
    private var proporcionImagen: CGFloat? {
        tira.first.map { CGFloat($0.width) / CGFloat(max(1, $0.height)) }
    }


    /// Su puesto de trabajo: los 4 juntos en fila sobre el centro del tramo ámbar (en puntos de la pantalla), un poco por
    /// fuera; nunca 2 y 2 en sus esquinas (Hub Decisión 062: «no me gusta que estén 2 de un lado y 2 del otro»).
    private func puestoLos4(_ i: Int) -> LosCuatroIslaReglas.P {
        let r = barritaEnPantalla, d = max(0.01, duracion)
        let x0 = Double(r.minX) + tramo.inicio / d * Double(r.width), x1 = Double(r.minX) + tramo.fin / d * Double(r.width)
        return .init((x0 + x1) / 2 + (Double(i) - 1.5) * LosCuatroIslaReglas.Num.arribaPaso, Double(r.minY) - 6)
    }

    /// Los 4 sostienen el tramo mientras el dedo lo mueve (salen de la isla y lo siguen) y vuelven a casa al soltar. Con
    /// «reducir movimiento» llegan sin viajar.
    private var los4: some View {
        let activo = los4Salen != nil || los4Vuelven != nil
        return TimelineView(.animation(minimumInterval: 1.0 / 60, paused: !activo)) { ctx in
            Canvas { gc, size in
                let l = LosCuatroIslaReglas.lugar(ancho: Double(size.width), alto: Double(size.height), arriba: arriba)
                if let s = los4Salen {
                    let t = sinMovimiento ? 99 : ctx.date.timeIntervalSince(s)
                    for i in 0 ..< LosCuatroIslaReglas.cuantos {
                        let pose = LosCuatroIslaReglas.salir(i, l, a: puestoLos4(i), t: t)
                        // Ya en su puesto, laten despacio: están sosteniendo el tiempo.
                        let lat = pose.u >= 1 && !sinMovimiento ? 0.18 * (1 + sin(t * 4 + Double(i))) / 2 : 0
                        LosCuatroIsla.punto(&gc, i, pose, latido: lat, t: t, quieto: sinMovimiento)
                    }
                } else if let v = los4Vuelven, los4Desde.count == LosCuatroIslaReglas.cuantos {
                    let t = sinMovimiento ? 99 : ctx.date.timeIntervalSince(v)
                    if t < LosCuatroIslaReglas.total(LosCuatroIslaReglas.Num.vuelve) {
                        for i in 0 ..< LosCuatroIslaReglas.cuantos {
                            LosCuatroIsla.punto(&gc, i, LosCuatroIslaReglas.volver(i, l, desde: los4Desde[i], t: t), t: t, quieto: sinMovimiento)
                        }
                    }
                }
            }
        }
        .onChange(of: los4Vuelven) { _, v in
            // Ya en casa: el reloj de la animación se apaga.
            guard v != nil else { return }
            let espera = sinMovimiento ? 0.05 : LosCuatroIslaReglas.total(LosCuatroIslaReglas.Num.vuelve) + 0.05
            DispatchQueue.main.asyncAfter(deadline: .now() + espera) { if los4Vuelven == v { los4Vuelven = nil } }
        }
    }

    /// El look del rollo con la luz de esta toma: lo mismo que se verá en el rollo.
    private var revelado: ReveladoCamara.Plan {
        let r = RollosCamara.shared.rollo(rolloId)
        return ReveladoCamara.plan(look: r?.look ?? .cine, retoque: r?.retoque, medida: medida, neutro: true)
    }

    /// Arma el Moment con el tramo de ahora y lo pone en bucle (solo el lento). El cuadro quieto queda encima hasta que el
    /// Moment nuevo tiene su primer cuadro listo.
    @MainActor
    private func rearmar(enElLento: Bool = false) async {
        vuelta += 1
        let mia = vuelta
        do {
            let a = try await MomentArmado.armar(moment.url, tramo: tramo, fps: moment.fps, luces: luces, revelado: revelado, toma: moment.toma, hasta: moment.corte)
            // El dedo volvió a tomar el tramo mientras se armaba (al soltar se arma otra vez con el nuevo), o ya hay otro
            // armado en camino: este no se pone.
            guard mia == vuelta, !detenido else { return }
            armado = a
            plan = a.plan
            tramo = a.plan.tramo
            rep.poner(a.item(), desde: enElLento ? M.arranqueAlSoltar(a.plan) : 0, mudo: true)
            rep.play()
            falla = nil
        } catch {
            guard mia == vuelta else { return }
            falla = "No se pudo armar el Moment."
        }
        armando = false
    }

    /// Con `enGrupo` (Clubs T5, la Puerta a Clubs), Clubs copia el Moment a tu circulito del grupo antes de que el rollo lo
    /// mueva; el Moment se guarda en el rollo igual que siempre.
    private func guardar(enGrupo puerta: PuertaAClubs? = nil) {
        guard let a = armado, !guardando else { return }
        guardando = true
        rep.pause()
        MomentsGuardado.shared.empiezaAGuardar(moment.id)
        Task { @MainActor in
            do {
                // Al rollo va sin color encima: el look es una receta que se puede cambiar después.
                let u = try await MomentArmado.exportar(a.sinColor)
                if let puerta {
                    // Al grupo va como se ve, con su look puesto.
                    do {
                        let uConLook = try await MomentArmado.exportar(a, paraMandar: true)
                        defer { try? FileManager.default.removeItem(at: uConLook) }
                        _ = try puerta.compartir(moment: uConLook, titulo: nil)
                    } catch {
                        try? FileManager.default.removeItem(at: u)
                        MomentsGuardado.shared.noSeGuardo(moment.id)
                        guardando = false
                        falla = "No se pudo compartir en el grupo. Prueba otra vez."
                        return
                    }
                    UINotificationFeedbackGenerator().notificationOccurred(.success)
                }
                try await MomentArmado.alRollo(u, a, de: moment, duracion: duracion, medida: medida, rolloId: rolloId)
                // Ya está en su rollo: de aquí va solo a Fotos, sin que nadie espere.
                MomentsGuardado.shared.yaEnElRollo(moment)
                listo()
            } catch {
                MomentsGuardado.shared.noSeGuardo(moment.id)
                guardando = false
                falla = "No se pudo guardar el Moment. Prueba otra vez."
            }
        }
    }

    private func descartar() {
        rep.pause()
        MomentsGuardado.shared.descartar(moment)
        listo()
    }
}
