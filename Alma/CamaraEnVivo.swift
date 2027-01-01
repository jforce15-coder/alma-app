import AVFoundation
import AVKit
import ImageIO
import SwiftUI
import UIKit

/// La Cámara de Alma, rebanada 2: la cámara en vivo con Moments (Juan, 13-dic-2026; lógica pura en MomentsReglas.swift). Es
/// lo primero que se ve al tocar Cámara (Juan, 14-dic-2026; CamaraVista.swift), con un rollo nuevo; el chip de arriba deja
/// seguir un rollo anterior. Cada foto, video o Moment entra como toma al rollo abierto, igual que las importadas
/// (RollosCamara.agregar): carpeta privada de la app, fuera del respaldo de iCloud, sin red.
///   · Girar el teléfono no la cierra (Juan, 14-dic-2026; CamaraGiroReglas.swift): la imagen en vivo es UNA sola vista mientras
///     la cámara vive (`previa`); al cambiar de acomodo solo cambia de lugar, y el coordinador de giro se rehace solo si
///     cambia el lente. Lo de UIKit se suelta en el hilo principal.
///   · Acomodo (tinta, banco «Cámara de Alma»): en vertical, B · Perillas al pulgar (las perillas abajo, junto al botón); en
///     horizontal, A · Placa clásica (las perillas arriba en las esquinas, el botón a la derecha). En los dos, Foto · Video ·
///     Moments en palabras arriba, el botón grande al centro y la perilla del Look. Cara de cámara clásica: negro mate, ámbar y
///     diales (EstiloCamara).
///   · Foto y Video, C · Imagen (Juan, 24-dic-2026; ControlesPro.swift): la imagen es el control. Deslizar cambia el control
///     elegido, hacia arriba da luz, un toque enfoca y dos dedos acercan. Todo abre en automático.
///   · Zoom en Moments: deslizar el dedo arriba y abajo sobre la imagen acerca y aleja, también mientras graba; marcas ×0,5 · ×1 · ×2
///     (×0,5 con el gran angular, si el teléfono lo tiene). Un toquecito en la mano al pasar por una marca.
///   · Moment: mantener el Obturador de goma (ObturadorMoment.swift) o un botón de volumen graba hasta 5 s a la mayor velocidad
///     de cuadros que dé la cámara (hasta 240); soltar para y apretar más fuerte deja el Marcador del Moment (ObturadorReglas).
///     Después se revisa y se guarda solo el tramo en cámara lenta, sin parpadeo (MomentoArmado.swift: el armado, la revisión
///     con la barrita y «Guardar Moment»).
///   · Efectos al grabar (Moments v3, T3): mientras se graba un Moment, la onda que sale del obturador, lo cálido detrás de ella
///     y el polvo dorado son una capa encima de la vista (MomentoEfectos.swift, que nunca llega al archivo), y el sonido de
///     tiempo detenido va por MomentoSonido.swift (aquí no se toca el audio).
///   · Sin micrófono: el video de la Cámara va sin sonido salvo la voz encima (CamaraReglas), así que la cámara no graba audio y
///     no toca la sesión de audio. Su sesión de cámara es propia (la de CamaraSeguimiento es la frontal mínima de «Alma te
///     sigue», que no graba y no se toca): si iOS le da la cámara a otra, aquí se avisa.
///   · El Look de la perilla es el del rollo (el mismo que se elige al cerrarlo); en vivo se ve aproximado y se pone de verdad
///     al armar el video.
///   · Noche al instante (Moments v3, T7; Juan, 16-dic-2026: «de noche con poca luz adaptarse inmediatamente»): en Moments se
///     mira el ISO y la exposición (KVO) y, si la cámara llega a su tope, baja de 240 a 120 cuadros y luego a 60 sin rehacer
///     la sesión (MomentoImagenReglas.divisorParaLuz); con luz vuelve a 240. Nunca mientras graba. El Moment se lleva el zoom
///     y la luz con que se grabó (MomentoImagenReglas.Toma) para su imagen propia al armarlo.
///   · Moments te dice qué grabar (Moments v3, T6; Juan, 16-dic-2026: «Alma se va a la Island bar y desde ahí da sus
///     recomendaciones», como el Modo creador): en Moments la sesión lleva además una salida de cuadros. Alma mira 2 por
///     segundo y ninguno mientras se graba (MomentsConsejo.swift, MomentsConsejoReglas.tocaMirar); los cuadros se miran en el
///     teléfono y se sueltan. El consejo sale en la isla, encima de la Cámara (MomentsConsejoIsla), y lo que Alma reconoce
///     se marca en la imagen (MomentsMarcas, rebanada 2; Juan, 17-dic-2026).
final class CamaraEnVivo: NSObject, ObservableObject, AVCapturePhotoCaptureDelegate, AVCaptureFileOutputRecordingDelegate,
                          AVCaptureVideoDataOutputSampleBufferDelegate {
    typealias M = MomentsReglas
    typealias G = CamaraGiroReglas
    typealias O = ObturadorReglas

    /// Lo que la cámara acaba de hacer (archivos en la carpeta temporal; la vista los pasa al rollo).
    enum Hecho {
        /// `raw`: el original para editar a fondo, si el formato está en RAW.
        case foto(URL, raw: URL?)
        case video(URL)
        /// `toma`: el zoom y la luz con que se grabó (T7). `marca`: el segundo del Marcador del Moment dentro de la toma
        /// (ObturadorReglas), si se apretó más fuerte. `corte`: hasta dónde sirve la toma (donde se soltó el obturador,
        /// ObturadorReglas.Sostener.Fin), aunque la cámara haya parado tarde.
        case moment(URL, fps: Double, toma: MomentoImagenReglas.Toma, marca: Double?, corte: Double?)
    }

    @Published private(set) var permiso: Bool? = CamaraEnVivo.leerPermiso()
    /// La cámara quedó lista: un apretón que llegó mientras abría (ObturadorReglas.Pendiente) se cumple ahora.
    @Published private(set) var lista = false { didSet { if lista && !oldValue { cumplirPendiente() } } }
    @Published private(set) var tipo: M.Tipo = M.tipoDeFabrica
    /// El tipo con que abre la cámara la próxima vez (alma://camara?tipo=moments, el control «Moment» del Centro de control,
    /// ControlesReglas): la vista lo toma una vez al aparecer (o al volver a pedirse con la cámara ya abierta).
    static var tipoAlAbrir: M.Tipo?
    /// Cuándo se pidió grabar un Moment al abrir (Camino › Capture a moment, Juan 22-dic-2026: el atajo «Grabar un Moment»,
    /// AccionRapida.swift, y alma://camara?tipo=moments&grabar=1): la vista lo toma una vez y, al quedar lista la cámara,
    /// graba como un toque (5 s solos). Si tarda más de AccionRapidaReglas.grabarHasta, no graba sola.
    static var grabarAlAbrir: Date?
    /// Al empezar a grabar Alma calla y deja de mirar (T6); al terminar puede volver.
    @Published private(set) var grabando = false { didSet { if grabando != oldValue { consejo.grabando(grabando) } } willSet { pro.grabando = newValue } }
    @Published private(set) var desde: Date?
    @Published private(set) var zoomVisible: Double = 1
    @Published private(set) var marcas: [Double] = [1, 2]
    /// Los cuadros por segundo con los que graba un Moment en este teléfono (0 mientras no se sabe).
    @Published private(set) var fpsMoment: Double = 0
    /// Entre cuánto se partieron los cuadros por la poca luz (1 = el tope del formato; 2 o 4 = poca luz).
    @Published private(set) var divisorLuz = 1
    /// Luces de noche que laten (Juan, 18-dic-2026: «el flickering en las luces en la noche»): Moments bajó a 120 cuadros con
    /// la obturación fija en 1/120 s (MomentoImagenReglas.Antiparpadeo). La leyenda dice «SIN PARPADEO».
    @Published private(set) var antiparpadeo = false
    /// El histograma del brillo para las Guías de cámara (GuiasCamaraReglas.histograma), 4 veces por segundo, solo en Moments
    /// con el histograma encendido y sin grabar. Vacío si no hay.
    @Published private(set) var histogramaVivo: [Double] = []
    /// Lo que se mide en cada cuadro de Moments (el parpadeo, el histograma y la Guía de la toma), en la cola de los cuadros.
    let medidor = MedidorCuadros()
    /// La Guía de la toma (Juan, 18-dic-2026: eligió B · Guía con flecha): lo que dibuja GuiaTomaVista, 4 veces por segundo.
    let guiaToma = GuiaTomaVivo()
    /// Los controles profesionales (ControlesPro.swift): lo que está a mano. Vacío, la cámara de siempre.
    let pro = MandosCamara()
    @Published var aviso: String?
    /// El aviso se puede tocar para volver a pedir la cámara.
    @Published private(set) var tocaReintentar = false
    /// El Turno de la cámara: la seña de esta Cámara, si está abierta y cómo va la recuperación (en el hilo principal).
    private let sena = UUID()
    private var abierta = false, volverAlFrente = false, recuperando = false
    private var motivoPausa = TurnoCamaraReglas.Motivo.otro
    private var intento = 0, ronda = 0
    var alTerminar: ((Hecho) -> Void)?

    let sesion = AVCaptureSession()
    private let cola = DispatchQueue(label: "alma.camara.envivo", qos: .userInitiated)
    private let salidaFoto = AVCapturePhotoOutput()
    private let salidaVideo = AVCaptureMovieFileOutput()
    /// Moments te dice qué grabar (T6): lo que Alma aconseja desde la isla y la salida de cuadros con que mira (solo en
    /// Moments). Si la cámara falla con esa salida puesta, se quita y no vuelve: grabar el Moment va primero.
    let consejo = MomentsConsejo()
    /// El cuadro para los colores de la ola de partículas del Moment (MomentoEfectos): solo mientras hay efecto.
    let cuadroOla = CuadroOla()
    private let salidaCuadros = AVCaptureVideoDataOutput()
    private let colaCuadros = DispatchQueue(label: "alma.camara.consejo", qos: .utility)
    private var cuadrosNegados = false   // en la cola
    private var rawNegado = false, proResNegado = false   // en la cola: este teléfono dijo que no; ya no se ofrece
    private var tirando = false          // en la cola: la toma que se cierra no se guarda, o la Cámara se va: se corta ya

    // En la cola.
    private var configurada = false
    private var entrada: AVCaptureDeviceInput?
    private var trasera: AVCaptureDevice?
    private var granAngular: AVCaptureDevice?
    private var tipoGrabando: M.Tipo = .video
    private var fpsGrabando = 30.0
    private var tomaGrabando = MomentoImagenReglas.Toma()
    // Noche al instante (en la cola): el formato de Moments (su tope, su mínimo y la duración de cuadro de cada extremo), el
    // divisor de ahora, cuándo cambió y la observación del ISO y la exposición.
    private var tipoAplicado: M.Tipo = .foto
    private var grabandoEnCola = false
    private var luzTope = 0.0, luzMinimo = 0.0, luzDivisor = 1
    private var luzDuracionTope: CMTime = .invalid, luzDuracionMax: CMTime = .invalid
    private var luzCambio = Date.distantPast, luzRevisada = Date.distantPast
    private var observaLuz: [NSKeyValueObservation] = []
    // Los controles profesionales, en la cola: lo que está a mano, con qué se armó la cámara y el que sigue a la luz.
    private var mano: MandosCamara.R.Mano = [:]
    private var armadoCon: ArmadoPro?
    private var observaPro: NSKeyValueObservation?
    private var proRevisado = Date.distantPast
    /// Los RAW que esperan a su foto lista para ver (la cámara los entrega por separado).
    private var fotosRaw: [Int64: (foto: URL?, raw: URL?)] = [:]
    /// La parada (en la cola; ObturadorReglas.Parada): se pidió grabar, la cámara avisó que empezó de verdad y si ya
    /// soltaron. El «para» se manda cuando la cámara de verdad graba, nunca antes (antes se perdía: «siguió contando»).
    private var parada = O.Parada()
    /// El antiparpadeo de captura (en la cola): si está puesto y si la obturación quedó fija en 1/120.
    private var antiparpadeoEstado = MomentoImagenReglas.Antiparpadeo()
    private var obturacionFija = false

    // En el hilo principal: el Marcador del Moment, cuándo empezó de verdad la toma y si se tira (toque corto en Video no
    // aplica; en Moments lo dice `sostener`).
    private var marcaEn: Date?
    private var empezoEn: Date?
    private var tirarToma = false
    /// El Moment sostenido (ObturadorReglas.Sostener), con una sola puerta de salida: soltar, cancelar, perder el dedo, cerrar
    /// la Cámara o irse la app cortan por `salir`. La pantalla cuenta con él (deja de contar al soltar).
    @Published private(set) var sostener = O.Sostener()
    /// Cómo terminó el último Moment (para el golpe firme si llegó a los 5 s con el dedo encima).
    private(set) var ultimoFin: O.Sostener.Fin?
    /// Cada Moment cuenta una vuelta (la vigilancia de la parada solo mira la suya).
    private var vueltaMoment = 0
    /// Un apretón que llegó con la cámara todavía abriendo: no se pierde (ObturadorReglas.Pendiente).
    private var pendiente = O.Pendiente()
    /// La vista: un Moment empezó solo (el apretón pendiente se cumplió al quedar lista la cámara).
    var alEmpezarSolo: (() -> Void)?

    // En el hilo principal: el zoom (factor del dispositivo), la imagen en vivo y su giro.
    private(set) var zoomDispositivo = 1.0
    private var base = 1.0, zMin = 1.0, zMax = 1.0
    private var dispositivo: AVCaptureDevice?
    private var vistaPrevia: VistaPreviaCamara?
    private var giro: AVCaptureDevice.RotationCoordinator?
    private var observaGiro: NSKeyValueObservation?
    private var avisos: [NSObjectProtocol] = []
    private let tic = UISelectionFeedbackGenerator()

    override init() {
        super.init()
        sesion.automaticallyConfiguresApplicationAudioSession = false   // sin micrófono: la sesión de audio no se toca
        salidaCuadros.alwaysDiscardsLateVideoFrames = true   // Alma mira 2 cuadros por segundo: los que llegan tarde se sueltan
        salidaCuadros.setSampleBufferDelegate(self, queue: colaCuadros)
        medidor.alHistograma = { [weak self] h in DispatchQueue.main.async { self?.histogramaVivo = h } }
        medidor.alToma = { [weak self] l, imagen in
            let ahora = ProcessInfo.processInfo.systemUptime
            DispatchQueue.main.async {
                guard let self else { return }
                // Tercios y primer plano usan las cajas de MomentsMarcas (personas, animales, lo que resalta): sin Vision nuevo.
                // Viven en la misma imagen girada que la rejilla de luz; sin marcas, la lista llega vacía y solo guía la luz.
                // Con algo elegido (ElegirSujeto), solo eso.
                let sujeto = self.consejo.marcas.sujeto.pintura.elegido.flatMap { $0.que == .uno ? [$0.caja] : nil } ?? self.consejo.marcas.pintura.marcas.map(\.caja)
                self.guiaToma.recibir(l, sujeto: sujeto, imagen: imagen, ahora: ahora)
            }
        }
        pro.leer = { [weak self] in self?.dispositivo.map(LenteManual.leer) ?? MandosCamara.Lecturas() }
        pro.alCambiar = { [weak self] in self?.ponerPro() }
        // Lo que la persona elige grabar (ElegirSujeto): el enfoque y la luz van ahí, y sus tomas las lleva la Guía de movimiento.
        consejo.marcas.sujeto.enfocar = { [weak self] p in self?.enfocarEn(p, sigue: true) }
        consejo.marcas.sujeto.lleva = { [weak self] m, alGrabar in self?.guiaToma.movimiento.elegir(m, alGrabar: alGrabar) }
        let nc = NotificationCenter.default
        // Cambió la escena después de tocar para enfocar: el enfoque vuelve a seguir solo.
        avisos.append(nc.addObserver(forName: AVCaptureDevice.subjectAreaDidChangeNotification, object: nil, queue: .main) { [weak self] n in
            guard let self, let d = n.object as? AVCaptureDevice, d.uniqueID == self.dispositivo?.uniqueID else { return }
            self.enfocarEn(nil)
        })
        avisos.append(nc.addObserver(forName: AVCaptureSession.wasInterruptedNotification, object: sesion, queue: .main) { [weak self] n in
            self?.pausada(TurnoCamaraReglas.Motivo(n.userInfo?[AVCaptureSessionInterruptionReasonKey] as? Int))
            self?.guiaToma.reiniciar()   // sin cuadros no llegan lecturas: la guía no se queda quieta sobre la imagen pausada
            self?.salir(nil, por: .appSeFue)
        })
        avisos.append(nc.addObserver(forName: AVCaptureSession.interruptionEndedNotification, object: sesion, queue: .main) { [weak self] _ in
            self?.volvio()
        })
        avisos.append(nc.addObserver(forName: AVCaptureSession.runtimeErrorNotification, object: sesion, queue: .main) { [weak self] _ in
            guard let self, self.abierta else { return }   // ya cerrada, un error no la vuelve a prender
            self.cola.async {
                self.quitarCuadros()
                if !self.sesion.isRunning { self.sesion.startRunning() }
            }
        })
    }

    deinit {
        avisos.forEach { NotificationCenter.default.removeObserver($0) }
        let s = sesion
        if s.isRunning { DispatchQueue.global(qos: .userInitiated).async { s.stopRunning() } }
        // La cámara puede irse desde su cola (el último que la sostenía era un bloque de la cola): la vista previa, el
        // coordinador de giro y su observación son de UIKit y se sueltan en el hilo principal.
        let o = observaGiro, g = giro, v = vistaPrevia, mia = sena
        DispatchQueue.main.async {
            TurnoCamara.shared.soltar(mia)
            o?.invalidate()
            v?.capa.session = nil
            withExtendedLifetime(g) {}
        }
    }

    static func leerPermiso() -> Bool? {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized: return true
        case .notDetermined: return nil
        default: return false
        }
    }

    // MARK: - Abrir y cerrar (hilo principal)

    func abrir() {
        abierta = true
        volverAlFrente = false
        permiso = Self.leerPermiso()
        if permiso == nil {
            AVCaptureDevice.requestAccess(for: .video) { ok in
                DispatchQueue.main.async {
                    self.permiso = ok
                    if ok, self.abierta { self.abrir() }   // si ya se cerró, no se prende
                }
            }
            return
        }
        guard permiso == true else { return }
        // Primero la sueltan las demás funciones de Alma (TurnoCamara); si mientras tanto se cerró, no se prende.
        TurnoCamara.shared.tomar(sena) { [weak self] in
            guard let self, self.abierta else { return }
            self.prender()
        }
    }

    private func prender() {
        let t = tipo, z = zoomVisible, m = pro.mano
        cola.async { [weak self] in
            guard let self else { return }
            self.mano = m
            if !self.configurada { self.configurada = self.configurar() }
            guard self.configurada else {
                DispatchQueue.main.async { self.aviso = "Este teléfono no deja usar su cámara trasera." }
                return
            }
            self.aplicar(t, zoom: z)
            if !self.sesion.isRunning { self.sesion.startRunning() }
            DispatchQueue.main.async { self.lista = true }
        }
    }

    /// La pantalla de la cámara está a la vista (CapaMomentsGuardados). Si se cerró mientras grababa, el Moment se guarda solo.
    var enPantalla = true
    /// Cerrada a media grabación, la cámara sigue viva hasta que el archivo quede cerrado: así la toma no se pierde.
    private var hastaCerrarToma: CamaraEnVivo?

    func cerrar() {
        // Cerrar la Cámara corta el Moment sostenido por la misma puerta que soltar.
        salir(nil, por: .vistaSeFue)
        if grabando {
            hastaCerrarToma = self
            DispatchQueue.main.asyncAfter(deadline: .now() + 10) { [weak self] in self?.hastaCerrarToma = nil }
        }
        abierta = false
        volverAlFrente = false
        volvio()
        cola.async { [weak self] in
            guard let self else { return }
            if self.salidaVideo.isRecording { self.salidaVideo.stopRecording() }
            if self.sesion.isRunning { self.sesion.stopRunning() }
            // Con la cámara ya apagada, el turno queda libre (si no se volvió a abrir).
            DispatchQueue.main.async { if !self.abierta { TurnoCamara.shared.soltar(self.sena) } }
        }
    }

    // MARK: - El Turno de la cámara (hilo principal; TurnoCamaraReglas)

    /// Alma se va al fondo: la cámara se apaga de verdad, para que otra app (la del iPhone) la use sin tener que cerrar Alma.
    func alFondo() {
        guard abierta else { return }
        cerrar()
        volverAlFrente = true
    }

    /// Alma vuelve: se prende solo si estaba abierta al irse.
    func alFrente() { if volverAlFrente { abrir() } }

    /// iOS pausó la cámara: se dice por qué y, si sirve insistir, se recupera sola.
    private func pausada(_ m: TurnoCamaraReglas.Motivo) {
        motivoPausa = m
        guard abierta, !recuperando else { return }
        recuperar()
    }

    /// La persona tocó el aviso: otra ronda de intentos.
    func reintentar() {
        intento = 0
        ronda += 1
        recuperar()
    }

    private func recuperar() {
        aviso = TurnoCamaraReglas.aviso(motivoPausa, intento: intento)
        guard let espera = TurnoCamaraReglas.reintentar(motivoPausa, intento: intento) else {
            recuperando = false
            tocaReintentar = TurnoCamaraReglas.sePuedeTocar(motivoPausa)
            return
        }
        recuperando = true
        tocaReintentar = false
        let r = ronda
        DispatchQueue.main.asyncAfter(deadline: .now() + espera) { [weak self] in
            guard let self, self.abierta, r == self.ronda else { return }
            self.intento += 1
            TurnoCamara.shared.tomar(self.sena) { [weak self] in
                guard let self, self.abierta, r == self.ronda else { return }
                self.cola.async { [weak self] in
                    guard let self else { return }
                    if self.sesion.isRunning { self.sesion.stopRunning() }
                    self.sesion.startRunning()
                    let ok = self.sesion.isRunning && !self.sesion.isInterrupted
                    DispatchQueue.main.async {
                        guard self.abierta, r == self.ronda else { return }   // si se cerró, cerrar ya encoló el apagado
                        guard ok, !self.sesion.isInterrupted else { self.recuperar(); return }   // otra pausa mientras tanto cuenta
                        self.recuperando = false
                        self.aviso = nil
                        // La cuenta vuelve a cero solo si aguanta: una pausa enseguida gasta el siguiente intento.
                        DispatchQueue.main.asyncAfter(deadline: .now() + 5) { [weak self] in
                            if let self, r == self.ronda, !self.recuperando { self.intento = 0 }
                        }
                    }
                }
            }
        }
    }

    /// iOS devolvió la cámara (o se cerró): se olvida la pausa y lo que estaba por intentarse.
    private func volvio() {
        ronda += 1
        intento = 0
        recuperando = false
        tocaReintentar = false
        aviso = nil
    }

    /// Foto · Video · Moments (no mientras graba).
    func poner(_ t: M.Tipo) {
        guard !grabando, t != tipo else { return }
        tipo = t
        pro.ponerTipo(t)
        tic.selectionChanged()
        let z = zoomVisible, m = pro.mano
        cola.async { [weak self] in
            guard let self, self.configurada else { return }
            self.mano = m
            self.aplicar(t, zoom: z)
        }
    }

    // MARK: - Los controles profesionales (hilo principal)

    /// Con qué se armó la cámara para los controles a mano. Si cambia (el lente, los cuadros o el formato), se vuelve a armar;
    /// lo demás se pone al vuelo, también grabando.
    private struct ArmadoPro: Equatable {
        var lente: String
        var fps: Double
        var maximo: Bool
    }

    /// Lo que está a mano cambió (o el zoom cayó en otro lente): se le pide al lente.
    private func ponerPro() {
        let m = pro.mano, z = zoomVisible
        cola.async { [weak self] in
            guard let self, self.configurada, let dev = self.entrada?.device else { return }
            let antes = self.mano
            self.mano = m
            let quieto = !self.grabandoEnCola && !self.salidaVideo.isRecording
            if quieto, let a = self.armadoCon, a != self.armarCon(self.tipoAplicado, zoom: z) {
                self.aplicar(self.tipoAplicado, zoom: z)
                return
            }
            guard m != antes, (try? dev.lockForConfiguration()) != nil else { return }
            LenteManual.poner(m, antes: antes, en: dev, tipo: self.tipoAplicado, lectura: LenteManual.leer(dev))
            dev.unlockForConfiguration()
        }
    }

    /// Tocar la imagen: el enfoque y la luz van ahí (nil: vuelven al centro). `p`, en puntos de la vista previa.
    /// `sigue`: es lo elegido para grabar en Moments (ElegirSujeto), que mueve el punto con el sujeto y no lo toca grabando.
    /// Una sola puerta para los dos: lo que está a mano se respeta siempre.
    func enfocarEn(_ p: CGPoint?, sigue: Bool = false) {
        let q = p.flatMap { vistaPrevia?.capa.captureDevicePointConverted(fromLayerPoint: $0) }
        cola.async { [weak self] in
            guard let self, !(sigue && self.grabandoEnCola), let dev = self.entrada?.device else { return }
            LenteManual.enfocar(q, self.mano, en: dev, sigue: sigue, exposicionFija: self.obturacionFija)
        }
    }

    // MARK: - Zoom (hilo principal)

    /// Deslizar sobre la imagen: `inicial` es el zoom (del dispositivo) al tocar y `dy` lo que se movió el dedo.
    func zoomArrastre(desde inicial: Double, dy: Double) {
        let antes = zoomVisible
        formatoPorZoom?.cancel()   // el dedo volvió: el cambio de formato espera a que suelte
        let z = M.zoomArrastre(inicial: inicial, dy: dy, minimo: zMin, maximo: zMax)
        ponerZoom(z, rampa: false)
        if M.marcaCruzada(antes: antes, despues: zoomVisible, marcas: marcas) != nil { tic.selectionChanged() }
    }

    /// Ir a una marca (×0,5 · ×1 · ×2), suave.
    func irAMarca(_ visible: Double) {
        ponerZoom(max(zMin, min(zMax, M.dispositivo(visible, base: base))), rampa: true)
        tic.selectionChanged()
        revisarFormatoPorZoom()
    }

    /// Zoom con calidad (Juan, 18-dic-2026: «mejorar la calidad cuando hacemos zoom»): al soltar el zoom, si con este zoom
    /// otro formato da más detalle (MomentsReglas.mejorFormato con zoom; 4K a 120 en vez de 1080p a 240), se cambia. Espera
    /// 0,35 s (si el dedo vuelve, se cancela); solo en Moments y nunca grabando. La imagen se corta un instante.
    private var formatoPorZoom: DispatchWorkItem?
    func revisarFormatoPorZoom() {
        formatoPorZoom?.cancel()
        guard tipo == .moments else { ponerPro(); return }   // con algo a mano, el zoom puede caer en otro lente
        let item = DispatchWorkItem { [weak self] in
            guard let self, self.tipo == .moments, !self.grabando else { return }
            let z = self.zoomVisible
            self.cola.async {
                guard self.configurada, self.tipoAplicado == .moments, !self.grabandoEnCola, !self.salidaVideo.isRecording,
                      let e = self.elegirFormato(.moments, zoom: z), let actual = self.entrada?.device else { return }
                if e.dev.uniqueID != actual.uniqueID || e.formato != actual.activeFormat { self.aplicar(.moments, zoom: z) }
            }
        }
        formatoPorZoom = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35, execute: item)
    }

    /// La línea de datos de las Guías de cámara: cuadros por segundo, obturación, ISO y temperatura (de la cámara de ahora).
    func datosGuias() -> String? {
        guard let dev = dispositivo else { return nil }
        var fps = tipo == .moments ? fpsMoment : 0
        if fps <= 0 {
            let d = dev.activeVideoMinFrameDuration.seconds
            fps = d.isFinite && d > 0 ? 1 / d : 30
        }
        return GuiasCamaraReglas.datos(fps: fps, exposicion: dev.exposureDuration.seconds, iso: Double(dev.iso), kelvin: LenteManual.kelvin(dev))
    }

    /// La marca que sigue (o la anterior), en vuelta.
    func otraMarca(_ paso: Int) {
        guard !marcas.isEmpty else { return }
        let ahora = M.marcaCercana(zoomVisible, marcas: marcas).flatMap { marcas.firstIndex(of: $0) }
            ?? (marcas.lastIndex(where: { $0 <= zoomVisible }) ?? 0)
        irAMarca(marcas[(ahora + paso + marcas.count) % marcas.count])
    }

    private func ponerZoom(_ pedido: Double, rampa: Bool) {
        // Grabando no se cambia de lente: el zoom llega hasta donde da el de ahora.
        let z = grabando ? dispositivo.map { max(Double($0.minAvailableVideoZoomFactor), min(Double($0.maxAvailableVideoZoomFactor), pedido)) } ?? pedido : pedido
        zoomDispositivo = z
        zoomVisible = M.visible(z, base: base)
        cola.async { [weak self] in
            guard let dev = self?.entrada?.device, (try? dev.lockForConfiguration()) != nil else { return }
            let f = CGFloat(max(Double(dev.minAvailableVideoZoomFactor), min(Double(dev.maxAvailableVideoZoomFactor), z)))
            if rampa { dev.ramp(toVideoZoomFactor: f, withRate: 6) } else { dev.videoZoomFactor = f }
            dev.unlockForConfiguration()
        }
    }

    // MARK: - Tomar, grabar (hilo principal)

    private var anguloCaptura: CGFloat { CGFloat(G.anguloCaptura(giro.map { Double($0.videoRotationAngleForHorizonLevelCapture) })) }

    func tomarFoto() {
        let a = anguloCaptura
        cola.async { [weak self] in
            guard let self, self.sesion.outputs.contains(self.salidaFoto) else { return }
            if let c = self.salidaFoto.connection(with: .video), c.isVideoRotationAngleSupported(a) { c.videoRotationAngle = a }   // en la cola
            // Como la app del iPhone (Juan, 24-dic-2026): HEIF, todo el procesado de Apple (varias tomas juntas, poca luz) y
            // el tamaño que mejor sale con esta luz (CapturaReglas.medidaFoto).
            let ajustes = self.salidaFoto.availablePhotoCodecTypes.contains(.hevc)
                ? AVCapturePhotoSettings(format: [AVVideoCodecKey: AVVideoCodecType.hevc]) : AVCapturePhotoSettings()
            ajustes.photoQualityPrioritization = self.salidaFoto.maxPhotoQualityPrioritization
            if self.fotoRaw(a) { return }
            if let dev = self.entrada?.device,
               let m = Self.medidaFoto(dev, iso: Double(dev.iso), hasta: self.salidaFoto.maxPhotoDimensions) { ajustes.maxPhotoDimensions = m }
            self.salidaFoto.capturePhoto(with: ajustes, delegate: self)
        }
    }

    /// Con el formato en RAW: el RAW (ProRAW donde lo haya) y, de la misma toma, su HEIF para verla en el rollo. false: ahora
    /// no se puede (el RAW normal sale solo sin zoom digital) y va la foto de siempre. En la cola.
    private func fotoRaw(_ a: CGFloat) -> Bool {
        guard MandosCamara.R.maximo(mano), let dev = entrada?.device else { return false }
        let tipos = salidaFoto.availableRawPhotoPixelFormatTypes
        let pro = tipos.first { AVCapturePhotoOutput.isAppleProRAWPixelFormat($0) }
        guard let raw = pro ?? tipos.first(where: { AVCapturePhotoOutput.isBayerRAWPixelFormat($0) }) else { return false }
        if pro == nil, abs(dev.videoZoomFactor - 1) > 0.001 {
            DispatchQueue.main.async { self.pro.decir("El RAW sale sin zoom: esta va en HEIF") }
            return false
        }
        let vista: [String: Any]? = salidaFoto.availablePhotoCodecTypes.contains(.hevc) ? [AVVideoCodecKey: AVVideoCodecType.hevc] : [AVVideoCodecKey: AVVideoCodecType.jpeg]
        let ajustes = AVCapturePhotoSettings(rawPixelFormatType: raw, processedFormat: vista)
        // iOS solo deja la mejor calidad en ProRAW; el RAW normal es un solo cuadro, sin procesar.
        ajustes.photoQualityPrioritization = pro == nil ? .speed : salidaFoto.maxPhotoQualityPrioritization
        if pro != nil, let m = Self.medidaFoto(dev, iso: Double(dev.iso), hasta: salidaFoto.maxPhotoDimensions) { ajustes.maxPhotoDimensions = m }
        fotosRaw[ajustes.uniqueID] = (nil, nil)
        salidaFoto.capturePhoto(with: ajustes, delegate: self)
        return true
    }

    func grabar() {
        guard !grabando else { return }
        let a = anguloCaptura, t = tipo, fps = fpsMoment, zoom = zoomVisible
        grabando = true
        desde = Date()
        marcaEn = nil
        empezoEn = nil
        tirarToma = false
        cola.async { [weak self] in
            guard let self, self.sesion.outputs.contains(self.salidaVideo), !self.salidaVideo.isRecording else {
                // No pudo empezar: la pantalla y el obturador se sueltan (nunca se quedan tomados).
                DispatchQueue.main.async {
                    self?.grabando = false
                    self?.desde = nil
                    _ = self?.sostener.termino(empezoEn: nil)
                }
                return
            }
            if let c = self.salidaVideo.connection(with: .video) {
                if c.isVideoRotationAngleSupported(a) { c.videoRotationAngle = a }
            }
            self.tipoGrabando = t
            // En Moments, los cuadros de verdad (los de la luz de ahora) y lo que la imagen propia necesita saber al armar.
            self.fpsGrabando = t == .moments && self.luzTope > 0 ? self.luzTope / Double(self.luzDivisor) : fps
            let dev = self.entrada?.device
            let isoMax = Double(dev?.activeFormat.maxISO ?? 0)
            // La escala del formato (4K = 2): con más píxeles, el mismo zoom se afila menos al armar.
            let anchoFormato = dev.map { Double(CMVideoFormatDescriptionGetDimensions($0.activeFormat.formatDescription).width) } ?? 1920
            self.tomaGrabando = MomentoImagenReglas.Toma(zoom: zoom, isoRelativo: isoMax > 0 ? Double(dev?.iso ?? 0) / isoMax : 0,
                                                         escala: anchoFormato / 1920)
            self.grabandoEnCola = true
            self.tirando = false
            self.medidor.pausa = true
            self.salidaVideo.maxRecordedDuration = t == .moments ? CMTime(seconds: M.segundos, preferredTimescale: 600) : .invalid
            let u = FileManager.default.temporaryDirectory.appendingPathComponent("camara-\(UUID().uuidString).mov")
            self.parada.grabar()
            self.salidaVideo.startRecording(to: u, recordingDelegate: self)
        }
    }

    /// Para la grabación. `tirar`: un Moment más corto que la presión mínima (ObturadorReglas.alSoltar) no deja toma. Si la
    /// cámara todavía no empezó de verdad (soltaron mientras arrancaba), para apenas avise que empezó (ObturadorReglas.Parada).
    /// Un Moment que con la luz de ahora necesita más toma para no repetir cuadros sigue grabando ese resto por debajo
    /// (`cerrarToma`); con `ya` (la Cámara o la app se van) corta al instante.
    func parar(tirar: Bool = false, ya: Bool = false) {
        if tirar { tirarToma = true }
        cola.async { [weak self] in
            guard let self else { return }
            self.tirando = tirar || ya
            if self.parada.parar(), self.salidaVideo.isRecording { self.cerrarToma() }
        }
    }

    /// Cierra la toma, en la cola. Un Moment dura 5 s en lento sin repetir cuadros solo si se grabó lo suficiente
    /// (MomentsReglas.minimoGrabado: 0,73 s a 240, 1,35 s a 120, 2,6 s a 60): si se soltó antes, la cámara completa lo que falta.
    private func cerrarToma() {
        let falta = tipoGrabando == .moments && !tirando ? M.minimoGrabado(fps: fpsGrabando) - salidaVideo.recordedDuration.seconds : 0
        guard falta.isFinite, falta > 0.005 else { salidaVideo.stopRecording(); return }
        let u = salidaVideo.outputFileURL
        cola.asyncAfter(deadline: .now() + falta) { [weak self] in
            guard let self, self.salidaVideo.isRecording, self.salidaVideo.outputFileURL == u else { return }
            self.salidaVideo.stopRecording()
        }
    }

    // MARK: - El Moment sostenido: una sola puerta de salida (hilo principal)

    static func ahora() -> Double { Date().timeIntervalSinceReferenceDate }

    /// Apretar el obturador (o un volumen) en Moments: graba al instante. true si empezó. Con la cámara todavía abriendo, el
    /// apretón se guarda y se cumple apenas quede lista (ObturadorReglas.Pendiente; la vista se entera por `alEmpezarSolo`).
    func apretar(_ m: O.Mano) -> Bool {
        guard tipo == .moments, !grabando else { return false }
        guard lista else {
            pendiente.apretar(m, t: Self.ahora())
            return false
        }
        return empezarMoment(m)
    }

    private func empezarMoment(_ m: O.Mano) -> Bool {
        guard sostener.apretar(m, t: Self.ahora()) == .grabar else { return false }
        vueltaMoment += 1
        ultimoFin = nil
        grabar()
        return true
    }

    /// La cámara quedó lista con un apretón guardado: empieza el Moment; si ya soltaron, fue un toque (sus 5 s).
    private func cumplirPendiente() {
        guard let p = pendiente.lista(t: Self.ahora()), tipo == .moments, !grabando, empezarMoment(p.mano) else { return }
        alEmpezarSolo?()
        if p.toque { salir(p.mano, por: .soltar) }
    }

    /// **La única salida del Moment**: soltar el dedo o el volumen, el toque cancelado o perdido, la Cámara que se cierra o
    /// la app que se va. Soltar decide el modo (ObturadorReglas.Sostener.salir): un toque sigue solo hasta sus 5 s (nadie para a
    /// la cámara); dejar presionado menos de 1 s sigue hasta cumplir 1 s; si no, corta al instante (la pantalla deja de
    /// contar) y pide parar a la cámara; si la cámara no cierra el archivo, se le vuelve a pedir (ObturadorReglas.esperaParada).
    @discardableResult
    func salir(_ m: O.Mano?, por s: O.Salida) -> O.Sostener.Accion {
        pendiente.salir(m, por: s)
        let a = sostener.salir(m, por: s, t: Self.ahora())
        cumplir(a, vuelta: vueltaMoment, ya: s.deCualquiera)
        return a
    }

    /// Lo que pide la puerta de salida: parar (y vigilar que la cámara cierre) o esperar a que se cumpla el segundo mínimo.
    private func cumplir(_ a: O.Sostener.Accion, vuelta: Int, ya: Bool = false) {
        switch a {
        case .parar(let tira):
            parar(tirar: tira, ya: ya)
            vigilarParada(vuelta, intento: 1)
        case .esperar(let falta):
            DispatchQueue.main.asyncAfter(deadline: .now() + max(0.01, falta)) { [weak self] in
                guard let self, self.vueltaMoment == vuelta else { return }
                self.cumplir(self.sostener.cumplio(t: CamaraEnVivo.ahora()), vuelta: vuelta)
            }
        default:
            break
        }
    }

    private func vigilarParada(_ vuelta: Int, intento: Int) {
        // La primera vez se le da también el resto que la cámara completa por debajo (cerrarToma).
        let espera = O.esperaParada + (intento == 1 ? M.minimoGrabado(fps: fpsMoment) : 0)
        DispatchQueue.main.asyncAfter(deadline: .now() + espera) { [weak self] in
            guard let self, self.vueltaMoment == vuelta, case .parando = self.sostener.estado else { return }
            if intento <= O.reintentosParada {
                self.cola.async {
                    if self.parada.parar(), self.salidaVideo.isRecording { self.salidaVideo.stopRecording() }
                }
                self.vigilarParada(vuelta, intento: intento + 1)
            } else {
                // La cámara nunca empezó ni avisó: la pantalla y el obturador se sueltan solos.
                self.cola.async {
                    guard !self.salidaVideo.isRecording else { return }
                    self.parada.termino()
                    self.grabandoEnCola = false
                    self.medidor.pausa = false
                    DispatchQueue.main.async {
                        guard self.vueltaMoment == vuelta, case .parando = self.sostener.estado else { return }
                        self.ultimoFin = self.sostener.termino(empezoEn: nil)
                        self.tirarToma = false
                        self.grabando = false
                        self.desde = nil
                    }
                }
            }
        }
    }

    /// El Marcador del Moment (apretar más fuerte, o un volumen con el dedo grabando): vale el último.
    func marcar() {
        guard grabando, tipo == .moments else { return }
        marcaEn = Date()
    }

    // MARK: - La vista previa y el giro (hilo principal)

    /// La imagen en vivo: UNA sola vista (y una sola capa con la sesión) mientras la cámara vive. Al girar el teléfono el
    /// acomodo cambia (B ↔ A) y SwiftUI rehace el visor; la caja nueva (PreviaCamara) se lleva esta misma vista. Antes cada
    /// visor hacía su capa: dos capas colgadas de la misma sesión, un coordinador de giro nuevo sobre una capa que aún no
    /// estaba en pantalla y la vieja soltando la sesión después. Esa era la causa del cierre al girar (Juan, 14-dic-2026).
    var previa: VistaPreviaCamara {
        if let v = vistaPrevia { return v }
        let v = VistaPreviaCamara()
        v.backgroundColor = .black
        v.capa.videoGravity = .resizeAspectFill
        v.capa.session = sesion
        vistaPrevia = v
        return v
    }

    /// La caja del visor ya tiene la vista previa: si falta el coordinador de giro, se arma (CamaraGiroReglas.rehacerGiro).
    func previaPuesta() { rehacerGiroSiHaceFalta() }

    private func rehacerGiroSiHaceFalta() {
        guard let dev = dispositivo, let v = vistaPrevia,
              G.rehacerGiro(lenteAntes: giroDe, lenteAhora: dev.uniqueID, hayCoordinador: giro != nil, capaConectada: v.capa.connection != nil)
        else { return }
        observaGiro?.invalidate()
        observaGiro = nil
        let g = AVCaptureDevice.RotationCoordinator(device: dev, previewLayer: v.capa)
        giro = g
        giroDe = dev.uniqueID
        observaGiro = g.observe(\.videoRotationAngleForHorizonLevelPreview, options: [.initial, .new]) { [weak self] g, _ in
            let a = Double(g.videoRotationAngleForHorizonLevelPreview)
            DispatchQueue.main.async { self?.girarPrevia(a) }
        }
    }

    /// El lente con el que se armó el coordinador de giro.
    private var giroDe: String?

    private func girarPrevia(_ a: Double) {
        if let x = G.angulo(a) {   // Alma sabe qué es izquierda y derecha en la pantalla (T6)
            consejo.girar(x); cuadroOla.girar(x)
            // La Guía de la toma: la rejilla se pone de pie con el giro nuevo y la línea de antes ya no vale.
            if medidor.angulo != x { medidor.angulo = x; guiaToma.reiniciar() }
        }
        guard let x = G.angulo(a), let con = vistaPrevia?.capa.connection, con.isVideoRotationAngleSupported(CGFloat(x)) else { return }
        con.videoRotationAngle = CGFloat(x)
    }

    // MARK: - En la cola de la cámara

    private func configurar() -> Bool {
        let tipos: [AVCaptureDevice.DeviceType] = [.builtInTripleCamera, .builtInDualWideCamera, .builtInDualCamera, .builtInWideAngleCamera]
        guard let dev = AVCaptureDevice.DiscoverySession(deviceTypes: tipos, mediaType: .video, position: .back).devices.first,
              let e = try? AVCaptureDeviceInput(device: dev) else { return false }
        trasera = dev
        granAngular = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back)
        sesion.beginConfiguration()
        defer { sesion.commitConfiguration() }
        guard sesion.canAddInput(e) else { return false }
        sesion.addInput(e)
        entrada = e
        // La mejor calidad de Apple en la foto; se fija antes de arrancar (cambiarla andando vuelve a armar la sesión).
        salidaFoto.maxPhotoQualityPrioritization = .quality
        if sesion.canSetSessionPreset(.photo) { sesion.sessionPreset = .photo }
        return true
    }

    /// Pone el tipo: la salida que le toca (foto, o video para Video y Moments), el formato y la cámara. Un Moment usa el
    /// formato más rápido (MomentsReglas.mejorFormato) de la cámara trasera o, si es más rápido, del lente normal solo.
    /// Con zoom mayor a ×1,3 elige el formato que da más detalle (MomentsReglas.mejorFormato con zoom).
    private func elegirFormato(_ t: M.Tipo, zoom visible: Double) -> (dev: AVCaptureDevice, formato: AVCaptureDevice.Format, fps: Double)? {
        guard t == .moments, let trasera else { return nil }
        var elegido: (dev: AVCaptureDevice, formato: AVCaptureDevice.Format, fps: Double)?
        // Con algo a mano, el lente suelto (el normal o el gran angular: los que corren a 240).
        let lentes = MandosCamara.R.pideLente(mano, t) ? [Self.lenteSuelto(trasera, visible, hasta: 1)] : [trasera, granAngular].compactMap { $0 }
        for dev in lentes where elegido == nil || dev.uniqueID != elegido!.dev.uniqueID {
            // Color normal de 8 bits: es el que la Cámara mide (el parpadeo, la guía) y en el que se hace el look.
            let ocho = dev.formats.filter { let l = Self.tipoDe($0); return CapturaReglas.tiposComunes.contains(l) && !CapturaReglas.esDiezBits(l) }
            let fs = ocho.isEmpty ? dev.formats : ocho
            let infos = fs.map(Self.info)
            guard let k = M.mejorFormato(infos, zoom: visible) else { continue }
            let fps = M.fpsMoment(infos[k])
            if elegido == nil || fps > elegido!.fps + 0.5 { elegido = (dev, fs[k], fps) }
        }
        return elegido
    }

    /// El lente suelto que toca con este zoom. iOS no deja fijar la obturación, el ISO, los blancos ni el enfoque en la cámara
    /// que junta varios lentes: con algo a mano se usa el lente solo, y sin nada a mano, la de siempre. `hasta`: sin pasar del
    /// lente donde entra ese zoom.
    private static func lenteSuelto(_ trasera: AVCaptureDevice, _ visible: Double, hasta: Double = .infinity) -> AVCaptureDevice {
        let lentes = trasera.constituentDevices
        guard !lentes.isEmpty else { return trasera }
        let k = MandosCamara.R.lente(min(visible, hasta), inicios: inicios(trasera))
        return lentes[min(k, lentes.count - 1)]
    }

    /// Desde qué zoom visible entra cada lente de esta cámara.
    private static func inicios(_ dev: AVCaptureDevice) -> [Double] {
        MandosCamara.R.inicios(cambios: dev.virtualDeviceSwitchOverVideoZoomFactors.map(\.doubleValue), normal: factorNormal(dev))
    }

    /// Con qué se tiene que armar la cámara para lo que está a mano.
    private func armarCon(_ t: M.Tipo, zoom visible: Double) -> ArmadoPro {
        let K = MandosCamara.R.self
        var suelto = ""
        if K.pideLente(mano, t), let trasera, !trasera.constituentDevices.isEmpty {
            suelto = Self.lenteSuelto(trasera, visible, hasta: t == .moments ? 1 : .infinity).uniqueID
        }
        return ArmadoPro(lente: suelto, fps: t == .video ? K.fps(mano) : 0, maximo: K.maximo(mano))
    }

    private func aplicar(_ t: M.Tipo, zoom visible: Double) {
        guard let trasera else { return }
        let elegido = elegirFormato(t, zoom: visible)
        let suelto = MandosCamara.R.pideLente(mano, t)
        let quiero = elegido?.dev ?? (suelto ? Self.lenteSuelto(trasera, visible, hasta: t == .moments ? 1 : .infinity) : trasera)
        let lectura = (entrada?.device).map(LenteManual.leer) ?? MandosCamara.Lecturas()
        let fpsVideo = MandosCamara.R.fps(mano)

        sesion.beginConfiguration()
        if t == .foto {
            if sesion.outputs.contains(salidaVideo) { sesion.removeOutput(salidaVideo) }
            if !sesion.outputs.contains(salidaFoto), sesion.canAddOutput(salidaFoto) { sesion.addOutput(salidaFoto) }
        } else {
            if sesion.outputs.contains(salidaFoto) { sesion.removeOutput(salidaFoto) }
            if !sesion.outputs.contains(salidaVideo), sesion.canAddOutput(salidaVideo) { sesion.addOutput(salidaVideo) }
        }
        // Moments te dice qué grabar (T6): la salida de cuadros vive solo en Moments, después de la de video (que manda). Si la
        // sesión no la deja convivir con ella, Alma no aconseja y la Cámara queda como antes.
        if t == .moments && !cuadrosNegados {
            if !sesion.outputs.contains(salidaCuadros), sesion.canAddOutput(salidaCuadros) {
                sesion.addOutput(salidaCuadros)
                // Para mirar basta la imagen chica (la de la vista previa): la grande a 240 le quitaba aire a la grabación.
                salidaCuadros.automaticallyConfiguresOutputBufferDimensions = false
                salidaCuadros.deliversPreviewSizedOutputBuffers = true
            }
        } else if sesion.outputs.contains(salidaCuadros) {
            sesion.removeOutput(salidaCuadros)
        }
        if entrada?.device.uniqueID != quiero.uniqueID, let nueva = try? AVCaptureDeviceInput(device: quiero) {
            if let vieja = entrada { sesion.removeInput(vieja) }
            if sesion.canAddInput(nueva) { sesion.addInput(nueva); entrada = nueva }
            else if let vieja = entrada, sesion.canAddInput(vieja) { sesion.addInput(vieja) }
        }
        let proRes = t == .video && MandosCamara.R.maximo(mano)
        let deVideo = t == .video ? (entrada?.device).flatMap { Self.formatoVideo($0, fps: fpsVideo, proRes: proRes) ?? Self.formatoVideo($0) } : nil
        switch t {
        case .foto: if sesion.canSetSessionPreset(.photo) { sesion.sessionPreset = .photo }
        case .video, .moments:
            // Con un formato elegido manda el formato; sin él, el de fábrica del teléfono.
            let p: AVCaptureSession.Preset = t == .moments || deVideo != nil ? .inputPriority : .high
            if sesion.canSetSessionPreset(p) { sesion.sessionPreset = p }
        }
        // El color: en la foto lo lleva Apple (colores amplios); en video, el normal, que es donde se hace el look y el que se ve
        // igual en cualquier pantalla. Nunca HDR ni Log.
        sesion.automaticallyConfiguresCaptureDeviceForWideColor = t == .foto

        guard let dev = entrada?.device else { sesion.commitConfiguration(); return }
        // El formato y su velocidad van dentro de la misma configuración de la sesión: la cámara se arma una sola vez.
        if (try? dev.lockForConfiguration()) != nil {
            if let e = elegido, e.dev.uniqueID == dev.uniqueID {
                dev.activeFormat = e.formato
                let rango = e.formato.videoSupportedFrameRateRanges.max { $0.maxFrameRate < $1.maxFrameRate }
                let d = rango.map { e.fps >= $0.maxFrameRate - 0.01 ? $0.minFrameDuration : CMTime(value: 1, timescale: CMTimeScale(e.fps.rounded())) }
                    ?? CMTime(value: 1, timescale: CMTimeScale(e.fps.rounded()))
                dev.activeVideoMinFrameDuration = d
                dev.activeVideoMaxFrameDuration = d
                luzTope = e.fps
                luzMinimo = rango.map { Double($0.minFrameRate) } ?? e.fps
                luzDuracionTope = d
                luzDuracionMax = rango?.maxFrameDuration ?? d
                luzDivisor = 1
                luzCambio = Date()
            } else if let f = deVideo {
                dev.activeFormat = f
                let d = CMTime(value: 1, timescale: CMTimeScale(fpsVideo))
                if f.videoSupportedFrameRateRanges.contains(where: { CMTimeCompare(d, $0.minFrameDuration) >= 0 && CMTimeCompare(d, $0.maxFrameDuration) <= 0 }) {
                    dev.activeVideoMinFrameDuration = d
                    dev.activeVideoMaxFrameDuration = d
                }
                luzTope = 0
                luzDivisor = 1
            } else {
                dev.activeVideoMinFrameDuration = .invalid
                dev.activeVideoMaxFrameDuration = .invalid
                luzTope = 0
                luzDivisor = 1
            }
            // La luz (Juan, 15-dic-2026: «si tomamos de noche con poca luz, que se adapte inmediatamente», como un trompetista
            // a la luz de las candelas): exposición y balance de blancos siempre automáticos y, donde el teléfono lo dé, el
            // refuerzo de poca luz. Lo cálido lo pone el Look del rollo.
            if dev.isExposureModeSupported(.continuousAutoExposure) { dev.exposureMode = .continuousAutoExposure }
            obturacionFija = false
            if dev.isWhiteBalanceModeSupported(.continuousAutoWhiteBalance) { dev.whiteBalanceMode = .continuousAutoWhiteBalance }
            if dev.isLowLightBoostSupported { dev.automaticallyEnablesLowLightBoostWhenAvailable = true }
            // El foco, siempre solo; en video se mueve suave, sin tirones a la vista.
            if dev.isFocusModeSupported(.continuousAutoFocus) { dev.focusMode = .continuousAutoFocus }
            if dev.isSmoothAutoFocusSupported { dev.isSmoothAutoFocusEnabled = t != .foto }
            if t != .foto, dev.activeFormat.supportedColorSpaces.contains(.sRGB) { dev.activeColorSpace = .sRGB }
            if dev.exposureTargetBias != 0 { dev.setExposureTargetBias(0, completionHandler: nil) }
            dev.unlockForConfiguration()
        }
        let conProRes = t != .foto && prepararVideo(t, formato: dev.activeFormat)
        sesion.commitConfiguration()
        if t == .foto { prepararFoto(dev) }
        // Noche al instante (T7): en Moments se mira el ISO y la exposición; en Foto y Video no.
        tipoAplicado = t
        medidor.fps = t == .moments ? luzTope : 0
        observaLuz = t == .moments && luzTope > 0 ? [
            dev.observe(\.iso, options: [.new]) { [weak self] _, _ in self?.cola.async { self?.revisarLuz() } },
            dev.observe(\.exposureDuration, options: [.new]) { [weak self] _, _ in self?.cola.async { self?.revisarLuz() } },
            // Con la obturación fija en 1/120 el ISO sigue a la escena con lo que la cámara dice que falta.
            dev.observe(\.exposureTargetOffset, options: [.new]) { [weak self] _, _ in self?.cola.async { self?.revisarLuz() } },
        ] : []

        // Con la obturación o el ISO a mano, el otro sigue a la luz (LenteManual.seguir), a lo más 10 veces por segundo.
        observaPro = t == .moments ? nil : dev.observe(\.exposureTargetOffset, options: [.new]) { [weak self] _, _ in
            self?.cola.async {
                guard let self, !self.mano.isEmpty, Date().timeIntervalSince(self.proRevisado) >= 0.1, let d = self.entrada?.device else { return }
                self.proRevisado = Date()
                LenteManual.seguir(self.mano, en: d, tipo: self.tipoAplicado)
            }
        }
        armadoCon = armarCon(t, zoom: visible)
        // Los límites de este lente, y si dio el formato de máxima calidad (RAW o ProRes).
        let hayMaximo = t == .foto ? (!MandosCamara.R.maximo(mano) || !salidaFoto.availableRawPhotoPixelFormatTypes.isEmpty) && !rawNegado
            : t == .video && Self.formatoVideo(dev, fps: fpsVideo, proRes: true) != nil && !proResNegado
        let sinMaximo = MandosCamara.R.maximo(mano) && !(t == .foto ? hayMaximo : conProRes)
        // Con estos cuadros puede no haber ProRes y con otros sí: se deja de ofrecer solo si la salida dijo que no.
        if sinMaximo { if t == .foto { rawNegado = true } else if hayMaximo { proResNegado = true } }
        let limites = LenteManual.limites(dev, suelto: suelto ? dev : Self.lenteSuelto(trasera, visible),
                                          cuadros: MandosCamara.R.cuadros.filter { Self.formatoVideo(dev, fps: $0) != nil },
                                          maximo: hayMaximo && !sinMaximo)

        // El zoom: el mismo que se veía (×1 sigue siendo ×1 aunque cambie de cámara), dentro de lo que da este formato.
        let normal = Self.factorNormal(trasera)
        let k = trasera.constituentDevices.firstIndex { $0.uniqueID == dev.uniqueID }
        // Un lente suelto: su factor 1 es el zoom visible donde entra (×0,5, ×1, ×5).
        let entraEn = Self.inicios(trasera)
        let b = suelto && k != nil && k! < entraEn.count ? 1 / entraEn[k!] : Self.factorNormal(dev)
        let mn = Double(dev.minAvailableVideoZoomFactor)
        let mx = max(mn, M.maximoDispositivo(maximo: Double(dev.maxAvailableVideoZoomFactor), base: b, tope: M.topeVisible(t)))
        let z = max(mn, min(mx, M.dispositivo(visible, base: b)))
        if (try? dev.lockForConfiguration()) != nil {
            dev.videoZoomFactor = CGFloat(z)
            // Lo que está a mano, encima de lo automático y con el formato ya puesto (los límites son los suyos).
            LenteManual.poner(mano, antes: [:], en: dev, tipo: t, lectura: lectura)
            dev.unlockForConfiguration()
        }
        let fps = elegido?.fps ?? 0
        let unico = suelto || trasera.constituentDevices.isEmpty
        DispatchQueue.main.async {
            self.divisorLuz = 1
            self.antiparpadeo = false
            // Con un lente suelto se puede pedir el zoom de los demás: al soltar los dedos entra el que toca (ponerPro).
            self.base = b
            self.zMin = suelto ? M.dispositivo(1 / normal, base: b) : mn
            self.zMax = suelto ? max(mx, M.dispositivo(M.topeVisible(t), base: b)) : mx
            self.pro.armada(limites, enLente: unico, sinMaximo: sinMaximo)
            self.zoomDispositivo = z
            self.zoomVisible = M.visible(z, base: b)
            self.marcas = suelto ? M.marcas(base: normal, maximoVisible: M.topeVisible(t), tipo: t) : M.marcas(base: b, maximoVisible: M.visible(mx, base: b), tipo: t)
            if t == .moments { self.fpsMoment = fps }
            // El coordinador de giro: solo si falta o cambió el lente (girar el teléfono no lo rehace).
            self.dispositivo = dev
            self.rehacerGiroSiHaceFalta()
        }
    }

    /// Noche al instante (T7; Juan, 16-dic-2026: «de noche con poca luz adaptarse inmediatamente», como un trompetista a la
    /// luz de las velas): si la cámara llega a su ISO máximo con la exposición al tope, baja de 240 a 120 cuadros (el doble de
    /// luz por cuadro) y luego a 60; con luz de sobra vuelve (MomentoImagenReglas.divisorParaLuz). Solo cambia la duración del
    /// cuadro (sin rehacer la sesión) y nunca mientras graba. En la cola; a lo más 10 veces por segundo.
    private func revisarLuz() {
        let ahora = Date()
        guard tipoAplicado == .moments, luzTope > 0, ahora.timeIntervalSince(luzRevisada) >= 0.1, let dev = entrada?.device else { return }
        luzRevisada = ahora
        let f = dev.activeFormat
        let luz = MomentoImagenReglas.Luz(iso: Double(dev.iso), isoMax: Double(f.maxISO),
                                          exposicion: dev.exposureDuration.seconds, exposicionMax: f.maxExposureDuration.seconds)
        // Luces de noche que laten (Juan, 18-dic-2026): lo medido en los cuadros decide el antiparpadeo; con él, 120 cuadros y
        // la obturación fija en 1/120 (al final, con el divisor ya puesto).
        let enGrabacion = grabandoEnCola || salidaVideo.isRecording
        let medido = medidor.estado()
        let anti = antiparpadeoEstado.revisar(parpadeo: medido.parpadeo, luz: medido.luz, t: ahora.timeIntervalSinceReferenceDate, grabando: enGrabacion)
        defer { obturacionRed(dev, puesta: anti && luzDivisor == 2, grabando: enGrabacion) }
        let nuevo = MomentoImagenReglas.divisorParaLuz(luzDivisor, luz: luz, tope: luzTope, minimo: luzMinimo,
                                                       desdeCambio: ahora.timeIntervalSince(luzCambio),
                                                       grabando: grabandoEnCola || salidaVideo.isRecording, parpadeo: anti)
        guard nuevo != luzDivisor, luzDuracionTope.isValid else { return }
        let d = CMTimeMultiply(luzDuracionTope, multiplier: Int32(nuevo))
        // La duración tiene que caber en el formato (si no, el teléfono se niega con una excepción).
        guard CMTimeCompare(d, luzDuracionTope) >= 0, !luzDuracionMax.isValid || CMTimeCompare(d, luzDuracionMax) <= 0,
              (try? dev.lockForConfiguration()) != nil else { return }
        dev.activeVideoMinFrameDuration = d
        dev.activeVideoMaxFrameDuration = d
        dev.unlockForConfiguration()
        luzDivisor = nuevo
        luzCambio = ahora
        let fps = luzTope / Double(nuevo)
        medidor.fps = fps
        DispatchQueue.main.async {
            self.fpsMoment = fps
            self.divisorLuz = nuevo
        }
    }

    /// La obturación anclada a la red (Juan, 18-dic-2026: «el flickering en las luces en la noche»): con las luces que laten
    /// y Moments a 120 cuadros, cada cuadro expone 1/120 s (un latido entero de la red de 60 Hz) y el ISO sigue a la escena
    /// (MomentoImagenReglas.isoInicial e isoCorregido, a lo más 1/3 de paso por vez). Al irse (sin grabar) vuelve a la
    /// exposición automática. Solo si 1/120 cabe en el formato y en el cuadro. En la cola.
    private func obturacionRed(_ dev: AVCaptureDevice, puesta: Bool, grabando: Bool) {
        let I = MomentoImagenReglas.self
        let f = dev.activeFormat
        let d = CMTime(value: 1, timescale: 120)
        let cabe = dev.isExposureModeSupported(.custom) && CMTimeCompare(d, f.minExposureDuration) >= 0
            && CMTimeCompare(d, f.maxExposureDuration) <= 0
            && (!dev.activeVideoMinFrameDuration.isValid || CMTimeCompare(d, dev.activeVideoMinFrameDuration) <= 0)
        if puesta && cabe {
            let mn = Double(f.minISO), mx = Double(f.maxISO)
            if obturacionFija {
                let iso = I.isoCorregido(iso: Double(dev.iso), desfaseEV: Double(dev.exposureTargetOffset), minimo: mn, maximo: mx)
                guard abs(iso - Double(dev.iso)) >= 1, (try? dev.lockForConfiguration()) != nil else { return }
                dev.setExposureModeCustom(duration: AVCaptureDevice.currentExposureDuration, iso: Float(iso), completionHandler: nil)
                dev.unlockForConfiguration()
            } else {
                let iso = I.isoInicial(iso: Double(dev.iso), exposicion: dev.exposureDuration.seconds, minimo: mn, maximo: mx)
                guard (try? dev.lockForConfiguration()) != nil else { return }
                dev.setExposureModeCustom(duration: d, iso: Float(iso), completionHandler: nil)
                dev.unlockForConfiguration()
                obturacionFija = true
                DispatchQueue.main.async { self.antiparpadeo = true }
            }
        } else if obturacionFija && !grabando {
            if (try? dev.lockForConfiguration()) != nil {
                if dev.isExposureModeSupported(.continuousAutoExposure) { dev.exposureMode = .continuousAutoExposure }
                dev.unlockForConfiguration()
            }
            obturacionFija = false
            DispatchQueue.main.async { self.antiparpadeo = false }
        }
    }

    /// La cámara falló con la salida de cuadros de Alma puesta (T6): se quita y no vuelve mientras esta cámara viva. Grabar el
    /// Moment va primero; sin esa salida, Alma solo deja de aconsejar. En la cola.
    private func quitarCuadros() {
        guard sesion.outputs.contains(salidaCuadros) else { return }
        cuadrosNegados = true
        sesion.beginConfiguration()
        sesion.removeOutput(salidaCuadros)
        sesion.commitConfiguration()
    }

    /// El factor del dispositivo que equivale a ×1: con gran angular, donde entra el lente normal (2); sin él, 1.
    private static func factorNormal(_ dev: AVCaptureDevice) -> Double {
        guard dev.constituentDevices.contains(where: { $0.deviceType == .builtInUltraWideCamera }) else { return 1 }
        return dev.virtualDeviceSwitchOverVideoZoomFactors.first?.doubleValue ?? 1
    }

    private static func info(_ f: AVCaptureDevice.Format) -> M.Formato {
        let d = CMVideoFormatDescriptionGetDimensions(f.formatDescription)
        let fps = f.videoSupportedFrameRateRanges.map(\.maxFrameRate).max() ?? 0
        return M.Formato(ancho: Int(d.width), alto: Int(d.height), fps: fps,
                         estabiliza: f.isVideoStabilizationModeSupported(.standard) || f.isVideoStabilizationModeSupported(.cinematic),
                         binado: f.isVideoBinned)
    }

    /// Las cuatro letras del tipo de imagen de un formato («420v», «x420»).
    private static func tipoDe(_ f: AVCaptureDevice.Format) -> String { CapturaReglas.letras(CMFormatDescriptionGetMediaSubType(f.formatDescription)) }

    /// El mejor formato para Video en este lente (CapturaReglas.mejorVideo), solo entre los que graban en color normal. nil:
    /// el de fábrica del teléfono (sessionPreset .high).
    private static func formatoVideo(_ dev: AVCaptureDevice, fps: Double = CapturaReglas.fpsVideo, proRes: Bool = false) -> AVCaptureDevice.Format? {
        let tipos = proRes ? CapturaReglas.tiposProRes : CapturaReglas.tiposComunes
        let fs = dev.formats.filter { tipos.contains(tipoDe($0)) && $0.supportedColorSpaces.contains(.sRGB) }
        let k = CapturaReglas.mejorVideo(fs.map { f in
            let d = CMVideoFormatDescriptionGetDimensions(f.formatDescription)
            let r = f.videoSupportedFrameRateRanges.first { $0.minFrameRate <= fps && $0.maxFrameRate >= fps }
            return CapturaReglas.Formato(ancho: Int(d.width), alto: Int(d.height), fpsMin: r?.minFrameRate ?? 0, fpsMax: r?.maxFrameRate ?? 0,
                                         diezBits: CapturaReglas.esDiezBits(tipoDe(f)),
                                         estabiliza: f.isVideoStabilizationModeSupported(.cinematic) || f.isVideoStabilizationModeSupported(.standard),
                                         binado: f.isVideoBinned)
        }, fps: fps)
        return k.map { fs[$0] }
    }

    /// El tamaño de la foto con esta luz, entre los que da el formato de ahora y sin pasar de `hasta` (lo que la salida deja).
    private static func medidaFoto(_ dev: AVCaptureDevice, iso: Double, hasta: CMVideoDimensions? = nil) -> CMVideoDimensions? {
        let ms = dev.activeFormat.supportedMaxPhotoDimensions.filter { m in
            hasta.map { m.width <= $0.width && m.height <= $0.height } ?? true
        }
        guard let m = CapturaReglas.medidaFoto(ms.map { .init(ancho: Int($0.width), alto: Int($0.height)) }, iso: iso) else { return nil }
        return ms.first { Int($0.width) == m.ancho && Int($0.height) == m.alto }
    }

    /// La mano quieta y HEVC en la salida de video (en la cola, con el formato ya puesto): solo lo que el teléfono dice que da.
    /// Antes la estabilización se pedía al apretar y la cámara se reacomodaba justo en los primeros cuadros de la toma.
    /// Devuelve si quedó en ProRes (solo si se pidió y el teléfono lo da).
    private func prepararVideo(_ t: M.Tipo, formato f: AVCaptureDevice.Format) -> Bool {
        guard let c = salidaVideo.connection(with: .video) else { return false }
        if c.isVideoStabilizationSupported {
            let modo: [CapturaReglas.Estabiliza: AVCaptureVideoStabilizationMode] = [.normal: .standard, .cine: .cinematic, .optica: .off]
            let elegido = CapturaReglas.estabilizacion(moment: t == .moments) { f.isVideoStabilizationModeSupported(modo[$0] ?? .off) }
            c.preferredVideoStabilizationMode = modo[elegido] ?? .off
        }
        guard salidaVideo.supportedOutputSettingsKeys(for: c).contains(AVVideoCodecKey) else { return false }
        let conProRes = t == .video && MandosCamara.R.maximo(mano) && CapturaReglas.tiposProRes.contains(Self.tipoDe(f))
            && salidaVideo.availableVideoCodecTypes.contains(.proRes422)
        if conProRes { salidaVideo.setOutputSettings([AVVideoCodecKey: AVVideoCodecType.proRes422], for: c) }
        else if salidaVideo.availableVideoCodecTypes.contains(.hevc) { salidaVideo.setOutputSettings([AVVideoCodecKey: AVVideoCodecType.hevc], for: c) }
        return conProRes
    }

    /// La salida de foto con lo mejor que da este teléfono (en la cola, con el formato de foto ya puesto).
    private func prepararFoto(_ dev: AVCaptureDevice) {
        guard sesion.outputs.contains(salidaFoto), salidaFoto.connection(with: .video) != nil else { return }
        // ProRAW, solo con el formato en RAW: encenderlo rehace la cámara.
        let raw = MandosCamara.R.maximo(mano) && salidaFoto.isAppleProRAWSupported
        if salidaFoto.isAppleProRAWEnabled != raw { salidaFoto.isAppleProRAWEnabled = raw }
        if let m = Self.medidaFoto(dev, iso: 0), m.width != salidaFoto.maxPhotoDimensions.width { salidaFoto.maxPhotoDimensions = m }
        if salidaFoto.isZeroShutterLagSupported { salidaFoto.isZeroShutterLagEnabled = true }
        if salidaFoto.isResponsiveCaptureSupported { salidaFoto.isResponsiveCaptureEnabled = true }
    }

    // MARK: - Lo que entrega la cámara

    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        guard error == nil, let data = photo.fileDataRepresentation() else {
            DispatchQueue.main.async { self.aviso = "No salió la foto. Prueba otra vez." }
            return
        }
        if photo.isRawPhoto {
            // El RAW espera a su foto: los dos se entregan juntos al terminar la toma.
            let u = FileManager.default.temporaryDirectory.appendingPathComponent("camara-\(UUID().uuidString).dng")
            guard (try? data.write(to: u, options: .atomic)) != nil else { return }
            let n = photo.resolvedSettings.uniqueID
            cola.async { self.fotosRaw[n]?.raw = u }
            return
        }
        let tipo = CGImageSourceCreateWithData(data as CFData, nil).flatMap { CGImageSourceGetType($0) as String? } ?? ""
        let u = FileManager.default.temporaryDirectory.appendingPathComponent("camara-\(UUID().uuidString)." + (tipo.contains("hei") ? "heic" : "jpg"))
        do { try data.write(to: u, options: .atomic) } catch {
            DispatchQueue.main.async { self.aviso = "No se pudo guardar la foto." }
            return
        }
        let n = photo.resolvedSettings.uniqueID
        cola.async {
            if self.fotosRaw[n] != nil { self.fotosRaw[n]?.foto = u; return }
            DispatchQueue.main.async { self.alTerminar?(.foto(u, raw: nil)) }
        }
    }

    func photoOutput(_ output: AVCapturePhotoOutput, didFinishCaptureFor resolvedSettings: AVCaptureResolvedPhotoSettings, error: Error?) {
        let n = resolvedSettings.uniqueID
        cola.async {
            guard let p = self.fotosRaw.removeValue(forKey: n) else { return }
            guard let foto = p.foto else {
                if let raw = p.raw { try? FileManager.default.removeItem(at: raw) }
                return
            }
            DispatchQueue.main.async { self.alTerminar?(.foto(foto, raw: p.raw)) }
        }
    }

    /// Los cuadros para Alma (Moments te dice qué grabar, T6). Llegan en su cola a la velocidad de la cámara (hasta 240 por
    /// segundo) y casi todos se sueltan aquí mismo: Alma mira 2 por segundo y ninguno mientras se graba (MomentsConsejo.toca →
    /// MomentsConsejoReglas.tocaMirar). El cuadro se mira en el teléfono y se suelta: no se guarda ni sale de aquí.
    func captureOutput(_ output: AVCaptureOutput, didOutput sb: CMSampleBuffer, from connection: AVCaptureConnection) {
        let ahora = ProcessInfo.processInfo.systemUptime
        // Cada cuadro: el parpadeo de las luces y, si está encendido, el histograma de las Guías (MedidorCuadros, barato).
        // Grabando no se mide nada: el teléfono entero es para la grabación.
        if let pb = CMSampleBufferGetImageBuffer(sb) { medidor.medir(pb, ahora: ahora) }
        // La ola de partículas del Moment (MomentoEfectos): un cuadro cada 1/20 s, solo mientras hay efecto.
        if cuadroOla.toca(ahora), let pb = CMSampleBufferGetImageBuffer(sb) { cuadroOla.tomar(pb) }
        // Lo que la persona eligió grabar se sigue 6 veces por segundo, nunca mientras se graba (MomentsConsejo.tocaSeguir).
        if consejo.tocaSeguir(ahora), let pb = CMSampleBufferGetImageBuffer(sb) { consejo.marcas.sujeto.seguir(pb, ahora: ahora) }
        guard consejo.toca(ahora), let pb = CMSampleBufferGetImageBuffer(sb) else { return }
        consejo.mirar(pb, ahora: ahora)
    }

    func fileOutput(_ output: AVCaptureFileOutput, didStartRecordingTo u: URL, from connections: [AVCaptureConnection]) {
        // Desde aquí cuenta el Marcador del Moment y el corte (la toma empieza aquí, no al apretar).
        let ahora = Date()
        DispatchQueue.main.async { self.empezoEn = ahora }
        // Si soltaron mientras la cámara arrancaba, se para ahora que de verdad graba (ObturadorReglas.Parada).
        cola.async { [weak self] in
            guard let self, self.parada.empezoDeVerdad(), self.salidaVideo.isRecording else { return }
            self.cerrarToma()
        }
    }

    func fileOutput(_ output: AVCaptureFileOutput, didFinishRecordingTo u: URL, from connections: [AVCaptureConnection], error: Error?) {
        // Un Moment termina «con error» al llegar a sus 5 s: si el archivo quedó bien, sirve.
        let bien = error == nil || ((error as NSError?)?.userInfo[AVErrorRecordingSuccessfullyFinishedKey] as? Bool ?? false)
        let t = tipoGrabando, fps = fpsGrabando, toma = tomaGrabando
        cola.async { [weak self] in
            self?.grabandoEnCola = false
            self?.medidor.pausa = false
            self?.parada.termino()
        }
        DispatchQueue.main.async {
            defer { self.hastaCerrarToma = nil }
            // El Moment sostenido termina aquí: si se tira y hasta dónde sirve (donde se soltó).
            var fin = self.sostener.termino(empezoEn: self.empezoEn?.timeIntervalSinceReferenceDate)
            self.ultimoFin = fin
            if t == .moments && fin.tirar { self.tirarToma = true }
            if t == .moments { fin.corte = M.corteUtil(fin.corte, fps: fps) }
            self.grabando = false
            self.ponerPro()   // lo que esperaba a que parara (volver a la cámara de siempre, otro lente)
            self.desde = nil
            let marca = self.marcaEn.map { O.marcaEnToma($0.timeIntervalSince(self.empezoEn ?? $0)) }
            self.marcaEn = nil
            if self.tirarToma {
                // Más corto que la presión mínima: no queda Moment (la vista ya lo dijo).
                self.tirarToma = false
                try? FileManager.default.removeItem(at: u)
                return
            }
            guard bien else {
                try? FileManager.default.removeItem(at: u)
                self.aviso = "Se cortó la grabación. Prueba otra vez."
                return
            }
            self.alTerminar?(t == .moments ? .moment(u, fps: fps, toma: toma, marca: marca, corte: fin.corte) : .video(u))
        }
    }
}

