import SwiftUI

/// Escoger los Moments del **Recopilado** (Moments, R1; lógica en RecopiladoReglas.swift). Se abre con «Recopilado» en «Tus
/// rollos» (ElegirRolloCamara, CamaraVista.swift). Una cuadrícula con todos los Moments de todos los rollos, con su miniatura y
/// lo que dura. Tocar uno lo escoge y le pone su número; tocarlo otra vez lo quita. Con 2 o más, «Armar» hace el rollo nuevo
/// (RollosCamara.recopilar) y abre la edición de siempre (EdicionCamaraVista): mood, look, gancho, voz, título, Fotos y Compartir. Aquí no se arma ningún video: eso lo hace solo CamaraVideo.
/// Nada sale del teléfono, y los Moments de origen no se mueven ni se borran.
/// Con `ver` es **Tus Moments** (Juan, 1-ene-2027: «¿Dónde puedo ver como todos los moments que he tomado?»): la misma cuadrícula,
/// a un toque desde la cámara en Moments; tocar uno lo abre en grande y arriba se ve cómo va lo de Fotos (MomentsGuardado.swift).
/// «Escoger» y «Ver» cambian de una cosa a la otra sin salir.
/// De las dos formas va agrupada por **Session** (Juan, 1-ene-2027; SessionMomentsReglas.swift): la más nueva primero, con su
/// nombre, «Hacer el video» (SessionVideoVista) y sus Moments del primero al último. Al escoger uno solo se puede separar la
/// Session ahí o quitarlo de ella: el Moment no se mueve ni se borra (lo recuerda SessionMoments.swift).
struct RecopiladoVista: View {
    typealias R = CamaraReglas
    typealias Q = RecopiladoReglas
    typealias S = SessionMomentsReglas

    @Environment(\.dismiss) private var cerrar
    @Environment(\.accessibilityReduceMotion) private var sinMovimiento
    @ObservedObject private var rollos = RollosCamara.shared
    @ObservedObject private var guardado = SessionMoments.shared
    @State private var todos: [Q.Elegible] = []
    @State private var cargado = false
    @State private var elegidos: [UUID] = []
    @State private var armando = false
    @State private var falla: String?
    /// El Recopilado recién armado, abierto en la edición.
    @State private var abierto: UUID?
    /// El video de una Session, abierto; y la Session que se está haciendo.
    @State private var video: VideoDeSession?
    @State private var haciendo: UUID?
    @State private var porNombrar: S.Session?
    @State private var nombre = ""
    /// Ver (tocar abre en grande) o escoger para el Recopilado.
    @State private var viendo: Bool
    @State private var grande: Q.Elegible?

    init(ver: Bool = false) { _viendo = State(initialValue: ver) }

    private let columnas = [GridItem(.adaptive(minimum: 104), spacing: 8)]

