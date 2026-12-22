import AVFoundation
import SwiftUI

extension Notification.Name {
    /// Ajustes → Voz y modos → «Voice ID» (Puente: accion "vozId").
    static let abrirVozID = Notification.Name("alma.vozid.abrir")
}

/// Voice ID (Hub #2011; Decisión 151 del Hub). Juan: «Solo para lo que actúa: enviar, pagar, abrir puertas».
///   · La huella: Juan lee 3 frases en Ajustes → Voice ID; se guarda solo en el llavero de este aparato (nunca sale).
///   · En la llamada, cada vez que Juan termina de hablar, se compara lo que dijo con su huella (VozIDReglas) y el veredicto
///     (tuya · dudosa · otra · poca) se le manda al Hub (acción vozId). Lo que Alma oye mientras ella habla no cuenta.
///   · El Hub (vozid.js) frena enviar, pagar o dar el código de una puerta si el último veredicto es «otra»: ahí Alma pide
///     que se confirme tocando o escribiendo. Sin huella, todo sigue como antes.
final class VozID: ObservableObject {
    static let shared = VozID()
    typealias R = VozIDReglas

    @Published private(set) var perfil: R.Perfil?
    @Published private(set) var ultimo: R.Veredicto?
    @Published private(set) var ultimoCuando: Date?

    private let clave = "voz_id_perfil"
    private let cola = DispatchQueue(label: "alma.vozid", qos: .utility)
    // En la cola: lo que va de la frase (16 kHz) y cuánto lleva callado.
    private var frase: [Float] = []
    private var silencio: Double = 0
    private var conVoz: Double = 0
    private var mandado: (v: R.Veredicto, cuando: Date)?
    private var perfilCola: R.Perfil?

    private init() {
        if let t = Llave.leer(clave), let d = t.data(using: .utf8), let p = try? JSONDecoder().decode(R.Perfil.self, from: d) {
            perfil = p; perfilCola = p
        }
    }

    var tieneHuella: Bool { perfil != nil }

    func guardar(_ p: R.Perfil) {
        guard let d = try? JSONEncoder().encode(p), let t = String(data: d, encoding: .utf8) else { return }
        Llave.guardar(clave, t)
        perfil = p; ultimo = nil
        cola.async { self.perfilCola = p; self.frase = []; self.mandado = nil }
        VozNativa.shared.anotar("Voice ID: huella guardada (\(p.frases) frases)")
    }

    func borrar() {
        Llave.borrar(clave)
        perfil = nil; ultimo = nil
        cola.async { self.perfilCola = nil; self.frase = [] }
        mandarAlHub(["estado": "borrada"])   // el Hub deja de frenar por la voz en cuanto la borras
        VozNativa.shared.anotar("Voice ID: huella borrada")
    }

    // MARK: - En la llamada (VozNativa.microfono, PCM de 16 bits a 16 kHz)

    /// Un trozo de lo que dijo Juan (`cuenta` = false mientras suena Alma, la señal o el coro: eso no es su voz).
    func oir(_ p: UnsafePointer<Int16>, _ n: Int, cuenta: Bool) {
        guard perfilCola != nil || perfil != nil, n > 0 else { return }
        let trozo = cuenta ? (0..<n).map { Float(p[$0]) / 32768 } : []
        let dur = Double(n) / R.hz
        cola.async { self.sumar(trozo, dur) }
    }

    private func sumar(_ trozo: [Float], _ dur: Double) {
        guard perfilCola != nil else { return }
        var e: Float = 0
        for s in trozo { e += s * s }
        let rms = trozo.isEmpty ? 0 : sqrt(e / Float(trozo.count))
        if rms > 0.01 {
            frase.append(contentsOf: trozo); silencio = 0; conVoz += dur
            let tope = Int(R.maxVoz * 1.5 * R.hz)
            if frase.count > tope { frase.removeFirst(frase.count - tope) }
        } else {
            if !frase.isEmpty && !trozo.isEmpty { frase.append(contentsOf: trozo) }   // la pausa entre palabras cuenta para el ritmo
            silencio += dur
        }
        // Terminó de hablar (0,6 s callado): se juzga la frase.
        guard silencio >= 0.6, !frase.isEmpty else { return }
        let x = frase, habla = conVoz
        frase = []; conVoz = 0
        juzgar(x, segundos: habla)
    }