// MARK: - Lo que se mide en cada cuadro

/// Lo que se mide en cada cuadro de Moments, en la cola de los cuadros (Juan, 18-dic-2026): la luz media de cada cuadro para
/// saber si las luces laten (MomentoImagenReglas.hayParpadeo, cada 0,25 s sobre el último medio segundo) y, si está
/// encendido, el histograma de las Guías de cámara y la Guía de la toma (GuiaTomaReglas: una rejilla de luz de 32 × 24 y su
/// simetría, reflejo o capas), las dos 4 veces por segundo. Un punto de cada 16: barato aun a 240 cuadros. Si se
/// saltan cuadros (llegaron tarde), la serie vuelve a empezar (el parpadeo se mide con cuadros seguidos). Nada se guarda.
final class MedidorCuadros: @unchecked Sendable {
    typealias I = MomentoImagenReglas
    private let candado = NSLock()
    private var luces: [Double] = []
    private var ultimo = 0.0, revisado = 0.0, histoEn = 0.0, tomaEn = 0.0
    private var parpadeo = false
    private var luz = 0.0
    private var _fps = 0.0
    private var _pausa = false
    private var _histograma = false
    private var _toma = false
    private var _angulo = 90.0
    /// El análisis de la Guía de la toma va en su propia cola (la de los cuadros vuelve enseguida), uno a la vez.
    private let colaToma = DispatchQueue(label: "alma.camara.toma", qos: .utility)
    private var tomaOcupada = false
    /// El histograma nuevo (desde la cola de los cuadros).
    var alHistograma: (([Double]) -> Void)?
    /// La lectura de la Guía de la toma (nil: nada claro) y el tamaño del cuadro ya de pie (desde la cola de los cuadros).
    var alToma: ((GuiaTomaReglas.Lectura?, CGSize) -> Void)?

