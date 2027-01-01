import Photos
import SwiftUI
import UIKit

/// Los Moments **se guardan solos** (Juan, 1-ene-2027; lógica pura en MomentsGuardadoReglas.swift). Dos cosas, de a una y sin que
/// nadie espere:
///   · Nada grabado se pierde: la toma se aparta en la carpeta de la app apenas termina de grabarse (Camara/PorGuardar, con su
///     ficha). Guardarla o tocar «Otra vez» la quita de ahí; si no pasó ninguna de las dos (se cerró la Cámara o la app), se arma
///     con el tramo sugerido y entra a su rollo.
///   · Cada Moment del rollo llega a la app Fotos como se ve (MomentArmado.comoSeVe) por la única puerta de la Cámara a Fotos
///     (CamaraVideo.agregarAFotos). Nunca lee las fotos ni pide el acceso completo. Lo que Fotos haga después (por ejemplo,
///     subirlas a iCloud si está encendido) es de Fotos.
/// Se detiene al grabar, al revisar un Moment y cuando la app se va al fondo, y sigue después. Si Fotos falla, el Moment ya está
/// en su rollo: solo queda pendiente.
@MainActor
final class MomentsGuardado: ObservableObject {
    static let shared = MomentsGuardado()
    typealias G = MomentsGuardadoReglas

    /// Lo que dice la línea de «Tus Moments».
    @Published private(set) var estado = G.Estado.alDia
    /// El interruptor «Guardar en Fotos».
    @Published var encendido: Bool {
        didSet {
            guard encendido != oldValue else { return }
            UserDefaults.standard.set(encendido, forKey: G.clave)
            avisoPermiso = false
            contar()   // lo acaba de escoger la persona: ya lo sabe
            guard encendido else { acomodar(); return }
            otraVez()
            // La persona lo acaba de encender: se le pide el permiso, o se le dice dónde darlo.
            if ahora.permiso == .sinPreguntar { pedirPermiso() } else if ahora.permiso == .no { avisoPermiso = true }
        }
    }
    /// «Falta tu permiso», una sola vez, en la cámara.
    @Published private(set) var avisoPermiso = false

    private let rollos = RollosCamara.shared
    private var ahora = G.Ahora()
    private var porGuardar: [G.PorGuardar] = []
    /// Los apartados que se leyeron sin su ficha (leerApartados): antes de armarlos se mira otra vez si ya se puede leer.
    private var rescatados: Set<UUID> = []
    /// Los apartados que alguien tiene a la vista (la revisión) o que se están guardando: esos no se tocan.
    private var enRevision: Set<UUID> = []
    private var guardandose: Set<UUID> = []
    private var grabando = false
    /// Se está editando un rollo: su vista previa y su video necesitan el teléfono entero.
    private var editando = 0
    private var hechas = 0
    private var probados: Set<UUID> = []
    private var cortes: [UUID: Int] = [:]
    /// Cuándo se grabó cada Moment (la fecha de su archivo), para no leerla del disco cada vez.
    private var fechas: [UUID: Date] = [:]
    private var enCurso: G.Trabajo?
    private var tarea: Task<Void, Never>?
    /// El trabajo lo paró la app (se empezó a grabar, se fue al fondo): no cuenta como corte.
    private var loParo = false
    private var pidiendo = false