    private func juzgar(_ x: [Float], segundos: Double) {
        let h = R.huella(x)
        let v = R.veredicto(h, perfilCola)
        let ahora = Date()
        DispatchQueue.main.async { self.ultimo = v; self.ultimoCuando = ahora }
        guard R.mandar(v, ultimo: mandado?.v, hace: mandado.map { ahora.timeIntervalSince($0.cuando) } ?? .infinity) else { return }
        // «poca» no frena nada ni cambia lo de antes: no se manda (el Hub sigue con el último veredicto que vale).
        guard v != .poca else { return }
        mandado = (v, ahora)
        let cuerpo = R.paraHub(v, h, perfilCola)
        DispatchQueue.main.async {
            if v == .otra { VozNativa.shared.anotar("Voice ID: \(R.texto(v)) (\(cuerpo["distancia"] ?? "-") · \(cuerpo["semitonos"] ?? "-") st)") }
            self.mandarAlHub(cuerpo)
        }
    }

    // MARK: - El Hub (con la sesión que la app guardó en su llavero)

    private func mandarAlHub(_ voz: [String: Any]) {
        guard let url = Llave.leer("voz_url"), VozChicoReglas.valida(url), let u = URL(string: url),
              let token = Llave.leer("voz_token"), let sesion = Llave.leer("voz_sesion") else { return }
        let cuerpo: [String: Any] = ["hub": 1, "action": "vozId", "token": token, "session": sesion, "voz": voz]
        guard JSONSerialization.isValidJSONObject(cuerpo), let datos = try? JSONSerialization.data(withJSONObject: cuerpo) else { return }
        var r = URLRequest(url: u); r.httpMethod = "POST"; r.setValue("text/plain;charset=utf-8", forHTTPHeaderField: "Content-Type"); r.timeoutInterval = 15
        r.httpBody = datos
        HubReintento.pedir(r) { _, _, _ in }
    }
}

// MARK: - Grabar la huella (Ajustes → Voice ID)

/// Graba una frase de Juan y devuelve su huella (16 kHz mono). Sin llamada: si hay una llamada, se pide colgar antes.
final class GrabaHuella: ObservableObject {
    @Published private(set) var grabando = false
    @Published private(set) var nivel: Float = 0
    private let motor = AVAudioEngine()
    private var muestras: [Float] = []
    private var convertidor: AVAudioConverter?
    private let formato16 = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: VozIDReglas.hz, channels: 1, interleaved: false)!

    func grabar(segundos: TimeInterval = 6, _ fin: @escaping (VozIDReglas.Huella?) -> Void) {
        guard !grabando else { return }
        AVAudioSession.sharedInstance().requestRecordPermission { si in
            DispatchQueue.main.async {
                guard si else { fin(nil); return }
                self.empezar(segundos, fin)
            }
        }
    }

    private func empezar(_ segundos: TimeInterval, _ fin: @escaping (VozIDReglas.Huella?) -> Void) {
        SesionAudio.tomar(.huella, .playAndRecord, modo: .voiceChat, opciones: [.defaultToSpeaker, .allowBluetoothA2DP])
        let entrada = motor.inputNode, f = entrada.outputFormat(forBus: 0)
        guard f.sampleRate > 0, let conv = AVAudioConverter(from: f, to: formato16) else { terminar(); fin(nil); return }
        convertidor = conv; muestras = []
        guard TapSeguro.instalar(en: entrada, buffer: 2048, formato: f, bloque: { [weak self] b, _ in self?.oir(b) }) else { terminar(); fin(nil); return }
        motor.prepare()
        do { try motor.start() } catch { terminar(); fin(nil); return }
        grabando = true
        DispatchQueue.main.asyncAfter(deadline: .now() + segundos) { [weak self] in
            guard let self else { return }
            let x = self.muestras
            self.terminar()
            DispatchQueue.global(qos: .userInitiated).async {
                let h = VozIDReglas.huella(x)
                DispatchQueue.main.async { fin(h) }
            }
        }
    }

    private func oir(_ b: AVAudioPCMBuffer) {
        guard let conv = convertidor else { return }
        let cap = AVAudioFrameCount(Double(b.frameLength) * VozIDReglas.hz / b.format.sampleRate) + 32
        guard let out = AVAudioPCMBuffer(pcmFormat: formato16, frameCapacity: cap) else { return }
        var dado = false
        conv.convert(to: out, error: nil) { _, st in
            if dado { st.pointee = .noDataNow; return nil }
            dado = true; st.pointee = .haveData; return b
        }
        guard out.frameLength > 0, let p = out.floatChannelData else { return }
        let trozo = Array(UnsafeBufferPointer(start: p[0], count: Int(out.frameLength)))
        var e: Float = 0; for s in trozo { e += s * s }
        let rms = sqrt(e / Float(max(1, trozo.count)))
        DispatchQueue.main.async { self.muestras.append(contentsOf: trozo); self.nivel = min(1, rms * 8) }
    }

    private func terminar() {
        motor.inputNode.removeTap(onBus: 0)
        if motor.isRunning { motor.stop() }
        convertidor = nil; grabando = false; nivel = 0
        SesionAudio.soltar(.huella)
    }
}

