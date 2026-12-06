import AVFoundation
import CryptoKit
import UIKit
import onnxruntime

/// La voz local de Claudio local y Maricarmen (Juan, 17-nov-2026). Las reglas están en VozKokoroReglas.swift y
/// FonemasES.swift (lógica pura, con pruebas); aquí lo que toca iOS:
/// · MotorVoz: una frase de texto → audio PCM de 16 bits. Dos motores: Kokoro (el modelo ONNX en el teléfono, con
///   onnxruntime, el mismo que ya trae sherpa-onnx para el Modo calle) y la voz del iPhone (AVSpeechSynthesizer).
/// · HablaPorFrases: dice un texto frase por frase con el motor del personaje; si Kokoro falla, no está o tarda, esa frase y
///   las que siguen van con la voz del iPhone, sin cortar la conversación.
/// · VocesLocales: los ajustes de cada personaje, la descarga del modelo y de las voces (con su suma de comprobación) y el
///   catálogo que se cambia sin otra versión de la app.
protocol MotorVoz: AnyObject {
    var nombre: String { get }
    /// Dice una frase: entrega el audio (PCM 16 bits mono a `hz`) en trozos y al final `fin(true)`; `fin(false)` si no pudo.
    /// Todo en el hilo principal.
    func sintetizar(_ frase: String, hz: Int, trozo: @escaping (Data) -> Void, fin: @escaping (Bool) -> Void)
    func cancelar()
}

// MARK: - La voz del iPhone

final class MotorIphone: MotorVoz {
    let nombre = "iphone"
    private let voz: AVSpeechSynthesisVoice?
    private let velocidad: Float, tono: Float, volumen: Float
    private let sintetizador = AVSpeechSynthesizer()
    private var convertidor: AVAudioConverter?
    private var vuelta = 0

    init(voz: AVSpeechSynthesisVoice?, ajustes a: ClaudioLocalReglas.Ajustes) {
        self.voz = voz; velocidad = a.velocidad; tono = a.tono; volumen = a.volumen
    }

    func sintetizar(_ frase: String, hz: Int, trozo: @escaping (Data) -> Void, fin: @escaping (Bool) -> Void) {
        vuelta += 1
        let mia = vuelta
        guard !frase.isEmpty, let formato = AVAudioFormat(commonFormat: .pcmFormatInt16, sampleRate: Double(hz), channels: 1, interleaved: true) else { fin(true); return }
        let u = AVSpeechUtterance(string: frase)
        u.voice = voz; u.rate = velocidad; u.pitchMultiplier = tono; u.volume = volumen
        u.preUtteranceDelay = 0; u.postUtteranceDelay = 0
        let hecho = Bandera()
        sintetizador.write(u) { [weak self] b in
            guard let pcm = b as? AVAudioPCMBuffer else { return }
            let datos = pcm.frameLength > 0 ? self?.convertir(pcm, a: formato) : nil
            DispatchQueue.main.async {
                guard let self, self.vuelta == mia, !hecho.on else { return }
                if let d = datos, !d.isEmpty { trozo(d); return }
                guard pcm.frameLength == 0 else { return }
                hecho.on = true
                fin(true)
            }
        }
    }

    func cancelar() { vuelta += 1; sintetizador.stopSpeaking(at: .immediate) }

    /// Un trozo de la voz del iPhone (22 kHz o lo que traiga) a PCM de 16 bits en `hz`.
    private func convertir(_ b: AVAudioPCMBuffer, a formato: AVAudioFormat) -> Data? {
        if convertidor == nil || convertidor?.inputFormat != b.format || convertidor?.outputFormat != formato { convertidor = AVAudioConverter(from: b.format, to: formato) }
        guard let c = convertidor else { return nil }
        let cap = AVAudioFrameCount(Double(b.frameLength) * formato.sampleRate / b.format.sampleRate) + 64
        guard let out = AVAudioPCMBuffer(pcmFormat: formato, frameCapacity: cap) else { return nil }
        var dado = false
        c.convert(to: out, error: nil) { _, st in
            if dado { st.pointee = .noDataNow; return nil }
            dado = true; st.pointee = .haveData; return b
        }
        guard out.frameLength > 0, let p = out.int16ChannelData else { return nil }
        return Data(bytes: p[0], count: Int(out.frameLength) * 2)
    }
}

/// Un sí/no que se marca desde otro hilo y se lee en el principal.
final class Bandera { var on = false }

// MARK: - Kokoro

final class MotorKokoro: MotorVoz {
    let nombre = "kokoro"
    let ajustes: VozKokoroReglas.Ajustes
    private let tabla: [Float]
    private let excepciones: [String: String]
    private var vuelta = 0
    /// Lo que se anota: cuánto tardó cada frase (para saber si el teléfono va bien con Kokoro).
    var paso: ((String) -> Void)?

    init(ajustes: VozKokoroReglas.Ajustes, tabla: [Float], excepciones: [String: String]) {
        self.ajustes = ajustes; self.tabla = tabla; self.excepciones = excepciones
    }
    /// El modelo todavía no está abierto: su primera frase tarda más (KokoroOnnx.estaAbierto).
    var fria: Bool { !KokoroOnnx.estaAbierto(VocesLocales.shared.modeloURL.path) }

    func sintetizar(_ frase: String, hz: Int, trozo: @escaping (Data) -> Void, fin: @escaping (Bool) -> Void) {
        vuelta += 1
        let mia = vuelta
        // En pasadas de hasta VozKokoroReglas.maxPasada fonemas (la memoria del modelo no crece sin tope).
        let pasadas = VozKokoroReglas.pasadas(FonemasES.frase(frase, acento: ajustes.acento, excepciones: excepciones))
        guard !pasadas.isEmpty else { fin(true); return }   // solo signos: nada que decir
        let estilos = tabla, velocidad = ajustes.velocidad
        let modelo = VocesLocales.shared.modeloURL.path
        let t0 = Date()
        KokoroOnnx.cola.async {
            let r: (Data?, String)
            do {
                let k = try KokoroOnnx.abrir(modelo)
                var m: [Float] = []
                for tk in pasadas { m += try k.generar(tokens: tk, estilo: VozKokoroReglas.estilo(estilos, tokens: tk.count), velocidad: velocidad) }
                r = (VozKokoroReglas.pcm16(m, a: hz), "")
            } catch { r = (nil, "\(error)") }
            let (datos, falla) = r
            DispatchQueue.main.async { [weak self] in
                guard let self, self.vuelta == mia else { return }
                guard let d = datos, !d.isEmpty else { self.paso?("Kokoro no pudo: " + (falla.isEmpty ? "sin audio" : falla)); fin(false); return }
                self.paso?(String(format: "Kokoro: %.1f s de voz en %.1f s", Double(d.count / 2) / Double(hz), Date().timeIntervalSince(t0)))
                for t in VozKokoroReglas.trozos(d, hz: hz) { trozo(t) }
                fin(true)
            }
        }
    }