    /// Los cuadros por segundo de ahora (0 fuera de Moments: no se mide nada).
    var fps: Double {
        get { candado.lock(); defer { candado.unlock() }; return _fps }
        set { candado.lock(); _fps = newValue; luces.removeAll(); parpadeo = false; candado.unlock() }
    }

    /// Mientras se graba no se mide (la luz y el parpadeo ya se decidieron antes de grabar).
    var pausa: Bool {
        get { candado.lock(); defer { candado.unlock() }; return _pausa }
        set { candado.lock(); _pausa = newValue; candado.unlock() }
    }

    /// Si se calcula el histograma (Guías encendidas, en Moments y sin grabar).
    var histograma: Bool {
        get { candado.lock(); defer { candado.unlock() }; return _histograma }
        set { candado.lock(); _histograma = newValue; candado.unlock() }
    }

    /// Si se busca la Guía de la toma (puesta, en Moments y sin grabar).
    var toma: Bool {
        get { candado.lock(); defer { candado.unlock() }; return _toma }
        set { candado.lock(); _toma = newValue; candado.unlock() }
    }

    /// El giro de la vista previa (para poner de pie la rejilla de luz, como la ve Juan).
    var angulo: Double {
        get { candado.lock(); defer { candado.unlock() }; return _angulo }
        set { candado.lock(); _angulo = newValue; candado.unlock() }
    }