/// Ajustes → Voz y modos → Voice ID: grabar la huella (3 frases), ver el último veredicto y borrarla.
struct VozIDVista: View {
    @ObservedObject private var id = VozID.shared
    @ObservedObject private var llamada = VozNativa.shared
    @StateObject private var graba = GrabaHuella()
    @Environment(\.dismiss) private var cerrar
    @State private var huellas: [VozIDReglas.Huella] = []
    @State private var aviso: String?

    private var enLlamada: Bool { llamada.estado == .hablando || llamada.estado == .conectando }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Etiqueta("Alma · Ajustes")
                            Spacer()
                            Button { cerrar() } label: {
                                Image(systemName: "xmark").font(.system(size: 15, weight: .medium)).frame(width: 40, height: 40)
                                    .background(Circle().fill(Tinta.tinta.opacity(0.06)))
                            }.buttonStyle(.plain).accessibilityLabel("Cerrar")
                        }
                        VStack(alignment: .leading, spacing: 0) {
                            Text("Voice")
                            Text("ID").italic()
                        }.font(Tipo.serif(44)).lineSpacing(-4).accessibilityAddTraits(.isHeader)
                        Text("Alma platica con quien sea, pero enviar un mensaje, pagar o dar el código de una puerta por voz solo lo hace si la voz es la tuya. Si no la reconoce, te pide que lo confirmes tocando o escribiendo. Tu huella se queda en este aparato.")
                            .font(Tipo.sans(13)).foregroundStyle(Tinta.suave)
                    }
                    .listRowBackground(Color.clear).listRowInsets(EdgeInsets(top: 8, leading: 4, bottom: 8, trailing: 4))
                }
                if id.tieneHuella { conHuella } else { grabar }
                if let aviso { Section { Text(aviso).font(Tipo.sans(13)).foregroundStyle(Tinta.suave) } }
            }
        }
    }

    private var conHuella: some View {
        Section {
            HStack(spacing: 12) {
                Image(systemName: "waveform.badge.checkmark").font(.system(size: 22)).foregroundStyle(Color.almaCoral)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Tu huella está lista").font(Tipo.sans(15, .medium))
                    Text(id.ultimo.map { "La última vez: " + VozIDReglas.texto($0).lowercased() } ?? "Funciona en tu próxima llamada con Alma.")
                        .font(Tipo.sans(12)).foregroundStyle(Tinta.suave)
                }
            }
            Button("Grabarla otra vez") { huellas = []; VozID.shared.borrar(); aviso = nil }
            Button("Borrar mi huella", role: .destructive) { VozID.shared.borrar(); huellas = []; aviso = "Listo: la borré. Alma vuelve a actuar sin revisar la voz." }
        }
    }

    private var grabar: some View {
        Section {
            let i = min(huellas.count, VozIDReglas.frases.count - 1)
            VStack(alignment: .leading, spacing: 10) {
                Text("Frase \(huellas.count + 1) de \(VozIDReglas.frasesHuella)").font(Tipo.sans(12, .medium)).foregroundStyle(Tinta.suave)
                Text("«\(VozIDReglas.frases[i])»").font(Tipo.serif(22))
                ProgressView(value: Double(graba.nivel)).tint(Color.almaCoral).opacity(graba.grabando ? 1 : 0)
            }
            Button {
                aviso = nil
                graba.grabar { h in
                    guard let h else { aviso = "No te oí bien. Léela en voz alta, a tu ritmo, en un lugar tranquilo."; return }
                    huellas.append(h)
                    if huellas.count >= VozIDReglas.frasesHuella {
                        if let p = VozIDReglas.perfil(huellas) { VozID.shared.guardar(p); aviso = "Listo: ya reconozco tu voz." }
                        else { huellas = []; aviso = "No alcancé a oír tu tono. Probemos otra vez las 3 frases." }
                    }
                }
            } label: {
                Text(graba.grabando ? "Te escucho…" : "Leer en voz alta").font(Tipo.sans(15, .medium)).frame(maxWidth: .infinity)
            }
            .disabled(graba.grabando || enLlamada)
            if enLlamada { Text("Cuelga la llamada con Alma para grabar tu huella.").font(Tipo.sans(12)).foregroundStyle(Tinta.suave) }
        }
    }
}
