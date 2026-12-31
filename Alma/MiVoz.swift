import AVFoundation
import SwiftUI

extension Notification.Name {
    /// Ajustes → Voz y modos → «Mi voz» (Puente: accion "miVoz").
    static let abrirMiVoz = Notification.Name("alma.mivoz.abrir")
}

// Mi voz (Juan, 30-dic-2026: «un archivo específico de mi voz que voy a ir entrenando constantemente»). La primera grabación
// guiada: 10 s de tono de sala (el silencio del cuarto), 5 frases leídas, un semáforo por toma y las que sirven al Archivo de voz.
//   · El Archivo de voz vive SOLO en este aparato: Application Support/MiVoz, fuera de la copia de iCloud y con protección
//     completa. Ni el audio ni lo que se dijo salen al Hub, al registro ni a ningún otro lado: aquí no hay red, ni registro,
//     ni compartir (lo cuida el paso «Probar Mi voz» de testflight.yml).
//   · El audio se guarda crudo: tal como lo entrega el micrófono, sin arreglos de iOS, en WAV de 24 bit.
//   · Las reglas (umbrales, semáforo, qué entra al archivo) están en MiVozReglas.swift, con su prueba en Pruebas/MiVoz.

// MARK: - El Archivo de voz en el aparato

/// Los archivos del Archivo de voz: `indice.json` y un `<uuid>.wav` por toma. Se llama fuera del hilo principal.
enum MiVozAlmacen {
    typealias R = MiVozReglas
    enum Lectura { case ok(R.Archivo), sinCarpeta, roto }

    private static let indice = "indice.json"

    private static var raiz: URL? {
        (try? FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true))?
            .appendingPathComponent("MiVoz", isDirectory: true)
    }

    /// La carpeta, creada y marcada fuera de la copia de iCloud. nil si no se pudo marcar: ahí no se guarda nada.
    private static func carpeta() -> URL? {
        guard var dir = raiz else { return nil }
        do {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true, attributes: [.protectionKey: FileProtectionType.complete])
            var fuera = URLResourceValues()
            fuera.isExcludedFromBackup = true
            try dir.setResourceValues(fuera)
            return dir
        } catch { return nil }
    }

    /// Cada escritura vuelve a marcar el archivo fuera de la copia (escribir de una vez lo reemplaza).
    private static func escribir(_ d: Data, _ nombre: String, en dir: URL) -> Bool {
        var u = dir.appendingPathComponent(nombre)
        do {
            try d.write(to: u, options: [.atomic, .completeFileProtection])
            var fuera = URLResourceValues()
            fuera.isExcludedFromBackup = true
            try u.setResourceValues(fuera)
            return true
        } catch {
            try? FileManager.default.removeItem(at: u)
            return false
        }
    }

    /// Lee el índice y lo deja igual que la carpeta (R.conciliar). Un índice que no se puede leer no toca los audios.
    static func leer() -> Lectura {
        guard let dir = carpeta() else { return .sinCarpeta }
        let nombres = Set((try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? [])
        var a = R.Archivo()
        if nombres.contains(indice) {
            guard let d = try? Data(contentsOf: dir.appendingPathComponent(indice)),
                  let leido = try? JSONDecoder().decode(R.Archivo.self, from: d) else { return .roto }
            a = leido
        }
        let c = R.conciliar(a, archivos: nombres)
        for n in c.sobran { try? FileManager.default.removeItem(at: dir.appendingPathComponent(n)) }
        if c.archivo != a { _ = guardarIndice(c.archivo) }
        return .ok(c.archivo)
    }

    static func guardarIndice(_ a: R.Archivo) -> Bool {
        guard let dir = carpeta(), let d = try? JSONEncoder().encode(a) else { return false }
        return escribir(d, indice, en: dir)
    }

    static func guardarAudio(_ wav: Data, id: String) -> Bool {
        guard R.idValido(id), let dir = carpeta() else { return false }
        return escribir(wav, id + ".wav", en: dir)
    }

    /// Borra el audio de una toma, de verdad (no hay papelera). true solo si el archivo ya no está en el aparato.
    static func borrarAudio(_ id: String) -> Bool {
        guard R.idValido(id), let dir = raiz else { return false }
        let u = dir.appendingPathComponent(id + ".wav")
        try? FileManager.default.removeItem(at: u)
        return !FileManager.default.fileExists(atPath: u.path)
    }

    /// Borra la carpeta entera, de verdad (no hay papelera). true solo si la carpeta ya no está en el aparato.
    static func borrarTodo() -> Bool {
        guard let dir = raiz else { return false }
        try? FileManager.default.removeItem(at: dir)
        return !FileManager.default.fileExists(atPath: dir.path)
    }
}

// MARK: - Grabar (crudo, sin arreglos de iOS)