    /// Lo último medido: si las luces laten y la luz media.
    func estado() -> (parpadeo: Bool, luz: Double) {
        candado.lock(); defer { candado.unlock() }
        return (parpadeo, luz)
    }

    func medir(_ pb: CVPixelBuffer, ahora: Double) {
        candado.lock()
        if _pausa { candado.unlock(); return }
        let fps = _fps, conHisto = _histograma && ahora - histoEn >= 0.25
        if conHisto { histoEn = ahora }
        // Nunca en el mismo cuadro que el histograma (los dos costos no se suman) ni con un análisis todavía en curso.
        let conToma = _toma && !conHisto && !tomaOcupada && ahora - tomaEn >= GuiaTomaReglas.cada, angulo = _angulo
        if conToma { tomaEn = ahora; tomaOcupada = true }
        candado.unlock()
        guard fps > 0, CVPixelBufferGetPlaneCount(pb) >= 2,
              CVPixelBufferLockBaseAddress(pb, .readOnly) == kCVReturnSuccess else {
            if conToma { candado.lock(); tomaOcupada = false; candado.unlock() }   // la guía no queda trabada
            return
        }
        var l = 0.0
        var h: [Double] = []
        var rejilla: [Double] = []
        var imagen = CGSize.zero
        if let base = CVPixelBufferGetBaseAddressOfPlane(pb, 0) {
            let ancho = CVPixelBufferGetWidthOfPlane(pb, 0), alto = CVPixelBufferGetHeightOfPlane(pb, 0)
            let fila = CVPixelBufferGetBytesPerRowOfPlane(pb, 0)
            let bytes = UnsafeRawBufferPointer(start: base, count: fila * alto)
            l = I.luzMedia(bytes, ancho: ancho, alto: alto, fila: fila, paso: 16)
            if conHisto { h = GuiasCamaraReglas.histograma(bytes, ancho: ancho, alto: alto, fila: fila) }
            if conToma {
                // Del cuadro solo queda la rejilla de luz (32 × 24 números); el cuadro se suelta enseguida.
                rejilla = GuiaTomaReglas.rejilla(bytes, ancho: ancho, alto: alto, fila: fila)
                let t = MomentsMarcasReglas.imagenGirada(ancho: Double(ancho), alto: Double(alto), angulo: angulo)
                imagen = CGSize(width: t.ancho, height: t.alto)
            }
        }
        CVPixelBufferUnlockBaseAddress(pb, .readOnly)
        candado.lock()
        if ultimo > 0, ahora - ultimo > 1.5 / fps { luces.removeAll() }
        ultimo = ahora
        luz = l
        luces.append(l)
        let cabe = max(8, Int(0.5 * fps))
        if luces.count > cabe { luces.removeFirst(luces.count - cabe) }
        if ahora - revisado >= 0.25 {
            revisado = ahora
            parpadeo = I.hayParpadeo(luces: luces, fps: fps)
        }
        candado.unlock()
        if conHisto, !h.isEmpty { alHistograma?(h) }
        if conToma {
            // De pie como en la pantalla y se busca la composición, fuera de la cola de los cuadros.
            let r = rejilla, img = imagen
            colaToma.async { [weak self] in
                guard let self else { return }
                let g = GuiaTomaReglas.girar(r, columnas: GuiaTomaReglas.columnas, angulo: angulo)
                self.alToma?(GuiaTomaReglas.analizar(g.valores, columnas: g.columnas, siguiendo: true), img)
                self.candado.lock(); self.tomaOcupada = false; self.candado.unlock()
            }
        }
    }
}