    func cancelar() { vuelta += 1 }
}

/// El modelo de Kokoro abierto con onnxruntime (la API de C). Uno para toda la app, siempre en `cola`.
final class KokoroOnnx {
    enum Falla: Error, CustomStringConvertible {
        case sinApi, onnx(String), sinSalida
        var description: String {
            switch self { case .sinApi: return "onnxruntime no está"; case .onnx(let m): return m; case .sinSalida: return "el modelo no devolvió audio" }
        }
    }

    static let cola = DispatchQueue(label: "alma.kokoro", qos: .userInitiated)
    private static var abierto: KokoroOnnx? { didSet { candado.lock(); rutaAbierta = abierto?.ruta; candado.unlock() } }
    private static let candado = NSLock()
    private static var rutaAbierta: String?

    /// El modelo listo para usar (lo abre la primera vez, ~1 s). Solo desde `cola`.
    static func abrir(_ ruta: String) throws -> KokoroOnnx {
        if let k = abierto, k.ruta == ruta { return k }
        abierto = nil
        let k = try KokoroOnnx(ruta)
        abierto = k
        return k
    }
    /// ¿El modelo ya está abierto? (desde cualquier hilo). Guardia 6-dic-2026 (Hub #1400): con el modelo cerrado (la primera
    /// frase de la llamada, o después de soltarlo) Kokoro tarda más en su primer audio y no está trabado: VozNeuralReglas.sinAudio
    /// le da la espera de «fría», como a la voz gratis.
    static func estaAbierto(_ ruta: String) -> Bool { candado.lock(); defer { candado.unlock() }; return rutaAbierta == ruta }
    /// Suelta la memoria del modelo (iOS pide memoria o se borró el modelo); se vuelve a abrir al hablar.
    static func soltar() { cola.async { abierto = nil } }

    let ruta: String
    private let api: UnsafePointer<OrtApi>
    private var env: OpaquePointer?
    private var sesion: OpaquePointer?
    private var memoria: OpaquePointer?
    private var correrOpciones: OpaquePointer?

    private init(_ ruta: String) throws {
        self.ruta = ruta
        guard let base = OrtGetApiBase(), let dame = base.pointee.GetApi, let a = dame(UInt32(ORT_API_VERSION)) else { throw Falla.sinApi }
        api = a
        try revisar(api.pointee.CreateEnv!(ORT_LOGGING_LEVEL_WARNING, "kokoro", &env))
        var opciones: OpaquePointer?
        try revisar(api.pointee.CreateSessionOptions!(&opciones))
        defer { api.pointee.ReleaseSessionOptions!(opciones) }
        // Dos hilos, como la voz gratis: más hilos que los núcleos rápidos del iPhone solo suman memoria y calor.
        try revisar(api.pointee.SetIntraOpNumThreads!(opciones, 2))
        try revisar(api.pointee.CreateSession!(env, ruta, opciones, &sesion))
        try revisar(api.pointee.CreateCpuMemoryInfo!(OrtArenaAllocator, OrtMemTypeDefault, &memoria))
        // Tras cada pasada, la memoria del modelo vuelve a lo de antes (sin esto quedaba en lo de la pasada más larga).
        try revisar(api.pointee.CreateRunOptions!(&correrOpciones))
        try revisar(api.pointee.AddRunConfigEntry!(correrOpciones, "memory.enable_memory_arena_shrinkage", "cpu:0"))
    }

    deinit {
        if let o = correrOpciones { api.pointee.ReleaseRunOptions!(o) }
        if let m = memoria { api.pointee.ReleaseMemoryInfo!(m) }
        if let s = sesion { api.pointee.ReleaseSession!(s) }
        if let e = env { api.pointee.ReleaseEnv!(e) }
    }

    /// Fonemas (sin los ceros de los bordes), la fila del estilo (256) y la velocidad → la voz (−1…1, 24 kHz).
    func generar(tokens: [Int64], estilo: [Float], velocidad: Float) throws -> [Float] {
        let ids = [0] + tokens + [0]
        let pIds = UnsafeMutablePointer<Int64>.allocate(capacity: ids.count)
        let pEstilo = UnsafeMutablePointer<Float>.allocate(capacity: estilo.count)
        let pVel = UnsafeMutablePointer<Float>.allocate(capacity: 1)
        pIds.initialize(from: ids, count: ids.count)
        pEstilo.initialize(from: estilo, count: estilo.count)
        pVel.initialize(to: velocidad)
        var vIds: OpaquePointer?, vEstilo: OpaquePointer?, vVel: OpaquePointer?, salida: OpaquePointer?
        defer {
            for v in [vIds, vEstilo, vVel, salida] { if let v { api.pointee.ReleaseValue!(v) } }
            pIds.deallocate(); pEstilo.deallocate(); pVel.deallocate()
        }
        let fIds: [Int64] = [1, Int64(ids.count)], fEstilo: [Int64] = [1, Int64(estilo.count)], fVel: [Int64] = [1]
        try revisar(api.pointee.CreateTensorWithDataAsOrtValue!(memoria, pIds, ids.count * 8, fIds, 2, ONNX_TENSOR_ELEMENT_DATA_TYPE_INT64, &vIds))
        try revisar(api.pointee.CreateTensorWithDataAsOrtValue!(memoria, pEstilo, estilo.count * 4, fEstilo, 2, ONNX_TENSOR_ELEMENT_DATA_TYPE_FLOAT, &vEstilo))
        try revisar(api.pointee.CreateTensorWithDataAsOrtValue!(memoria, pVel, 4, fVel, 1, ONNX_TENSOR_ELEMENT_DATA_TYPE_FLOAT, &vVel))
        // Los nombres del modelo de onnx-community (fijo por su suma de comprobación).
        try "input_ids".withCString { n1 in
            try "style".withCString { n2 in
                try "speed".withCString { n3 in
                    try "waveform".withCString { o1 in
                        let entradas: [UnsafePointer<CChar>?] = [n1, n2, n3]
                        let valores: [OpaquePointer?] = [vIds, vEstilo, vVel]
                        let salidas: [UnsafePointer<CChar>?] = [o1]
                        try revisar(api.pointee.Run!(sesion, correrOpciones, entradas, valores, 3, salidas, 1, &salida))
                    }
                }
            }
        }
        guard let valor = salida else { throw Falla.sinSalida }
        var info: OpaquePointer?
        try revisar(api.pointee.GetTensorTypeAndShape!(valor, &info))
        defer { if let info { api.pointee.ReleaseTensorTypeAndShapeInfo!(info) } }
        var n = 0
        try revisar(api.pointee.GetTensorShapeElementCount!(info, &n))
        var datos: UnsafeMutableRawPointer?
        try revisar(api.pointee.GetTensorMutableData!(valor, &datos))
        guard let p = datos, n > 0 else { throw Falla.sinSalida }
        return Array(UnsafeBufferPointer(start: p.assumingMemoryBound(to: Float.self), count: n))
    }

