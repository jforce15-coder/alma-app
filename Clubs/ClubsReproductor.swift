import AVFoundation
import SwiftUI
import UIKit

/// EL QUE HACE SONAR LAS HISTORIAS DEL GRUPO (T4 · Escuchar). Toma una cola de ClubsColaReglas y la suena nota por nota:
///   · Tocar el centro suena lo nuevo en orden (al día, las últimas diez); «Últimas 10», las diez últimas. Tocar el centro (o
///     «Parar») mientras suena, para.
///   · El audio de la app se pide por la Ventanilla (tomarAudio) y se suelta al terminar (soltarAudio): Clubs no lo toca.
///     Antes de empezar y antes de cada nota pregunta una sola cosa, ventanilla.puedoSonar() (la llamada con Alma o la
///     pantalla que se graba: ClubsColaReglas.puedeSonar); si la pantalla empieza a grabarse a la mitad, para.
///   · El video y la voz suenan con un AVPlayer (el video se ve en el centro con un AVPlayerLayer: nada de pantalla completa,
///     AirPlay ni PiP). Lo del ejemplo no tiene archivo: dura lo que dice su nota y se ve en silencio.
///   · El centro reacciona a la voz con la envolvente que viaja con la nota (supuesto S10): cada cuadro del único bucle de la
///     escena (ClubsMovimiento) lee el nivel de ese instante (ponVoz).
///   · Lo que termina de sonar queda oído (en el grupo y en el servidor) y «N nuevas» baja.
///   · Con la pantalla bloqueada sigue mientras dura la cola (la app tiene audio en segundo plano; entre una nota y otra, o en
///     una foto, la sostiene una tarea de fondo).
/// Todo en el hilo principal.
final class ClubsReproductor: ObservableObject {
    typealias Q = ClubsColaReglas

    private weak var estado: ClubsGrupoEstado?
    /// La cola que suena (nil: en silencio).
    @Published private(set) var cola: Q.Cola?
    /// La nota que está en el centro ahora (se queda en la pausa entre una y otra; nil en silencio). También es
    /// estado.suena: la pastilla de la hoja de Moments (T5) dice quién suena.
    @Published private(set) var actual: ClubsNota? {
        didSet { if estado?.suena != actual { estado?.suena = actual } }
    }
    /// Cuánto dura la nota del centro (s).
    @Published private(set) var duracion: Double = 0
    /// La foto de la nota del centro, ya leída (no se lee en cada cuadro).
    @Published private(set) var imagen: UIImage?
    /// El reproductor del video y la voz (el centro lo muestra con un AVPlayerLayer).
    let player = AVPlayer()
    /// La nota del centro suena desde su archivo (el video se ve; sin archivo, la cara de quien habla).
    private(set) var conArchivo = false

    private var desde: Double = 0
    private var ronda = 0
    private var conAudio = false
    private var conVoz = false
    /// La nota del centro todavía no termina (el fin del archivo y el aviso de reserva no la terminan dos veces).
    private var enCurso = false
    private var espera: DispatchWorkItem?
    private var finDelArchivo: [NSObjectProtocol] = []
    private var pantalla: NSObjectProtocol?
    private var tarea: UIBackgroundTaskIdentifier = .invalid

    init(estado: ClubsGrupoEstado) {
        self.estado = estado
        player.allowsExternalPlayback = false
        player.actionAtItemEnd = .pause
        pantalla = NotificationCenter.default.addObserver(forName: UIScreen.capturedDidChangeNotification, object: nil,
                                                          queue: .main) { [weak self] _ in self?.revisarSiPuede() }
    }

    deinit {
        if let p = pantalla { NotificationCenter.default.removeObserver(p) }
        finDelArchivo.forEach { NotificationCenter.default.removeObserver($0) }
    }

    var sonando: Bool { cola != nil }
    /// Quién habla ahora (el id de la persona): las órbitas y los Moments lo muestran en chico.
    var habla: String? { actual?.de }