/// Lo que cambia muchas veces por segundo mientras se graba. Aparte, para que solo el medidor se vuelva a pintar.
final class MiVozNivel: ObservableObject {
    @Published fileprivate(set) var pico: Double = -200     // dBFS del último trozo
    @Published fileprivate(set) var puedeLeer = false       // ya se puede decir «Lee ahora»
    @Published fileprivate(set) var avance: Double = 0      // de 0 a 1, en el silencio del cuarto
}

/// Graba el silencio del cuarto (10 s) o una frase (se para sola) y entrega las muestras tal como llegaron del micrófono.
final class MiVozGraba: ObservableObject {
    typealias R = MiVozReglas
    enum Que: Equatable { case sala, frase(Int) }
    struct Grabado { let que: Que; let muestras: [Float]; let hz: Double }
    enum Fin { case listo(Grabado), noAbrio, cortada }

    @Published private(set) var grabando: Que?
    @Published private(set) var abriendo = false
    /// Ya paró y está entregando lo grabado: todavía no se empieza otra.
    @Published private(set) var entregando = false
    @Published private(set) var sinPermiso = false
    let nivel = MiVozNivel()

    /// Se graba ahora (VozNativa.soltarAudio no suelta el audio mientras tanto).
    private(set) static var activa = false

    private let motor = AVAudioEngine()
    private let cola = DispatchQueue(label: "alma.mivoz.graba", qos: .userInitiated)
    // En la cola: lo que va de la grabación.
    private var muestras: [Float] = []
    private var hzCola: Double = 0
    private var para = R.ParaSola(ruidoSala: nil)
    private var corridaCola = -1
    private var paraSola = false
    // En el hilo principal.
    private var corrida = 0
    private var pedido = 0             // sube con cada grabar() y cada parar(): lo que quedó esperando de un pedido anterior ya no arranca
    private var permiso = false        // iOS está preguntando por el micrófono (su cartel deja la app inactiva un momento)
    private var alVolver: (() -> Void)?   // arrancar cuando Alma vuelva a estar a la vista
    private var ultimoAudio = Date()   // cuándo llegó el último trozo del micrófono
    private var reloj: Timer?
    private var fin: ((Fin) -> Void)?
    private var avisos: [NSObjectProtocol] = []