    private func revisar(_ s: OpaquePointer?) throws {
        guard let s else { return }
        let m = api.pointee.GetErrorMessage!(s).map { String(cString: $0) } ?? "error de onnxruntime"
        api.pointee.ReleaseStatus!(s)
        throw Falla.onnx(m)
    }
}

// MARK: - Hablar por frases, con la voz neural siempre que se pueda

/// Dice un texto frase por frase con la voz neural del personaje (Voz local conversacional, VozNeuralReglas): la voz gratis
/// (Pocket) y, si esa frase falla o se traba, Kokoro; `ultimo` (la voz del iPhone) solo si ninguna neural pudo con esa
/// frase, y la siguiente vuelve a intentar la neural. Si el teléfono va lento, cada frase de la voz gratis se junta entera
/// antes de sonar (una pausa entre frases, la misma voz). Entre frases, una pausa según el signo. Todo en el hilo principal.
final class HablaPorFrases {
    private let cadena: [MotorVoz]
    private let ultimo: MotorVoz
    private let hz: Int
    /// Lo que se anota (también cuánto tarda la voz neural por frase).
    var paso: ((String) -> Void)? { didSet { for m in cadena { (m as? MotorKokoro)?.paso = paso; (m as? MotorPocket)?.paso = paso } } }
    /// El modo para el registro del Hub (llamada · calle · conferencia · claudio · maricarmen).
    var modo = "llamada"
    /// Hasta cuándo suena lo que ya se entregó (para saber cuándo volver a escuchar).
    private(set) var finCola: Date?

    private var frases: [String] = []
    private var indice = 0, intento = 0
    private var fallos: [VozNeuralReglas.Motor: Int] = [:]
    /// Cuánto tarda la voz gratis en armar un segundo de voz en este teléfono (lo último medido, guardado entre llamadas).
    private var ritmo: Double? = { let r = UserDefaults.standard.double(forKey: VozNeuralReglas.claveRitmo); return r > 0 ? r : nil }()
    private var juntando = false
    /// La oración de la voz gratis aún no suena: se junta hasta que alcance para no cortarse (VozNeuralReglas.soltar).
    private var suelta = true
    private var motorFrase: MotorVoz?, tipoFrase: VozNeuralReglas.Motor = .iphone
    private var inicioFrase = Date(), audioFrase = 0.0, trozosFrase = 0
    private var junto = Data()
    private var reloj: Timer?
    private var alTrozo: ((Data) -> Void)?, alFin: (() -> Void)?
    private var ultimoError: String?, anotoIphone = false
    /// Lo primero que suena de cada `decir` entra con fundido (VozNeuralReglas.fundido): sin golpe.
    private var fundir = false
    /// Si una frase va con la voz del iPhone, se anota en el Hub (no cuando la voz del iPhone se pidió a propósito).
    private let informar: Bool

    init(cadena: [MotorVoz], ultimo: MotorVoz, hz: Int, informar: Bool = true) {
        self.cadena = cadena; self.ultimo = ultimo; self.hz = hz; self.informar = informar
    }
    /// Un motor (o ninguno) y el de respaldo: lo de antes (Escuchar las voces, poner_voz, Modo Alice). Sin anotar en el Hub.
    convenience init(principal: MotorVoz?, respaldo: MotorVoz, hz: Int) {
        self.init(cadena: [principal].compactMap { $0 }, ultimo: respaldo, hz: hz, informar: false)
    }

    private var tipos: [VozNeuralReglas.Motor] { cadena.map(HablaPorFrases.tipo) }
    private static func tipo(_ m: MotorVoz) -> VozNeuralReglas.Motor { m is MotorPocket ? .pocket : m is MotorKokoro ? .kokoro : .iphone }
    private static func nombre(_ t: VozNeuralReglas.Motor) -> String { t == .pocket ? "La voz gratis" : t == .kokoro ? "Kokoro" : "La voz del iPhone" }

    /// Hay voz neural en esta conversación (no se dio por perdida): el «ajá» solo se arma con ella.
    var conNeural: Bool { !VozNeuralReglas.usaIphone(cadena: tipos, fallos: fallos) }
    var conKokoro: Bool { conNeural }

    func decir(_ texto: String, trozo: @escaping (Data) -> Void, fin: @escaping () -> Void) {
        cancelar()
        frases = VozNeuralReglas.unirCortas(VozKokoroReglas.frases(VozNeuralReglas.texto(texto), max: VozNeuralReglas.maxOracion))
        indice = 0; fundir = true
        alTrozo = trozo; alFin = fin
        siguiente(con: nil)
    }

    func cancelar() {
        intento += 1
        reloj?.invalidate(); reloj = nil
        for m in cadena { m.cancelar() }
        ultimo.cancelar()
        junto = Data()
        alTrozo = nil; alFin = nil
    }