    private init() {
        encendido = UserDefaults.standard.object(forKey: G.clave) as? Bool ?? true
        ahora.contado = UserDefaults.standard.bool(forKey: G.claveContado)
        leerApartados()
        let c = NotificationCenter.default
        c.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { MomentsGuardado.shared.alFrente(false) }
        }
        c.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { MomentsGuardado.shared.alFrente(true) }
        }
        c.addObserver(forName: ProcessInfo.thermalStateDidChangeNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { MomentsGuardado.shared.acomodar() }
        }
    }

    // MARK: - Un Moment recién grabado

    /// Aparta la toma antes de que se vea. `revisar` false: nadie la va a revisar (la Cámara se cerró mientras grababa).
    /// Devuelve dónde quedó; si no se pudo apartar, sigue donde estaba y todo funciona como antes.
    func apartar(_ u: URL, _ p: G.PorGuardar, revisar: Bool) -> URL {
        let dir = RollosCamara.porGuardar, destino = dir.appendingPathComponent(p.archivo)
        RollosCamara.asegurar(dir)
        // Primero la grabación; sin su ficha igual se recuerda aquí y, si la app se cierra, se rescata (leerApartados).
        do { try FileManager.default.moveItem(at: u, to: destino) } catch { return u }
        porGuardar.append(p)
        if !escribir(p) { _ = escribir(p) }
        if revisar { enRevision.insert(p.id) }
        acomodar()
        return destino
    }

    /// La revisión está a la vista: esa toma no se toca.
    func revisando(_ id: UUID) {
        guard porGuardar.contains(where: { $0.id == id }) else { return }
        enRevision.insert(id)
        acomodar()
    }

    /// La revisión se cerró. Si no se guardó ni se descartó, el Moment se guarda solo.
    func soltar(_ id: UUID) {
        enRevision.remove(id)
        acomodar()
    }

    func empiezaAGuardar(_ id: UUID) {
        guardandose.insert(id)
        acomodar()
    }

    func noSeGuardo(_ id: UUID) {
        guardandose.remove(id)
        acomodar()
    }

    /// «Otra vez»: la persona la descartó. Si un intento de guardarla la alcanzó a poner en el rollo, también sale de ahí.
    func descartar(_ m: MomentPorRevisar) {
        for r in rollos.rollos where r.tomas.contains(where: { $0.id == m.id }) { rollos.borrarToma(r.id, m.id) }
        quitar(m)
    }

    /// Ya quedó en su rollo (RollosCamara.quedoEscrita) o se descartó: lo apartado sobra.
    private func quitar(_ m: MomentPorRevisar) {
        try? FileManager.default.removeItem(at: m.url)
        quitarApartado(m.id)
        acomodar()
    }

    /// Se guardó desde la revisión y quedó escrito: llega a Fotos. La primera vez iOS pregunta; sin permiso se explica una sola vez.
    func yaEnElRollo(_ m: MomentPorRevisar) {
        quitar(m)
        guard encendido else { return }
        switch CamaraVideo.permisoFotos() {
        case .si: break
        case .sinPreguntar: pedirPermiso()
        case .no:
            guard !UserDefaults.standard.bool(forKey: G.claveAviso) else { return }
            UserDefaults.standard.set(true, forKey: G.claveAviso)
            avisoPermiso = true
        }
    }

    func cerrarAviso() { avisoPermiso = false }

    private func quitarApartado(_ id: UUID) {
        if let p = porGuardar.first(where: { $0.id == id }) {
            let dir = RollosCamara.porGuardar
            try? FileManager.default.removeItem(at: dir.appendingPathComponent(p.archivo))
            try? FileManager.default.removeItem(at: dir.appendingPathComponent(p.ficha))
        }
        porGuardar.removeAll { $0.id == id }
        enRevision.remove(id)
        guardandose.remove(id)
    }

    private func escribir(_ p: G.PorGuardar) -> Bool {
        guard let d = try? JSONEncoder().encode(p) else { return false }
        let u = RollosCamara.porGuardar.appendingPathComponent(p.ficha)
        return (try? d.write(to: u, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])) != nil
    }

    private nonisolated static func leerFicha(_ nombre: String) -> G.PorGuardar? {
        (try? Data(contentsOf: RollosCamara.porGuardar.appendingPathComponent(nombre))).flatMap { try? JSONDecoder().decode(G.PorGuardar.self, from: $0) }
    }

    /// Lo que dejó la vez pasada: las tomas apartadas, con su ficha o, si no se lee, con valores por defecto. Una ficha sin su
    /// toma ya no sirve.
    private func leerApartados() {
        let fm = FileManager.default, dir = RollosCamara.porGuardar
        let hay = G.apartados((try? fm.contentsOfDirectory(atPath: dir.path)) ?? [], rescate: UUID(), hoy: Date(), ficha: Self.leerFicha) { n in
            (try? fm.attributesOfItem(atPath: dir.appendingPathComponent(n).path))?[.creationDate] as? Date
        }
        porGuardar = hay.siguen
        rescatados = hay.rescatados
        // La app se cerró entre poner el archivo en el rollo y anotarlo: ese archivo sobra, aquí está la grabación.
        for p in hay.siguen { rollos.barrerRestos(p.id, en: p.rollo) }
        for n in hay.sobran { try? fm.removeItem(at: dir.appendingPathComponent(n)) }
        // Los temporales que quedaron a medias si la app se cerró.
        for u in (try? fm.contentsOfDirectory(at: fm.temporaryDirectory, includingPropertiesForKeys: nil)) ?? []
        where [MomentArmado.temporalFotos, MomentArmado.temporalRescate].contains(where: { u.lastPathComponent.hasPrefix($0) }) { try? fm.removeItem(at: u) }
    }

    // MARK: - Cuándo

    /// La pantalla de la cámara dice si se ve la imagen en vivo y si está grabando.
    func camara(viva: Bool, grabando g: Bool) {
        guard ahora.camaraViva != viva || grabando != g else { return }
        ahora.camaraViva = viva
        grabando = g
        if g { avisoPermiso = false }
        acomodar()
    }

    func editar(_ si: Bool) {
        // Se cuentan: al pasar del video de una Session a su edición, una pantalla entra antes de que la otra salga.
        editando = max(0, editando + (si ? 1 : -1))
        acomodar()
    }

    /// Se abrió la Cámara, se encendió el interruptor o se tocó «Probar otra vez»: lo que falló se intenta una vez más.
    func otraVez() {
        probados = []
        cortes = [:]
        ahora.hayEspacio = true
        acomodar()
    }

    /// Se abrió «Tus Moments»: si hay algo que llevar a Fotos y iOS nunca preguntó, pregunta aquí.
    func seVenLosMoments() {
        otraVez()
        if encendido, ahora.permiso == .sinPreguntar, !faltan().isEmpty { pedirPermiso() }
    }

    /// El aviso de la primera vez ya se vio (o la persona decidió): desde aquí se puede copiar.
    func contar() {
        guard !ahora.contado else { return }
        ahora.contado = true
        UserDefaults.standard.set(true, forKey: G.claveContado)
        acomodar()
    }

    func pedirPermiso() {
        guard !pidiendo else { return }
        pidiendo = true
        Task { @MainActor in
            _ = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
            pidiendo = false
            acomodar()
        }
    }

    private func alFrente(_ si: Bool) {
        ahora.alFrente = si
        acomodar()
    }

    // MARK: - De a uno

    private func faltan() -> [G.Copia] {
        G.faltan(rollos.rollos) { r, t in
            if let f = self.fechas[t.id] { return f }
            let f = RollosCamara.fecha(r, t)
            self.fechas[t.id] = f
            return f
        }
    }

    /// Mira cómo está todo: para lo que ya no se puede seguir haciendo, o empieza lo que sigue. Se puede llamar cuantas veces sea.
    private func acomodar() {
        ahora.encendido = encendido
        ahora.permiso = CamaraVideo.permisoFotos()
        ahora.ocupada = grabando || editando > 0 || !enRevision.isEmpty || !guardandose.isEmpty
        ahora.caliente = [.serious, .critical].contains(ProcessInfo.processInfo.thermalState)
        let pendientes = faltan()
        if let t = enCurso {
            // Uno a la vez: si ya no se puede, se corta; al terminar de cortarse vuelve a pasar por aquí.
            if !G.puede(t, ahora, hoy: Date()) { loParo = true; tarea?.cancel() }
        } else if let t = G.siguiente(porGuardar: porGuardar, faltan: pendientes, probados: probados, ahora, hoy: Date()) {
            enCurso = t
            loParo = false
            tarea = Task { @MainActor in
                let fin = await self.hacer(t)
                self.termino(t, fin)
            }
        }
        if pendientes.isEmpty { hechas = 0 }
        let e = G.estado(ahora, enCurso: enCurso, porGuardar: porGuardar.count, faltan: pendientes.map(\.id), probados: probados, hechas: hechas,
                         atascados: porGuardar.filter { probados.contains($0.id) }.count)
        if estado != e { estado = e }
    }

    private enum Fin { case hecho, cortado, sinEspacio, fallo }

    private func termino(_ t: G.Trabajo, _ fin: Fin) {
        enCurso = nil
        tarea = nil
        switch fin {
        case .hecho: break
        case .sinEspacio: ahora.hayEspacio = false
        case .fallo: probados.insert(t.id)
        case .cortado:
            if loParo { break }
            cortes[t.id, default: 0] += 1
            if cortes[t.id, default: 0] >= G.cortesMaximos { probados.insert(t.id) }
        }
        acomodar()
    }

    private func hacer(_ t: G.Trabajo) async -> Fin {
        do {
            // Con la cámara a la vista, primero que termine de abrir.
            try await Task.sleep(nanoseconds: ahora.camaraViva ? 1_500_000_000 : 400_000_000)
            let libre = await Task.detached(priority: .utility) { RollosCamara.libre() }.value
            if let libre, libre < G.libreMinimo { return .sinEspacio }
            switch t {
            case .guardar(let p): try await guardarSolo(conFicha(p))
            case .copiar(let c): try await copiar(c)
            }
            return .hecho
        } catch {
            return Self.fin(error)
        }
    }

    private static func fin(_ error: Error) -> Fin {
        if Task.isCancelled || error is CancellationError { return .cortado }
        if (error as? CocoaError)?.code == .fileWriteOutOfSpace { return .sinEspacio }
        switch (error as? AVError)?.code {
        case .diskFull?: return .sinEspacio
        case .operationInterrupted?: return .cortado
        default: break
        }
        switch (error as? PHPhotosError)?.code {
        case .notEnoughSpace?: return .sinEspacio
        case .operationInterrupted?, .accessUserDenied?, .accessRestricted?: return .cortado
        default: return .fallo
        }
    }

    /// Lleva un Moment a Fotos y lo anota en su toma.
    private func copiar(_ c: G.Copia) async throws {
        guard let r = rollos.rollo(c.rollo.id), let t = r.tomas.first(where: { $0.id == c.id }) else { return }
        let (u, temporal) = try await MomentArmado.comoSeVe(r, t)
        defer { if temporal { try? FileManager.default.removeItem(at: u) } }
        try Task.checkCancellation()
        // La borraron mientras tanto: ya no va.
        guard rollos.rollo(r.id)?.tomas.contains(where: { $0.id == t.id }) == true else { return }
        // Agregar y anotar van juntos: ni grabar ni salir de la app los separa (si no, el próximo intento lo repetiría).
        let fondo = RatoDeFondo("Moment a Fotos")
        defer { fondo.cerrar() }
        try await Task { @MainActor in
            let id = try await CamaraVideo.agregarAFotos(u, fecha: c.creado, mover: temporal)
            self.rollos.enFotos(t.id, id)
            self.hechas += 1
        }.value
    }

    /// La ficha de un rescatado, si ahora sí se lee (con el teléfono bloqueado, iOS no la deja leer).
    private func conFicha(_ p: G.PorGuardar) -> G.PorGuardar {
        guard rescatados.remove(p.id) != nil, let f = Self.leerFicha(p.ficha), f.id == p.id else { return p }
        if let i = porGuardar.firstIndex(where: { $0.id == p.id }) { porGuardar[i] = f }
        return f
    }

    /// Un Moment que nadie alcanzó a guardar: se arma con el tramo que la revisión habría sugerido y entra a su rollo.
    private func guardarSolo(_ p0: G.PorGuardar) async throws {
        var p = p0
        let url = RollosCamara.porGuardar.appendingPathComponent(p.archivo)
        let m = MomentPorRevisar(p, url: url)
        // Un intento anterior ya la puso en su rollo: se termina de anotar. Si su archivo ya no está, se vuelve a armar.
        for r in rollos.rollos {
            guard let t = r.tomas.first(where: { $0.id == p.id }) else { continue }
            guard FileManager.default.fileExists(atPath: RollosCamara.archivo(r, t.archivo).path) else { rollos.borrarToma(r.id, t.id); continue }
            if t.momento == true, t.neutro != true { rollos.neutro(r.id, t.id, medida: nil, base: nil) }
            guard rollos.quedoEscrita(t.id, en: r.id) else { throw MomentArmado.Falla.exportar("no quedó escrito") }
            quitarApartado(p.id)
            return
        }
        if p.vaComoVideo {
            // Entra con otro nombre del mismo archivo (o una copia): la grabación apartada no se toca hasta que la toma quede escrita.
            let fm = FileManager.default
            let otro = fm.temporaryDirectory.appendingPathComponent(MomentArmado.temporalRescate + UUID().uuidString + ".mov")
            defer { try? fm.removeItem(at: otro) }   // al entrar al rollo ya se movió de ahí
            do { try fm.linkItem(at: url, to: otro) } catch { try fm.copyItem(at: url, to: otro) }
            guard rollos.revivir(p.rollo, creado: p.fecha, look: p.look, retoque: p.retoque),
                  let t = await rollos.agregar(otro, tipo: .video, a: p.rollo, id: p.id, fecha: p.fecha),
                  rollos.quedoEscrita(t.id, en: p.rollo) else { throw MomentArmado.Falla.exportar("no quedó escrito") }
            quitarApartado(p.id)
            return
        }
        // El intento se anota antes: si este Moment cierra la app, no la cierra para siempre.
        p.intentos += 1
        anotar(p)
        var armado = false
        do {
            let x = await MomentArmado.medir(m)
            try Task.checkCancellation()
            let revelado = ReveladoCamara.plan(look: p.look ?? .cine, retoque: p.retoque, medida: x.medida, neutro: true)
            let a = try await MomentArmado.armar(url, tramo: x.tramo, fps: m.fps, luces: x.luces, revelado: revelado, toma: m.toma, hasta: m.corte)
            let u = try await MomentArmado.exportar(a.sinColor)
            armado = true
            defer { try? FileManager.default.removeItem(at: u) }   // al entrar al rollo ya se movió de ahí
            try await MomentArmado.alRollo(u, a, de: m, duracion: x.duracion, medida: x.medida, rolloId: p.rollo)
        } catch {
            let fin = Self.fin(error)
            p.intentos = G.intentos(antes: p0.intentos, armado: armado, cortado: fin == .cortado, sinEspacio: fin == .sinEspacio)
            anotar(p)
            throw error
        }
        quitarApartado(p.id)
    }

    private func anotar(_ p: G.PorGuardar) {
        guard let i = porGuardar.firstIndex(where: { $0.id == p.id }) else { return }
        porGuardar[i] = p
        _ = escribir(p)
    }
}

