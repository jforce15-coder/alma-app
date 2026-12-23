import SwiftUI
import UIKit

/// LO QUE PASA AL GRABAR UNA NOTA DEL GRUPO (T3). Une el botón (ClubsGrabarReglas.Boton), la cámara con voz (ClubsGrabador) y el
/// grupo (ClubsGrupoEstado): lo comparten el botón de abajo (ClubsGrabarVista) y el centro mientras grabas (ClubsGrabarCentro).
///   · Antes de grabar revisa los permisos: si falta preguntar, los pide y ese toque no graba («Da el permiso y vuelve a grabar»).
///   · El audio de la app se pide por la Ventanilla (tomarAudio) y se suelta al terminar (soltarAudio): Clubs no lo toca.
///   · Al mandar, la nota entra al servidor (fase 1: el grupo de ejemplo, en tu teléfono) y a las historias del grupo; como eres
///     quien habló más recién, tu círculo sube a la 1ª órbita.
///   · Mientras grabas, tu voz mueve el centro como a la roca (movimiento.ponVoz: la gelatina del único bucle de la escena).
///   · Cinco seguidas: con 5 cosas tuyas seguidas no empieza a grabar, ni abre la foto ni el texto, hasta que otra persona
///     ponga algo (estado.puedoPoner); lo dice con una línea amable y una háptica suave.
///   · Sin reloj propio: el tiempo avanza con cada nivel de la voz (20 por segundo) y un solo aviso al tope corta la nota.
/// Todo en el hilo principal.
final class ClubsGrabarControl: ObservableObject {
    typealias G = ClubsGrabarReglas

    let grabador = ClubsGrabador()
    private weak var estado: ClubsGrupoEstado?

    @Published private(set) var boton = G.Boton()
    /// Lo que graba ahora (con cámara o solo audio).
    @Published private(set) var modo: G.Modo = .camara
    /// El interruptor «Solo audio» (de fábrica apagado: se graba con cámara).
    @Published private(set) var soloAudio = false
    @Published private(set) var segundos: Double = 0
    /// Tu voz ahora, de 0 a 1 (el centro reacciona a ella).
    @Published private(set) var nivel: Float = 0
    /// La línea junto al botón.
    @Published private(set) var pista: String?
    /// Mandando una nota: el botón espera.
    @Published private(set) var enviando = false
    /// El teclado del texto corto está abierto.
    @Published var escribiendo = false
    @Published var texto = ""
    /// La cámara de la foto está abierta.
    @Published var tomandoFoto = false

    private var mensaje: String?
    private var borrarMensaje: DispatchWorkItem?
    private var corte: DispatchWorkItem?
    private var conAudio = false
    private var conVoz = false
    private let suave = UIImpactFeedbackGenerator(style: .soft)
    private let rigido = UIImpactFeedbackGenerator(style: .rigid)
    private let firme = UIImpactFeedbackGenerator(style: .heavy)
    private let golpe = UINotificationFeedbackGenerator()

    init(estado: ClubsGrupoEstado) {
        self.estado = estado
        grabador.alNivel = { [weak self] n in self?.oir(n) }
        grabador.alCortar = { [weak self] in self?.cortada() }
    }

    var grabando: Bool { boton.grabando }
    private var ahora: Double { ProcessInfo.processInfo.systemUptime }

    // MARK: - El botón

    /// El dedo baja sobre el botón.
    func apretar() {
        guard !enviando, !tomandoFoto, !escribiendo else { return }
        if boton.fase == .quieto {
            guard puedoPoner() else { return }
            let m = G.modo(soloAudio: soloAudio)
            let a = G.antes(m, camara: ClubsGrabador.permiso(.video), microfono: ClubsGrabador.permiso(.audio))
            switch a {
            case .grabar:
                modo = m
            case .pedir:
                mostrar(G.textoPermiso(a), por: 0)
                ClubsGrabador.pedirPermisos(m) { [weak self] in self?.mostrar(nil) }
                return
            case .sinCamara, .sinMicrofono:
                golpe.notificationOccurred(.warning)
                mostrar(G.textoPermiso(a), por: 3)
                return
            }
        }
        hacer(boton.apretar(ahora))
    }

