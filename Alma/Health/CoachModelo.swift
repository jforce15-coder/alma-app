import AVFoundation
import SwiftUI

/// Lo único que se guarda del coach: la marca y el nivel de cada ejercicio (CoachHistoria). Un archivo chico en este teléfono,
/// cifrado con el bloqueo y fuera de la copia de iCloud. Ni imágenes ni puntos del cuerpo. Es privado a este archivo a propósito.
private enum CoachGuardado {
    enum Lee { case nada, hay(CoachHistoria), roto }
    static var carpeta: URL { FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Coach", isDirectory: true) }
    static var archivo: URL { carpeta.appendingPathComponent("resultados.json") }

    static func lee() -> Lee {
        guard FileManager.default.fileExists(atPath: archivo.path) else { return .nada }
        guard let d = FileManager.default.contents(atPath: archivo.path), let h = try? JSONDecoder().decode(CoachHistoria.self, from: d) else { return .roto }
        return .hay(h)
    }
    /// Se escribe aparte, se comprueba que quedó cifrado y solo entonces reemplaza al anterior.
    static func guarda(_ h: CoachHistoria) -> Bool {
        let f = FileManager.default, nuevo = carpeta.appendingPathComponent("resultados-nuevo.json")
        do {
            try f.createDirectory(at: carpeta, withIntermediateDirectories: true, attributes: [.protectionKey: FileProtectionType.complete])
            var c = carpeta, v = URLResourceValues()
            v.isExcludedFromBackup = true
            try c.setResourceValues(v)
            try JSONEncoder().encode(h).write(to: nuevo, options: [.atomic, .completeFileProtection])
            #if !targetEnvironment(simulator)
            guard try f.attributesOfItem(atPath: nuevo.path)[.protectionKey] as? FileProtectionType == .complete else { throw CocoaError(.fileWriteNoPermission) }
            #endif
            if f.fileExists(atPath: archivo.path) { _ = try f.replaceItemAt(archivo, withItemAt: nuevo) } else { try f.moveItem(at: nuevo, to: archivo) }
            return true
        } catch {
            try? f.removeItem(at: nuevo)
            return false
        }
    }
    static func borra() -> Bool {
        try? FileManager.default.removeItem(at: carpeta)
        return !FileManager.default.fileExists(atPath: carpeta.path)
    }
}

/// Lo que se dibuja encima del video en cada lectura. Aparte del modelo: así 15 veces por segundo solo se redibujan los palitos.
@MainActor final class CoachTrazo: ObservableObject {
    struct Dibujo: Equatable {
        var puntos: [CoachUnion: CoachVector] = [:]
        var rojos: [CoachUnion: CoachVector] = [:]
        var bien = false
    }
    @Published var dibujo = Dibujo()
    @Published var valor: Double?
    @Published var sostiene = 0.0
}

/// El reloj de la demostración: por dónde va el movimiento y cuánto baja, adaptado a la persona (CoachAdapta).
@MainActor final class CoachReloj {
    var adapta: CoachAdapta { didSet { antes = nil } }
    private var antes: Date?
    init(_ t: CoachTanda) { adapta = CoachAdapta(t) }
    private var movimiento: CoachMovimiento { .de(adapta.tanda.ejercicio, lado: adapta.tanda.lado) }

    func avanza(_ d: Date) -> Double {
        let dt = antes.map { d.timeIntervalSince($0) } ?? 0
        if dt > 0 { var a = adapta; a.avanza(dt); adapta = a }
        antes = d
        return adapta.fase
    }
    /// `quieto` (Reducir movimiento): solo la pose a la que hay que llegar.
    func pose(_ d: Date, quieto: Bool) -> CoachPose {
        let t = quieto ? movimiento.punto : avanza(d)
        return .muestra(adapta.tanda.ejercicio, lado: adapta.tanda.lado, t: t, alcance: adapta.alcance)
    }
    func postura(_ d: Date, quieto: Bool) -> (CoachPostura, Double) {
        let m = movimiento
        return (m.postura(quieto ? m.punto : avanza(d), alcance: adapta.alcance), m.giro)
    }
}

/// Lleva la sesión de «Flexibilidad guiada»: prepararse, la demostración, la cuenta, hacerlo viéndose y cómo fue. Todo avanza
/// solo (la persona está a dos metros del teléfono), todo tiene su límite de tiempo y «Parar» sirve siempre. Las decisiones
/// viven en CoachReglas; aquí solo se conectan con la cámara y la voz.
@MainActor final class CoachModelo: ObservableObject {
    enum Fase: Equatable { case inicio, abriendo, encuadre, muestra, cuenta(Int), haciendo, resultado(CoachResultado), pausa(String), resumen }