    init() {
        // Una llamada, salir de Alma o un cambio del audio (se conectó otro micrófono) cortan la toma: se dice y se repite.
        // Salir de Alma también corta lo que estaba abriendo: una toma solo arranca y sigue con Alma a la vista.
        let nc = NotificationCenter.default
        avisos = [
            nc.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] _ in self?.mirarMotor() },
            nc.addObserver(forName: .AVAudioEngineConfigurationChange, object: motor, queue: .main) { [weak self] _ in self?.mirarMotor() },
            nc.addObserver(forName: UIApplication.willResignActiveNotification, object: nil, queue: .main) { [weak self] _ in
                guard let self, !self.permiso else { return }   // el cartel del permiso no es salir de Alma
                self.cortar()
            },
            nc.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
                guard let self, let arrancar = self.alVolver else { return }
                self.alVolver = nil
                arrancar()
            },
        ]
    }

    /// Llegó un aviso del audio. iOS para el motor cuando una llamada u otro micrófono interrumpen la toma: si ya no corre, la
    /// toma se corta; si sigue, el aviso era de algo anterior. Se mira otra vez medio segundo después, por si iOS avisó antes
    /// de pararlo (y el reloj de la toma la corta si el micrófono deja de mandar audio).
    private func mirarMotor() {
        guard grabando != nil else { return }
        if !motor.isRunning { cortar(); return }
        let n = corrida
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            guard let self, self.corrida == n, self.grabando != nil, !self.motor.isRunning else { return }
            self.cortar()
        }
    }

    deinit {
        avisos.forEach { NotificationCenter.default.removeObserver($0) }
        reloj?.invalidate()
        if grabando != nil || abriendo {
            MiVozGraba.activa = false
            motor.inputNode.removeTap(onBus: 0)
            motor.stop()
            SesionAudio.termino(.miVoz)
            VozNativa.soltarAudio()
        }
    }

    /// Empieza a grabar. `ruidoSala`: el ruido del cuarto, para saber cuándo hay voz. `fin` llega en el hilo principal.
    func grabar(_ que: Que, ruidoSala: Double?, _ fin: @escaping (Fin) -> Void) {
        guard grabando == nil, !abriendo, !entregando else { return }
        let s = AVAudioSession.sharedInstance()
        if s.recordPermission == .denied { sinPermiso = true; return }
        abriendo = true
        self.fin = fin
        pedido += 1
        let p = pedido
        permiso = s.recordPermission == .undetermined
        s.requestRecordPermission { si in
            DispatchQueue.main.async {
                guard p == self.pedido else { return }   // se cerró la hoja o se cortó mientras iOS preguntaba
                self.permiso = false
                guard si else { self.noAbre(nil); self.sinPermiso = true; return }
                self.sinPermiso = false
                if UIApplication.shared.applicationState == .active { self.empezar(que, ruidoSala, pedido: p, intento: 1); return }
                // El cartel de iOS todavía se está yendo: la toma arranca cuando Alma vuelve a estar a la vista. Si tarda, no arranca.
                self.alVolver = { [weak self] in self?.empezar(que, ruidoSala, pedido: p, intento: 1) }
                DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in
                    guard let self, p == self.pedido, self.alVolver != nil else { return }
                    self.cortar()
                }
            }
        }
    }

    /// Deja de abrir. `f`: lo que se le dice a quien pidió la toma (nil: nada). `tomado`: Mi voz ya había tomado el audio
    /// (venía de un primer intento): se suelta todo.
    private func noAbre(_ f: Fin?, tomado: Bool = false) {
        let avisar = fin
        if tomado { parar() } else { fin = nil; abriendo = false; permiso = false; alVolver = nil; pedido += 1 }
        if let f { avisar?(f) }
    }

    private func empezar(_ que: Que, _ ruidoSala: Double?, pedido p: Int, intento: Int) {
        guard p == pedido, abriendo, grabando == nil else { return }
        // Una toma solo arranca con Alma a la vista: en segundo plano o con la app inactiva, no.
        guard UIApplication.shared.applicationState == .active else { noAbre(.cortada, tomado: intento > 1); return }
        guard !GrabaHuella.microfonoOcupado, !GrabaHuella.activa else { noAbre(.noAbrio, tomado: intento > 1); return }
        // Crudo: el modo de medición es como iOS entrega el micrófono sin sus arreglos (sin volumen automático ni filtro de
        // ruido). Sin Bluetooth: ese micrófono llega comprimido. No se mezcla: si suena música, se pausa mientras se graba.
        SesionAudio.tomar(.miVoz, .playAndRecord, modo: .measurement, opciones: [.defaultToSpeaker])
        MiVozGraba.activa = true
        let entrada = motor.inputNode, f = entrada.outputFormat(forBus: 0)
        corrida += 1
        let n = corrida, hz = f.sampleRate
        var sola = false
        if case .frase = que { sola = true }
        cola.sync {
            muestras = []
            muestras.reserveCapacity(Int(max(0, hz) * (sola ? 12 : R.salaSegundos + 1)))
            hzCola = hz; para = R.ParaSola(ruidoSala: ruidoSala); corridaCola = n; paraSola = sola
        }
        var puesta = false
        if hz > 0, f.channelCount > 0 {
            puesta = TapSeguro.instalar(en: entrada, buffer: 4096, formato: f, bloque: { [weak self] b, _ in self?.oir(b, n) })
        }
        if puesta { motor.prepare() }
        guard puesta, (try? motor.start()) != nil else {
            // iOS puede estar cambiando la ruta del audio: se prueba una vez más y, si no, se dice.
            motor.inputNode.removeTap(onBus: 0)
            if motor.isRunning { motor.stop() }
            cola.async { self.corridaCola = -1 }
            guard intento < 2 else { noAbre(.noAbrio, tomado: true); return }
            DispatchQueue.main.asyncAfter(deadline: .now() + TapSeguro.espera) { [weak self] in
                self?.empezar(que, ruidoSala, pedido: p, intento: intento + 1)   // si se cerró la hoja o se cortó, el pedido ya es otro
            }
            return
        }
        abriendo = false; grabando = que
        nivel.pico = -200; nivel.puedeLeer = false; nivel.avance = 0
        let desde = Date()
        ultimoAudio = desde
        reloj = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] t in
            guard let self, self.corrida == n, self.grabando != nil else { t.invalidate(); return }
            // Otra escucha abrió el micrófono (una llamada, el anillo, el Modo calle): la toma se corta.
            if GrabaHuella.microfonoOcupado { self.cortar(); return }
            let va = Date().timeIntervalSince(desde)
            // El micrófono dejó de mandar audio (iOS se lo dio a una llamada o a otra app): la toma se corta.
            if Date().timeIntervalSince(self.ultimoAudio) > 3 { self.cortar(); return }
            if que == .sala {
                self.nivel.avance = min(1, va / R.salaSegundos)
                if va >= R.salaSegundos { self.entregar() }
            } else if va >= R.maxToma + 2 { self.entregar() }   // por si el micrófono dejó de mandar audio
        }
    }

    /// En el hilo del audio: se copia el trozo (el canal 0, tal cual) y se sigue en la cola.
    private func oir(_ b: AVAudioPCMBuffer, _ n: Int) {
        guard let p = b.floatChannelData, b.frameLength > 0 else { return }
        let trozo = Array(UnsafeBufferPointer(start: p[0], count: Int(b.frameLength)))
        cola.async { [weak self] in self?.sumar(trozo, n) }
    }

    private func sumar(_ trozo: [Float], _ n: Int) {
        guard n == corridaCola, hzCola > 0, !trozo.isEmpty else { return }
        muestras.append(contentsOf: trozo)
        var s2 = 0.0
        var mx: Float = 0
        for v in trozo { s2 += Double(v) * Double(v); mx = max(mx, abs(v)) }
        let rms = R.db((s2 / Double(trozo.count)).squareRoot()), pico = R.db(Double(mx))
        var yaPara = false
        if paraSola { yaPara = para.sumar(db: rms, dt: Double(trozo.count) / hzCola) }
        let leer = para.puedeLeer
        DispatchQueue.main.async { [weak self] in
            guard let self, self.corrida == n, self.grabando != nil else { return }
            self.ultimoAudio = Date()
            self.nivel.pico = max(pico, self.nivel.pico - 2)   // baja de a poco: el medidor no parpadea entre sílabas
            if self.nivel.puedeLeer != leer { self.nivel.puedeLeer = leer }
            if yaPara { self.entregar() }
        }
    }

    /// «Listo»: Juan para la toma él mismo.
    func listo() {
        guard let que = grabando, case .frase = que else { return }
        entregar()
    }

    /// Al cerrar la hoja a media grabación: se suelta todo y no se guarda nada.
    func cancelar() {
        guard grabando != nil || abriendo else { return }
        parar()
        cola.async { self.muestras = []; self.corridaCola = -1 }
    }

    /// Corta la toma, o lo que estaba abriendo, y se lo dice a quien la pidió. No se guarda nada.
    private func cortar() {
        guard grabando != nil || abriendo else { return }
        let f = fin
        cancelar()
        f?(.cortada)
    }

    private func entregar() {
        guard let que = grabando else { return }
        let f = fin
        parar()
        entregando = true
        cola.async {
            let g = Grabado(que: que, muestras: self.muestras, hz: self.hzCola)
            self.muestras = []; self.corridaCola = -1
            DispatchQueue.main.async { self.entregando = false; f?(.listo(g)) }
        }
    }

    private func parar() {
        reloj?.invalidate(); reloj = nil
        motor.inputNode.removeTap(onBus: 0)
        if motor.isRunning { motor.stop() }
        fin = nil; grabando = nil; abriendo = false; MiVozGraba.activa = false
        permiso = false; alVolver = nil; pedido += 1
        nivel.pico = -200; nivel.puedeLeer = false; nivel.avance = 0
        SesionAudio.termino(.miVoz)
        VozNativa.soltarAudio()   // suelta solo si nadie más usa el audio (nunca corta otra escucha)
    }
}