    var body: some View {
        let grabados = todos.map(SessionMoments.grabado)
        let sesiones = S.agrupar(grabados, guardado.ajustes)
        NavigationStack {
            VStack(spacing: 0) {
                encabezado
                if viendo { LineaEnFotos().padding(.horizontal, 22).padding(.bottom, 6) }
                if !cargado {
                    Spacer()
                    ProgressView().tint(EstiloCamara.ambar)
                    Spacer()
                } else if todos.isEmpty {
                    Spacer()
                    Text("Todavía no hay Moments.\nGraba un Moment con la cámara y vuelve aquí.")
                        .font(EstiloCamara.texto(15)).multilineTextAlignment(.center).foregroundStyle(EstiloCamara.gris)
                        .padding(.horizontal, 30)
                    Spacer()
                } else {
                    ScrollView {
                        LazyVGrid(columns: columnas, spacing: 8) { secciones(sesiones, sueltos: S.sueltos(grabados, guardado.ajustes)) }
                        .padding(.horizontal, 14).padding(.bottom, 12)
                    }
                }
                if !viendo { pie(sesiones) }
            }
            .background(EstiloCamara.negro.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(item: $abierto) { id in EdicionCamaraVista(id: id) }
            .navigationDestination(item: $video) { v in SessionVideoVista(video: v) }
        }
        .tint(EstiloCamara.ambar)
        .preferredColorScheme(.dark)
        .sensoryFeedback(.selection, trigger: elegidos)
        .onAppear { if viendo { MomentsGuardado.shared.seVenLosMoments() } }
        .fullScreenCover(item: $grande) { e in MomentEnGrande(e: e) }
        // Se vuelve a leer si cambian los rollos (un Moment nuevo, un rollo borrado).
        .task(id: rollos.rollos.map { $0.id.uuidString + "\($0.tomas.count)" }) { await cargar() }
        .alert("No se pudo guardar", isPresented: Binding(get: { falla != nil }, set: { if !$0 { falla = nil } })) {
            Button("Entendido", role: .cancel) { falla = nil }
        } message: { Text(falla ?? "") }
        .alert("Nombre de la Session", isPresented: Binding(get: { porNombrar != nil }, set: { if !$0 { porNombrar = nil } }), presenting: porNombrar) { s in
            TextField("Camino al río", text: $nombre)
            Button("Guardar") { corrige(S.nombrar(s, nombre, guardado.ajustes)) }
            Button("Cancelar", role: .cancel) {}
        } message: { _ in Text("También es el título de su video. Vacío, vuelve a su fecha.") }
    }

    // MARK: - Partes

    private var encabezado: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 6) {
                Text(viendo ? "Tus Moments" : "Recopilado").font(EstiloCamara.serif(34)).foregroundStyle(EstiloCamara.tinta)
                Text(viendo ? Q.cuenta(todos.count) : "ESCOGE LOS MOMENTS EN ORDEN").font(EstiloCamara.mono(12)).foregroundStyle(EstiloCamara.gris)
            }
            Spacer()
            if todos.count >= Q.minimo {
                Button { viendo.toggle() } label: {
                    Text(viendo ? "Escoger" : "Ver").font(EstiloCamara.texto(15, .semibold)).foregroundStyle(EstiloCamara.tinta)
                        .padding(.horizontal, 16).frame(minHeight: 44).background(Capsule().fill(EstiloCamara.boton))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(viendo ? "Escoger Moments para un Recopilado" : "Ver los Moments en grande")
            }
            Button { cerrar() } label: {
                Image(systemName: "xmark").font(.system(size: 16, weight: .bold)).foregroundStyle(EstiloCamara.tinta)
                    .frame(width: 44, height: 44).background(Circle().fill(EstiloCamara.boton))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Cerrar")
        }
        .padding(.horizontal, 22).padding(.top, 22).padding(.bottom, 12)
    }