/// Un rato más para terminar algo corto si la app se va al fondo. Si iOS avisa que se acabó, lo cierra ahí mismo.
@MainActor
private final class RatoDeFondo {
    private var id = UIBackgroundTaskIdentifier.invalid

    init(_ nombre: String) {
        id = UIApplication.shared.beginBackgroundTask(withName: nombre) { [weak self] in
            MainActor.assumeIsolated { self?.cerrar() }
        }
    }

    func cerrar() {
        guard id != .invalid else { return }
        UIApplication.shared.endBackgroundTask(id)
        id = .invalid
    }
}

extension MomentPorRevisar {
    /// Lo mismo que se grabó, leído de su ficha.
    init(_ p: MomentsGuardadoReglas.PorGuardar, url: URL) {
        self.init(id: p.id, url: url, fps: p.fps, toma: .init(zoom: p.zoom, isoRelativo: p.isoRelativo, escala: p.escala),
                  marca: p.marca, corte: p.corte, fecha: p.fecha, look: p.look, retoque: p.retoque)
    }
}

// MARK: - Lo que se ve

/// Lo de los Moments guardados en la pantalla de la cámara: abre «Tus Moments» encima (mientras, la cámara descansa) y le dice a
/// MomentsGuardado cuándo puede trabajar.
struct CapaMomentsGuardados: ViewModifier {
    @ObservedObject var camara: CamaraEnVivo
    @Binding var abierto: Bool
    /// Hay otra cosa encima que necesita el teléfono entero (el Modo creador).
    let ocupada: Bool
    @State private var aLaVista = false