// MARK: - La pantalla de la cámara en vivo

/// Un Moment recién grabado, por revisar.
struct MomentPorRevisar: Identifiable {
    var id = UUID()
    let url: URL
    let fps: Double
    /// El zoom y la luz con que se grabó (para la imagen propia al armarlo, T7).
    var toma = MomentoImagenReglas.Toma()
    /// El segundo del Marcador del Moment dentro de la toma (ObturadorReglas), si lo hay: la revisión abre centrada ahí.
    var marca: Double? = nil
    /// Hasta dónde sirve la toma: donde se soltó el obturador (ObturadorReglas.Sostener.Fin.corte).
    var corte: Double? = nil
    /// Cuándo se grabó, y el look de su rollo en ese momento (MomentsGuardadoReglas.PorGuardar).
    var fecha = Date()
    var look: CamaraReglas.Look? = nil
    var retoque: CamaraReglas.Retoque? = nil
}

struct CamaraEnVivoVista: View {
    typealias M = MomentsReglas
    typealias R = CamaraReglas
    typealias G = CamaraGiroReglas
    typealias O = ObturadorReglas
    typealias E = EncabezadoMomentsReglas
    /// El rollo abierto (CamaraVista lo cambia con el chip sin cerrar la cámara).
    let rolloId: UUID
    /// La X: cierra la Cámara.
    let cerrarCamara: () -> Void
    /// La última toma: abre el rollo (la tira, el recorte y «Cerrar rollo»).
    let verRollo: () -> Void
    /// El chip «Rollo nuevo ▾»: nil = un rollo nuevo; si no, el rollo anterior que se sigue.
    let cambiarRollo: (UUID?) -> Void
    @StateObject private var camara = CamaraEnVivo()
    @ObservedObject private var rollos = RollosCamara.shared
    @State private var zoomAlTocar: Double?
    /// Las Guías de cámara (GuiasCamaraReglas): lo que está encendido, guardado en el teléfono.
    @AppStorage(GuiasCamaraReglas.clave) private var guiasDatos: Data = Data()
    private var guias: GuiasCamaraReglas.Guias { GuiasCamaraReglas.leer(guiasDatos) }
    @State private var moment: MomentPorRevisar?
    @State private var destello = false
    @State private var guardando: String?
    /// Grabar un Moment al abrir (CamaraEnVivo.grabarAlAbrir): cuándo se pidió, hasta que la cámara quede lista.
    @State private var grabarSolo: Date?
    @State private var creador = false
    /// «Tus Moments», a un toque (CapaMomentsGuardados).
    @State private var tusMoments = false
    @State private var elegirRollo = false
    /// El acomodo de ahora: con una medida de paso a medio giro (0 × 0), se queda el de antes (CamaraGiroReglas.horizontal).
    @State private var horizontal = false
    /// El Obturador de goma (Moments v3, T2): quién sostiene el Moment y desde cuándo lo dice camara.sostener (una sola
    /// puerta de salida); aquí, dónde quedó el marcador en el anillo.
    @State private var marcaAnillo: Double?
    @Environment(\.scenePhase) private var escena
    /// El iPad tiene su propio punto para el obturador (se sostiene por los costados también en vertical).
    private var aparato: O.Aparato { UIDevice.current.userInterfaceIdiom == .pad ? .ipad : .iphone }
    /// El área útil de la Cámara: los puntos del obturador (ObturadorReglas.lugar) se miden aquí.
    private static let espacio = "camara-area"
    @State private var haptica = HapticaObturador()
    /// Los efectos al grabar (Moments v3, T3; MomentoEfectos y MomentoSonido): cuándo se apretó y cuándo se soltó.
    @State private var efectosDesde: Date?
    @State private var efectosSoltado: Date?
    /// El Momento mágico en pantalla (MomentoEfectosReglas.Magia): cuándo empieza a verse.
    @State private var efectosMagia: Date?
    /// El encabezado de Moments (EncabezadoMomentsReglas): flota sobre la imagen y se esconde solo.
    @State private var encabezado = E.Estado()

    private var rollo: R.Rollo? { rollos.rollo(rolloId) }
    /// Alma aconseja desde la isla (T6) solo con la Cámara en Moments, lista, sin grabar y sin nada encima (ni la revisión de
    /// un Moment ni el Modo creador).
    private var almaMira: Bool { camara.tipo == .moments && camara.lista && !camara.grabando && moment == nil && !creador && !tusMoments }
    private var look: R.Look { rollo?.look ?? .cine }
    /// La tira de controles en Moments, donde van las marcas del zoom: sale con su botón.
    @State private var controlesEnMoments = false
    @State private var medidaVisor = CGSize(width: 390, height: 660)
    /// Dónde van la regla y las tomas de lo elegido para que nada se tape (ControlesProReglas.sitio).
    private var sitioMoments: MandosCamara.R.Sitio {
        MandosCamara.R.sitio(abierta: controlesEnMoments, tomas: almaMira, acostado: medidaVisor.width > medidaVisor.height)
    }

    var body: some View {
        GeometryReader { g in
            let valida = G.medidaValida(ancho: g.size.width, alto: g.size.height)
            let ancho = G.medida(Double(g.size.width)), alto = G.medida(Double(g.size.height))
            // El obturador va en el punto de los mapas de calor de cada aparato (ObturadorReglas.lugar): abajo al centro en el
            // iPhone vertical; en el borde derecho a media altura en el iPhone horizontal y en el iPad.
            let lugar = O.lugar(ancho: ancho, alto: alto, aparato: aparato)
            let placa = valida ? lugar.lado == .derechaAlMedio : (horizontal || aparato == .ipad)
            // Lo alto del área segura de arriba (la isla o el notch): en Moments la imagen sube hasta ahí; los controles no.
            let arriba = CGFloat(E.imagenSube(camara.tipo, arriba: Double(g.safeAreaInsets.top)))
            Group {
                if camara.tipo != .moments { imagenEsElControl(lugar, ancho: ancho, alto: alto, seguro: g.safeAreaInsets) }
                else if placa { placaClasica(lugar, arriba: arriba) } else { perillasAlPulgar(lugar, alto: alto, arriba: arriba) }
            }
            .frame(width: CGFloat(ancho), height: CGFloat(alto))
            .coordinateSpace(.named(Self.espacio))
            .onAppear { horizontal = G.horizontal(ancho: g.size.width, alto: g.size.height, antes: horizontal) }
            .onChange(of: g.size) { _, t in horizontal = G.horizontal(ancho: t.width, alto: t.height, antes: horizontal) }
        }
        // Los efectos al grabar un Moment: una capa encima de todo (la onda cruza toda la pantalla), nunca en el archivo.
        .overlayPreferenceValue(PuntosEfectos.self) { p in efectos(p) }
        // Moments te dice qué grabar (T6): Alma en la isla con su consejo, encima de la Cámara; calla al grabar.
        .overlay { MomentsConsejoIsla(consejo: camara.consejo, enMoments: almaMira, guia: camara.guiaToma, movimiento: camara.guiaToma.movimiento) }
        .background(EstiloCamara.negro.ignoresSafeArea())
        .preferredColorScheme(.dark)
        .statusBarHidden(true)
        .onAppear {
            camara.alTerminar = { recibir($0) }
            conectarPro()
            // Un apretón que llegó mientras la cámara abría se cumple al quedar lista (ObturadorReglas.Pendiente).
            camara.alEmpezarSolo = { empezoMoment() }
            traerEncabezado()
            tomarTipoPedido()
            camara.abrir()
            intentarGrabarSolo()   // después de abrir: la cámara arranca antes de grabar
            MomentoSonido.shared.preparar()
        }
        // Con la cámara ya abierta, otro pedido (el control «Moment»): pone su tipo.
        .onReceive(NotificationCenter.default.publisher(for: .abrirCamara)) { _ in tomarTipoPedido(); intentarGrabarSolo() }
        // Grabar un Moment al abrir: graba apenas la cámara queda lista.
        .onChange(of: camara.lista) { _, l in if l { intentarGrabarSolo() } }
        .onDisappear {
            grabarSolo = nil
            // La Cámara se va: el Moment sostenido se corta por la misma puerta que soltar.
            salirMoment(nil, por: .vistaSeFue)
            terminarEfectos(corto: true)
            camara.cuadroOla.encender(false)
            camara.guiaToma.movimiento.poner(false, grabando: false, zoom: 1)   // y su giroscopio
            camara.consejo.marcas.sujeto.soltar()   // el enfoque vuelve a automático
            camara.cerrar()
        }
        // La app se va al fondo con el dedo encima: también corta.
        .onChange(of: escena) { _, f in
            if f == .background { salirMoment(nil, por: .appSeFue); camara.alFondo() }
            if f == .active { camara.alFrente() }
        }
        .onChange(of: camara.grabando) { _, g in if !g { paroLaGrabacion() } }
        // El encabezado de Moments: al grabar se esconde ya; al volver a Moments se ve un momento y se esconde solo.
        .onChange(of: enPantallaGrabando) { _, g in if g { withAnimation(.easeIn(duration: E.anima)) { encabezado.esconder() } } }
        .onChange(of: camara.tipo) { _, t in if E.seEsconde(t) { traerEncabezado() } }
        // Otro rollo (el chip): lo que se grabe desde ahora entra a ese.
        .onChange(of: rolloId) { _, _ in camara.alTerminar = { recibir($0) }; conectarPro() }
        .sheet(isPresented: $elegirRollo) {
            ElegirRolloCamara(abierto: rolloId) { cambiarRollo($0) }
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
                .presentationCornerRadius(28)
        }
        .onChange(of: moment == nil) { _, sinMoment in
            // Mientras se revisa un Moment la cámara descansa (a 240 cuadros gasta).
            if sinMoment { camara.abrir() } else { camara.cerrar() }
        }
        .fullScreenCover(item: $moment) { m in
            RevisarMomentVista(rolloId: rolloId, moment: m) { moment = nil }
        }
        .fullScreenCover(isPresented: $creador) { CreadorCamaraVista(rolloId: rolloId) }
        .onChange(of: creador) { _, abierto in
            // Mientras se crea, la cámara descansa.
            if abierto { camara.cerrar() } else { camara.abrir() }
        }
        .modifier(CapaMomentsGuardados(camara: camara, abierto: $tusMoments, ocupada: creador))
    }