    /// La frase `indice`: con `forzado` (tras una falla de la neural) o con el motor que toca.
    private func siguiente(con forzado: VozNeuralReglas.Motor?) {
        reloj?.invalidate(); reloj = nil
        intento += 1
        let mio = intento
        guard indice < frases.count else { let f = alFin; alTrozo = nil; alFin = nil; f?(); return }
        let t = forzado ?? VozNeuralReglas.motor(cadena: tipos, fallos: fallos)
        let motor: MotorVoz = t == .iphone ? ultimo : (cadena.first { HablaPorFrases.tipo($0) == t } ?? ultimo)
        motorFrase = motor; tipoFrase = motor === ultimo ? .iphone : t
        inicioFrase = Date(); audioFrase = 0; trozosFrase = 0; junto = Data(); suelta = tipoFrase != .pocket
        if motor === ultimo { anotarIphone() } else { vigilar(mio) }
        motor.sintetizar(frases[indice], hz: hz, trozo: { [weak self] d in self?.llego(d, mio) }, fin: { [weak self] ok in self?.termino(ok, mio) })
    }

    /// Si la neural no entrega audio en un rato (VozNeuralReglas.sinAudio), la frase se da por trabada.
    private func vigilar(_ mio: Int) {
        reloj?.invalidate()
        let limite = VozNeuralReglas.sinAudio(primerTrozo: trozosFrase == 0, fria: (motorFrase as? MotorPocket)?.fria == true || (motorFrase as? MotorKokoro)?.fria == true)
        reloj = Timer.scheduledTimer(withTimeInterval: limite, repeats: false) { [weak self] _ in
            guard let self, mio == self.intento else { return }
            self.fallar(String(format: "se trabó (%.0f s sin audio)", limite))
        }
    }

    private func llego(_ d: Data, _ mio: Int) {
        guard mio == intento else { return }
        trozosFrase += 1
        audioFrase += Double(d.count / 2) / Double(hz)
        guard motorFrase !== ultimo else { entregar(d); return }
        vigilar(mio)
        guard !suelta else { entregar(d); return }
        // La voz gratis: la oración empieza a sonar cuando lo armado alcanza para no cortarse a la mitad.
        junto.append(d)
        let enCola = Swift.max(0, (finCola ?? Date()).timeIntervalSinceNow)
        let r = VozNeuralReglas.ritmoParaSoltar(guardado: ritmo, segundos: Date().timeIntervalSince(inicioFrase), audio: audioFrase)
        let falta = Swift.max(0, VozNeuralReglas.duracion(frases[indice]) - audioFrase)
        guard VozNeuralReglas.soltar(enCola: enCola, junto: Double(junto.count / 2) / Double(hz), falta: falta, ritmo: r) else { return }
        suelta = true
        for t in VozKokoroReglas.trozos(junto, hz: hz) { entregar(t) }
        junto = Data()
    }

    private func entregar(_ d: Data) {
        guard !d.isEmpty else { return }
        finCola = VozKokoroReglas.finCola(finCola, ahora: Date(), dura: Double(d.count / 2) / Double(hz))
        if fundir { fundir = false; alTrozo?(VozNeuralReglas.fundido(d, hz: hz)); return }
        alTrozo?(d)
    }

    private func termino(_ ok: Bool, _ mio: Int) {
        guard mio == intento else { return }
        reloj?.invalidate(); reloj = nil
        let neural = motorFrase !== ultimo
        if neural && !ok { fallar("no pudo"); return }
        if !junto.isEmpty { for t in VozKokoroReglas.trozos(junto, hz: hz) { entregar(t) }; junto = Data() }
        if neural && tipoFrase == .pocket {
            ritmo = VozNeuralReglas.ritmo(ritmo, segundos: Date().timeIntervalSince(inicioFrase), audio: audioFrase)
            if let r = ritmo { UserDefaults.standard.set(r, forKey: VozNeuralReglas.claveRitmo) }
            let j = VozNeuralReglas.juntar(ritmo: ritmo, antes: juntando)
            if j != juntando {
                juntando = j
                paso?(j ? String(format: "La voz gratis va lenta (%.1f s por segundo de voz): junta más de cada oración antes de sonar, para que no se corte, sin pasar a la voz del iPhone", ritmo ?? 0)
                        : "La voz gratis va bien otra vez: cada oración suena casi en cuanto empieza a armarse")
            }
        }
        if indice + 1 < frases.count { entregar(VozNeuralReglas.silencio(VozNeuralReglas.pausa(frases[indice], motor: tipoFrase), hz: hz)) }
        indice += 1
        siguiente(con: nil)
    }

    /// La neural no pudo con esta frase (error o se trabó): la misma frase con la siguiente de la cadena; tras
    /// VozNeuralReglas.maxFallos, ese motor ya no se intenta en esta conversación.
    private func fallar(_ por: String) {
        reloj?.invalidate(); reloj = nil
        let t = tipoFrase
        motorFrase?.cancelar()
        junto = Data()
        fallos[t, default: 0] += 1
        ultimoError = HablaPorFrases.nombre(t) + " " + por
        let sig = VozNeuralReglas.siguiente(despuesDe: t, cadena: tipos, fallos: fallos)
        paso?(HablaPorFrases.nombre(t) + " " + por + ": esta frase con " + (sig == .iphone ? "la voz del iPhone" : HablaPorFrases.nombre(sig))
              + ((fallos[t] ?? 0) >= VozNeuralReglas.maxFallos ? " (ya no se intenta en esta conversación)" : ""))
        siguiente(con: sig)
    }

    /// Una frase con la voz del iPhone: queda el motivo en los pasos, en Ajustes y en el Hub (una vez por conversación).
    private func anotarIphone() {
        guard ultimo is MotorIphone, !anotoIphone else { return }
        anotoIphone = true
        guard informar else { return }
        let v = VocesLocales.shared
        let motivo = VozNeuralReglas.motivoIphone(cadenaVacia: cadena.isEmpty, gratisBajando: v.gratisFraccion, ultimoError: ultimoError)
        paso?("Voz del iPhone: " + motivo)
        v.anotarIphone(motivo, modo: modo)
    }
}

/// Un motor que no dice nada (para armar una frase solo con la voz neural: si no puede, no hay audio y quien la pidió decide).
final class MotorMudo: MotorVoz {
    let nombre = "mudo"
    func sintetizar(_ frase: String, hz: Int, trozo: @escaping (Data) -> Void, fin: @escaping (Bool) -> Void) { fin(false) }
    func cancelar() {}
}

// MARK: - Los ajustes, el modelo y las voces en el teléfono

final class VocesLocales: ObservableObject {
    static let shared = VocesLocales()

