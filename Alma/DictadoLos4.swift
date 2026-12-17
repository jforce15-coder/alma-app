import AVFoundation
import Speech
import UIKit

/// La voz dentro de la pestaña de uno de Los 4 (Juan, 17-dic-2026: «ahí debería haber un botón de navegación por voz: no es
/// esta la página, quiero que te metas a esta otra, y pum… no quiero que lo compres en esta tienda, quiero que te metas a
/// esta otra»). Juan toca el micrófono de la barra y dice qué cambiar; lo dicho va a Los4PantallaReglas.voz: si nombra un
/// sitio, la pestaña va ahí al momento, y la frase llega a ese agente como Corrección de Juan (Hub op corregir).
/// Las mismas piezas de «Navega con la voz» (NavegadorVoz): el dictado en el teléfono cuando se puede, el audio por
/// SesionAudio (.navegador), el micrófono por TapSeguro, sus pausas y sus frases (NavegadorVozReglas). Un solo micrófono a la
/// vez: con la llamada, el Modo calle, la conferencia, Alice o el pellizco dictando, no escucha y lo dice.
final class DictadoLos4: ObservableObject {
    static let shared = DictadoLos4()
    typealias R = NavegadorVozReglas

    @Published private(set) var escuchando = false
    /// Lo que va oyendo, en vivo (para que Juan vea que sí lo oye).
    @Published private(set) var oido = ""
    /// De quién es la escucha de ahora (el micrófono de su pestaña se pinta encendido).
    @Published private(set) var rol: SesionesReglas.Rol?

    private let reconocedor = SFSpeechRecognizer(locale: Locale(identifier: "es-MX"))
    private var motor = AVAudioEngine()
    private var pedido: SFSpeechAudioBufferRecognitionRequest?
    private var tarea: SFSpeechRecognitionTask?
    private var reloj: Timer?
    private var desde = Date(), ultimoCambio = Date()
    private var vuelta = 0
    private var fin: ((String) -> Void)?
    private var aviso: ((String) -> Void)?

    private var ocupado: Bool {
        VozNativa.enLlamadaAhora || ModoCalle.shared.ocupaMicrofono || Conferencia.shared.activa || ModoAlice.shared.activo || GestosMano.shared.dictando
    }

    /// Toca el micrófono: empieza a escuchar o, si ya escucha, termina y usa lo oído. listo: lo dicho; nota: lo que pasó.
    func alternar(_ r: SesionesReglas.Rol, listo: @escaping (String) -> Void, nota: @escaping (String) -> Void) {
        if escuchando { terminar(usar: true); return }
        guard !ocupado else { nota(R.fraseMicOcupado); return }
        guard let rec = reconocedor, rec.isAvailable else { nota(R.fraseSinDictado); return }
        fin = listo; aviso = nota; rol = r
        SFSpeechRecognizer.requestAuthorization { st in
            AVAudioSession.sharedInstance().requestRecordPermission { mic in
                DispatchQueue.main.async {
                    guard st == .authorized, mic else { nota(R.frasePermisos); self.rol = nil; return }
                    self.empezar(rec)
                }
            }
        }
    }

    /// Al salir de la pestaña: deja de escuchar sin usar lo oído.
    func cancelar() { terminar(usar: false) }

    private func empezar(_ rec: SFSpeechRecognizer, intento: Int = 0) {
        vuelta += 1; let v = vuelta
        oido = ""; desde = Date(); ultimoCambio = Date()
        EscuchaInicio.shared.detener()   // un solo micrófono a la vez
        SesionAudio.tomar(.navegador, .playAndRecord, modo: .measurement, opciones: [.defaultToSpeaker, .allowBluetoothA2DP, .duckOthers])
        let p = SFSpeechAudioBufferRecognitionRequest()
        p.shouldReportPartialResults = true
        p.requiresOnDeviceRecognition = rec.supportsOnDeviceRecognition   // la voz no sale del teléfono cuando se puede
        p.taskHint = .dictation
        pedido = p
        motor = AVAudioEngine()
        guard TapSeguro.instalar(en: motor.inputNode, buffer: 1024, bloque: { [weak p] b, _ in p?.append(b) }) else {
            pedido = nil
            if intento == 0 {
                DispatchQueue.main.asyncAfter(deadline: .now() + TapSeguro.espera) { [weak self] in self?.empezar(rec, intento: 1) }
            } else { SesionAudio.soltar(.navegador); rol = nil; aviso?(R.fraseMicNo) }
            return
        }
        do { motor.prepare(); try motor.start() } catch { soltar(); rol = nil; aviso?(R.fraseMicNo); return }
        escuchando = true
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        tarea = rec.recognitionTask(with: p) { [weak self] r, err in
            DispatchQueue.main.async {
                guard let self, v == self.vuelta, self.escuchando else { return }
                if let r {
                    let t = r.bestTranscription.formattedString
                    if t != self.oido { self.oido = t; self.ultimoCambio = Date() }
                    if r.isFinal { self.terminar(usar: true) }
                } else if err != nil { self.terminar(usar: true) }
            }
        }
        reloj?.invalidate()
        // Las pausas de «Navega con la voz»: una corrección es una o dos frases, así que se espera el silencio de fin.
        reloj = Timer.scheduledTimer(withTimeInterval: 0.2, repeats: true) { [weak self] _ in
            guard let self, self.escuchando else { return }
            let ahora = Date()
            if !self.oido.isEmpty && ahora.timeIntervalSince(self.ultimoCambio) >= R.silencioFin * 1.5 { self.terminar(usar: true) }
            else if ahora.timeIntervalSince(self.desde) >= R.escuchaMax * 1.5 { self.terminar(usar: true) }
        }
    }

    private func terminar(usar: Bool) {
        guard escuchando else { rol = nil; return }
        let dicho = oido.trimmingCharacters(in: .whitespacesAndNewlines)
        soltar()
        escuchando = false
        let f = fin, n = aviso
        fin = nil; aviso = nil; rol = nil
        guard usar else { return }
        if dicho.isEmpty { n?(Los4PantallaReglas.fraseNoOi) } else { f?(dicho) }
    }

    private func soltar() {
        reloj?.invalidate(); reloj = nil
        tarea?.cancel(); tarea = nil
        pedido?.endAudio(); pedido = nil
        if motor.isRunning { motor.stop() }
        motor.inputNode.removeTap(onBus: 0)
        SesionAudio.soltar(.navegador)
    }
}