// MARK: - El modelo de la pantalla

/// Lo que sabe la pantalla: el archivo, el silencio del cuarto de esta vez, la frase que toca y el resultado de la última toma.
/// El archivo de verdad vive en una cola (leer, revisar y escribir no pasan por el hilo principal).
final class MiVozModelo: ObservableObject {
    typealias R = MiVozReglas
    enum Estado: Equatable { case abriendo, lista, sinCarpeta, roto }
    struct Resultado: Equatable {
        var frase: Int
        var revision: R.Revision
        var guardado: R.Guardado?   // nil: sirvió, pero no se pudo escribir en el aparato
    }

    @Published private(set) var estado: Estado = .abriendo
    @Published private(set) var archivo = R.Archivo()
    @Published private(set) var sala: R.Revision?
    @Published private(set) var resultado: Resultado?
    /// La frase que toca grabar (nil: la primera grabación está completa).
    @Published private(set) var objetivo: Int?
    @Published private(set) var trabajando = false
    @Published var aviso: String?

    private let cola = DispatchQueue(label: "alma.mivoz.archivo", qos: .userInitiated)
    private var verdad = R.Archivo()   // en la cola

    private var total: Int { R.frases.count }
    private func decir(_ t: String) { UIAccessibility.post(notification: .announcement, argument: t) }

    func abrir() {
        estado = .abriendo
        cola.async {
            let l = MiVozAlmacen.leer()
            if case .ok(let a) = l { self.verdad = a }
            DispatchQueue.main.async {
                switch l {
                case .ok(let a):
                    self.archivo = a; self.estado = .lista
                    self.objetivo = R.siguiente(a, guion: R.guionPrimera, de: self.total)
                case .sinCarpeta: self.estado = .sinCarpeta
                case .roto: self.estado = .roto
                }
            }
        }
    }

    /// Empieza una grabación: lo de antes ya no se muestra.
    func empieza() { aviso = nil; resultado = nil }

    func midioSala(_ x: [Float], _ hz: Double) {
        guard estado == .lista else { return }
        trabajando = true
        cola.async {
            let r = R.analizarSala(x, hz: hz)
            var copia = self.verdad
            copia.sala = R.Sala(ruido: r.m.ruido, estado: r.estado, cuando: Date())
            if MiVozAlmacen.guardarIndice(copia) { self.verdad = copia }   // la medida del cuarto es de esta vez: si no se escribe, igual sirve
            let a = self.verdad
            DispatchQueue.main.async {
                self.trabajando = false; self.archivo = a; self.sala = r
                self.decir("Tono de sala: " + R.titulo(r.estado))
            }
        }
    }

    func medirOtraVez() { sala = nil; aviso = nil }