    // MARK: - Lo que se toca

    /// El centro: si suena, para; si no, lo nuevo (al día, las últimas diez).
    func tocarCentro() {
        if sonando { parar(); return }
        empezar(.centro)
    }

    /// «Últimas 10»: si ya suenan, para; si no, las diez últimas.
    func tocarUltimas() {
        if sonando, cola?.modo == .ultimas { parar(); return }
        empezar(.ultimas)
    }

    /// Para todo y suelta el audio (al tocar, al empezar a grabar, al salir del grupo).
    func parar() {
        ronda += 1
        enCurso = false
        limpiarNota(soltar: true)
        actual = nil
        imagen = nil
        cola = nil
        soltarAudio()
        terminarTarea()
    }

    // MARK: - La cola

    private func empezar(_ modo: Q.Modo) {
        guard let e = estado else { return }
        parar()
        guard !e.grabar.grabando else { return }
        guard e.ventanilla.puedoSonar() else { avisar(Q.noSuena); return }
        let c = Q.cola(modo, notas: e.notas)
        guard !c.ids.isEmpty else { return }
        let r = ronda
        cola = c
        e.ventanilla.tomarAudio { [weak self] ok in
            DispatchQueue.main.async {
                guard let self, self.ronda == r else { return }
                guard ok else { self.parar(); self.avisar(Q.noSuena); return }
                self.conAudio = true
                self.empezarTarea()
                self.siguiente(r)
            }
        }
    }

    private func siguiente(_ r: Int) {
        guard ronda == r, var c = cola, let e = estado else { return }
        let paso = Q.paso(&c, en: e.notas, puedoSonar: e.ventanilla.puedoSonar())
        cola = c
        switch paso {
        case .fin: parar()
        case .callada: parar(); avisar(Q.noSuena)
        case .suena(let n): sonar(n, r)
        }
    }

    private func sonar(_ n: ClubsNota, _ r: Int) {
        limpiarNota(soltar: true)
        imagen = n.tipo == .foto || n.tipo == .moment ? n.archivo.flatMap { UIImage(contentsOfFile: $0) } : nil
        actual = n
        enCurso = true
        duracion = Q.duracion(n)
        desde = ProcessInfo.processInfo.systemUptime
        if n.tipo.suena, let a = n.archivo, FileManager.default.fileExists(atPath: a) {
            let item = AVPlayerItem(url: URL(fileURLWithPath: a))
            let c = NotificationCenter.default
            finDelArchivo = [
                c.addObserver(forName: .AVPlayerItemDidPlayToEndTime, object: item, queue: .main) { [weak self] _ in self?.termino(r) },
                c.addObserver(forName: .AVPlayerItemFailedToPlayToEndTime, object: item, queue: .main) { [weak self] _ in self?.termino(r) }
            ]
            conArchivo = true
            player.replaceCurrentItem(with: item)
            player.play()
            // Por si el archivo nunca avisa que terminó: ninguna nota pasa del tope de grabar.
            esperar(max(duracion, ClubsGrabarReglas.tope) + 2) { [weak self] in self?.termino(r) }
        } else {
            esperar(duracion) { [weak self] in self?.termino(r) }
        }
        if n.tipo.suena { ponerVoz(true) }
    }

    private func termino(_ r: Int) {
        guard ronda == r, enCurso, var c = cola, let e = estado else { return }
        enCurso = false
        limpiarNota(soltar: false)   // la nota se queda en el centro (el último cuadro del video) hasta que entra la siguiente
        let id = Q.termino(&c)
        cola = c
        if let id {
            e.notas = Q.marcar(e.notas, oidas: [id])
            let servidor = e.servidor, grupo = e.grupo.id
            Task { @MainActor in try? await servidor.marcarOidas([id], grupo: grupo) }
        }
        esperar(Q.pausa) { [weak self] in self?.siguiente(r) }
    }

