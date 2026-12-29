import AVFoundation
import SwiftUI

extension Notification.Name {
    /// Ajustes → Voz y modos → «Voice ID» (Puente: accion "vozId").
    static let abrirVozID = Notification.Name("alma.vozid.abrir")
}

/// Voice ID (Hub #2011; Decisión 151 del Hub). Juan: «Solo para lo que actúa: enviar, pagar, abrir puertas».
///   · La huella: Juan lee 3 frases en Ajustes → Voice ID; se guarda solo en el llavero de este aparato (nunca sale).
///   · En la llamada, cada vez que Juan termina de hablar, se compara lo que dijo con su huella (VozIDReglas) y el veredicto
///     (tuya · dudosa · otra · cortada) se le manda al Hub (acción vozId). Lo que se dice encima de Alma se oye cortado: no
///     se juzga y, si pedía actuar, Alma pide que se lo repitan (solo la última parte si fue largo).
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
    private var mandadoLargo = false
    private var perfilCola: R.Perfil?
    private var juzgadoHasta = 0   // cuántas muestras del turno ya se juzgaron
    private var encima = R.Encima()   // lo dicho encima de Alma en la frase de ahora
    private var numero = 0, abierto = false   // el tramo de ahora (R.Tramos): uno nuevo después de cada pausa juzgada
    private var tramos = R.Tramos()   // en el hilo principal: qué veredicto tuvo cada tramo
    /// ¿Hay huella? La lee el hilo del micrófono: protegida con un candado (el perfil vive en la cola y en el hilo principal).
    private let candado = NSLock()
    private var hayHuellaAudio = false
    private func ponerHayHuella(_ si: Bool) { candado.lock(); hayHuellaAudio = si; candado.unlock() }

    private init() {
        if let t = Llave.leer(clave), let d = t.data(using: .utf8), let p = try? JSONDecoder().decode(R.Perfil.self, from: d) {
            if p.version == R.version { perfil = p; perfilCola = p; hayHuellaAudio = true }
            else { Llave.borrar(clave) }   // una huella de otra versión no sirve: se pide grabarla otra vez
        }
    }

    var tieneHuella: Bool { perfil?.version == R.version }

    func guardar(_ p: R.Perfil) {
        guard let d = try? JSONEncoder().encode(p), let t = String(data: d, encoding: .utf8) else { return }
        Llave.guardar(clave, t)
        perfil = p; ultimo = nil; ponerHayHuella(true)
        cola.async { self.perfilCola = p; self.frase = []; self.juzgadoHasta = 0; self.mandado = nil; self.encima = R.Encima(); self.olvidarTramos() }
        VozNativa.shared.anotar("Voice ID: huella de voz guardada (\(p.frases) frases)")
    }

    func borrar() {
        Llave.borrar(clave)
        perfil = nil; ultimo = nil; ponerHayHuella(false)
        cola.async { self.perfilCola = nil; self.frase = []; self.juzgadoHasta = 0; self.encima = R.Encima(); self.olvidarTramos() }
        mandarAlHub(["estado": "borrada"])   // el Hub deja de frenar por la voz en cuanto la borras
        VozNativa.shared.anotar("Voice ID: huella de voz borrada")
    }

    // MARK: - De qué turno es cada veredicto (R.Tramos)

    /// Llegó escrito un turno de la llamada: sus tramos de voz. Uno por turno, siempre, en el hilo principal.
    func turno() -> R.Tramos.Turno { tramos.turno() }
    func veredictos(_ l: [Int]) -> [String?] { tramos.de(l).map { $0?.rawValue } }
    /// Empieza una llamada (o cambió la huella): nada de lo que se oyó antes cuenta.
    func nuevaLlamada() { cola.async { self.frase = []; self.conVoz = 0; self.silencio = 0; self.juzgadoHasta = 0; self.encima = R.Encima(); self.olvidarTramos() } }
    private func olvidarTramos() { abierto = false; DispatchQueue.main.async { self.tramos.limpiar() } }
    private func abrirTramo() {
        guard !abierto else { return }
        abierto = true; numero += 1
        let n = numero
        DispatchQueue.main.async { self.tramos.abrir(n) }
    }
    /// `sigue`: se oyó cortado; si lo que sigue es claro, se juzga otra vez el mismo tramo.
    private func juzgarTramo(_ v: R.Veredicto, sigue: Bool = false) {
        guard abierto else { return }
        abierto = sigue
        let n = numero
        DispatchQueue.main.async { self.tramos.juzgar(n, v) }
    }

    // MARK: - En la llamada (VozNativa.microfono, PCM de 16 bits a 16 kHz)

    /// Un trozo de lo que dijo Juan (`s`: con Alma callada, encima de ella, la cola de su eco o nada).
    /// Se juzga el TURNO completo (todo lo que dice desde que Alma calla hasta que vuelve a hablar): en cada pausa de 0,6 s
    /// se juzga lo que va del turno (así el veredicto llega rápido) y el turno se cierra cuando Alma habla o tras 3 s callado.
    func oir(_ p: UnsafePointer<Int16>, _ n: Int, _ s: R.Sonido) {
        candado.lock(); let hay = hayHuellaAudio; candado.unlock()
        guard hay, n > 0 else { return }
        let trozo: [Float] = s != .nada ? (0..<n).map { Float(p[$0]) / 32768 } : []
        let dur = Double(n) / R.hz
        cola.async { self.sumar(trozo, dur, s) }
    }

    private func sumar(_ trozo: [Float], _ dur: Double, _ s: R.Sonido) {
        guard perfilCola != nil else { return }
        var e: Float = 0
        for m in trozo { e += m * m }
        let rms = trozo.isEmpty ? 0 : sqrt(e / Float(trozo.count))
        if s != .limpia { cerrarTurno() }   // antes de sumar: lo que ya se dijo con Alma callada se juzga por lo suyo
        if encima.sumar(s, voz: rms > 0.01, dur) { abrirTramo(); juzgarTramo(.cortada, sigue: true); avisar(.cortada, nil) }
        if abierto, frase.isEmpty, encima.segundos == 0 { abierto = false }   // lo cortado terminó: lo que venga es otro tramo
        guard s == .limpia else { return }
        if rms > 0.01 {
            abrirTramo()
            frase.append(contentsOf: trozo); silencio = 0; conVoz += dur
            let tope = Int(R.maxVoz * 2 * R.hz)
            if frase.count > tope {   // en bloques: no se mueve todo el arreglo en cada trozo
                let quita = frase.count - Int(R.maxVoz * R.hz)
                frase.removeFirst(quita); juzgadoHasta = max(0, juzgadoHasta - quita)
            }
        } else {
            if !frase.isEmpty { frase.append(contentsOf: trozo) }   // la pausa entre palabras cuenta para el ritmo
            silencio += dur
        }
        // Una pausa de 0,6 s: se juzga lo que va del turno (si hay algo nuevo).
        if silencio >= 0.6, frase.count > juzgadoHasta + Int(0.3 * R.hz) {
            let nuevo = Array(frase[juzgadoHasta...])
            juzgadoHasta = frase.count
            juzgar(frase, nuevo)
        }
        if silencio >= 3 { cerrarTurno() }
    }

    private func cerrarTurno() {
        if !frase.isEmpty, frase.count > juzgadoHasta + Int(0.3 * R.hz) { juzgar(frase, Array(frase[juzgadoHasta...])) }
        else if !frase.isEmpty { juzgarTramo(R.conEncima(.poca, encima.segundos, clara: encima.clara)) }   // un ruido corto
        frase = []; conVoz = 0; juzgadoHasta = 0
    }

    /// `x`: el turno hasta ahora. `nuevo`: lo que se dijo desde la última pausa, que se juzga también solo (otra persona pudo
    /// terminar la frase). Queda el veredicto que más cuida.
    private func juzgar(_ x: [Float], _ nuevo: [Float]) {
        var h = R.huella(x)
        var v = R.veredicto(h, perfilCola)
        if nuevo.count < x.count, let hn = R.huella(nuevo) {
            let vn = R.veredicto(hn, perfilCola), p = R.peor(v, vn)
            if p != v { v = p; h = hn }
        }
        // El tramo, por lo suyo: si es muy corto para saber quién habló, «poca», aunque lo de antes fuera tu voz.
        let propio = nuevo.count < x.count ? R.veredicto(R.huella(nuevo), perfilCola) : v
        juzgarTramo(R.conEncima(propio, encima.segundos, clara: encima.clara))
        avisar(R.conEncima(v, encima.segundos, clara: encima.clara), h)
    }

    private func avisar(_ v: R.Veredicto, _ h: R.Huella?) {
        let ahora = Date()
        DispatchQueue.main.async { self.ultimo = v; self.ultimoCuando = ahora }
        // Una frase cortada que resultó larga se vuelve a mandar: Alma pide solo la última parte.
        let crecio = v == .cortada && mandado?.v == .cortada && encima.largo && !mandadoLargo
        guard crecio || R.mandar(v, ultimo: mandado?.v, hace: mandado.map { ahora.timeIntervalSince($0.cuando) } ?? .infinity) else { return }
        // «poca» no frena nada ni cambia lo de antes: no se manda (el Hub sigue con el último veredicto que vale).
        guard v != .poca else { return }
        mandado = (v, ahora); mandadoLargo = v == .cortada && encima.largo
        let orden = Int64(ahora.timeIntervalSince1970 * 1000)
        var cuerpo = R.paraHub(v, h, perfilCola)
        if v == .cortada { cuerpo["dicho"] = encima.dicho.rounded() }   // cuánto duró, para pedir todo o solo la última parte
        cuerpo["orden"] = orden   // si uno viejo llega tarde, no pisa al nuevo en el Hub
        DispatchQueue.main.async {
            if v == .otra { VozNativa.shared.anotar("Voice ID: " + R.texto(v)) }   // sin números de la voz en el registro
            self.mandarSeguro(cuerpo, cuando: ahora)
        }
    }

    /// Manda el veredicto hasta que el Hub conteste que lo guardó (3 veces como mucho). Si mientras tanto salió uno más nuevo,
    /// deja de insistir; si no llegó nunca, lo olvida para que la próxima frase lo vuelva a mandar.
    private func mandarSeguro(_ cuerpo: [String: Any], cuando: Date, intento: Int = 1) {
        mandarAlHub(cuerpo) { llego in
            self.cola.async {
                guard !llego, self.mandado?.cuando == cuando else { return }
                guard intento < 3 else { self.mandado = nil; return }
                self.cola.asyncAfter(deadline: .now() + 0.7) {
                    guard self.mandado?.cuando == cuando else { return }
                    self.mandarSeguro(cuerpo, cuando: cuando, intento: intento + 1)
                }
            }
        }
    }

    // MARK: - El Hub (con la sesión que la app guardó en su llavero)

    private func mandarAlHub(_ voz: [String: Any], _ fin: ((Bool) -> Void)? = nil) {
        guard let url = Llave.leer("voz_url"), VozChicoReglas.valida(url), let u = URL(string: url),
              let token = Llave.leer("voz_token"), let sesion = Llave.leer("voz_sesion") else { fin?(false); return }
        let cuerpo: [String: Any] = ["hub": 1, "action": "vozId", "token": token, "session": sesion, "voz": voz]
        guard JSONSerialization.isValidJSONObject(cuerpo), let datos = try? JSONSerialization.data(withJSONObject: cuerpo) else { fin?(false); return }
        var r = URLRequest(url: u); r.httpMethod = "POST"; r.setValue("text/plain;charset=utf-8", forHTTPHeaderField: "Content-Type"); r.timeoutInterval = 15
        r.httpBody = datos
        HubReintento.pedir(r) { d, _, _ in
            let j = d.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] } ?? [:]
            fin?(j["ok"] as? Bool == true)
        }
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

    /// Graba una huella ahora (VozNativa.soltarAudio no suelta el audio mientras tanto).
    private(set) static var activa = false
    @Published private(set) var revisando = false
    @Published private(set) var sinPermiso = false
    @Published private(set) var avance: Double = 0
    private var reloj: Timer?
    private var fin: ((VozIDReglas.Huella?) -> Void)?

    /// ¿Hay otra escucha con el micrófono abierto? (las mismas que mira VozNativa.soltarAudio). Grabar ahí la cortaría.
    static var microfonoOcupado: Bool {
        let v = VozNativa.shared
        return v.estado != .apagada || v.anilloListo || Conferencia.shared.activa || EscuchaInicio.shared.escuchando
            || ModoAlice.shared.activo || GestosMano.shared.dictando || ModoCalle.shared.ocupaMicrofono
    }

    deinit { reloj?.invalidate(); if grabando { GrabaHuella.activa = false; motor.inputNode.removeTap(onBus: 0); motor.stop(); VozNativa.soltarAudio() } }

    func grabar(segundos: TimeInterval = 6, _ fin: @escaping (VozIDReglas.Huella?) -> Void) {
        guard !grabando, !revisando else { return }
        if AVAudioSession.sharedInstance().recordPermission == .denied { sinPermiso = true; return }
        AVAudioSession.sharedInstance().requestRecordPermission { si in
            DispatchQueue.main.async {
                guard si else { self.sinPermiso = true; return }
                self.sinPermiso = false
                self.empezar(segundos, fin)
            }
        }
    }

    /// Al cerrar la hoja a media grabación: se suelta todo y no se guarda nada.
    func cancelar() { guard grabando else { return }; fin = nil; terminar() }

    private func empezar(_ segundos: TimeInterval, _ fin: @escaping (VozIDReglas.Huella?) -> Void) {
        // El mismo modo y las mismas opciones que la llamada: así la huella suena como Juan en la llamada.
        SesionAudio.tomar(.huella, .playAndRecord, modo: .default, opciones: VozNativa.opciones)
        let entrada = motor.inputNode, f = entrada.outputFormat(forBus: 0)
        guard f.sampleRate > 0, let conv = AVAudioConverter(from: f, to: formato16) else { terminar(); fin(nil); return }
        convertidor = conv; muestras = []
        guard TapSeguro.instalar(en: entrada, buffer: 2048, formato: f, bloque: { [weak self] b, _ in self?.oir(b, conv) }) else { terminar(); fin(nil); return }
        motor.prepare()
        do { try motor.start() } catch { terminar(); fin(nil); return }
        grabando = true; GrabaHuella.activa = true; avance = 0; self.fin = fin
        let desde = Date()
        reloj = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] t in
            guard let self else { t.invalidate(); return }
            self.avance = min(1, Date().timeIntervalSince(desde) / segundos)
            guard self.avance >= 1 else { return }
            t.invalidate()
            let x = self.muestras, f = self.fin
            self.fin = nil
            self.terminar()
            self.revisando = true
            DispatchQueue.global(qos: .userInitiated).async {
                let h = VozIDReglas.huella(x)
                DispatchQueue.main.async { [weak self] in self?.revisando = false; f?(h) }
            }
        }
    }

    private func oir(_ b: AVAudioPCMBuffer, _ conv: AVAudioConverter) {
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
        DispatchQueue.main.async { guard self.grabando else { return }; self.muestras.append(contentsOf: trozo); self.nivel = min(1, rms * 8) }
    }

    private func terminar() {
        reloj?.invalidate(); reloj = nil
        motor.inputNode.removeTap(onBus: 0)
        if motor.isRunning { motor.stop() }
        convertidor = nil; grabando = false; GrabaHuella.activa = false; nivel = 0; avance = 0
        VozNativa.soltarAudio()   // suelta solo si nadie más usa el audio (nunca corta otra escucha)
    }
}