    func terminoToma(_ frase: Int, _ x: [Float], _ hz: Double) {
        guard estado == .lista, R.frases.indices.contains(frase) else { return }
        trabajando = true
        let ruido = sala?.m.ruido
        cola.async {
            let r = R.analizarToma(x, hz: hz, ruidoSala: ruido, esperado: R.esperado(R.frases[frase]))
            var guardado: R.Guardado? = .noEntra
            if R.entra(r.estado) {
                let t = R.Toma(id: UUID().uuidString, guion: R.guionPrimera, frase: frase, cuando: Date(), estado: r.estado,
                               voz: r.m.voz, dur: r.m.dur, hz: Int(hz.rounded()), pico: r.m.pico, snr: r.m.snr)
                var copia = self.verdad
                let puesto = R.poner(t, en: &copia)
                if !puesto.entro {
                    guardado = puesto
                } else if MiVozAlmacen.guardarAudio(R.wav24(x, hz: t.hz), id: t.id), MiVozAlmacen.guardarIndice(copia) {
                    // «Guardada» solo con el audio y el índice ya escritos; el audio de la anterior se va después.
                    if let vieja = puesto.anterior { _ = MiVozAlmacen.borrarAudio(vieja) }
                    self.verdad = copia
                    guardado = puesto
                } else {
                    _ = MiVozAlmacen.borrarAudio(t.id)
                    guardado = nil
                }
            }
            let a = self.verdad, res = Resultado(frase: frase, revision: r, guardado: guardado)
            let dicho = R.titulo(r.estado) + ". " + R.textoGuardado(res.guardado)
            DispatchQueue.main.async {
                self.trabajando = false; self.archivo = a; self.resultado = res
                self.decir(dicho)
            }
        }
    }

    /// Después de una toma: a la primera frase que falte (nil: están todas).
    func seguir() {
        resultado = nil; aviso = nil
        objetivo = R.siguiente(archivo, guion: R.guionPrimera, de: total)
    }

    /// Repetir una frase que ya está en el archivo.
    func repetir(_ frase: Int) {
        guard R.frases.indices.contains(frase) else { return }
        resultado = nil; aviso = nil; objetivo = frase
    }

    func borrar(_ id: String) {
        trabajando = true
        cola.async {
            // Primero el audio, y se comprueba que ya no está; después la lista. Si el audio sigue ahí, la toma sigue en la lista.
            var copia = self.verdad
            var audioFuera = false, listaAlDia = false
            if R.quitar(id, de: &copia) {
                audioFuera = MiVozAlmacen.borrarAudio(id)
                if audioFuera {
                    self.verdad = copia
                    listaAlDia = MiVozAlmacen.guardarIndice(copia)
                }
            }
            let a = self.verdad, texto = R.textoBorrada(audioFuera: audioFuera, listaAlDia: listaAlDia)
            DispatchQueue.main.async {
                self.trabajando = false; self.archivo = a; self.resultado = nil
                if self.objetivo == nil { self.objetivo = R.siguiente(a, guion: R.guionPrimera, de: self.total) }
                self.aviso = texto
            }
        }
    }

    func borrarTodo() {
        trabajando = true
        cola.async {
            let ok = MiVozAlmacen.borrarTodo()
            if ok { self.verdad = R.Archivo() }
            let a = self.verdad
            DispatchQueue.main.async {
                self.trabajando = false
                self.aviso = R.textoBorradoTodo(ok)
                guard ok else { return }
                self.archivo = a; self.resultado = nil; self.sala = nil; self.objetivo = 0; self.estado = .lista
            }
        }
    }
}

// MARK: - La pantalla (Ajustes → Voz y modos → Mi voz)

/// Los colores del semáforo: los del sistema de estilo del Hub (ds/tokens/colors.css: success, warning, error) y, en oscuro,
/// su versión clara. El color nunca va solo: cada luz lleva su dibujo y su palabra.
enum MiVozColor {
    static func de(_ e: MiVozReglas.Semaforo) -> Color {
        switch e {
        case .verde: return WColor.din(0x3D6B52, 0x9FD1B4)
        case .amarillo: return WColor.din(0x9A5020, 0xE8B48C)
        case .rojo: return WColor.din(0xC0392B, 0xF09A8E)
        }
    }
    static func dibujo(_ e: MiVozReglas.Semaforo) -> String {
        switch e {
        case .verde: return "checkmark.circle.fill"
        case .amarillo: return "exclamationmark.triangle.fill"
        case .rojo: return "xmark.octagon.fill"
        }
    }
}

/// La luz del semáforo, con su palabra.
struct MiVozLuz: View {
    let estado: MiVozReglas.Semaforo
    var conTexto = true

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: MiVozColor.dibujo(estado)).font(.system(size: 18)).foregroundStyle(MiVozColor.de(estado))
            if conTexto { Text(MiVozReglas.titulo(estado)).font(Tipo.sans(15, .medium)) }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(MiVozReglas.titulo(estado))
    }
}