    enum Estado: Equatable { case falta, bajando(Double), listo, error(String) }
    @Published private(set) var modelo: Estado = .falta { didSet { if case .error = modelo { reintentar() } } }
    @Published private(set) var voces: [VozKokoroReglas.Voz] = VozKokoroReglas.incluidas
    @Published private(set) var bajandoVoz: Set<String> = []
    @Published private(set) var errorVoz: String?
    @Published private(set) var porPersonaje: [VozKokoroReglas.Personaje: VozKokoroReglas.Ajustes] = [:]
    private(set) var pronunciaciones: [String: String] = [:]
    private var tablas: [String: [Float]] = [:]
    private var observaProgreso: NSKeyValueObservation?
    private var tareaModelo: URLSessionDownloadTask?
    /// La voz gratis (Pocket; la descarga en VozPocket.swift). Voz local conversacional: se asegura sola al abrir la app.
    @Published var gratis: Estado = .falta {
        didSet {
            if case .error = gratis { reintentar() }
            if case .listo = gratis, oldValue != .listo { intentos = 0; precalentar(.alma) }
        }
    }
    /// La última vez que habló la voz del iPhone y por qué (se ve en Ajustes → Voces locales).
    @Published private(set) var ultimoIphone: String? = UserDefaults.standard.string(forKey: "voz_iphone_ultimo")
    private var intentos = 0
    private var relojReintento: Timer?
    private var frasesListas: [String: Data] = [:]
    private var armando: [ObjectIdentifier: HablaPorFrases] = [:]
    var observaGratis: NSKeyValueObservation?
    /// Maricarmen con su voz de ElevenLabs, a prueba (MaricarmenReglas.vozElevenLabs). De fábrica, apagada (solo voz local).
    @Published var maricarmenElevenLabs: Bool = MaricarmenReglas.vozElevenLabsAlAbrir() {
        didSet { UserDefaults.standard.set(maricarmenElevenLabs, forKey: MaricarmenReglas.claveVozElevenLabs) }
    }
    /// Voz híbrida (Hub #1012; VozHibridaReglas): automática (lo que diga el Hub) · encendida · apagada. De fábrica, automática.
    @Published var hibrida: VozHibridaReglas.Ajuste = VozHibridaReglas.ajuste(UserDefaults.standard.string(forKey: VozHibridaReglas.claveAjuste)) {
        didSet { UserDefaults.standard.set(hibrida.rawValue, forKey: VozHibridaReglas.claveAjuste) }
    }
    /// Sonido mientras piensa (Juan, 24-nov-2026: «el tap tap sí me gustaba»): el tecleo suave de la voz local mientras
    /// espera la respuesta (VozFluidaReglas.tocaTecleo). De fábrica, encendido.
    @Published var tecleo: Bool = (UserDefaults.standard.object(forKey: "voz_local_tecleo") as? Bool) ?? true {
        didSet { UserDefaults.standard.set(tecleo, forKey: "voz_local_tecleo") }
    }
    /// Pausa natural (Juan, 5-dic-2026; VozFluidaReglas.esperaNatural y abreCon): el piso humano antes de contestar y la
    /// reacción corta antes de una respuesta larga. De fábrica, encendida.
    @Published var pausaNatural: Bool = (UserDefaults.standard.object(forKey: "voz_local_pausa_natural") as? Bool) ?? true {
        didSet { UserDefaults.standard.set(pausaNatural, forKey: "voz_local_pausa_natural") }
    }
    /// La voz de Alma (Juan, 25-nov-2026; VozPocketReglas.VarianteAlma): de fábrica la más grave y pausada, o neutral o
    /// más aguda. Se guarda en este teléfono; VozPocketReglas.voz(.alma) la lee, así cambia toda la voz local de Alma.
    @Published var varianteAlma: VozPocketReglas.VarianteAlma = VozPocketReglas.varianteAlma(UserDefaults.standard.string(forKey: VozPocketReglas.claveVarianteAlma)) {
        didSet {
            UserDefaults.standard.set(varianteAlma.rawValue, forKey: VozPocketReglas.claveVarianteAlma)
            if varianteAlma != oldValue { precalentar(.alma) }
        }
    }

    let carpeta: URL
    var modeloURL: URL { carpeta.appendingPathComponent("model_quantized.onnx") }
    func archivoVoz(_ id: String) -> URL { carpeta.appendingPathComponent("voces", isDirectory: true).appendingPathComponent(id + ".bin") }
    private var catalogoLocal: URL { carpeta.appendingPathComponent("catalogo.json") }
    private static let clavePropias = "voz_local_propias"