    /// El dedo se mueve: `arriba`, los puntos que subió desde donde tocó.
    func mover(arriba: Double) {
        let antes = boton.fase
        boton.mover(arriba: arriba)
        guard boton.fase != antes else { return }
        rigido.impactOccurred(intensity: boton.fase == .cancelando ? 0.9 : 0.5)
        actualizarPista()
    }

    /// El dedo sube.
    func soltar() { hacer(boton.soltar(ahora)) }

    /// iOS cortó el toque.
    func interrumpir() { hacer(boton.interrumpir()) }

    /// VoiceOver no mantiene: su toque empieza a grabar (queda grabando) y el siguiente manda.
    func alternar() {
        apretar()
        soltar()
    }

    /// El interruptor «Solo audio» (no mientras graba).
    func cambiarModo() {
        guard !grabando else { return }
        soloAudio.toggle()
        suave.impactOccurred(intensity: 0.6)
        mostrar(G.pistaModo(soloAudio: soloAudio), por: 1.6)
    }

    /// Se cierra el grupo: deja de grabar sin mandar y apaga la cámara.
    func cerrar() {
        corte?.cancel()
        if boton.grabando {
            boton.parar()
            nivel = 0
            grabador.descartar { [weak self] in self?.soltarAudio() }
        }
        ponerVoz(false)
        if tomandoFoto { cerrarFoto() }
    }

    private func hacer(_ p: G.Paso) {
        switch p {
        case .nada: actualizarPista()
        case .empezar: empezar()
        case .mandar(let s): terminar(segundos: s)
        case .muyCorta: tirar(G.muyCorta, advertir: true)
        case .cancelada: tirar(G.cancelada, advertir: false)
        }
        if !boton.grabando { ponerVoz(false) }
    }

    /// Mientras grabas, tu voz mueve el centro como a la roca (la gelatina de ClubsMovimiento, el único bucle de la escena).
    private func ponerVoz(_ si: Bool) {
        guard let m = estado?.movimiento, si != conVoz else { return }
        conVoz = si
        if si { m.ponVoz { [weak self] in Double(self?.nivel ?? 0) } } else { m.ponVoz(nil) }
    }

    private func empezar() {
        estado?.reproductor.parar()   // grabar calla la nota que sonaba (T4): una sola voz mueve el centro
        suave.impactOccurred(intensity: 0.8)
        firme.prepare()
        mensaje = nil
        borrarMensaje?.cancel()
        segundos = 0
        nivel = 0
        actualizarPista()
        guard let e = estado, let carpeta = try? e.servidor.carpetaLista() else {
            boton.parar()
            mostrar("No se pudo grabar la nota: inténtalo otra vez", por: 2.4)
            return
        }
        let m = modo
        let archivo = carpeta.appendingPathComponent("nota-\(UUID().uuidString)." + (m == .camara ? "mp4" : "m4a"))
        let ronda = boton.desde
        ponerVoz(true)
        e.ventanilla.tomarAudio { [weak self] ok in
            guard let self else { return }
            guard ok else {
                if self.boton.grabando, self.boton.desde == ronda { self.boton.parar() }
                self.corte?.cancel()
                if !self.boton.grabando { self.ponerVoz(false) }
                self.mostrar("Termina la llamada para grabar una nota", por: 2.4)
                return
            }
            self.conAudio = true
            // Si ya soltó (una nota muy corta) o ya es otra nota, no se enciende nada.
            guard self.boton.grabando, self.boton.desde == ronda else { self.soltarAudio(); return }
            self.grabador.empezar(m, en: archivo) { [weak self] listo in
                guard let self, !listo else { return }
                if self.boton.grabando, self.boton.desde == ronda { self.boton.parar() }
                self.corte?.cancel()
                if !self.boton.grabando { self.ponerVoz(false) }
                self.grabador.descartar { [weak self] in self?.soltarAudio() }
                self.mostrar("No se pudo abrir la cámara o el micrófono", por: 2.4)
            }
        }
        programarCorte()
    }