/// El semáforo de una revisión: la luz y, debajo, cada cosa por corregir con cómo corregirla.
struct MiVozSemaforo: View {
    var titulo: String?
    let revision: MiVozReglas.Revision

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let titulo { Text(titulo).font(Tipo.sans(12, .medium)).foregroundStyle(.secondary) }
            MiVozLuz(estado: revision.estado)
            ForEach(Array(revision.problemas.enumerated()), id: \.offset) { _, p in
                VStack(alignment: .leading, spacing: 2) {
                    Text(p.texto).font(Tipo.sans(14))
                    Text(p.arreglo).font(Tipo.sans(13)).foregroundStyle(.secondary)
                }
                .accessibilityElement(children: .combine)
            }
        }
    }
}

/// Mientras se graba una frase: «Espera…» o «Lee ahora», y el nivel de la voz con su palabra.
struct MiVozMedidor: View {
    @ObservedObject var nivel: MiVozNivel

    var body: some View {
        let zona = MiVozReglas.zona(nivel.pico)
        VStack(alignment: .leading, spacing: 6) {
            Text(nivel.puedeLeer ? "Lee ahora" : "Espera…").font(Tipo.sans(17, .semibold))
            ProgressView(value: MiVozReglas.barra(nivel.pico)).tint(MiVozColor.de(zona))
                .accessibilityHidden(true)
            Text(MiVozReglas.textoNivel(nivel.pico)).font(Tipo.sans(12)).foregroundStyle(.secondary)
        }
    }
}

/// Mientras se mide el silencio del cuarto: cuánto falta.
struct MiVozCuenta: View {
    @ObservedObject var nivel: MiVozNivel

    var body: some View {
        let quedan = max(0, Int((MiVozReglas.salaSegundos * (1 - nivel.avance)).rounded(.up)))
        VStack(alignment: .leading, spacing: 6) {
            ProgressView(value: nivel.avance).tint(Color.almaCoral)
            Text("Midiendo… quedan \(quedan) s. No hables ni muevas el aparato.").font(Tipo.sans(12)).foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Midiendo el tono de sala")
    }
}

/// Ajustes → Voz y modos → Mi voz: la primera grabación guiada y el Archivo de voz.
struct MiVozVista: View {
    typealias R = MiVozReglas
    @StateObject private var m = MiVozModelo()
    @StateObject private var graba = MiVozGraba()
    @Environment(\.dismiss) private var cerrar
    @State private var ocupado = false
    @State private var preguntarBorrarTodo = false
    @State private var porBorrar: R.Toma?

    private var quieto: Bool { graba.grabando == nil && !graba.abriendo && !graba.entregando && !m.trabajando }
    private var midiendo: Bool { graba.grabando == MiVozGraba.Que.sala }
    private func grabandoFrase(_ i: Int) -> Bool { graba.grabando == MiVozGraba.Que.frase(i) }
    private var botonSala: String { midiendo ? "Midiendo…" : m.sala == nil ? "Medir el tono de sala" : "Medir otra vez" }
    private var salaSirve: Bool { m.sala.map { $0.estado != .rojo } ?? false }

    var body: some View {
        NavigationStack {
            List {
                encabezado
                switch m.estado {
                case .abriendo:
                    Section {
                        HStack(spacing: 10) { ProgressView(); Text("Abriendo tu Archivo de voz…").font(Tipo.sans(14)) }
                    }
                case .sinCarpeta:
                    Section {
                        Text("No pude abrir el lugar donde se guarda tu Archivo de voz en este aparato. No se grabó ni se borró nada.").font(Tipo.sans(14))
                        Button("Probar otra vez") { m.abrir() }
                    }
                case .roto:
                    Section {
                        Text("No pude leer tu Archivo de voz. Tus audios siguen en este aparato. Prueba otra vez o bórralo todo para empezar de nuevo.").font(Tipo.sans(14))
                        Button("Probar otra vez") { m.abrir() }
                        Button("Borrar todo y empezar de nuevo", role: .destructive) { preguntarBorrarTodo = true }
                    }
                case .lista:
                    resumen
                    paso
                    cuarto
                    archivo
                }
                if graba.sinPermiso {
                    Section {
                        Text("Alma no tiene permiso para usar el micrófono.").font(Tipo.sans(13))
                        Button("Abrir Ajustes") {
                            if let u = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(u) }
                        }
                    }
                }
                if ocupado, graba.grabando == nil {
                    Section { Text("Cuelga la llamada con Alma y apaga el Modo calle o el anillo para grabar tu voz.").font(Tipo.sans(13)).foregroundStyle(.secondary) }
                }
                if let aviso = m.aviso { Section { Text(aviso).font(Tipo.sans(13)) } }
            }
            .confirmationDialog("¿Borrar esta toma?", isPresented: Binding(get: { porBorrar != nil }, set: { if !$0 { porBorrar = nil } }),
                                titleVisibility: .visible, presenting: porBorrar) { t in
                Button("Borrar", role: .destructive) { m.borrar(t.id) }
            } message: { t in Text(R.linea(t) + ". Se borra de este aparato y no se puede deshacer.") }
        }
        .onAppear {
            ocupado = GrabaHuella.microfonoOcupado || GrabaHuella.activa
            if m.estado == .abriendo { m.abrir() }
        }
        .onReceive(Timer.publish(every: 1, on: .main, in: .common).autoconnect()) { _ in
            if graba.grabando == nil { ocupado = GrabaHuella.microfonoOcupado || GrabaHuella.activa }
        }
        .onDisappear { graba.cancelar() }
        .confirmationDialog("¿Borrar todo tu Archivo de voz?", isPresented: $preguntarBorrarTodo, titleVisibility: .visible) {
            Button("Borrar todo", role: .destructive) { graba.cancelar(); m.borrarTodo() }
        } message: { Text("Se borran todas tus tomas de este aparato. No se puede deshacer.") }
    }