    private init() {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first ?? FileManager.default.temporaryDirectory
        carpeta = base.appendingPathComponent("Kokoro", isDirectory: true)
        try? FileManager.default.createDirectory(at: carpeta.appendingPathComponent("voces", isDirectory: true), withIntermediateDirectories: true)
        var c = carpeta
        var v = URLResourceValues(); v.isExcludedFromBackup = true
        try? c.setResourceValues(v)
        let u = UserDefaults.standard
        let migrar = !u.bool(forKey: VozKokoroReglas.claveGratis)
        for p in VozKokoroReglas.Personaje.allCases {
            var d = u.dictionary(forKey: "voz_local_" + p.rawValue)
            if migrar, d != nil { d = VozKokoroReglas.aGratis(d); u.set(d, forKey: "voz_local_" + p.rawValue) }
            porPersonaje[p] = VozKokoroReglas.leer(d, p)
        }
        u.set(true, forKey: VozKokoroReglas.claveGratis)
        // Voz local conversacional (24-nov-2026): una sola vez, quien tenía la voz del iPhone guardada pasa a la voz neural
        // (Juan: «quiero una voz local conversacional»). La del iPhone ya no se elige: queda solo de último recurso.
        if !u.bool(forKey: VozKokoroReglas.claveNeural) {
            for p in VozKokoroReglas.Personaje.allCases {
                let k = "voz_local_" + p.rawValue
                if let d = u.dictionary(forKey: k) { let n = VozKokoroReglas.aNeural(d); u.set(n, forKey: k); porPersonaje[p] = VozKokoroReglas.leer(n, p) }
            }
            u.set(true, forKey: VozKokoroReglas.claveNeural)
        }
        // Respaldo de voz local (23-nov-2026): una sola vez, Alma con la voz del iPhone guardada pasa a la voz gratis.
        if !u.bool(forKey: VozKokoroReglas.claveAlmaLocal) {
            let k = "voz_local_" + VozKokoroReglas.Personaje.alma.rawValue
            if let d = u.dictionary(forKey: k) {
                let n = VozKokoroReglas.almaALocal(d)
                u.set(n, forKey: k); porPersonaje[.alma] = VozKokoroReglas.leer(n, .alma)
            }
            u.set(true, forKey: VozKokoroReglas.claveAlmaLocal)
        }
        modelo = modeloListo ? .listo : .falta
        gratis = gratisLista ? .listo : .falta
        cargarCatalogo(try? Data(contentsOf: catalogoLocal))
        NotificationCenter.default.addObserver(forName: UIApplication.didReceiveMemoryWarningNotification, object: nil, queue: .main) { _ in
            KokoroOnnx.soltar()
            PocketOnnx.soltar()
            VozNativa.shared.anotar("iOS pidió memoria: suelto las voces locales (se vuelven a abrir al hablar)" + MemoriaApp.texto)
        }
        // En segundo plano y sin nadie hablando: las voces locales se sueltan (iOS cierra antes a una app grande en el fondo).
        NotificationCenter.default.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main) { [weak self] _ in
            self?.soltarSiLibre("la app pasó a segundo plano")
        }
        // Al volver a la app: que la voz neural esté en el teléfono (o se siga bajando) y abierta, lista para la llamada.
        NotificationCenter.default.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            self?.asegurar(); self?.precalentar(.alma)
        }
    }

    // MARK: Ajustes

    func ajustes(_ p: VozKokoroReglas.Personaje) -> VozKokoroReglas.Ajustes { porPersonaje[p] ?? VozKokoroReglas.deFabrica(p) }

    func poner(_ a: VozKokoroReglas.Ajustes, para p: VozKokoroReglas.Personaje) {
        var a = a
        if !VozKokoroReglas.motores(p).contains(a.motor) { a.motor = .pocket }
        porPersonaje[p] = a
        UserDefaults.standard.set(VozKokoroReglas.guardar(a), forKey: "voz_local_" + p.rawValue)
        if a.motor == .kokoro && !vozLista(a.voz) { descargarVoz(a.voz, celular: true) }
        if a.motor == .pocket && !gratisLista { descargarGratis(celular: true) }
    }

    // MARK: Lo que pide ClaudioLocal

    var modeloListo: Bool {
        ((try? FileManager.default.attributesOfItem(atPath: modeloURL.path)[.size]) as? NSNumber)?.intValue == VozKokoroReglas.modeloBytes
    }
    func vozLista(_ id: String) -> Bool { FileManager.default.fileExists(atPath: archivoVoz(id).path) }

    /// La cadena de voces neurales del personaje (Voz local conversacional, VozNeuralReglas): la voz gratis y Kokoro, en el
    /// orden que eligió (de fábrica, la voz gratis primero). Solo lo que ya está en el teléfono; lo que falta se baja solo
    /// (asegurar). Vacía: aún no hay voz neural (habla la del iPhone y queda anotado por qué).
    func cadena(para p: VozKokoroReglas.Personaje) -> [MotorVoz] {
        asegurar()
        let a = ajustes(p)
        // Solo el primero de la cadena se abre ya; el otro, si el primero falla (memoria, guardia 25-nov-2026).
        let g: MotorVoz? = motorGratis(p, respaldo: nil, abrir: a.motor != .kokoro), k: MotorVoz? = motorKokoro(a, bajar: false)
        return (a.motor == .kokoro ? [k, g] : [g, k]).compactMap { $0 }
    }

    /// El primer motor neural del personaje (o nil): para quien suena una sola voz (Modo Alice, Probar).
    func motor(para p: VozKokoroReglas.Personaje) -> MotorVoz? { cadena(para: p).first }

    /// Lo que se ve en el registro: «voz neural: voz gratis (Alma) → Kokoro (ef_dora)».
    func descripcion(_ c: [MotorVoz], _ p: VozKokoroReglas.Personaje) -> String {
        guard !c.isEmpty else {
            if case .bajando(let f) = gratis { return String(format: "la voz neural se está bajando (%ld %%): voz del iPhone mientras", Int(f * 100)) }
            return "sin voz neural en el teléfono: voz del iPhone"
        }
        return "voz neural: " + c.map { m -> String in
            if let g = m as? MotorPocket { return "voz gratis (" + g.voz.nombre + ")" }
            if let k = m as? MotorKokoro { return "Kokoro (" + k.ajustes.voz + ")" }
            return m.nombre
        }.joined(separator: " → ")
    }

    var gratisFraccion: Double? { if case .bajando(let f) = gratis { return f }; return nil }

    // MARK: Asegurar y precalentar (Voz local conversacional)

    /// Que la voz neural esté en el teléfono: la voz gratis se baja siempre que falte (Wi-Fi o datos); Kokoro y sus voces,
    /// su respaldo, por Wi-Fi. Si falla, se reintenta (30 s, 2 min, 10 min, 30 min). Al abrir la app y antes de cada llamada.
    func asegurar() {
        var bajandoG = false, bajandoK = false
        if case .bajando = gratis { bajandoG = true }
        if case .bajando = modelo { bajandoK = true }
        if VozNeuralReglas.bajarGratis(lista: gratisLista, bajando: bajandoG) { descargarGratis(celular: true) }
        if VozNeuralReglas.bajarKokoro(listo: modeloListo, bajando: bajandoK, wifi: true) { descargarModelo(celular: false) }
        guard modeloListo else { return }   // las voces de Kokoro, cuando ya está su modelo (bajó por Wi-Fi)
        for p in VozKokoroReglas.Personaje.allCases {
            let id = ajustes(p).voz
            if !vozLista(id) && !bajandoVoz.contains(id) { descargarVoz(id, celular: false) }
        }
    }

    private func reintentar() {
        guard relojReintento == nil else { return }
        intentos += 1
        relojReintento = Timer.scheduledTimer(withTimeInterval: VozNeuralReglas.reintento(intentos), repeats: false) { [weak self] _ in
            self?.relojReintento = nil
            self?.asegurar()
        }
    }

    /// Suelta los modelos de la voz local (Kokoro y la voz gratis, cientos de MB) si nadie está hablando con ellos: ni la
    /// llamada, ni el Modo calle, ni la conferencia, ni el Modo Alice. Se vuelven a abrir al hablar (o al volver a la app).
    /// Espera unos segundos: al colgar para pasar a la conferencia, la voz sigue enseguida.
    func soltarSiLibre(_ por: String) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
            let v = VozNativa.shared.estado
            guard v != .hablando, v != .conectando, !ModoCalle.shared.encendido, !Conferencia.shared.activa, !ModoAlice.shared.activo else { return }
            KokoroOnnx.soltar()
            PocketOnnx.soltar()
            VozNativa.shared.anotar("Voces locales soltadas (" + por + "): se vuelven a abrir al hablar" + MemoriaApp.texto)
        }
    }

    /// Abre la voz gratis con la voz del personaje y dice algo sin sonar: la primera frase de la llamada ya no espera.
    func precalentar(_ p: VozKokoroReglas.Personaje) {
        // Con Kokoro de principal, la voz gratis es su respaldo: no se abre por si acaso (memoria, guardia 25-nov-2026).
        guard gratisLista, ajustes(p).motor != .kokoro, UIApplication.shared.applicationState != .background else { return }
        let v = VozPocketReglas.voz(p)
        guard !MotorPocket.calientes.contains(v.id) else { return }
        MotorPocket.calentar(v, carpeta: carpetaGratis)
    }

    // MARK: La voz del iPhone: solo de último recurso, y anotada

    /// Una frase la dijo la voz del iPhone: el motivo queda en Ajustes y va al Hub (acción vozLocal, evento «iphone»; si pasa
    /// más de una vez, el Hub avisa en Pendientes). Nunca la frase.
    func anotarIphone(_ motivo: String, modo: String) {
        let f = DateFormatter(); f.dateFormat = "d MMM HH:mm"; f.locale = Locale(identifier: "es")
        let t = f.string(from: Date()) + " · " + motivo
        ultimoIphone = t
        UserDefaults.standard.set(t, forKey: "voz_iphone_ultimo")
        guard Senal.shared.hayRed, let url = Llave.leer("voz_url"), let token = Llave.leer("voz_token"), let sesion = Llave.leer("voz_sesion"),
              let u = URL(string: url) else { return }
        var r = URLRequest(url: u); r.httpMethod = "POST"; r.setValue("text/plain;charset=utf-8", forHTTPHeaderField: "Content-Type"); r.timeoutInterval = 20
        r.httpBody = try? JSONSerialization.data(withJSONObject: RespaldoReglas.registro(token: token, sesion: sesion, evento: "iphone", causa: nil, modo: modo, detalle: motivo))
        URLSession.shared.dataTask(with: r) { _, _, _ in }.resume()
    }

    // MARK: Una frase entera con la voz neural (Guía de camino, «¿En qué te ayudo?»)

    /// Arma `t` entera con la voz neural de `p` y la entrega como WAV. nil si no hay voz neural lista o no salió en `espera` s
    /// (entonces quien la pidió decide: la voz del iPhone). Las frases fijas quedan guardadas en memoria.
    func decirEntera(_ t: String, _ p: VozKokoroReglas.Personaje, espera: Double = 4, listo: @escaping (Data?) -> Void) {
        let clave = p.rawValue + "|" + t
        if let w = frasesListas[clave] { listo(w); return }
        let c = cadena(para: p)
        guard !c.isEmpty else { listo(nil); return }
        let hz = ClaudioLocalReglas.hzIphone
        let h = HablaPorFrases(cadena: c, ultimo: MotorMudo(), hz: hz, informar: false)
        let id = ObjectIdentifier(h)
        armando[id] = h
        var pcm = Data(), hecho = false
        let terminar = { [weak self] (w: Data?) in
            guard !hecho else { return }
            hecho = true
            self?.armando[id]?.cancelar(); self?.armando[id] = nil
            if let w, t.count <= 60 { self?.frasesListas[clave] = w }
            listo(w)
        }
        h.decir(t, trozo: { pcm.append($0) }, fin: { terminar(pcm.isEmpty ? nil : VozKokoroReglas.wav(pcm, hz: hz)) })
        DispatchQueue.main.asyncAfter(deadline: .now() + espera) { terminar(nil) }
    }

    private func motorKokoro(_ a: VozKokoroReglas.Ajustes, bajar: Bool) -> MotorKokoro? {
        guard a.motor == .kokoro || a.motor == .pocket else { return nil }
        actualizarCatalogo()
        guard VozKokoroReglas.usarKokoro(a, modeloListo: modeloListo, vozLista: vozLista(a.voz), lentas: 0), let t = tabla(a.voz) else {
            if bajar && !modeloListo { descargarModelo(celular: false) }
            if bajar && !vozLista(a.voz) { descargarVoz(a.voz, celular: false) }
            return nil
        }
        return MotorKokoro(ajustes: a, tabla: t, excepciones: pronunciaciones)
    }

    func tabla(_ id: String) -> [Float]? {
        if let t = tablas[id] { return t }
        guard let d = try? Data(contentsOf: archivoVoz(id)), let t = VozKokoroReglas.estilos(d) else { return nil }
        tablas[id] = t
        return t
    }

    // MARK: El modelo

    /// Baja el modelo (~92 MB). Con `celular` false, solo por Wi-Fi (cuando lo pide una conversación, no Juan).
    func descargarModelo(celular: Bool) {
        if modeloListo { modelo = .listo; return }
        if case .bajando = modelo { return }
        guard let u = URL(string: VozKokoroReglas.modeloURL) else { return }
        modelo = .bajando(0)
        var r = URLRequest(url: u)
        r.allowsExpensiveNetworkAccess = celular; r.allowsConstrainedNetworkAccess = celular; r.timeoutInterval = 60
        let destino = modeloURL
        let tarea = URLSession.shared.downloadTask(with: r) { [weak self] tmp, resp, err in
            let problema: String? = {
                guard let tmp, (resp as? HTTPURLResponse)?.statusCode == 200 else {
                    return err.map { ($0 as NSError).code == NSURLErrorNotConnectedToInternet ? "sin internet" : $0.localizedDescription } ?? "no se pudo bajar"
                }
                guard VocesLocales.sha256(tmp) == VozKokoroReglas.modeloSHA else { return "el archivo no coincide con su suma de comprobación" }
                try? FileManager.default.removeItem(at: destino)
                return (try? FileManager.default.moveItem(at: tmp, to: destino)) == nil ? "no se pudo guardar" : nil
            }()
            DispatchQueue.main.async {
                guard let self else { return }
                self.observaProgreso = nil; self.tareaModelo = nil
                self.modelo = self.modeloListo ? .listo : .error(problema ?? "no se pudo bajar")
            }
        }
        observaProgreso = tarea.progress.observe(\.fractionCompleted) { [weak self] p, _ in
            let f = p.fractionCompleted
            DispatchQueue.main.async { if let s = self, case .bajando = s.modelo { s.modelo = .bajando(f) } }
        }
        tareaModelo = tarea
        tarea.resume()
    }

    /// Borra el modelo y las voces bajadas (se vuelven a bajar al elegir Kokoro).
    func borrar() {
        tareaModelo?.cancel(); tareaModelo = nil; observaProgreso = nil
        KokoroOnnx.soltar()
        try? FileManager.default.removeItem(at: modeloURL)
        try? FileManager.default.removeItem(at: carpeta.appendingPathComponent("voces", isDirectory: true))
        try? FileManager.default.createDirectory(at: carpeta.appendingPathComponent("voces", isDirectory: true), withIntermediateDirectories: true)
        tablas = [:]
        modelo = .falta
    }

    // MARK: Las voces

    /// Baja una voz del catálogo y la guarda como .bin (si era .npy, se convierte). Con suma de comprobación si la trae.
    func descargarVoz(_ id: String, celular: Bool) {
        guard !bajandoVoz.contains(id), let v = voces.first(where: { $0.id == id }), let u = URL(string: v.url) else { return }
        bajandoVoz.insert(id); errorVoz = nil
        var r = URLRequest(url: u)
        r.allowsExpensiveNetworkAccess = celular; r.allowsConstrainedNetworkAccess = celular; r.timeoutInterval = 30
        let destino = archivoVoz(id)
        URLSession.shared.dataTask(with: r) { [weak self] data, resp, _ in
            let problema: String? = {
                guard let data, (resp as? HTTPURLResponse)?.statusCode == 200 else { return "no se pudo bajar la voz \(id)" }
                if let s = v.sha256, SHA256.hash(data: data).map({ String(format: "%02x", $0) }).joined() != s { return "la voz \(id) no coincide con su suma" }
                guard let t = VozKokoroReglas.estilos(data) else { return "la voz \(id) no es un estilo de Kokoro (510 × 256)" }
                let bin = t.withUnsafeBufferPointer { Data(buffer: $0) }
                return (try? bin.write(to: destino, options: .atomic)) == nil ? "no se pudo guardar la voz \(id)" : nil
            }()
            DispatchQueue.main.async {
                guard let self else { return }
                self.bajandoVoz.remove(id)
                self.tablas[id] = nil
                self.errorVoz = problema
            }
        }.resume()
    }

    /// Una voz propia por enlace (https a un .bin o .npy de 510 × 256): queda en el catálogo de este teléfono.
    func agregarVoz(enlace: String, nombre: String, acento: FonemasES.Acento) -> String? {
        let e = enlace.trimmingCharacters(in: .whitespacesAndNewlines)
        guard e.hasPrefix("https://"), let u = URL(string: e) else { return "El enlace debe empezar con https://" }
        let base = u.deletingPathExtension().lastPathComponent.lowercased().filter { ($0.isASCII && ($0.isLetter || $0.isNumber)) || $0 == "_" || $0 == "-" }
        let id = String(("propia_" + base).prefix(40))
        guard VozKokoroReglas.idValido(id) else { return "El nombre del archivo no sirve" }
        var propias = UserDefaults.standard.array(forKey: Self.clavePropias) as? [[String: Any]] ?? []
        propias.removeAll { ($0["id"] as? String) == id }
        propias.append(["id": id, "url": e, "nombre": nombre.isEmpty ? id : nombre, "acento": acento.rawValue])
        UserDefaults.standard.set(propias, forKey: Self.clavePropias)
        cargarCatalogo(try? Data(contentsOf: catalogoLocal))
        descargarVoz(id, celular: true)
        return nil
    }

    // MARK: El catálogo (cambia sin otra versión de la app)

    private var catalogoPedido: Date?
    /// Lo pide a lo mucho cada 6 horas; lo guarda para usarlo sin internet.
    func actualizarCatalogo() {
        if let c = catalogoPedido, Date().timeIntervalSince(c) < 6 * 3600 { return }
        catalogoPedido = Date()
        guard let u = URL(string: VozKokoroReglas.catalogoURL) else { return }
        var r = URLRequest(url: u); r.timeoutInterval = 15; r.cachePolicy = .reloadIgnoringLocalCacheData
        let local = catalogoLocal
        URLSession.shared.dataTask(with: r) { [weak self] data, resp, _ in
            guard let data, (resp as? HTTPURLResponse)?.statusCode == 200, (try? JSONSerialization.jsonObject(with: data)) != nil else { return }
            try? data.write(to: local, options: .atomic)
            DispatchQueue.main.async { self?.cargarCatalogo(data) }
        }.resume()
    }

    private func cargarCatalogo(_ json: Data?) {
        let c = VozKokoroReglas.catalogo(json)
        var vs = c.voces
        let propias = UserDefaults.standard.array(forKey: Self.clavePropias) as? [[String: Any]] ?? []
        if let pj = try? JSONSerialization.data(withJSONObject: ["voces": propias]) {
            for v in VozKokoroReglas.catalogo(pj).voces where !VozKokoroReglas.incluidas.contains(where: { $0.id == v.id }) {
                if let i = vs.firstIndex(where: { $0.id == v.id }) { vs[i] = v } else { vs.append(v) }
            }
        }
        voces = vs
        pronunciaciones = c.pronunciaciones
    }

    // MARK: Suma de comprobación (por partes: el modelo pesa ~92 MB)

    static func sha256(_ u: URL) -> String? {
        guard let h = try? FileHandle(forReadingFrom: u) else { return nil }
        defer { try? h.close() }
        var s = SHA256()
        while true {
            guard let d = (try? h.read(upToCount: 1 << 20)) ?? nil, !d.isEmpty else { break }
            s.update(data: d)
        }
        return s.finalize().map { String(format: "%02x", $0) }.joined()
    }
}