/// Ajustes → Voz y modos → Voice ID: grabar la huella de voz (3 frases), ver el último veredicto y borrarla.
struct VozIDVista: View {
    @ObservedObject private var id = VozID.shared
    @StateObject private var graba = GrabaHuella()
    @Environment(\.dismiss) private var cerrar
    @State private var huellas: [VozIDReglas.Huella] = []
    @State private var aviso: String?
    @State private var regrabar = false
    @State private var preguntarBorrar = false
    @State private var ocupado = false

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
                        Text("Alma platica con quien sea. Pero si en una llamada con ella alguien que no eres tú le pide enviar un mensaje, un enlace de pago o el código de una puerta, no lo hace: te pide que se lo escribas en el chat. Tu huella de voz se queda en este aparato.")
                            .font(Tipo.sans(13)).foregroundStyle(Tinta.suave)
                    }
                    .listRowBackground(Color.clear).listRowInsets(EdgeInsets(top: 8, leading: 4, bottom: 8, trailing: 4))
                }
                if id.tieneHuella && !regrabar { conHuella } else { grabar }
                if graba.sinPermiso {
                    Section {
                        Text("Alma no tiene permiso para usar el micrófono.").font(Tipo.sans(13))
                        Button("Abrir Ajustes del iPhone") {
                            if let u = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(u) }
                        }
                    }
                }
                if let aviso { Section { Text(aviso).font(Tipo.sans(13)).foregroundStyle(Tinta.suave) } }
            }
        }
        .onAppear { ocupado = GrabaHuella.microfonoOcupado }
        .onReceive(Timer.publish(every: 1, on: .main, in: .common).autoconnect()) { _ in
            if !graba.grabando { ocupado = GrabaHuella.microfonoOcupado }
        }
        .onDisappear { graba.cancelar() }
        .confirmationDialog("¿Borrar tu huella de voz?", isPresented: $preguntarBorrar, titleVisibility: .visible) {
            Button("Borrar", role: .destructive) {
                VozID.shared.borrar(); huellas = []; regrabar = false
                aviso = "Listo: la borré. Alma vuelve a actuar sin revisar la voz."
            }
        } message: { Text("Alma vuelve a enviar, pagar o dar códigos por voz sin revisar quién habla.") }
    }

    private var conHuella: some View {
        Section {
            HStack(spacing: 12) {
                Image(systemName: "waveform.badge.checkmark").font(.system(size: 22)).foregroundStyle(Color.almaCoral)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Tu huella de voz está lista").font(Tipo.sans(15, .medium))
                    Text(ultimoTexto).font(Tipo.sans(12)).foregroundStyle(Tinta.suave)
                }
            }
            Button("Grabarla otra vez") { huellas = []; aviso = nil; regrabar = true }   // la de antes sigue hasta que la nueva esté lista
            Button("Borrar mi huella de voz", role: .destructive) { preguntarBorrar = true }
        }
    }

    private var ultimoTexto: String {
        guard let v = id.ultimo, let c = id.ultimoCuando else { return "Funciona en tu próxima llamada con Alma." }
        let hora = c.formatted(date: .omitted, time: .shortened)
        let t = "A las " + hora + ": " + VozIDReglas.texto(v).lowercased() + "."
        return v == .otra ? t + " ¿Eras tú? Grábala otra vez en un lugar tranquilo." : t
    }

    private var grabar: some View {
        Section {
            let i = min(huellas.count, VozIDReglas.frases.count - 1)
            VStack(alignment: .leading, spacing: 10) {
                Text("Frase \(huellas.count + 1) de \(VozIDReglas.frasesHuella)").font(Tipo.sans(12, .medium)).foregroundStyle(Tinta.suave)
                Text("«\(VozIDReglas.frases[i])»").font(Tipo.serif(22))
                if graba.grabando {
                    ProgressView(value: graba.avance).tint(Color.almaCoral)
                    ProgressView(value: Double(graba.nivel)).tint(Tinta.suave)
                }
            }
            Button {
                aviso = nil
                graba.grabar { h in
                    guard let h else { aviso = "No te oí bien. Léela en voz alta, a tu ritmo, en un lugar tranquilo."; return }
                    huellas.append(h)
                    if huellas.count >= VozIDReglas.frasesHuella {
                        if let p = VozIDReglas.perfil(huellas) { VozID.shared.guardar(p); regrabar = false; aviso = "Listo: ya reconozco tu voz." }
                        else { huellas = []; aviso = "Las 3 frases no se parecen lo suficiente. Léelas otra vez, tú, en un lugar tranquilo." }
                    } else { aviso = "Bien. Ahora la frase \(huellas.count + 1)." }
                }
            } label: {
                Text(graba.grabando ? "Te escucho…" : graba.revisando ? "Revisando…" : "Leer en voz alta").font(Tipo.sans(15, .medium)).frame(maxWidth: .infinity)
            }
            .disabled(graba.grabando || graba.revisando || ocupado)
            if ocupado { Text("Cuelga la llamada con Alma y apaga el Modo calle o el anillo para grabar tu huella de voz.").font(Tipo.sans(12)).foregroundStyle(Tinta.suave) }
            if regrabar { Button("Cancelar") { regrabar = false; huellas = []; aviso = nil } }
        }
    }
}