    private var encabezado: some View {
        Section {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Etiqueta("Alma · Ajustes")
                    Spacer()
                    Button { cerrar() } label: {
                        Image(systemName: "xmark").font(.system(size: 15, weight: .medium)).frame(width: 44, height: 44)
                            .background(Circle().fill(Color.primary.opacity(0.06)))
                    }.buttonStyle(.plain).accessibilityLabel("Cerrar")
                }
                VStack(alignment: .leading, spacing: 0) {
                    Text("Mi")
                    Text("voz").italic()
                }.font(Tipo.serif(44)).lineSpacing(-4).accessibilityElement(children: .ignore).accessibilityLabel("Mi voz").accessibilityAddTraits(.isHeader)
                Text("Tu primera grabación: 10 segundos de tono de sala (el silencio del cuarto) y 5 frases leídas. Cada toma te dice si sirvió y qué corregir. Tu voz se queda en este aparato.")
                    .font(Tipo.sans(13)).foregroundStyle(.secondary)
            }
            .listRowBackground(Color.clear).listRowInsets(EdgeInsets(top: 8, leading: 4, bottom: 8, trailing: 4))
        }
    }

    private var resumen: some View {
        Section {
            HStack(spacing: 12) {
                Image(systemName: "waveform").font(.system(size: 22)).foregroundStyle(Color.almaCoral).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(R.resumen(m.archivo)).font(Tipo.sans(15, .medium))
                    Text("\(R.hechas(m.archivo, guion: R.guionPrimera, de: R.frases.count)) de \(R.frases.count) frases de tu primera grabación")
                        .font(Tipo.sans(12)).foregroundStyle(.secondary)
                }
            }
            .accessibilityElement(children: .combine)
        }
    }

    @ViewBuilder private var paso: some View {
        if let i = m.objetivo, R.frases.indices.contains(i) {
            if salaSirve { frase(i) } else { silencio }
        } else {
            Section {
                VStack(alignment: .leading, spacing: 6) {
                    Label("Tu primera grabación está lista", systemImage: "checkmark.seal").font(Tipo.sans(15, .medium))
                    Text("Las \(R.frases.count) frases ya están en tu Archivo de voz. Si quieres mejorar una, repítela desde la lista.")
                        .font(Tipo.sans(13)).foregroundStyle(.secondary)
                }
            }
        }
    }

    // Paso 1: el silencio del cuarto.
    private var silencio: some View {
        Section {
            VStack(alignment: .leading, spacing: 10) {
                Text("Paso 1 · Tono de sala").font(Tipo.sans(12, .medium)).foregroundStyle(.secondary)
                Text("Deja el aparato quieto y no hables durante 10 segundos: mido el silencio del cuarto.").font(Tipo.serif(22))
                if midiendo { MiVozCuenta(nivel: graba.nivel) }
                else if m.trabajando { Text("Revisando…").font(Tipo.sans(13)).foregroundStyle(.secondary) }
                else if let s = m.sala { MiVozSemaforo(revision: s) }
            }
            Button { medirSala() } label: {
                Text(botonSala).font(Tipo.sans(15, .medium)).frame(maxWidth: .infinity)
            }
            .disabled(!quieto || ocupado)
        }
    }

    // Paso 2: una frase.
    private func frase(_ i: Int) -> some View {
        let guardada = R.toma(m.archivo, guion: R.guionPrimera, frase: i) != nil
        let resultado = m.resultado.flatMap { $0.frase == i ? $0 : nil }
        return Section {
            VStack(alignment: .leading, spacing: 10) {
                Text("Frase \(i + 1) de \(R.frases.count)").font(Tipo.sans(12, .medium)).foregroundStyle(.secondary)
                Text("«\(R.frases[i])»").font(Tipo.serif(24))
                if grabandoFrase(i) { MiVozMedidor(nivel: graba.nivel) }
                else if m.trabajando { Text("Revisando la toma…").font(Tipo.sans(13)).foregroundStyle(.secondary) }
                else if let r = resultado {
                    MiVozSemaforo(revision: r.revision)
                    Text(R.textoGuardado(r.guardado)).font(Tipo.sans(13, .medium))
                } else {
                    Text(guardada ? "Esta frase ya tiene su toma. Si la repites y sale igual o mejor, se queda la nueva."
                                  : "Toca «Grabar», espera a que diga «Lee ahora» y léela a tu ritmo. Al terminar quédate en silencio: la toma se para sola.")
                        .font(Tipo.sans(13)).foregroundStyle(.secondary)
                }
            }
            if grabandoFrase(i) {
                Button { graba.listo() } label: { Text("Listo").font(Tipo.sans(15, .medium)).frame(maxWidth: .infinity) }
            } else if resultado != nil, guardada {
                Button { m.seguir() } label: {
                    Text(R.siguiente(m.archivo, guion: R.guionPrimera, de: R.frases.count) == nil ? "Terminar" : "Siguiente frase")
                        .font(Tipo.sans(15, .medium)).frame(maxWidth: .infinity)
                }
                .disabled(!quieto)
                Button("Repetir esta frase") { grabarFrase(i) }.disabled(!quieto || ocupado)
            } else {
                Button { grabarFrase(i) } label: {
                    Text(resultado == nil ? "Grabar" : "Repetirla").font(Tipo.sans(15, .medium)).frame(maxWidth: .infinity)
                }
                .disabled(!quieto || ocupado)
                // Llegó aquí para repetir una frase que ya tenía toma y cambió de idea.
                if guardada, resultado == nil { Button("Dejarla como está") { m.seguir() }.disabled(!quieto) }
            }
        }
    }

    // El silencio del cuarto de esta vez, cuando ya se pasó a las frases.
    @ViewBuilder private var cuarto: some View {
        if let s = m.sala, salaSirve, m.objetivo != nil {
            Section {
                MiVozSemaforo(titulo: "Tono de sala", revision: s)
                Button("Medir el tono de sala otra vez") { m.medirOtraVez() }.disabled(!quieto)
            }
        }
    }

    @ViewBuilder private var archivo: some View {
        if !m.archivo.tomas.isEmpty {
            Section {
                ForEach(m.archivo.tomas.sorted(by: { ($0.guion, $0.frase) < ($1.guion, $1.frase) }), id: \.id) { t in fila(t) }
                Button("Borrar todo mi Archivo de voz", role: .destructive) { preguntarBorrarTodo = true }.disabled(!quieto)
            } header: {
                Text("Tu Archivo de voz")
            } footer: {
                Text("Se queda en este aparato: no sale al Hub ni a ningún otro lado, y no va en la copia de iCloud.")
            }
        }
    }

    private func fila(_ t: R.Toma) -> some View {
        HStack(spacing: 10) {
            MiVozLuz(estado: t.estado, conTexto: false)
            VStack(alignment: .leading, spacing: 2) {
                Text("Frase \(t.frase + 1)").font(Tipo.sans(15, .medium))
                Text(R.titulo(t.estado) + " · " + R.textoSegundos(t.voz)).font(Tipo.sans(12)).foregroundStyle(.secondary)
            }
            .accessibilityElement(children: .ignore).accessibilityLabel(R.linea(t))
            Spacer(minLength: 4)
            if t.guion == R.guionPrimera, R.frases.indices.contains(t.frase) {
                Button { m.repetir(t.frase) } label: { Image(systemName: "arrow.counterclockwise").frame(width: 44, height: 44) }
                    .buttonStyle(.borderless).disabled(!quieto).accessibilityLabel("Repetir la frase \(t.frase + 1)")
            }
            Button { porBorrar = t } label: { Image(systemName: "trash").frame(width: 44, height: 44) }
                .buttonStyle(.borderless).tint(MiVozColor.de(.rojo)).disabled(!quieto).accessibilityLabel("Borrar la toma de la frase \(t.frase + 1)")
        }
    }

    private func medirSala() {
        let modelo = m
        modelo.empieza()
        graba.grabar(.sala, ruidoSala: nil) { fin in
            switch fin {
            case .listo(let g): modelo.midioSala(g.muestras, g.hz)
            case .noAbrio: modelo.aviso = "No pude abrir el micrófono. Prueba otra vez."
            case .cortada: modelo.aviso = "La medida se cortó (entró una llamada o saliste de Alma). Mídelo otra vez."
            }
        }
    }

    private func grabarFrase(_ i: Int) {
        let modelo = m
        modelo.empieza()
        graba.grabar(.frase(i), ruidoSala: modelo.sala?.m.ruido) { fin in
            switch fin {
            case .listo(let g): modelo.terminoToma(i, g.muestras, g.hz)
            case .noAbrio: modelo.aviso = "No pude abrir el micrófono. Prueba otra vez."
            case .cortada: modelo.aviso = "La grabación se cortó (entró una llamada o saliste de Alma). Repite la frase."
            }
        }
    }
}