    @Published private(set) var fase = Fase.inicio
    @Published private(set) var texto = ""
    @Published private(set) var nota: String?
    @Published private(set) var corrige = false
    @Published private(set) var esquina: CoachEsquina.Lugar? = .derecha
    @Published private(set) var resultados: [CoachResultado] = []
    @Published private(set) var historia = CoachHistoria()
    @Published private(set) var figura: CoachFigura?
    let camara = CoachCamara(), trazo = CoachTrazo()
    private(set) var reloj = CoachReloj(CoachTanda(ejercicio: .encuadre, lado: nil))
    /// Lo que mide la vista de la cámara y dónde cabría el coach chiquito.
    var marcos: [CoachEsquina.Lugar: CoachReglas.Marco] = [:], pantalla = CGSize.zero

    /// Mientras se entrena, la pantalla no se apaga; por eso la prueba del modelo local la cuenta.
    static private(set) var despierta = false
    private var antesDespierta = false, mia = false

    private let voz = CoachVoz()
    private var indice = 0, vuelta = CoachVuelta(CoachTanda.todas[0]), seguidor = CoachSeguidor(), suave = CoachSuave(), quien = CoachEsquina(), paciencia = CoachPaciencia()
    private var tic: Timer?, entro = Date(), ultima = 0.0, bienDesde: Double?, faseReloj = 0.0, turno = 0, rota = false, cargo = false, colocada = false

    var tanda: CoachTanda { CoachTanda.todas[min(indice, CoachTanda.todas.count - 1)] }
    var video: URL? { Bundle.main.url(forResource: tanda.ejercicio.video, withExtension: "mp4") }
    /// Qué se enseña en esta vuelta. Se decide al empezar la demostración: no cambia a la mitad.
    private(set) var muestra = CoachMuestraQue.silueta
    /// La cámara está abierta. La vista previa se queda puesta debajo de la demostración: volver a verse es inmediato.
    var conCamara: Bool {
        switch fase {
        case .abriendo, .encuadre, .muestra, .cuenta, .haciendo, .resultado: return true
        case .inicio, .pausa, .resumen: return false
        }
    }
    var conVista: Bool {
        switch fase {
        case .encuadre, .cuenta, .haciendo: return true
        default: return false
        }
    }

    // MARK: Entrar y salir

    func llega() {
        guard !cargo else { return }
        cargo = true
        lee()
        camara.alAbrir = { [weak self] bien in MainActor.assumeIsolated { self?.abrio(bien) } }
        camara.alLeer = { [weak self] l in MainActor.assumeIsolated { self?.mira(l) } }
        camara.alCortarse = { [weak self] in MainActor.assumeIsolated { self?.interrumpe() } }
        voz.prepara(CoachTexto.todas)
        voz.arma(true)
        Task.detached(priority: .userInitiated) { [weak self] in
            let f = CoachFigura.carga()
            await MainActor.run {
                guard let self else { return }
                f?.viste(CoachReglas.ropa(paraGrados: self.grados), fundido: false)
                self.figura = f
            }
        }
    }
    /// El clima de donde está la persona (°C), si quien abre el coach lo sabe. nil: ropa templada.
    var grados: Double? {
        didSet { if grados != oldValue { figura?.viste(CoachReglas.ropa(paraGrados: grados), fundido: !UIAccessibility.isReduceMotionEnabled) } }
    }
    func seVa() { cargo = false; apaga(); voz.cierra(); fase = .inicio }