    @ViewBuilder private func secciones(_ sesiones: [S.Session], sueltos: [S.Grabado]) -> some View {
        let porId = Dictionary(todos.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        ForEach(Array(sesiones.enumerated()), id: \.element.id) { k, s in
            Section {
                celdas(s.moments, porId)
            } header: {
                encabezadoSession(s, anterior: k + 1 < sesiones.count ? sesiones[k + 1] : nil)
            }
        }
        if !sueltos.isEmpty {
            Section {
                celdas(sueltos, porId)
            } header: {
                Text("Fuera de su Session").font(EstiloCamara.serif(24)).foregroundStyle(EstiloCamara.gris)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(.top, 20)
                    .accessibilityAddTraits(.isHeader)
            }
        }
    }

    private func celdas(_ ms: [S.Grabado], _ porId: [UUID: Q.Elegible]) -> some View {
        ForEach(ms.compactMap { porId[$0.id] }) { e in celda(e) }
    }

    private func encabezadoSession(_ s: S.Session, anterior: S.Session?) -> some View {
        let hecho = guardado.video(s)
        return EncabezadoSession(
            titulo: S.titulo(s, ahora: Date()), detalle: S.detalle(s), tieneVideo: hecho != nil, haciendo: haciendo == s.id,
            activo: haciendo == nil && !armando, corregir: viendo ? { viendo = false } : nil,
            hacer: { hacerVideo(s) },
            ver: { if let hecho { video = VideoDeSession(id: hecho) } },
            nombrar: { nombre = s.nombre ?? ""; porNombrar = s },
            unir: anterior.map { a -> () -> Void in { corrige(S.unir(s, con: a, guardado.ajustes)) } })
    }

    /// Con un solo Moment escogido: corregir su Session.
    @ViewBuilder private func corregir(_ id: UUID, _ sesiones: [S.Session]) -> some View {
        HStack(spacing: 10) {
            if guardado.ajustes.fuera.contains(id) {
                botonChico("Devolver a su Session") { S.devolver(id, $0) }
            } else if let s = sesiones.first(where: { $0.moments.contains { $0.id == id } }) {
                if S.puedeSeparar(s, desde: id) { botonChico("Empezar otra Session aquí") { S.separar(s, desde: id, $0) } }
                botonChico("Quitar de la Session") { S.quitar(id, $0) }
            }
        }
    }

    private func botonChico(_ titulo: String, _ cambio: @escaping (S.Ajustes) -> S.Ajustes) -> some View {
        Button {
            corrige(cambio(guardado.ajustes))
            elegidos = []
        } label: {
            Text(titulo).font(EstiloCamara.texto(13, .semibold)).foregroundStyle(EstiloCamara.tinta).multilineTextAlignment(.center)
                .padding(.horizontal, 10).frame(maxWidth: .infinity, minHeight: 48)
                .background(RoundedRectangle(cornerRadius: 14).fill(EstiloCamara.boton))
        }
        .buttonStyle(.plain)
    }

    private func pie(_ sesiones: [S.Session]) -> some View {
        let escogidos = Q.enOrden(elegidos, de: todos)
        return VStack(spacing: 10) {
            if elegidos.count == 1 { corregir(elegidos[0], sesiones) }
            Text(resumen(escogidos)).font(EstiloCamara.mono(12)).foregroundStyle(EstiloCamara.gris)
                .frame(maxWidth: .infinity, alignment: .leading)
            BotonPrincipalCamara(titulo: armando ? "Armando…" : "Armar", icono: "film.stack", activo: Q.puedeArmar(elegidos) && !armando) {
                armar(escogidos)
            }
        }
        .padding(.horizontal, 18).padding(.top, 10).padding(.bottom, 12)
        .background(EstiloCamara.negro)
    }

    private func resumen(_ escogidos: [Q.Elegible]) -> String {
        let n = escogidos.count
        if n == 0 { return "TOCA LOS MOMENTS EN EL ORDEN EN QUE QUIERES VERLOS" }
        let cuantos = (n == 1 ? "1 MOMENT" : "\(n) MOMENTS") + " · " + R.segundos(Q.duracion(escogidos)).uppercased()
        if n < Q.minimo { return cuantos + " · ESCOGE AL MENOS \(Q.minimo)" }
        if n >= Q.maximo { return cuantos + " · MÁXIMO \(Q.maximo)" }
        return cuantos
    }

    private func celda(_ e: Q.Elegible) -> some View {
        let numero = Q.numero(elegidos, e.id)
        let elegido = numero != nil && !viendo
        return Button {
            if viendo { grande = e; return }
            withAnimation(sinMovimiento ? nil : Animation.snappy(duration: 0.2)) { elegidos = Q.alternar(elegidos, e.id) }
        } label: {
            Color.clear
                .aspectRatio(0.75, contentMode: .fit)
                .overlay { MiniaturaToma(rollo: e.rollo, toma: e.toma) }
                .overlay(alignment: .bottomLeading) {
                    Text(R.segundos(e.toma.duracion)).font(EstiloCamara.mono(11)).foregroundStyle(EstiloCamara.tinta)
                        .padding(.horizontal, 7).padding(.vertical, 3).background(Capsule().fill(.black.opacity(0.6)))
                        .padding(6)
                }
                .overlay(alignment: .topTrailing) { if !viendo { marca(numero) } }
                .clipShape(RoundedRectangle(cornerRadius: 14))
                .overlay(RoundedRectangle(cornerRadius: 14).stroke(elegido ? EstiloCamara.ambar : EstiloCamara.raya, lineWidth: elegido ? 3 : 1))
                // Con «Reducir movimiento», el escogido no se encoge: solo cambia su borde y su número.
                .scaleEffect(elegido && !sinMovimiento ? 0.95 : 1)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Moment de " + R.nombre(e.rollo) + ", " + R.segundos(e.toma.duracion))
        .accessibilityValue(viendo ? "" : numero.map { "Escogido, número \($0)" } ?? "")
        .accessibilityAddTraits(elegido ? .isSelected : [])
    }

    /// El círculo para escoger, con su número.
    private func marca(_ numero: Int?) -> some View {
        ZStack {
            if let numero {
                Circle().fill(EstiloCamara.ambar)
                Text("\(numero)").font(EstiloCamara.texto(14, .bold)).foregroundStyle(EstiloCamara.negro)
            } else {
                Circle().fill(.black.opacity(0.35))
                Circle().stroke(EstiloCamara.tinta.opacity(0.85), lineWidth: 2)
            }
        }
        .frame(width: 28, height: 28)
        .padding(6)
    }

    // MARK: - Leer y armar

    private func cargar() async {
        let rs = rollos.rollos
        // Leer las fechas de los archivos fuera del hilo de la pantalla.
        let lista = await Task.detached(priority: .userInitiated) { () -> [Q.Elegible] in Q.elegibles(rs) { RollosCamara.fecha($0, $1) } }.value
        todos = lista
        let hay = Set(lista.map(\.id))
        elegidos = elegidos.filter { hay.contains($0) }
        cargado = true
    }

    /// Guarda una corrección de las Sessions y, si no quedó escrita, lo dice (cuando ya se cerró el menú o el aviso de donde salió).
    private func corrige(_ n: S.Ajustes) {
        guard !guardado.cambiar(n) else { return }
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 500_000_000)
            falla = "El cambio se ve ahora, pero no quedó guardado en el teléfono. Tus Moments siguen ahí. Revisa si hay espacio y prueba otra vez."
        }
    }