    func body(content: Content) -> some View {
        content
            .onAppear {
                aLaVista = true
                camara.enPantalla = true
                MomentsGuardado.shared.otraVez()
                avisar()
            }
            .onDisappear {
                aLaVista = false
                camara.enPantalla = false
                MomentsGuardado.shared.camara(viva: false, grabando: false)
            }
            .onChange(of: camara.grabando) { _, _ in avisar() }
            .onChange(of: ocupada) { _, _ in avisar() }
            .onChange(of: abierto) { _, a in
                if a { camara.cerrar() } else { camara.abrir() }
                avisar()
            }
            .fullScreenCover(isPresented: $abierto) { RecopiladoVista(ver: true) }
    }

    private func avisar() { MomentsGuardado.shared.camara(viva: aLaVista && !abierto, grabando: camara.grabando || ocupada) }
}

/// «Guardar en Fotos», con los ajustes de la cámara (el botón de las Guías).
struct InterruptorEnFotos: View {
    @ObservedObject private var guardado = MomentsGuardado.shared
    var body: some View { Toggle("Guardar Moments en Fotos", isOn: $guardado.encendido) }
}

/// Cómo va lo de Fotos, en una línea, con su botón si hace falta. En «Tus Moments».
struct LineaEnFotos: View {
    typealias G = MomentsGuardadoReglas
    @ObservedObject private var guardado = MomentsGuardado.shared