    private func lee() {
        switch CoachGuardado.lee() {
        case .nada: historia = CoachHistoria(); rota = false
        case .hay(let h): historia = h; rota = false
        case .roto: rota = true; nota = CoachTexto.noSeAbre
        }
    }
    func borraTodo() {
        if CoachGuardado.borra() { historia = CoachHistoria(); rota = false; nota = nil } else { nota = "No se pudo borrar. Prueba otra vez." }
    }

    /// La tapa de privacidad está puesta (lo dice la vista). Mientras no diga nada, cuenta como puesta.
    var tapada = true

    func empezar() {
        guard !Self.despierta || mia else { nota = "Ya hay un entrenamiento abierto en otra ventana."; return }
        nota = nil
        Task {
            var permiso = AVCaptureDevice.authorizationStatus(for: .video)
            if permiso == .notDetermined { permiso = await AVCaptureDevice.requestAccess(for: .video) ? .authorized : .denied }
            guard cargo, fase == .inicio || fase == .resumen else { return }
            guard permiso == .authorized else { nota = CoachTexto.sinPermiso; fase = .inicio; return }
            // La pregunta del permiso pone la tapa: se espera a que se quite; si no se quita, no se abre.
            let desde = Date()
            while CoachPuerta.de(tapada: tapada, lleva: Date().timeIntervalSince(desde)) == .espera { try? await Task.sleep(nanoseconds: 100_000_000) }
            guard cargo, fase == .inicio || fase == .resumen else { return }
            guard !tapada else { nota = CoachTexto.tapada; return }
            if rota { lee() }
            indice = 0; resultados = []
            abre()
        }
    }
    /// Desde la pausa: la misma vuelta, otra vez.
    func seguir() { guard case .pausa = fase else { return }; abre() }