    /// Un toque: la Session se vuelve video (SessionMoments.hacerVideo) y se abre.
    private func hacerVideo(_ s: S.Session) {
        guard haciendo == nil else { return }
        haciendo = s.id
        Task { @MainActor in
            let v = await guardado.hacerVideo(s, de: todos)
            haciendo = nil
            if let v { video = v } else { falla = "El video de esta Session no quedó guardado en el teléfono. Tus Moments siguen ahí. Revisa si hay espacio y prueba otra vez." }
        }
    }

    private func armar(_ escogidos: [Q.Elegible]) {
        guard Q.puedeArmar(escogidos.map(\.id)), !armando else { return }
        armando = true
        Task { @MainActor in
            let r = await rollos.recopilar(escogidos)
            armando = false
            if let r {
                elegidos = []
                abierto = r.id
            } else {
                falla = "El Recopilado no quedó guardado en el teléfono. Tus Moments siguen ahí. Revisa si hay espacio y prueba otra vez."
            }
        }
    }
}

/// Un Moment en grande, con su look y en bucle (VisorToma): cuándo se grabó, de qué rollo es y si ya está en Fotos.
private struct MomentEnGrande: View {
    let e: RecopiladoReglas.Elegible
    @Environment(\.dismiss) private var cerrar
    @ObservedObject private var rollos = RollosCamara.shared

    var body: some View {
        // El rollo de ahora: así se ve cuando llega a Fotos.
        let r = rollos.rollo(e.rollo.id) ?? e.rollo
        let enFotos = r.tomas.first { $0.id == e.id }?.enFotos != nil
        VStack(spacing: 12) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(e.creado.formatted(.dateTime.day().month(.wide).year().locale(Locale(identifier: "es_GT"))))
                        .font(EstiloCamara.serif(28)).foregroundStyle(EstiloCamara.tinta)
                    Text(CamaraReglas.nombre(r).uppercased() + (enFotos ? " · YA ESTÁ EN FOTOS" : ""))
                        .font(EstiloCamara.mono(12)).foregroundStyle(EstiloCamara.gris)
                }
                .accessibilityElement(children: .combine)
                Spacer()
                Button { cerrar() } label: {
                    Image(systemName: "xmark").font(.system(size: 16, weight: .bold)).foregroundStyle(EstiloCamara.tinta)
                        .frame(width: 44, height: 44).background(Circle().fill(EstiloCamara.boton))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Cerrar")
            }
            .padding(.horizontal, 22).padding(.top, 22)
            VisorToma(rollo: r, toma: e.toma)
                .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                .padding(.horizontal, 12).padding(.bottom, 12)
                .accessibilityElement()
                .accessibilityLabel("El Moment, en cámara lenta y sin sonido")
        }
        .background(EstiloCamara.negro.ignoresSafeArea())
        .preferredColorScheme(.dark)
    }
}