    // MARK: Foto y Video, C · La imagen es el control (Juan, 24-dic-2026; ControlesPro.swift)

    /// La imagen de borde a borde con todo encima. El obturador sigue en su punto (ObturadorReglas.lugar), con AUTO de un lado y el
    /// control elegido del otro; la tira de controles, abajo.
    private func imagenEsElControl(_ l: O.Lugar, ancho: Double, alto: Double, seguro s: EdgeInsets) -> some View {
        let columna = l.lado == .derechaAlMedio
        let encabezado = 62.0, altoTira = Double(TiraPro.alto), medio = O.lado / 2
        let m = MandosCamara.R.marco(ancho: ancho + Double(s.leading + s.trailing), alto: alto + Double(s.top + s.bottom),
                                     foto: camara.tipo == .foto, encabezado: Double(s.top) + encabezado)
        // De la pantalla entera al área útil.
        let x = m.x - Double(s.leading), y = m.y - Double(s.top)
        let tira = columna ? alto - altoTira - 4 : l.y - medio - 8 - altoTira
        let anchoTira = columna ? ancho - O.columnaDerecha : ancho
        let boton = 26.0
        return ZStack(alignment: .topLeading) {
            visor(bajan: CGFloat(max(0, encabezado - y)), suben: CGFloat(max(0, y + m.alto - tira - 6)))
                .frame(width: CGFloat(m.ancho), height: CGFloat(m.alto))
                .clipped()
                .position(x: CGFloat(x + m.ancho / 2), y: CGFloat(y + m.alto / 2))
            VStack(spacing: 0) {
                LinearGradient(colors: [.black.opacity(0.62), .clear], startPoint: .top, endPoint: .bottom).frame(height: s.top + 90)
                Spacer(minLength: 0)
                LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black.opacity(0.74), location: 0.34), .init(color: .black.opacity(0.88), location: 1)],
                               startPoint: .top, endPoint: .bottom).frame(height: CGFloat(alto - tira + 30) + s.bottom)
            }
            .ignoresSafeArea()
            .allowsHitTesting(false)
            HStack(alignment: .center) {
                botonCerrar
                Spacer(minLength: 8)
                tipos
                Spacer(minLength: 8)
                ultimaToma
            }
            .padding(.horizontal, 16)
            .frame(width: CGFloat(ancho), height: CGFloat(encabezado))
            ReglaPro(pro: camara.pro)
                .frame(width: CGFloat(anchoTira), height: 200, alignment: .bottom)
                .position(x: CGFloat(anchoTira / 2), y: CGFloat(tira - 4 - 100))
            TiraPro(pro: camara.pro)
                .frame(width: CGFloat(anchoTira))
                .position(x: CGFloat(anchoTira / 2), y: CGFloat(tira + altoTira / 2))
            if columna {
                AutoPro(pro: camara.pro).position(x: CGFloat(l.x), y: CGFloat(l.y - medio - 10 - boton))
                EstePro(pro: camara.pro).position(x: CGFloat(l.x), y: CGFloat(l.y + medio + 10 + boton))
            } else {
                AutoPro(pro: camara.pro).position(x: 34 + 32, y: CGFloat(l.y))
                EstePro(pro: camara.pro).position(x: CGFloat(ancho) - 34 - 32, y: CGFloat(l.y))
                leyenda.frame(width: CGFloat(ancho)).position(x: CGFloat(ancho / 2), y: CGFloat(min(alto - 12, l.y + medio + 22)))
            }
            disparador.position(x: CGFloat(l.x), y: CGFloat(l.y))
            SenalPro(pro: camara.pro)
                .position(x: CGFloat(anchoTira / 2), y: CGFloat(max(encabezado + 80, (tira + encabezado) / 2 - 30)))
        }
        .frame(width: CGFloat(ancho), height: CGFloat(alto))
    }

    /// Los controles leen y cambian el look del rollo abierto.
    private func conectarPro() {
        let id = rolloId
        camara.pro.rollo = { RollosCamara.shared.rollo(id) }
        camara.pro.cambiarRollo = { f in RollosCamara.shared.cambiar(id, f) }
    }

    // MARK: Vertical, B · Perillas al pulgar

    /// El iPhone vertical: el obturador al centro, con su centro justo en `l.y` (ObturadorReglas.lugar): la fila del
    /// obturador y, debajo, el Momento mágico (a las 4:30) y la línea de cómo se usa; la imagen toma lo que queda arriba.
    private func perillasAlPulgar(_ l: O.Lugar, alto: Double, arriba: CGFloat) -> some View {
        let abajo = CGFloat(max(O.abajoMinimo, alto - l.y - O.lado / 2))
        let d = O.desplazamientoMagico()
        // En Moments el encabezado flota (EncabezadoMomentsReglas) y la imagen sube hasta el borde de arriba, de lado a lado.
        let flota = E.seEsconde(camara.tipo)
        let fila = HStack(alignment: .center) {
            botonCerrar
            Spacer(minLength: 8)
            tipos
            Spacer(minLength: 8)
            ultimaToma
        }
        .padding(.horizontal, 16).padding(.top, 6)
        return VStack(spacing: 12) {
            if !flota { fila }
            visor(bajan: flota ? arriba + CGFloat(E.avisosBajan(camara.tipo)) : 0)
                .clipShape(UnevenRoundedRectangle(topLeadingRadius: flota ? 0 : 22, bottomLeadingRadius: 22,
                                                  bottomTrailingRadius: 22, topTrailingRadius: flota ? 0 : 22, style: .continuous))
                .padding(.horizontal, flota ? 0 : 10)
                // El encabezado flota sobre la imagen ya subida (de la orilla de la pantalla hacia abajo).
                .overlay(alignment: .top) { if flota { encabezadoFlotante(fila, arriba: arriba) } }
                .padding(.top, -arriba)
            ZStack(alignment: .top) {
                HStack(alignment: .center) {
                    perillaLook(64)
                    Spacer(minLength: 6)
                    disparador
                    Spacer(minLength: 6)
                    perillaZoom(64)
                }
                .padding(.horizontal, 22)
                .frame(height: CGFloat(O.lado))
                leyenda.padding(.bottom, 8).frame(maxHeight: .infinity, alignment: .bottom)
                if camara.tipo == .moments {
                    GeometryReader { b in
                        botonMagico.position(x: b.size.width / 2 + CGFloat(d.x), y: CGFloat(O.lado / 2 + d.y))
                    }
                }
            }
            .frame(height: CGFloat(O.lado) + abajo)
        }
    }

    // MARK: Horizontal, A · Placa clásica

    /// En el borde derecho (iPhone horizontal e iPad): el obturador y su Momento mágico en el punto exacto (`l`, en puntos del
    /// área útil), en la columna derecha, con la X arriba y la última toma abajo.
    private func placaClasica(_ l: O.Lugar, arriba: CGFloat) -> some View {
        let d = O.desplazamientoMagico()
        // En Moments la placa flota sobre la imagen y se esconde sola (EncabezadoMomentsReglas); la imagen sube hasta arriba.
        let flota = E.seEsconde(camara.tipo)
        let placa = HStack(alignment: .center) {
            // La X sube aquí: la columna derecha queda para el obturador, su Momento mágico y la última toma.
            botonCerrar
            perillaLook(46)
            Spacer(minLength: 8)
            VStack(spacing: 4) { tipos; leyenda }
            Spacer(minLength: 8)
            perillaZoom(46)
        }
        .padding(.horizontal, 20).padding(.vertical, 6)
        return VStack(spacing: 0) {
            if !flota {
                placa.background(
                    LinearGradient(colors: [EstiloCamara.boton, EstiloCamara.cuerpo], startPoint: .top, endPoint: .bottom)
                        .overlay(Rectangle().fill(EstiloCamara.raya).frame(height: 1), alignment: .bottom)
                        .ignoresSafeArea(edges: .top)
                )
            }
            HStack(spacing: 12) {
                visor(bajan: flota ? arriba + CGFloat(E.avisosBajan(camara.tipo)) : 0)
                    .clipShape(UnevenRoundedRectangle(topLeadingRadius: flota ? 0 : 18, bottomLeadingRadius: 18,
                                                      bottomTrailingRadius: 18, topTrailingRadius: flota ? 0 : 18, style: .continuous))
                    .overlay(alignment: .top) { if flota { encabezadoFlotante(placa, arriba: arriba) } }
                    .padding(.top, -arriba)
                GeometryReader { c in
                    let f = c.frame(in: .named(Self.espacio))
                    ZStack {
                        VStack(spacing: 10) {
                            Spacer(minLength: 4)
                            ultimaToma
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .padding(.vertical, 10)
                        disparador.position(x: CGFloat(l.x) - f.minX, y: CGFloat(l.y) - f.minY)
                        if camara.tipo == .moments {
                            botonMagico.position(x: CGFloat(l.x + d.x) - f.minX, y: CGFloat(l.y + d.y) - f.minY)
                        }
                    }
                }
                .frame(width: CGFloat(O.columnaDerecha))
            }
            .padding(.leading, 12).padding(.trailing, CGFloat(O.margenDerecho)).padding(.top, flota ? 0 : 8).padding(.bottom, 6)
        }
    }

    // MARK: El encabezado de Moments (EncabezadoMomentsReglas)

    /// En Moments el encabezado no ocupa lugar: flota sobre la imagen con una sombra para leerse, respeta la isla y se esconde
    /// solo. Escondido, queda una franja invisible arriba: un toque o deslizar hacia abajo lo trae.
    @ViewBuilder private func encabezadoFlotante<C: View>(_ contenido: C, arriba: CGFloat) -> some View {
        if encabezado.seVe(camara.tipo, grabando: enPantallaGrabando) {
            contenido
                .padding(.top, arriba)
                .padding(.bottom, 14)
                .background(LinearGradient(colors: [.black.opacity(0.72), .black.opacity(0)], startPoint: .top, endPoint: .bottom)
                    .allowsHitTesting(false))
                // Usarlo lo deja otro rato.
                .simultaneousGesture(TapGesture().onEnded { traerEncabezado() })
                .transition(.move(edge: .top).combined(with: .opacity))
        } else {
            Color.clear
                .frame(height: arriba + CGFloat(E.franja))
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0).onEnded { v in
                    if E.trae(dx: Double(v.translation.width), dy: Double(v.translation.height)) { traerEncabezado() }
                })
                .accessibilityElement()
                .accessibilityLabel("Mostrar los controles de arriba")
                .accessibilityAddTraits(.isButton)
                .accessibilityAction { traerEncabezado() }
        }
    }

    /// Trae el encabezado de Moments y lo esconde solo a los segundos de EncabezadoMomentsReglas.seVe.
    private func traerEncabezado() {
        guard let v = withAnimation(.easeOut(duration: E.anima), { encabezado.traer(grabando: enPantallaGrabando) }) else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + E.seVe) {
            withAnimation(.easeIn(duration: E.anima)) { encabezado.vencio(v) }
        }
    }

    // MARK: Piezas

    private var botonCerrar: some View {
        Button { cerrarCamara() } label: {
            Image(systemName: "xmark").font(.system(size: 16, weight: .bold)).frame(width: 44, height: 44)
                .background(Circle().fill(EstiloCamara.boton))
        }
        .buttonStyle(.plain)
        .foregroundStyle(EstiloCamara.tinta)
        .disabled(camara.grabando)
        .opacity(camara.grabando ? 0.4 : 1)
        .accessibilityLabel("Cerrar la Cámara")
    }

    /// Foto · Video · Moments, en palabras.
    private var tipos: some View {
        HStack(spacing: 6) {
            ForEach(Array(M.Tipo.allCases.enumerated()), id: \.offset) { k, t in
                if k > 0 { Text("·").font(EstiloCamara.mono(13)).foregroundStyle(EstiloCamara.gris.opacity(0.6)) }
                Button { camara.poner(t) } label: {
                    Text(t.nombre.uppercased())
                        .font(EstiloCamara.mono(13))
                        .foregroundStyle(camara.tipo == t ? EstiloCamara.ambar : EstiloCamara.gris)
                        .padding(.vertical, 8).padding(.horizontal, 4)
                }
                .buttonStyle(.plain)
                .disabled(camara.grabando)
                .accessibilityAddTraits(camara.tipo == t ? .isSelected : [])
            }
            // El cuarto tipo: el Modo creador (CreadorCamaraReglas), con las tomas de este rollo como Tu material.
            Text("·").font(EstiloCamara.mono(13)).foregroundStyle(EstiloCamara.gris.opacity(0.6))
            Button { creador = true } label: {
                Text(CreadorCamaraReglas.nombre.uppercased())
                    .font(EstiloCamara.mono(13))
                    .foregroundStyle(EstiloCamara.ambar)
                    .padding(.vertical, 8).padding(.horizontal, 4)
            }
            .buttonStyle(.plain)
            .disabled(camara.grabando)
            .accessibilityLabel("Modo creador")
        }
        .lineLimit(1)
        .minimumScaleFactor(0.8)
    }

    /// La última toma del rollo (un toque abre el rollo) y cuántas lleva.
    private var ultimaToma: some View {
        Button { verRollo() } label: {
            ZStack(alignment: .bottomTrailing) {
                Group {
                    if let r = rollo, let t = r.tomas.last { MiniaturaToma(rollo: r, toma: t) }
                    else { Image(systemName: "film").foregroundStyle(EstiloCamara.gris) }
                }
                .frame(width: 44, height: 56)
                .background(EstiloCamara.cuerpo)
                .clipShape(RoundedRectangle(cornerRadius: 9))
                .overlay(RoundedRectangle(cornerRadius: 9).stroke(EstiloCamara.raya))
                Text(R.dos(rollo?.tomas.count ?? 0)).font(EstiloCamara.mono(10)).foregroundStyle(EstiloCamara.negro)
                    .padding(.horizontal, 4).padding(.vertical, 1)
                    .background(Capsule().fill(EstiloCamara.ambar)).offset(x: 6, y: 6)
            }
        }
        .buttonStyle(.plain)
        .disabled(camara.grabando)
        .accessibilityLabel(R.cuantas(rollo?.tomas.count ?? 0) + " en el rollo. Ver el rollo")
    }

    private var leyenda: some View {
        var partes: [String] = ["LOOK " + look.nombre.uppercased(), M.etiqueta(camara.zoomVisible)]
        if camara.tipo == .moments && camara.fpsMoment > 0 { partes.append(MomentoImagenReglas.leyendaLuz(fps: camara.fpsMoment, divisor: camara.divisorLuz, antiparpadeo: camara.antiparpadeo)) }
        return VStack(spacing: 3) {
            Text(partes.joined(separator: " · ")).font(EstiloCamara.mono(11)).foregroundStyle(EstiloCamara.gris).lineLimit(1)
            // Cómo se usa un Moment, en pequeño (MomentsReglas.comoSeUsa).
            if let ayuda = M.comoSeUsa(camara.tipo, grabando: camara.grabando) {
                Text(ayuda).font(EstiloCamara.texto(11)).foregroundStyle(EstiloCamara.gris.opacity(0.85)).lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
        }
    }

    private func perillaLook(_ t: CGFloat) -> some View {
        let todos = R.Look.allCases
        let i = todos.firstIndex(of: look) ?? 0
        return PerillaCamara(titulo: "LOOK", valor: look.nombre, indice: i, cuenta: todos.count, tamano: t,
                             siguiente: { ponerLook(todos[(i + 1) % todos.count]) },
                             anterior: { ponerLook(todos[(i - 1 + todos.count) % todos.count]) })
    }

    private func perillaZoom(_ t: CGFloat) -> some View {
        let ms = camara.marcas
        let i = M.marcaCercana(camara.zoomVisible, marcas: ms).flatMap { ms.firstIndex(of: $0) }
            ?? (ms.lastIndex(where: { $0 <= camara.zoomVisible }) ?? 0)
        return PerillaCamara(titulo: "ZOOM", valor: M.etiqueta(camara.zoomVisible), indice: i, cuenta: ms.count, tamano: t,
                             siguiente: { camara.otraMarca(1) }, anterior: { camara.otraMarca(-1) })
    }

    private func ponerLook(_ l: R.Look) {
        rollos.cambiar(rolloId) { $0.look = l }
    }

    private var disparador: some View {
        let enMoments = camara.tipo == .moments
        return TimelineView(.animation(minimumInterval: 1.0 / 30, paused: enMoments ? !camara.sostener.enCurso : !camara.grabando)) { ctx in
            let s = camara.desde.map { ctx.date.timeIntervalSince($0) } ?? 0
            if enMoments {
                // El Obturador de goma, dos modos (ObturadorReglas): un toque graba 5 s solo con su conteo; dejar presionado graba
                // hasta soltar (mínimo 1 s); apretar más fuerte marca. Cuenta con camara.sostener, no con la cámara: al cortar
                // deja de contar al instante. Activo aunque la cámara siga abriendo: el apretón se guarda (Pendiente).
                let c = camara.sostener.cuenta(t: ctx.date.timeIntervalSinceReferenceDate)
                ObturadorMoment(grabando: c != nil, toque: camara.sostener.esToque, avance: M.avance(c ?? 0), segundos: c ?? 0, marca: marcaAnillo,
                                activo: camara.permiso != false && guardando == nil,
                                apretar: { apretarMoment(.dedo) }, soltar: { salirMoment(.dedo, por: .soltar) }, marcar: { momentoMagico() })
                    // De aquí sale la onda de los efectos (MomentoEfectos).
                    .anchorPreference(key: PuntosEfectos.self, value: .bounds) { PuntosEfectos.Valor(obturador: $0) }
            } else {
                DisparadorCamara(tipo: camara.tipo, grabando: camara.grabando, avance: M.avance(s), activo: camara.lista && guardando == nil) {
                    disparar()
                }
            }
        }
    }

    /// La imagen en vivo con el look aproximado, las marcas del zoom, el reloj de la grabación y los avisos. `bajan`: en Moments
    /// la imagen sube bajo la isla y el encabezado escondido; los avisos de arriba bajan esto para quedar a la vista.
    /// `suben`: en Foto y Video, lo de abajo de la imagen queda encima de la tira de controles.
    private func visor(bajan: CGFloat, suben: CGFloat = 0) -> some View {
        let a = MandosCamara.R.enVivo(look.ajuste, rollo?.retoque)
        let enMoments = camara.tipo == .moments
        return ZStack {
            EstiloCamara.cuerpo
            if camara.permiso == false {
                sinPermiso
            } else {
                PreviaCamara(camara: camara)
                    .saturation(a.saturacion)
                    .contrast(a.contraste)
                    .brightness(a.brillo)
                    .overlay(Color(red: 1, green: 0.6, blue: 0.25).opacity(a.calidez * 0.14).allowsHitTesting(false))
                    .overlay(Color(red: 0.10, green: 0.55, blue: 0.60).opacity(a.teal).allowsHitTesting(false))
                    .overlay(Color.white.opacity(a.desvanecido * 0.08).allowsHitTesting(false))
                    // La viñeta del look, a lo ancho y alto del visor (no es una esfera: la roca solo la dibuja RocaAlma).
                    .overlay(EllipticalGradient(colors: [.clear, .black.opacity(a.vineta * 0.5)], center: .center, startRadiusFraction: 0.45, endRadiusFraction: 0.8)
                        .allowsHitTesting(false))
                    // Alma marca lo que reconoce (Moments te dice qué grabar, rebanada 2): encima de la imagen y en su mismo
                    // acomodo; solo hay marcas con el consejo vivo (Moments, sin grabar, la isla a la vista).
                    .overlay(MomentsMarcasVista(marcas: camara.consejo.marcas))
                    // Las Guías de cámara (Juan, 18-dic-2026): cuadrícula, nivel, datos e histograma; nunca llegan al archivo.
                    .overlay {
                        TimelineView(.periodic(from: .now, by: 0.25)) { _ in
                            // Los datos ya están en la tira de controles en Foto y Video.
                            GuiasCamaraVista(guias: guias, datos: guias.datos && enMoments && camara.aviso == nil && guardando == nil ? camara.datosGuias() : nil,
                                             histograma: camara.tipo == .moments ? camara.histogramaVivo : [])
                        }
                    }
                    // La Guía de la toma (Juan, 18-dic-2026: eligió B · Guía con flecha): solo en Moments y sin grabar; se apaga
                    // en el botón de las Guías. Se redibuja sola con cada lectura (GuiaTomaVivo), no la pantalla entera.
                    .overlay {
                        if guiaTomaPuesta { GuiaTomaVista(vivo: camara.guiaToma, movimiento: camara.guiaToma.movimiento, bajan: bajan, nivel: guias.nivel) }
                    }
                    // La Guía de movimiento (Juan, 24-dic-2026): el camino que se propone y que sigue vivo mientras graba.
                    .overlay {
                        if guiaMovimientoPuesta { GuiaMovimientoVista(vivo: camara.guiaToma.movimiento, bajan: bajan) }
                    }
                    .contentShape(Rectangle())
                    // Los botones de volumen son el obturador, como la cámara del iPhone (ObturadorReglas.volumen): en Moments,
                    // apretar graba y soltar para; con el dedo grabando, marcan.
                    .background(BotonesVolumenCamara { apretado in
                        guard guardando == nil else { return }
                        switch O.volumen(camara.tipo, apretado: apretado, grabandoCon: camara.sostener.quienMarca) {
                        case .disparar: if camara.lista { disparar() }
                        case .apretar: apretarMoment(.volumen)
                        case .soltar: salirMoment(.volumen, por: .soltar)
                        case .marcar: momentoMagico()
                        case .nada: break
                        }
                    })
                    .gesture(
                        DragGesture(minimumDistance: 6)
                            .onChanged { v in
                                // Con la tira de controles abierta, a los lados cambia el elegido; arriba y abajo, el zoom.
                                if controlesEnMoments, camara.pro.deslizar(dx: Double(v.translation.width), dy: Double(v.translation.height), ancho: Double(medidaVisor.width) - 2 * sitioMoments.reglaLado) { return }
                                let ini = zoomAlTocar ?? camara.zoomDispositivo
                                if zoomAlTocar == nil { zoomAlTocar = ini }
                                camara.zoomArrastre(desde: ini, dy: v.translation.height)
                            }
                            .onEnded { _ in
                                if camara.pro.soltarDedo() { return }
                                zoomAlTocar = nil
                                // Zoom con calidad: al soltar, el formato que da más detalle con este zoom.
                                camara.revisarFormatoPorZoom()
                            }
                    )
                    // Un toque elige qué se graba (Juan, 24-dic-2026); deslizar sigue siendo el zoom.
                    .modifier(TocarParaElegir(sujeto: camara.consejo.marcas.sujeto, puesto: almaMira))
                    .accessibilityElement()
                    .accessibilityLabel(enMoments ? "La imagen de la cámara. Desliza hacia arriba para acercar y hacia abajo para alejar." : "La imagen de la cámara. Los controles están en la tira de abajo.")
                    .accessibilityValue(valorVisor)
                    .accessibilityAdjustableAction { d in
                        switch d {
                        case .increment: camara.otraMarca(1)
                        case .decrement: camara.otraMarca(-1)
                        default: break
                        }
                    }
                if !enMoments {
                    GestosPro(pro: camara.pro, tocar: { p in camara.pro.toco(p); camara.enfocarEn(p) },
                              zoomEmpieza: { zoomAlTocar = camara.zoomDispositivo },
                              zoom: { e in camara.zoomArrastre(desde: zoomAlTocar ?? camara.zoomDispositivo, dy: -log2(max(0.01, e)) * M.puntosPorDoble) },
                              zoomTermina: { zoomAlTocar = nil; camara.revisarFormatoPorZoom() })
                    FocoPro(pro: camara.pro)
                }
                // Lo elegido, su × y sus tomas: encima de la imagen, y solo sus botones reciben toques.
                if almaMira { ElegirSujetoVista(sujeto: camara.consejo.marcas.sujeto, marcas: camara.consejo.marcas, conTomas: guias.toma, abajo: CGFloat(sitioMoments.tomasAbajo)) }
                VStack {
                    if enPantallaGrabando { reloj } else { chips }
                    Spacer()
                    if enMoments { AvisoEnFotos() }
                    if let t = guardando ?? camara.aviso {
                        Text(t).font(EstiloCamara.texto(13, .semibold)).foregroundStyle(EstiloCamara.tinta)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 14).padding(.vertical, 8).background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(.black.opacity(0.7)))
                            .frame(minHeight: 44)
                            .contentShape(Rectangle())
                            .onTapGesture { if camara.tocaReintentar { camara.reintentar() } }
                            .allowsHitTesting(camara.tocaReintentar)
                            .accessibilityAddTraits(camara.tocaReintentar ? .isButton : [])
                    }
                    if enMoments && controlesEnMoments {
                        ReglaPro(pro: camara.pro)
                            .padding(.horizontal, CGFloat(sitioMoments.reglaLado))
                            .padding(.bottom, CGFloat(sitioMoments.reglaSube))
                    }
                    if enMoments && controlesEnMoments {
                        HStack(spacing: 0) { botonGuias; TiraPro(pro: camara.pro, conAuto: true); botonControles }
                    } else {
                        SinRegla(pro: camara.pro) {
                            marcasZoom
                                .frame(maxWidth: .infinity)
                                .overlay(alignment: .leading) { botonGuias }
                                .overlay(alignment: .trailing) { if enMoments { botonControles } }
                        }
                    }
                }
                .padding(12)
                .padding(.top, bajan)
                .padding(.bottom, suben)
                // Un toque graba sus 5 s solo: el conteo 1, 2, 3, 4, 5, grande en la imagen (ObturadorReglas.conteo).
                conteoToque
                if destello { Color.white.opacity(0.85).allowsHitTesting(false) }
            }
        }
        // El polvo dorado de los efectos se centra en la imagen (MomentoEfectos).
        .anchorPreference(key: PuntosEfectos.self, value: .bounds) { PuntosEfectos.Valor(imagen: $0) }
        .background(GeometryReader { g in Color.clear.onAppear { medidaVisor = g.size }.onChange(of: g.size) { _, m in medidaVisor = m } })
        .onAppear { ponerHistograma() }
        .onChange(of: guiasDatos) { _, _ in ponerHistograma() }
        .onChange(of: camara.grabando) { _, _ in ponerHistograma() }
        .onChange(of: camara.tipo) { _, _ in ponerHistograma() }
        .onChange(of: almaMira) { _, _ in ponerHistograma() }
    }

    /// Lo que VoiceOver dice del visor: el zoom y, con la Guía de la toma, qué hacer («Alma guía la toma: capas, lista»).
    private var valorVisor: String {
        let zoom = "Zoom " + M.etiqueta(camara.zoomVisible)
        guard guiaMovimientoPuesta, let v = camara.guiaToma.movimiento.voz ?? camara.guiaToma.voz else { return zoom }
        return zoom + " · " + v
    }

    /// La Guía de la toma se busca y se dibuja con la guía puesta y cuando Alma mira (Moments, lista, sin grabar y sin nada
    /// encima): la misma regla que el consejo de la isla.
    private var guiaTomaPuesta: Bool { guias.toma && almaMira }

    /// La Guía de movimiento sigue también mientras se graba un Moment (solo con el giroscopio).
    private var guiaMovimientoPuesta: Bool { guiaTomaPuesta || (guias.toma && grabandoMoment) }
    private var grabandoMoment: Bool { camara.tipo == .moments && camara.grabando }

    /// El histograma y la Guía de la toma se calculan solo con su guía encendida y sin grabar (en Moments: la salida de
    /// cuadros vive ahí).
    private func ponerHistograma() {
        if camara.tipo != .moments { camara.consejo.marcas.sujeto.soltar() }   // elegir qué se graba es de Moments
        camara.medidor.histograma = guias.histograma && !camara.grabando
        camara.medidor.toma = guiaTomaPuesta
        camara.guiaToma.encender(guiaTomaPuesta)
        camara.guiaToma.movimiento.poner(guiaMovimientoPuesta, grabando: grabandoMoment, zoom: camara.zoomVisible)
    }

    /// El botón de las Guías de cámara, abajo a la izquierda de la imagen: cuadrícula, nivel, datos, histograma y la Guía de la
    /// toma. Mientras graba no se cambia (las guías siguen a la vista).
    private var botonGuias: some View {
        Menu {
            Picker("Cuadrícula", selection: guia(\.cuadricula)) {
                ForEach(GuiasCamaraReglas.Cuadricula.allCases, id: \.self) { Text($0.nombre).tag($0) }
            }
            Toggle("Nivel", isOn: guia(\.nivel))
            Toggle("Datos de la cámara", isOn: guia(\.datos))
            if camara.tipo == .moments {
                Toggle("Histograma", isOn: guia(\.histograma))
                Toggle("Guía de la toma y del movimiento", isOn: guia(\.toma))
                Divider()
                InterruptorEnFotos()
            } else {
                Toggle("Histograma (solo en Moments)", isOn: .constant(false)).disabled(true)
                Toggle("Guía de la toma (solo en Moments)", isOn: .constant(false)).disabled(true)
            }
        } label: {
            Image(systemName: "grid")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(EstiloCamara.tinta)
                .frame(width: 30, height: 30)
                .background(Circle().fill(Color.black.opacity(0.55)))
                .frame(minWidth: 44, minHeight: 44)
        }
        .disabled(camara.grabando)
        .accessibilityLabel(camara.tipo == .moments ? "Guías de cámara y guardar en Fotos" : "Guías de cámara")
    }

    /// En Moments, el botón que cambia las marcas del zoom por la tira de controles (y de vuelta).
    private var botonControles: some View {
        Button { controlesEnMoments.toggle() } label: {
            Image(systemName: controlesEnMoments ? "xmark" : "slider.horizontal.3")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(EstiloCamara.tinta)
                .frame(width: 30, height: 30)
                .background(Circle().fill(Color.black.opacity(0.55)))
                .frame(minWidth: 44, minHeight: 44)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(controlesEnMoments ? "Cerrar los controles" : "Controles de la cámara")
    }

    private func guia<V>(_ k: WritableKeyPath<GuiasCamaraReglas.Guias, V>) -> Binding<V> {
        Binding(get: { guias[keyPath: k] }, set: { v in
            var g = guias
            g[keyPath: k] = v
            guiasDatos = GuiasCamaraReglas.guardar(g)
        })
    }

    /// La capa de los efectos al grabar un Moment (MomentoEfectos), mientras viven: la onda sale del obturador y el polvo se
    /// centra en la imagen. Sin efecto no hay capa (ni bucle de animación).
    @ViewBuilder private func efectos(_ p: PuntosEfectos.Valor) -> some View {
        if let d = efectosDesde, let o = p.obturador, let i = p.imagen {
            GeometryReader { geo in
                let b = geo[o]
                MomentoEfectos(desde: d, soltado: efectosSoltado, centro: CGPoint(x: b.midX, y: b.midY), imagen: geo[i], tamano: geo.size,
                               cuadro: camara.cuadroOla, magia: efectosMagia)
            }
            .ignoresSafeArea()
            .allowsHitTesting(false)
        }
    }

    private var sinPermiso: some View {
        VStack(spacing: 14) {
            Image(systemName: "camera.fill").font(.system(size: 34)).foregroundStyle(EstiloCamara.gris)
            Text("Para tomar fotos, videos y Moments, la Cámara de Alma necesita tu permiso de cámara.")
                .font(EstiloCamara.texto(15)).multilineTextAlignment(.center).foregroundStyle(EstiloCamara.tinta)
            Button {
                if let u = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(u) }
            } label: {
                Text("Abrir Ajustes").font(EstiloCamara.texto(15, .bold)).foregroundStyle(EstiloCamara.negro)
                    .padding(.horizontal, 24).padding(.vertical, 12).background(Capsule().fill(EstiloCamara.ambar))
            }
            .buttonStyle(.plain)
        }
        .padding(28)
    }

    /// ×0,5 · ×1 · ×2 sobre la imagen; la de ahora en ámbar.
    private var marcasZoom: some View {
        let ahora = M.marcaCercana(camara.zoomVisible, marcas: camara.marcas)
        return HStack(spacing: 8) {
            ForEach(camara.marcas, id: \.self) { m in
                // Entre marcas, la de abajo muestra el zoom de ahora (×1,4), como la cámara del iPhone.
                let entre = ahora == nil && m == camara.marcas.last(where: { $0 <= camara.zoomVisible })
                let elegida = ahora == m || entre
                Button { camara.irAMarca(m) } label: {
                    Text(entre ? M.etiqueta(camara.zoomVisible) : M.etiqueta(m))
                        .font(EstiloCamara.mono(12))
                        .foregroundStyle(elegida ? EstiloCamara.negro : EstiloCamara.tinta)
                        .frame(minWidth: 44, minHeight: 36)
                        .background(Circle().fill(elegida ? EstiloCamara.ambar : Color.black.opacity(0.55)).frame(width: 40, height: 40))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Zoom " + M.etiqueta(m))
            }
        }
    }

    /// Arriba de la imagen: el rollo y, en Moments, todos los Moments guardados.
    private var chips: some View {
        HStack(spacing: 8) {
            chipRollo
            if camara.tipo == .moments { chipTusMoments }
        }
        // Se tocan en 44 pt sin correr lo que va debajo.
        .padding(.vertical, -6)
    }

    /// «Tus Moments», a un toque (Juan, 1-ene-2027: «¿Dónde puedo ver como todos los moments que he tomado?»).
    private var chipTusMoments: some View {
        Button { tusMoments = true } label: {
            HStack(spacing: 6) {
                Image(systemName: "square.grid.2x2.fill").font(.system(size: 10, weight: .bold))
                Text("TUS MOMENTS").font(EstiloCamara.mono(12)).lineLimit(1)
            }
            .foregroundStyle(EstiloCamara.tinta)
            .padding(.horizontal, 14).padding(.vertical, 8)
            .background(Capsule().fill(.black.opacity(0.6)))
            .overlay(Capsule().stroke(EstiloCamara.raya))
            .frame(minHeight: 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(guardando != nil || camara.grabando)
        .accessibilityLabel("Tus Moments. Ver todos los que has guardado")
    }

    /// El chip de arriba: «Rollo nuevo ▾» (o el nombre del rollo que se sigue). Abre «Tus rollos» para seguir uno anterior o
    /// empezar otro, sin cerrar la cámara (Juan, 14-dic-2026). Mientras graba se ve el reloj en su lugar.
    private var chipRollo: some View {
        Button { elegirRollo = true } label: {
            HStack(spacing: 6) {
                Text(R.chip(rollo, nuevo: rollos.esNuevo(rolloId)).uppercased()).font(EstiloCamara.mono(12)).lineLimit(1)
                Image(systemName: "chevron.down").font(.system(size: 10, weight: .bold))
            }
            .foregroundStyle(EstiloCamara.tinta)
            .padding(.horizontal, 14).padding(.vertical, 8)
            .background(Capsule().fill(.black.opacity(0.6)))
            .overlay(Capsule().stroke(EstiloCamara.raya))
            .frame(minHeight: 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(guardando != nil)
        .accessibilityLabel(R.chip(rollo, nuevo: rollos.esNuevo(rolloId)) + ". Seguir un rollo anterior o empezar otro")
    }

    /// Lo que la pantalla muestra como grabando: en Moments, mientras el dedo (o el volumen) sostiene; en Video, la cámara.
    private var enPantallaGrabando: Bool { camara.tipo == .moments ? camara.sostener.enCurso : camara.grabando }

    /// El conteo de un toque (1, 2, 3, 4, 5), grande en el centro de la imagen, solo mientras ese toque graba sus 5 s.
    @ViewBuilder private var conteoToque: some View {
        if camara.tipo == .moments && camara.sostener.esToque {
            TimelineView(.periodic(from: .now, by: 0.1)) { ctx in
                let n = O.conteo(camara.sostener.cuenta(t: ctx.date.timeIntervalSinceReferenceDate) ?? 0)
                Text("\(n)")
                    .font(.system(size: 112, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(EstiloCamara.crema)
                    .shadow(color: .black.opacity(0.55), radius: 12)
                    .contentTransition(.numericText(countsDown: false))
                    .animation(.spring(response: 0.3, dampingFraction: 0.6), value: n)
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }

    /// Grabando: el punto rojo y el reloj (en un Moment, lo que falta de sus 5 s, contado con el dedo).
    @ViewBuilder private var reloj: some View {
        if enPantallaGrabando {
            TimelineView(.periodic(from: .now, by: 0.1)) { ctx in
                let s = camara.tipo == .moments
                    ? (camara.sostener.cuenta(t: ctx.date.timeIntervalSinceReferenceDate) ?? 0)
                    : (camara.desde.map { ctx.date.timeIntervalSince($0) } ?? 0)
                HStack(spacing: 8) {
                    Circle().fill(EstiloCamara.rojo).frame(width: 9, height: 9)
                    Text(textoReloj(s))
                        .font(EstiloCamara.mono(13)).foregroundStyle(EstiloCamara.tinta)
                }
                .padding(.horizontal, 12).padding(.vertical, 6).background(Capsule().fill(.black.opacity(0.65)))
            }
        } else if camara.tipo == .moments && camara.grabando {
            // Ya soltaste y la cámara completa lo que el lento necesita con esta luz (cerrarToma).
            Text("TERMINANDO · NO TE MUEVAS")
                .font(EstiloCamara.mono(13)).foregroundStyle(EstiloCamara.tinta)
                .padding(.horizontal, 12).padding(.vertical, 6).background(Capsule().fill(.black.opacity(0.65)))
        }
    }

    private func textoReloj(_ s: Double) -> String {
        guard camara.tipo == .moments else { return M.reloj(s) }
        let falta: String = R.segundos(max(0, M.segundos - s))
        return "MOMENT · " + falta.uppercased()
    }

    // MARK: Acciones

    private func disparar() {
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        switch camara.tipo {
        case .foto:
            camara.tomarFoto()
            destello = true
            withAnimation(.easeOut(duration: 0.25)) { destello = false }
        case .video:
            camara.grabando ? camara.parar() : camara.grabar()
        case .moments:
            // Moments se graba manteniendo el Obturador de goma (apretarMoment / salirMoment).
            break
        }
    }

    // MARK: El Obturador de goma (Moments v3, T2)

    /// Apretar (el dedo o un volumen): graba al instante, con su golpecito y el latido que sube. Si la cámara todavía abre, el
    /// apretón se guarda y empieza solo al quedar lista (camara.alEmpezarSolo). (VoiceOver aprieta sin soltar: graba los 5 s
    /// enteros y la cámara para sola.)
    private func apretarMoment(_ mano: O.Mano) {
        guard guardando == nil, camara.apretar(mano) else { return }
        empezoMoment()
    }

    /// Empezó un Moment (al apretar, o el apretón guardado al quedar lista la cámara).
    private func empezoMoment() {
        marcaAnillo = nil
        haptica.toque()
        haptica.empezarLatido()
        empezarEfectos()
    }

    /// **La única salida del Moment** en la pantalla (soltar el dedo o el volumen, el toque cancelado o perdido, la Cámara que
    /// se va, la app que se va): camara.salir decide (ObturadorReglas.Sostener.salir). Un toque sigue solo hasta sus 5 s con el
    /// conteo (el latido y los efectos siguen hasta que la cámara para); dejar presionado menos de 1 s sigue hasta cumplir 1 s;
    /// si no, corta al instante. Solo si la Cámara o la app se van antes de 1 s no queda Moment (se tira).
    private func salirMoment(_ mano: O.Mano?, por s: O.Salida) {
        guard case .parar(let tira) = camara.salir(mano, por: s) else { return }
        if tira {
            haptica.corto()
            terminarEfectos(corto: true)
            marcaAnillo = nil
        } else {
            haptica.pararLatido()
            terminarEfectos()
        }
    }

    /// El botón **Momento mágico** (Juan, 16-dic-2026: «al presionarlo se ejecuta la misma acción que tenemos con el press
    /// fuerte»): junto al obturador, a las 4:30. Llama a `momentoMagico()`, lo mismo que la presión fuerte. Vale mientras el
    /// Moment está en curso (sostenido, un toque que corre solo o completando su segundo).
    private var botonMagico: some View {
        BotonMomentoMagico(activo: camara.sostener.enCurso) { momentoMagico() }
    }

    /// **El Momento mágico: un solo punto de entrada.** Lo llaman la presión fuerte sobre el obturador, el botón Momento mágico
    /// y un volumen con el dedo grabando. Deja el Marcador del Moment (golpe rigid y su raya en el anillo) y su efecto en
    /// pantalla (Juan, 16-dic-2026): las partículas se doran desde el centro, laten dos anillos, sube polvo dorado y suena la
    /// campanita (MomentoEfectosReglas.Magia; nunca más de uno por `espera`).
    private func momentoMagico() {
        guard camara.grabando, camara.tipo == .moments, let c = camara.sostener.cuenta(t: CamaraEnVivo.ahora()) else { return }
        camara.marcar()
        haptica.marca()
        marcaAnillo = M.avance(c)
        efectoMagico()
    }

    /// El efecto del Momento mágico en la capa de los efectos (si está viva) y la campanita.
    private func efectoMagico() {
        guard let d = efectosDesde, efectosSoltado == nil else { return }
        let t = Date().timeIntervalSince(d)
        guard MomentoEfectosReglas.Magia.puede(ultima: efectosMagia.map { $0.timeIntervalSince(d) }, ahora: t) else { return }
        let inicio = MomentoEfectosReglas.Magia.inicio(ahora: t)
        efectosMagia = d.addingTimeInterval(inicio)
        DispatchQueue.main.asyncAfter(deadline: .now() + max(0, inicio - t)) { MomentoSonido.shared.campana() }
    }

    /// La cámara dejó de grabar: si el dedo seguía, fue a los 5 s (golpe firme). Todo vuelve a suelto.
    private func paroLaGrabacion() {
        if camara.ultimoFin?.lleno == true { haptica.lleno() } else { haptica.pararLatido() }
        terminarEfectos()
    }

    // MARK: Los efectos al grabar (Moments v3, T3)

    /// Al apretar: nace la capa (la onda y el polvo llegan con el golpe, MomentoEfectosReglas.golpe) y suena la subida en reversa.
    private func empezarEfectos() {
        efectosDesde = Date()
        efectosSoltado = nil
        efectosMagia = nil
        camara.cuadroOla.encender(true)
        MomentoSonido.shared.empezar()
    }

    /// Al soltar (o a los 5 s): el barrido de vuelta y todo se va en MomentoEfectosReglas.sale; luego la capa se quita. `corto`:
    /// un toque corto (todavía no se veía nada): se quita ya, sin barrido.
    private func terminarEfectos(corto: Bool = false) {
        guard let d = efectosDesde, efectosSoltado == nil else { return }
        MomentoSonido.shared.terminar(corto: corto)
        if corto {
            efectosDesde = nil
            efectosMagia = nil
            camara.cuadroOla.encender(false)
            return
        }
        efectosSoltado = Date()
        DispatchQueue.main.asyncAfter(deadline: .now() + MomentoEfectosReglas.sale + 0.05) {
            if efectosDesde == d {
                efectosDesde = nil
                efectosSoltado = nil
                efectosMagia = nil
                camara.cuadroOla.encender(false)
            }
        }
    }

    /// El tipo que pidió el control «Moment» (CamaraEnVivo.tipoAlAbrir), una sola vez; sin pedido, queda como estaba.
    /// También toma el pedido de grabar al abrir (CamaraEnVivo.grabarAlAbrir), una sola vez.
    private func tomarTipoPedido() {
        if let d = CamaraEnVivo.grabarAlAbrir { CamaraEnVivo.grabarAlAbrir = nil; grabarSolo = d }
        guard let t = CamaraEnVivo.tipoAlAbrir else { return }
        CamaraEnVivo.tipoAlAbrir = nil
        camara.poner(t)
    }

    /// **Grabar un Moment** (Camino › Capture a moment, Juan 22-dic-2026): con la cámara lista en Moments, graba como un
    /// toque (5 s solos, con su golpecito, latido, efectos y conteo) por las mismas puertas que el dedo: apretarMoment y
    /// salirMoment. Si la cámara tarda más de AccionRapidaReglas.grabarHasta en quedar lista, no graba sola.
    private func intentarGrabarSolo() {
        guard let d = grabarSolo else { return }
        guard AccionRapidaReglas.grabarAun(segundosDesdePedido: Date().timeIntervalSince(d)) else { grabarSolo = nil; return }
        guard camara.lista, camara.tipo == .moments, !camara.grabando, moment == nil, guardando == nil else { return }
        grabarSolo = nil
        apretarMoment(.dedo)
        salirMoment(.dedo, por: .soltar)
    }

    private func recibir(_ h: CamaraEnVivo.Hecho) {
        switch h {
        case .foto(let u, let raw):
            Task {
                if let t = await rollos.agregar(u, tipo: .foto, a: rolloId) {
                    if let raw { rollos.guardarRaw(raw, rolloId, t.id) }
                } else {
                    if let raw { try? FileManager.default.removeItem(at: raw) }
                    camara.aviso = "No se pudo guardar la foto en el rollo."
                }
            }
        case .video(let u):
            guardando = "Guardando el video en el rollo…"
            Task {
                if await rollos.agregar(u, tipo: .video, a: rolloId) == nil { camara.aviso = "No se pudo guardar el video en el rollo." }
                guardando = nil
            }
        case .moment(let u, let fps, let toma, let marca, let corte):
            marcaAnillo = nil
            // Antes de verse queda apartada en la carpeta de la app: si la revisión se corta, no se pierde (MomentsGuardado).
            let p = MomentsGuardadoReglas.PorGuardar(rollo: rolloId, fecha: Date(), fps: fps, zoom: toma.zoom, isoRelativo: toma.isoRelativo,
                                                     escala: toma.escala, marca: marca, corte: corte, look: rollo?.look, retoque: rollo?.retoque)
            let seVe = camara.enPantalla
            let url = MomentsGuardado.shared.apartar(u, p, revisar: seVe)
            if seVe { moment = MomentPorRevisar(p, url: url) }
        }
    }
}

// MARK: - Perilla, botón y vista previa

/// Una perilla de cámara clásica: moleteada, con su raya ámbar que gira a cada paso. Un toque pasa a lo que sigue.
struct PerillaCamara: View {
    let titulo: String
    let valor: String
    let indice: Int
    let cuenta: Int
    var tamano: CGFloat = 64
    let siguiente: () -> Void
    let anterior: () -> Void
    @Environment(\.accessibilityReduceMotion) private var sinMovimiento

    private var angulo: Double { cuenta > 1 ? -120 + 240 * Double(indice) / Double(cuenta - 1) : 0 }

    var body: some View {
        VStack(spacing: 4) {
            Button {
                UISelectionFeedbackGenerator().selectionChanged()
                siguiente()
            } label: {
                ZStack {
                    Circle().fill(LinearGradient(colors: [Color(white: 0.27), Color(white: 0.08)], startPoint: .top, endPoint: .bottom))
                    ForEach(0 ..< 40, id: \.self) { k in
                        Capsule().fill(Color.white.opacity(0.14)).frame(width: 1.5, height: tamano * 0.1)
                            .offset(y: -tamano * 0.42).rotationEffect(.degrees(Double(k) * 9))
                    }
                    Circle().fill(EstiloCamara.cuerpo).padding(tamano * 0.17)
                        .overlay(Circle().stroke(Color.white.opacity(0.06)).padding(tamano * 0.17))
                    Capsule().fill(EstiloCamara.ambar).frame(width: 3, height: tamano * 0.2)
                        .offset(y: -tamano * 0.2)
                        .rotationEffect(.degrees(angulo))
                        .animation(sinMovimiento ? nil : .spring(response: 0.35, dampingFraction: 0.7), value: indice)
                }
                .frame(width: tamano, height: tamano)
                .overlay(Circle().stroke(EstiloCamara.raya))
                .shadow(color: .black.opacity(0.5), radius: 0, y: 3)
            }
            .buttonStyle(.plain)
            Text(titulo).font(EstiloCamara.mono(10)).foregroundStyle(EstiloCamara.gris)
            Text(valor).font(EstiloCamara.texto(12, .semibold)).foregroundStyle(EstiloCamara.ambar)
                .lineLimit(1).minimumScaleFactor(0.7)
        }
        .frame(width: max(tamano, 80))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(titulo.capitalized)
        .accessibilityValue(valor)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { siguiente() }
        .accessibilityAdjustableAction { d in
            switch d {
            case .increment: siguiente()
            case .decrement: anterior()
            default: break
            }
        }
    }
}

/// El botón grande: crema para la foto, rojo para el video (cuadrado mientras graba), ámbar para el Moment con su anillo de 5 s.
struct DisparadorCamara: View {
    typealias M = MomentsReglas
    let tipo: M.Tipo
    let grabando: Bool
    let avance: Double
    var activo = true
    let accion: () -> Void

    var body: some View {
        Button(action: accion) {
            ZStack {
                Circle().stroke(EstiloCamara.crema, lineWidth: 5).frame(width: 84, height: 84)
                if tipo == .moments && grabando {
                    Circle().trim(from: 0, to: avance)
                        .stroke(EstiloCamara.ambar, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                        .frame(width: 84, height: 84)
                }
                switch tipo {
                case .foto:
                    Circle().fill(EstiloCamara.crema).frame(width: 68, height: 68)
                case .video:
                    RoundedRectangle(cornerRadius: grabando ? 8 : 34, style: .continuous).fill(EstiloCamara.rojo)
                        .frame(width: grabando ? 32 : 68, height: grabando ? 32 : 68)
                case .moments:
                    Circle().fill(EstiloCamara.ambar).frame(width: grabando ? 56 : 68, height: grabando ? 56 : 68)
                        .overlay(Text("5 S").font(EstiloCamara.mono(12)).foregroundStyle(EstiloCamara.negro))
                }
            }
            .frame(width: 92, height: 92)
            .animation(.easeOut(duration: 0.18), value: grabando)
            .opacity(activo ? 1 : 0.45)
        }
        .buttonStyle(.plain)
        .disabled(!activo || (tipo == .moments && grabando))
        .accessibilityLabel(M.etiquetaBoton(tipo, grabando: grabando))
    }
}

/// La vista de la imagen en vivo (AVCaptureVideoPreviewLayer). Una sola mientras la cámara vive: la hace CamaraEnVivo.previa.
final class VistaPreviaCamara: UIView {
    override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
    var capa: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
}

/// La caja del visor: lleva dentro la única vista previa de la cámara, llenándolo. Al girar el teléfono SwiftUI hace otra caja
/// (el otro acomodo) y la nueva se lleva la misma vista: la capa, su sesión y el giro no se rehacen (CamaraGiroReglas).
struct PreviaCamara: UIViewRepresentable {
    let camara: CamaraEnVivo

    func makeUIView(context: Context) -> UIView {
        let caja = UIView()
        caja.backgroundColor = .black
        caja.clipsToBounds = true
        poner(en: caja)
        return caja
    }

    func updateUIView(_ caja: UIView, context: Context) {
        if camara.previa.superview == nil { poner(en: caja) }
    }

    private func poner(en caja: UIView) {
        let v = camara.previa
        if v.superview !== caja {
            v.removeFromSuperview()
            v.frame = caja.bounds
            v.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            caja.addSubview(v)
        }
        camara.previaPuesta()
    }

    /// Solo suelta la vista si sigue en esta caja (si ya se la llevó la caja del otro acomodo, no se toca). La sesión no se
    /// suelta aquí: la capa es una sola y la cámara la suelta al irse.
    static func dismantleUIView(_ caja: UIView, coordinator: ()) {
        caja.subviews.forEach { $0.removeFromSuperview() }
    }
}

// MARK: - Los botones de volumen como obturador

/// Los botones de volumen (y el de Acción o el Control de cámara, donde los haya) disparan mientras la cámara está abierta,
/// como en la cámara del iPhone (Juan, 15-dic-2026). Usa AVCaptureEventInteraction (iOS 17.2): solo actúa con la sesión de
/// cámara corriendo, así que con la cámara en pausa (revisando un Moment, el Creador) el volumen vuelve a ser volumen.
struct BotonesVolumenCamara: UIViewRepresentable {
    /// true al apretar, false al soltar.
    let evento: (Bool) -> Void

    final class Coordinador { var evento: (Bool) -> Void = { _ in } }

    func makeCoordinator() -> Coordinador { Coordinador() }

    func makeUIView(context: Context) -> UIView {
        let v = UIView()
        v.backgroundColor = .clear
        v.isUserInteractionEnabled = true
        context.coordinator.evento = evento
        if #available(iOS 17.2, *) {
            let c = context.coordinator
            v.addInteraction(AVCaptureEventInteraction { e in
                switch e.phase {
                case .began: c.evento(true)
                // Soltar o que iOS cancele el botón: los dos sueltan (toda salida corta el Moment).
                case .ended, .cancelled: c.evento(false)
                default: break
                }
            })
        }
        return v
    }

    func updateUIView(_ v: UIView, context: Context) { context.coordinator.evento = evento }
}