    /// Si a la mitad ya no puede sonar (la pantalla empezó a grabarse), para.
    private func revisarSiPuede() {
        guard sonando, let e = estado, !e.ventanilla.puedoSonar() else { return }
        parar()
        avisar(Q.noSuena)
    }

    // MARK: - Lo de cada nota

    /// El nivel de la voz de la nota que suena, en este instante (0…1): lo lee la Foto que habla del centro.
    var nivel: Double { nivelAhora() }

    /// El nivel de la voz ahora (0…1): el instante del archivo que suena o, sin archivo, el reloj de la nota.
    private func nivelAhora() -> Double {
        guard let n = actual else { return 0 }
        var t = ProcessInfo.processInfo.systemUptime - desde
        if conArchivo {
            let s = player.currentTime().seconds
            if s.isFinite { t = s }
        }
        return Q.nivel(n.envolvente, en: t)
    }

    private func ponerVoz(_ si: Bool) {
        guard let m = estado?.movimiento, si != conVoz else { return }
        conVoz = si
        if si { m.ponVoz { [weak self] in self?.nivelAhora() ?? 0 } } else { m.ponVoz(nil) }
    }

    /// Calla la nota del centro. Con `soltar`, también suelta su archivo (al pasar a otra o al parar).
    private func limpiarNota(soltar: Bool) {
        espera?.cancel()
        espera = nil
        finDelArchivo.forEach { NotificationCenter.default.removeObserver($0) }
        finDelArchivo = []
        player.pause()
        if soltar {
            if player.currentItem != nil { player.replaceCurrentItem(with: nil) }
            conArchivo = false
        }
        ponerVoz(false)
    }

    private func esperar(_ s: Double, _ hacer: @escaping () -> Void) {
        let w = DispatchWorkItem(block: hacer)
        espera = w
        DispatchQueue.main.asyncAfter(deadline: .now() + max(0, s), execute: w)
    }

    private func soltarAudio() {
        guard conAudio else { return }
        conAudio = false
        estado?.ventanilla.soltarAudio()
    }

    private func avisar(_ texto: String) {
        estado?.aviso = texto
    }

    /// Con la pantalla bloqueada, el audio sostiene la app; entre una nota y otra (o en una foto) la sostiene esta tarea.
    private func empezarTarea() {
        guard tarea == .invalid else { return }
        tarea = UIApplication.shared.beginBackgroundTask(withName: "Clubs: las historias del grupo") { [weak self] in
            self?.terminarTarea()
        }
    }

    private func terminarTarea() {
        guard tarea != .invalid else { return }
        UIApplication.shared.endBackgroundTask(tarea)
        tarea = .invalid
    }
}

/// ¿Se está grabando (o proyectando) la pantalla? Es un motivo de puedoSonar (ClubsColaReglas.puedeSonar): lo del grupo no
/// sale del teléfono. Lo pregunta la Ventanilla en el hilo principal.
enum ClubsPantalla {
    static var seGraba: Bool {
        UIApplication.shared.connectedScenes.contains { s in
            (s as? UIWindowScene)?.traitCollection.sceneCaptureState == .active
        }
    }
}

/// El video de quien habla, recortado en el círculo del centro: un AVPlayerLayer (nunca AVPlayerViewController), sin
/// controles, sin AirPlay ni PiP.
struct ClubsVideoCirculo: UIViewRepresentable {
    let player: AVPlayer

    func makeUIView(context: Context) -> Capa {
        let v = Capa()
        v.capa.videoGravity = .resizeAspectFill
        v.capa.player = player
        v.isUserInteractionEnabled = false
        return v
    }

    func updateUIView(_ v: Capa, context: Context) {
        if v.capa.player !== player { v.capa.player = player }
    }

    final class Capa: UIView {
        override class var layerClass: AnyClass { AVPlayerLayer.self }
        var capa: AVPlayerLayer { layer as! AVPlayerLayer }
    }
}
