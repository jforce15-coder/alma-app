import AVFoundation
import Speech

/// La voz encima del video (Cámara de Alma, rebanada 1): grabar con el micrófono mientras corre la vista previa, o traer un
/// audio desde Archivos; después se transcribe **en el teléfono** (requiresOnDeviceRecognition: el audio nunca sale) y cada
/// palabra queda con su tiempo para los subtítulos (CamaraReglas.lineas). Si el iPhone no puede transcribir sin internet, no
/// se manda a ningún lado: los subtítulos se escriben a mano (CamaraReglas.repartir).
/// El audio pasa por SesionAudio (quién: .camara) como todo el audio de la app.
@MainActor
final class VozCamara: ObservableObject {
    static let shared = VozCamara()
    typealias R = CamaraReglas

    @Published private(set) var grabando = false
    @Published private(set) var transcribiendo = false
    @Published var aviso: String?

    private var grabadora: AVAudioRecorder?
    private var rolloId: UUID?
    private var nombre: String?
    private var destino: URL?

    private init() {}

    // MARK: - Grabar

    /// Empieza a grabar la voz del rollo. false si falta el permiso o el micrófono está ocupado (una llamada con Alma).
    func empezar(_ r: R.Rollo) async -> Bool {
        guard !grabando else { return true }
        if VozNativa.shared.estado == .hablando || VozNativa.shared.estado == .conectando {
            aviso = "Termina la llamada con Alma para grabar tu voz."
            return false
        }
        guard await AVAudioApplication.requestRecordPermission() else {
            aviso = "Sin permiso del micrófono. Puedes darlo en Ajustes › Alma › Micrófono."
            return false
        }
        SesionAudio.tomar(.camara, .playAndRecord, opciones: [.defaultToSpeaker, .allowBluetoothA2DP])
        let n = "voz-\(UUID().uuidString).m4a"
        let ajustes: [String: Any] = [
            AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 44_100, AVNumberOfChannelsKey: 1,
            AVEncoderAudioQualityKey: AVAudioQuality.high.rawValue,
        ]
        do {
            let g = try AVAudioRecorder(url: RollosCamara.archivo(r, n), settings: ajustes)
            guard g.record() else { throw CamaraVideo.Falla.exportar("micrófono") }
            grabadora = g; rolloId = r.id; nombre = n; destino = RollosCamara.archivo(r, n); grabando = true; aviso = nil
            return true
        } catch {
            SesionAudio.soltar(.camara)
            aviso = "No pude abrir el micrófono."
            return false
        }
    }

    /// Termina la grabación, la deja como la voz del rollo (la anterior se borra) y la transcribe.
    func terminar() async {
        guard grabando, let g = grabadora, let id = rolloId, let n = nombre else { return }
        let dur = g.currentTime
        g.stop()
        grabadora = nil; grabando = false
        SesionAudio.soltar(.camara)
        guard dur > 0.3, let r = RollosCamara.shared.rollo(id) else {
            if let u = destino { try? FileManager.default.removeItem(at: u) }
            return
        }
        await poner(n, duracion: dur, en: r)
    }

    /// Un audio de Archivos (una nota de voz, por ejemplo) como la voz del rollo.
    func importar(_ u: URL, a rolloId: UUID) async {
        guard let r = RollosCamara.shared.rollo(rolloId) else { return }
        let acceso = u.startAccessingSecurityScopedResource()
        defer { if acceso { u.stopAccessingSecurityScopedResource() } }
        let n = "voz-\(UUID().uuidString).\(u.pathExtension.isEmpty ? "m4a" : u.pathExtension.lowercased())"
        let destino = RollosCamara.archivo(r, n)
        do { try FileManager.default.copyItem(at: u, to: destino) } catch { aviso = "No pude leer ese audio."; return }
        let dur = (try? await AVURLAsset(url: destino).load(.duration).seconds) ?? 0
        guard dur.isFinite, dur > 0 else { try? FileManager.default.removeItem(at: destino); aviso = "Ese archivo no tiene audio."; return }
        await poner(n, duracion: dur, en: r)
    }

    private func poner(_ n: String, duracion: Double, en r: R.Rollo) async {
        if let vieja = r.voz, vieja.archivo != n { try? FileManager.default.removeItem(at: RollosCamara.archivo(r, vieja.archivo)) }
        RollosCamara.shared.cambiar(r.id) { $0.voz = R.Voz(archivo: n, duracion: duracion, palabras: []) }
        transcribiendo = true
        let u = RollosCamara.archivo(r, n)
        let ps = await Self.transcribir(u)
        transcribiendo = false
        switch ps {
        case .some(let p) where !p.isEmpty:
            RollosCamara.shared.cambiar(r.id) { if $0.voz?.archivo == n { $0.voz?.palabras = p } }
            aviso = "Subtítulos listos"
        case .some:
            aviso = "No entendí palabras en la voz: escribe los subtítulos a mano."
        case .none:
            aviso = "Este iPhone no transcribe sin internet: escribe los subtítulos a mano."
        }
    }

    // MARK: - Transcribir en el teléfono

    /// Las palabras dichas con su tiempo. nil si el teléfono no puede transcribir sin internet (o no hay permiso): la voz
    /// nunca se manda a un servidor. [] si no entendió nada.
    nonisolated static func transcribir(_ u: URL) async -> [R.Palabra]? {
        let permiso: SFSpeechRecognizerAuthorizationStatus = await withCheckedContinuation { c in
            SFSpeechRecognizer.requestAuthorization { c.resume(returning: $0) }
        }
        guard permiso == .authorized, let rec = SFSpeechRecognizer(locale: Locale(identifier: "es-MX")), rec.supportsOnDeviceRecognition else { return nil }
        let p = SFSpeechURLRecognitionRequest(url: u)
        p.requiresOnDeviceRecognition = true
        p.shouldReportPartialResults = false
        p.addsPunctuation = true
        return await withCheckedContinuation { (c: CheckedContinuation<[R.Palabra]?, Never>) in
            let fin = UnaVez()
            _ = rec.recognitionTask(with: p) { res, err in
                if let res, res.isFinal {
                    let ps = res.bestTranscription.segments.map { R.Palabra(texto: $0.substring, inicio: $0.timestamp, duracion: $0.duration) }
                    if fin.primera() { c.resume(returning: ps) }
                } else if err != nil {
                    if fin.primera() { c.resume(returning: []) }
                }
            }
        }
    }

    /// Para que la continuación se cierre una sola vez (el dictado puede avisar el final y un error).
    private final class UnaVez: @unchecked Sendable {
        private var hecho = false
        private let candado = NSLock()
        func primera() -> Bool {
            candado.lock(); defer { candado.unlock() }
            if hecho { return false }
            hecho = true
            return true
        }
    }
}