    private func abre() {
        guard CoachPuerta.de(tapada: tapada, lleva: .infinity) == .abre else { return }   // la única puerta a la cámara
        despierto(true)
        vuelta = CoachVuelta(tanda); seguidor = CoachSeguidor(); suave.olvida(); bienDesde = nil; ultima = CACurrentMediaTime()
        pasa(.abriendo)
        tic?.invalidate()
        tic = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.cadaDecima() } }
        camara.abrir()
    }
    private func apaga() {
        tic?.invalidate(); tic = nil
        turno += 1
        voz.calla()
        camara.cerrar()
        despierto(false)
        trazo.dibujo = .init(); trazo.valor = nil; trazo.sostiene = 0
    }

    /// «Parar»: se apaga la cámara y, si ya hay algo medido, se ve cómo fue.
    func parar() {
        apaga()
        if resultados.isEmpty { pasa(.inicio) } else { termina(dice: false) }
    }
    /// Alma quedó atrás, entró una llamada u otra app tomó la cámara: no se sigue a ciegas.
    func interrumpe() {
        switch fase {
        case .abriendo, .encuadre, .muestra, .cuenta, .haciendo, .resultado: pausa(CoachTexto.interrumpido, dice: false)
        case .inicio, .pausa, .resumen: break
        }
    }
    private func pausa(_ t: String, dice: Bool) {
        // Si se cortó viendo un resultado, esa vuelta ya está hecha.
        if case .resultado = fase { indice += 1; if indice >= CoachTanda.todas.count { apaga(); return termina(dice: false) } }
        apaga()
        pasa(.pausa(t))
        if dice { voz.di(t) }
        // La pantalla no se queda esperando para siempre: a los dos minutos se cierra lo que haya.
        let mio = turno
        DispatchQueue.main.asyncAfter(deadline: .now() + 120) { [weak self] in
            guard let self, self.turno == mio, case .pausa = self.fase else { return }
            self.parar()
        }
    }

    private func despierto(_ v: Bool) {
        guard v != mia else { return }
        mia = v
        if v { antesDespierta = UIApplication.shared.isIdleTimerDisabled }
        Self.despierta = v
        UIApplication.shared.isIdleTimerDisabled = v || antesDespierta
    }

    // MARK: Las fases

    private func pasa(_ f: Fase) {
        fase = f; entro = Date(); turno += 1
        let ve: Bool
        switch f { case .encuadre, .haciendo, .cuenta: ve = true; default: ve = false }
        camara.atiende(ve)
        switch f { case .haciendo, .encuadre, .cuenta: voz.arma(false); default: voz.arma(true) }
        if !ve { trazo.dibujo = .init() }
    }
    /// Corre `f` en `s` segundos si la fase sigue siendo esta.
    private func enUnRato(_ s: Double, _ f: @escaping () -> Void) {
        let mio = turno
        DispatchQueue.main.asyncAfter(deadline: .now() + s) { [weak self] in if self?.turno == mio { f() } }
    }

    private func abrio(_ bien: Bool) {
        guard fase == .abriendo else { return }
        guard bien else { return pausa(CoachTexto.sinCamara, dice: false) }
        texto = CoachEjercicio.encuadre.explica; paciencia = CoachPaciencia(); bienDesde = nil; colocada = false
        ultima = CACurrentMediaTime()
        pasa(.encuadre)
        voz.di(texto)
    }

    private func ensena() {
        let t = tanda, otroLado = t.lado == .izquierda
        reloj = CoachReloj(t)
        reloj.adapta = CoachAdapta(t, antes: historia.mejor(t))
        faseReloj = 0
        muestra = .toca(hayFigura: figura != nil, hayVideo: video != nil)
        texto = otroLado ? CoachTexto.otroLado : t.ejercicio.explica
        pasa(.muestra)
        if muestra == .video {
            // El video trae su voz: la vista avisa al terminar. Si no arranca, no se queda esperando.
            if !VozNativa.enLlamadaAhora { voz.paraVideo() }
            enUnRato(60) { [weak self] in self?.yaVi() }
        } else {
            let minimo = CoachMovimiento.de(t.ejercicio, lado: t.lado).ciclo / reloj.adapta.ritmo
            let desde = Date()
            voz.di(texto) { [weak self] in self?.enUnRato(max(0.3, minimo - Date().timeIntervalSince(desde))) { self?.yaVi() } }
        }
    }
    /// Terminó la demostración, o la persona la saltó.
    func yaVi() {
        guard fase == .muestra else { return }
        voz.calla()
        cuenta(3)
    }
    private func cuenta(_ n: Int) {
        guard n > 0 else { return haz() }
        texto = tanda.ejercicio == .piernas ? tanda.colocate : "Prepárate."
        pasa(.cuenta(n))
        voz.di(["Uno", "Dos", "Tres"][n - 1])
        enUnRato(1) { [weak self] in self?.cuenta(n - 1) }
    }
    private func haz() {
        vuelta = CoachVuelta(tanda); quien = CoachEsquina(); esquina = quien.lugar; corrige = false
        texto = tanda.empieza; ultima = CACurrentMediaTime()
        pasa(.haciendo)
    }

    private func acabo() {
        trazo.sostiene = 0
        if vuelta.estado == .rendida { return pausa(CoachTexto.noTeVi, dice: true) }
        let r = CoachResultado(tanda, vuelta.mejor), t = CoachTexto.resultado(r, antes: historia.mejor(tanda))
        if r.valor > 0 { resultados.append(r); UINotificationFeedbackGenerator().notificationOccurred(.success) }
        texto = t
        pasa(.resultado(r))
        voz.di(t) { [weak self] in self?.enUnRato(3) { self?.siguiente() } }
    }
    func siguiente() {
        guard case .resultado = fase else { return }
        indice += 1
        if indice < CoachTanda.todas.count { ensena() } else { apaga(); termina(dice: true) }
    }
    private func termina(dice: Bool) {
        pasa(.resumen)
        if !resultados.isEmpty {
            let h = historia.con(CoachSesion(fecha: Date(), resultados: resultados))
            // Si lo de antes no se pudo abrir, no se escribe encima: puede volver a abrirse después.
            if rota { nota = CoachTexto.noSeAbre } else if CoachGuardado.guarda(h) { historia = h } else { nota = CoachTexto.noSeGuardo }
        }
        texto = CoachTexto.listo
        if dice { voz.di(texto) }
    }

    // MARK: Cada lectura

    private func cadaDecima() {
        let ahora = CACurrentMediaTime(), lleva = Date().timeIntervalSince(entro)
        switch fase {
        case .abriendo: if lleva > 8 { pausa(CoachTexto.sinCamara, dice: false) }
        case .encuadre:
            if lleva > 90 { return pausa(CoachTexto.noTeVi, dice: true) }
            if ahora - ultima > 0.6 { mira(.init(cuerpos: [], luz: 1, t: ahora)) }
        case .haciendo: if ahora - ultima > 0.6 { mira(.init(cuerpos: [], luz: 1, t: ahora)) }   // la cámara se quedó callada: cuenta como no verla
        default: break
        }
    }

    private func mira(_ l: CoachCamara.Lectura) {
        guard conVista else { return }
        ultima = l.t
        let p = suave.pasa(seguidor.elige(l.cuerpos, t: l.t), t: l.t)
        // El marco de la vista y la forma de la imagen tienen que ser lo mismo: al girar el iPad hay un instante en que no, y
        // un palito fuera de lugar es peor que ninguno.
        var marco = camara.marco
        if let m = marco, let p, abs(m.ancho / m.alto - p.proporcion) > 0.06 { marco = nil }
        switch fase {
        case .encuadre: coloca(p, marco, l)
        case .haciendo: juzga(p, marco, l.t)
        default: dibuja(p, marco, [], bien: false)
        }
    }

    private func coloca(_ p: CoachPose?, _ marco: CoachReglas.Marco?, _ l: CoachCamara.Lectura) {
        let v = marco.map { CoachReglas.visible($0, ancho: pantalla.width, alto: pantalla.height, espejo: true) } ?? .init(x: 0, y: 0, ancho: 1, alto: 1)
        let e = CoachEncuadre.mira(p, visible: v, luz: l.luz)
        dibuja(p, marco, [], bien: colocada || e == .bien)
        guard !colocada else { return }   // ya se dijo «Ahí»: sigue la demostración
        if e == .bien {
            if bienDesde == nil { bienDesde = l.t }
            if !voz.habla, l.t - (bienDesde ?? l.t) > 1.2 {
                texto = e.frase; colocada = true
                voz.di(e.frase) { [weak self] in self?.ensena() }
            }
        } else {
            bienDesde = nil
            let hace = Date().timeIntervalSince(entro)
            if hace > 6 || (hace > 2 && !voz.habla && e != .sinPersona), texto != e.frase { texto = e.frase }
            if !voz.habla, hace > 2, paciencia.toca(e.frase, t: l.t) { voz.di(e.frase) }
        }
    }

    private func juzga(_ p: CoachPose?, _ marco: CoachReglas.Marco?, _ t: Double) {
        let s = vuelta.lee(p, t: t, callada: !voz.habla)
        dibuja(p, marco, s.marcas, bien: s.sostiene > 0)
        if !s.texto.isEmpty, s.texto != texto { texto = s.texto }
        let mal = s.falla.map { !$0.soloAnima } ?? false
        if mal != corrige { corrige = mal }
        trazo.valor = s.valor
        trazo.sostiene = s.sostiene
        if let d = s.decir { voz.di(d) }
        // Alma se adapta al terminar cada repetición: un poco más de lo que la persona llegó.
        let f = reloj.adapta.fase
        if f < faseReloj, vuelta.llega > 0 { var a = reloj.adapta; a.mide(llega: vuelta.llega); reloj.adapta = a }
        faseReloj = f
        let l = quien.mira(Array(trazo.dibujo.puntos.values), marcos: marcos, t: t)
        if l != esquina { esquina = l }
        if s.estado == .lista || s.estado == .rendida { acabo() }
    }

    private func dibuja(_ p: CoachPose?, _ marco: CoachReglas.Marco?, _ marcas: [CoachMarca], bien: Bool) {
        var d = CoachTrazo.Dibujo()
        if let p, let marco {
            for u in CoachUnion.allCases where p[u] != nil { if let q = p.puntos[u] { d.puntos[u] = CoachReglas.aPantalla(q, marco, espejo: true) } }
            // En pantalla va en espejo: la flecha también.
            for m in marcas where d.puntos[m.union] != nil { d.rojos[m.union] = CoachVector(-m.hacia.x, m.hacia.y) }
            d.bien = bien
        }
        if d != trazo.dibujo { trazo.dibujo = d }
    }
}