    /// Un solo aviso al tope por si la voz deja de llegar (el tope corta aunque no haya niveles).
    private func programarCorte() {
        corte?.cancel()
        let w = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.hacer(self.boton.tic(self.ahora))
        }
        corte = w
        DispatchQueue.main.asyncAfter(deadline: .now() + G.tope + 0.02, execute: w)
    }

    private func oir(_ n: Float) {
        guard boton.grabando else { return }
        nivel = n
        segundos = boton.segundos(ahora)
        hacer(boton.tic(ahora))
    }

    private func terminar(segundos s: Double) {
        corte?.cancel()
        if s >= G.tope { firme.impactOccurred(intensity: 1) } else { suave.impactOccurred(intensity: 0.7) }
        let m = modo
        segundos = s
        enviando = true
        actualizarPista()
        grabador.terminar { [weak self] toma in
            guard let self else { return }
            self.soltarAudio()
            self.nivel = 0
            guard let toma else {
                self.enviando = false
                self.mostrar("No se pudo grabar la nota: inténtalo otra vez", por: 2.4)
                return
            }
            let nota = G.nota(m, segundos: s, envolvente: toma.envolvente, texto: toma.dicho.texto,
                              palabras: toma.dicho.palabras, archivo: toma.archivo.path, ahora: Date())
            self.mandar(nota, aviso: G.enviada(m, segundos: s))
            ClubsGrabador.pedirTexto()
        }
    }

    private func tirar(_ texto: String, advertir: Bool) {
        corte?.cancel()
        nivel = 0
        segundos = 0
        grabador.descartar { [weak self] in self?.soltarAudio() }
        if advertir { golpe.notificationOccurred(.warning) } else { rigido.impactOccurred(intensity: 0.5) }
        mostrar(texto, por: advertir ? 2.4 : 1.8)
    }

    private func cortada() {
        guard boton.grabando else { return }
        boton.parar()
        ponerVoz(false)
        tirar("Se cortó la grabación", advertir: true)
    }

    private func soltarAudio() {
        guard conAudio else { return }
        conAudio = false
        estado?.ventanilla.soltarAudio()
    }

    // MARK: - Cinco seguidas

    /// ¿Puedo poner algo? Si ya puse 5 seguidas, lo dice («Ya pusiste 5 seguidas…») con una háptica suave y no empieza nada.
    func puedoPoner() -> Bool {
        guard let e = estado, !e.puedoPoner else { return true }
        suave.impactOccurred(intensity: 0.5)
        mostrar(G.yaPusiste, por: 2.4)
        return false
    }

    // MARK: - Mandar al grupo

    private func mandar(_ nota: ClubsNota, aviso texto: String) {
        guard let e = estado else {
            enviando = false
            return
        }
        enviando = true
        Task { @MainActor [weak self] in
            do {
                let guardada = try await e.servidor.mandar(nota: nota, grupo: e.grupo.id)
                e.notas.append(guardada)
                self?.golpe.notificationOccurred(.success)
                self?.mostrar(texto, por: 2.6)
            } catch let f as ClubsFallo {
                self?.mostrar(f.texto, por: 2.6)
            } catch {
                self?.mostrar("No se pudo mandar la nota", por: 2.6)
            }
            self?.enviando = false
        }
    }

    // MARK: - El texto corto (la última opción)

    func abrirTeclado() {
        guard !grabando, !enviando, puedoPoner() else { return }
        escribiendo = true
    }

    func cerrarTeclado() {
        escribiendo = false
        texto = ""
    }

    func enviarTexto() {
        guard let t = G.textoCorto(texto) else {
            golpe.notificationOccurred(.warning)
            mostrar(G.escribeAlgo, por: 2.2)
            return
        }
        cerrarTeclado()
        mandar(G.nota(.texto, segundos: 0, envolvente: [], texto: t, archivo: nil, ahora: Date()), aviso: G.textoEnviado)
    }

    // MARK: - La foto

    /// Abre la cámara de la foto (pide el permiso si falta).
    func abrirFoto() {
        guard !grabando, !enviando, puedoPoner() else { return }
        let a = G.antes(.foto, camara: ClubsGrabador.permiso(.video), microfono: .si)
        switch a {
        case .grabar:
            tomandoFoto = true
        case .pedir:
            ClubsGrabador.pedirPermisos(.foto) { [weak self] in
                guard let self else { return }
                if ClubsGrabador.permiso(.video) == .si { self.tomandoFoto = true } else { self.mostrar("Sin permiso de la cámara: dalo en Ajustes", por: 3) }
            }
        case .sinCamara, .sinMicrofono:
            golpe.notificationOccurred(.warning)
            mostrar("Sin permiso de la cámara: dalo en Ajustes", por: 3)
        }
    }

    func encenderFoto(_ listo: @escaping (Bool) -> Void) { grabador.encenderParaFoto(listo) }

    /// Toma la foto con la misma cámara y la manda.
    func disparar() {
        suave.impactOccurred(intensity: 0.9)
        grabador.tomarFoto { [weak self] foto in
            guard let self else { return }
            self.cerrarFoto()
            guard let foto else {
                self.mostrar("No se pudo tomar la foto: inténtalo otra vez", por: 2.4)
                return
            }
            self.mandarFoto(UIImage(cgImage: foto))
        }
    }

    func cerrarFoto() {
        grabador.apagarFoto()
        tomandoFoto = false
    }

    /// Una foto del carrete (PhotosPicker: no lee el resto de tus fotos).
    /// La Carpeta del grupo (T18): la abre encima del grupo.
    func abrirCarpeta() {
        guard let e = estado else { return }
        Task { @MainActor in e.abrirCarpeta() }
    }

    /// La cámara del grupo manda un Moment (lo destacado, T18): lo pide el grupo a su Ventanilla.
    func grabarMoment() {
        guard puedoPoner(), let e = estado else { return }
        Task { @MainActor in e.grabarMoment() }
    }

    func subirFoto(datos: Data) {
        guard puedoPoner() else { return }
        guard let imagen = UIImage(data: datos) else {
            mostrar("No se pudo abrir esa foto", por: 2.4)
            return
        }
        mandarFoto(imagen)
    }

    private func mandarFoto(_ imagen: UIImage) {
        guard let e = estado, let carpeta = try? e.servidor.carpetaLista(),
              let datos = Self.achicar(imagen, lado: 1600).jpegData(compressionQuality: 0.8) else {
            mostrar("No se pudo guardar la foto", por: 2.4)
            return
        }
        let archivo = carpeta.appendingPathComponent("foto-\(UUID().uuidString).jpg")
        do {
            try datos.write(to: archivo, options: [.atomic, .completeFileProtection])
        } catch {
            mostrar("No se pudo guardar la foto", por: 2.4)
            return
        }
        mandar(G.nota(.foto, segundos: 0, envolvente: [], texto: "", archivo: archivo.path, ahora: Date()), aviso: G.fotoEnviada)
        // La foto también queda en la Carpeta del grupo (T18), clasificada por la Ventanilla.
        Task { @MainActor in e.subirFoto(datos, nombre: "Foto del grupo.jpg") }
    }

    /// La foto sin pasar de `lado` puntos por su lado más largo.
    private static func achicar(_ imagen: UIImage, lado: CGFloat) -> UIImage {
        let s = imagen.size
        let f = min(1, lado / max(1, max(s.width, s.height)))
        guard f < 1 else { return imagen }
        let formato = UIGraphicsImageRendererFormat.default()
        formato.scale = 1
        let medida = CGSize(width: (s.width * f).rounded(), height: (s.height * f).rounded())
        return UIGraphicsImageRenderer(size: medida, format: formato).image { _ in imagen.draw(in: CGRect(origin: .zero, size: medida)) }
    }

    // MARK: - La línea junto al botón

    /// Muestra una línea; con `por` > 0 se borra sola a los `por` segundos.
    func mostrar(_ t: String?, por s: Double = 0) {
        borrarMensaje?.cancel()
        mensaje = t
        actualizarPista()
        guard t != nil, s > 0 else { return }
        let w = DispatchWorkItem { [weak self] in
            self?.mensaje = nil
            self?.actualizarPista()
        }
        borrarMensaje = w
        DispatchQueue.main.asyncAfter(deadline: .now() + s, execute: w)
    }

    private func actualizarPista() {
        let p = boton.grabando ? G.pista(boton.fase, modo: modo, segundos: boton.segundos(ahora)) : mensaje
        if p != pista { pista = p }
    }
}