    var body: some View {
        let l = G.linea(guardado.estado)
        HStack(spacing: 10) {
            Text(l.texto).font(EstiloCamara.texto(13)).foregroundStyle(EstiloCamara.gris)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityAddTraits(.updatesFrequently)
            if let b = l.boton {
                Button { tocar(b) } label: {
                    Text(G.texto(b)).font(EstiloCamara.texto(14, .semibold)).foregroundStyle(EstiloCamara.ambar)
                        .frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .frame(minHeight: 44)
        .modifier(CuentaEnFotos(seVe: guardado.estado == .porContar))
    }

    private func tocar(_ b: G.Boton) {
        switch b {
        case .encender: guardado.encendido = true
        case .apagar: guardado.encendido = false
        case .permitir: guardado.pedirPermiso()
        case .ajustes: AvisoEnFotos.abrirAjustes()
        case .otraVez: guardado.otraVez()
        }
    }
}

/// El aviso de la primera vez cuenta como visto cuando lleva unos segundos en la pantalla; VoiceOver lo lee.
private struct CuentaEnFotos: ViewModifier {
    let seVe: Bool

    func body(content: Content) -> some View {
        content.task(id: seVe) {
            guard seVe else { return }
            let l = MomentsGuardadoReglas.linea(.porContar)
            AccessibilityNotification.Announcement(l.texto).post()
            try? await Task.sleep(nanoseconds: UInt64(MomentsGuardadoReglas.segundosAviso * 1_000_000_000))
            if !Task.isCancelled { MomentsGuardado.shared.contar() }
        }
    }
}

/// Debajo de «Tus rollos»: si los Moments también van a Fotos, lo dice.
struct DondeQuedanLosRollos: View {
    @ObservedObject private var guardado = MomentsGuardado.shared
    @ObservedObject private var rollos = RollosCamara.shared

    var body: some View {
        Text(MomentsGuardadoReglas.dondeQuedan(encendido: guardado.encendido, permiso: CamaraVideo.permisoFotos(), rollos: rollos.rollos))
            .font(EstiloCamara.mono(12)).foregroundStyle(EstiloCamara.gris)
    }
}

/// En la cámara, cada cosa una sola vez: que los Moments también van a Fotos (con «Apagar»), o que falta el permiso.
struct AvisoEnFotos: View {
    @ObservedObject private var guardado = MomentsGuardado.shared

    var body: some View {
        Group {
            if guardado.avisoPermiso {
                tarjeta(MomentsGuardadoReglas.avisoSinPermiso, "Abrir Ajustes", cerrar: { guardado.cerrarAviso() }) {
                    guardado.cerrarAviso()
                    Self.abrirAjustes()
                }
            } else if guardado.estado == .porContar {
                let l = MomentsGuardadoReglas.linea(.porContar)
                tarjeta(l.texto, MomentsGuardadoReglas.texto(.apagar), cerrar: { guardado.contar() }) { guardado.encendido = false }
            }
        }
        .modifier(CuentaEnFotos(seVe: !guardado.avisoPermiso && guardado.estado == .porContar))
    }

    private func tarjeta(_ texto: String, _ boton: String, cerrar: @escaping () -> Void, hacer: @escaping () -> Void) -> some View {
        HStack(spacing: 8) {
            Text(texto).font(EstiloCamara.texto(13)).foregroundStyle(EstiloCamara.tinta)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button(action: hacer) {
                Text(boton).font(EstiloCamara.texto(14, .semibold)).foregroundStyle(EstiloCamara.ambar)
                    .frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            Button(action: cerrar) {
                Image(systemName: "xmark").font(.system(size: 13, weight: .bold)).foregroundStyle(EstiloCamara.tinta)
                    .frame(width: 44, height: 44).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Cerrar el aviso")
        }
        .padding(.leading, 14)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(.black.opacity(0.75)))
    }

    static func abrirAjustes() {
        if let u = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(u) }
    }
}
