import AVFoundation
import PhotosUI
import SwiftUI

/// La Cámara de Alma, rebanada 1: «del carrete al video» (Juan, 13-dic-2026; lógica en CamaraReglas.swift). Se abre con
/// alma://camara (AlmaApp.swift) a pantalla completa. La cara es la del Estudio de música del Hub: negro mate, controles
/// gruesos, Cormorant Garamond y Montserrat, aire de cámara clásica de diales y pocos botones (banco «Cámara de Alma», que Juan
/// ya vio: la tira del rollo y cerrar el rollo con música «Sin sonido» de fábrica).
///   · Al abrir (Juan, 14-dic-2026: «Al seleccionar el ícono de la cámara nos vamos directo a ver la cámara»): la cámara en vivo
///     al instante, con un rollo nuevo hecho en silencio (sin pantalla previa). El chip de arriba de la cámara («Rollo nuevo ▾»)
///     abre «Tus rollos» (ElegirRolloCamara): seguir un rollo anterior o empezar otro, sin cerrar la cámara. Un rollo nuevo
///     se escribe en el teléfono con su primera toma; si se sale vacío, no queda (CamaraReglas.seEscribe y vacio).
///   · El rollo (la última toma, junto al botón de la cámara): el visor arriba, la tira abajo (Cámara · Importar · las tomas,
///     que se reordenan arrastrando), el recorte de la toma elegida y «Cerrar rollo», que abre la edición (CamaraEdicion.swift).
/// Rebanada 2 (CamaraEnVivo.swift, MomentsReglas.swift): la cámara en vivo (Foto · Video · Moments); lo que se graba entra al
/// rollo como toma, igual que lo importado. Aquí no se abre la cámara: la sesión de cámara vive solo en CamaraEnVivo.swift.
/// El Morph (Moments v3, T8; MorphCamaraCapa, abajo): abierta al mantener la Cámara de la Barra del inicio o al deslizarla hacia
/// arriba, la Cámara no sube desde abajo: aparece detrás del botón del menú, que viaja y se convierte en el Obturador de goma.
extension Notification.Name {
    /// alma://camara (AlmaApp.swift): ContentView abre la Cámara a pantalla completa.
    static let abrirCamara = Notification.Name("alma.camara.abrir")
}

struct CamaraVista: View {
    @Environment(\.dismiss) private var cerrar
    @ObservedObject private var rollos = RollosCamara.shared
    @State private var ruta: [PasoCamara] = []
    /// El rollo abierto en la cámara: uno nuevo al abrir (en silencio), o el anterior que se eligió en el chip.
    @State private var rolloId: UUID?
    /// El Turno de la cámara es de toda esta pantalla, no solo de la imagen en vivo (TurnoCamara).
    @State private var turno = TurnoCamara.Sena()

    var body: some View {
        NavigationStack(path: $ruta) {
            Group {
                if let id = rolloId {
                    // Directo a la cámara en vivo: nada antes (Juan, 14-dic-2026).
                    CamaraEnVivoVista(rolloId: id, cerrarCamara: { cerrar() }, verRollo: { ruta.append(.rollo(id)) }, cambiarRollo: { cambiar(a: $0) })
                } else {
                    EstiloCamara.negro.ignoresSafeArea()
                }
            }
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: PasoCamara.self) { p in
                switch p {
                case .rollo(let id): RolloCamaraVista(id: id, camara: { ruta.removeAll() }) { ruta.append(.cerrar(id)) }
                case .cerrar(let id): EdicionCamaraVista(id: id)
                }
            }
        }
        .tint(EstiloCamara.ambar)
        .preferredColorScheme(.dark)
        // El Morph (Moments v3, T8): con el botón del menú de dónde salir, la Cámara aparece detrás del círculo que viaja.
        .modifier(MorphCamaraCapa())
        .onAppear {
            TurnoCamara.shared.tomar(turno.id) {}
            if rolloId == nil { rolloId = rollos.nuevo().id }
        }
        .onDisappear {
            TurnoCamara.shared.soltar(turno.id)
            if let id = rolloId { rollos.soltarSiVacio(id) }
        }
    }

    /// Cambiar de rollo sin cerrar la cámara: nil es «Rollo nuevo». El que se deja, si quedó vacío, no se queda.
    private func cambiar(a otro: UUID?) {
        if let otro, otro == rolloId { return }
        if let id = rolloId, otro == nil, rollos.esNuevo(id), rollos.rollo(id).map(CamaraReglas.vacio) ?? false { return }   // ya es uno nuevo
        if let id = rolloId { rollos.soltarSiVacio(id) }
        rolloId = otro ?? rollos.nuevo().id
    }
}

enum PasoCamara: Hashable { case rollo(UUID), cerrar(UUID) }

// MARK: - El Morph (Moments v3, T8)

/// Lo que el Morph le pide al Obturador de goma (ObturadorMoment.swift): mientras el círculo viaja, el obturador de verdad
/// espera escondido (`oculto`) y sordo (`sordo`: aunque el dedo siga apretado al llegar, no graba solo), y avisa dónde está
/// en la pantalla y si está activo (`avisa`), para que el círculo llegue justo encima y sea igual a él.
struct MorphObturador {
    var oculto = false
    var sordo = false
    var avisa: ((CGRect, Bool) -> Void)? = nil
}

private struct MorphObturadorClave: EnvironmentKey { static let defaultValue = MorphObturador() }
private struct MorphCamaraClave: EnvironmentKey { static let defaultValue: MorphCamaraReglas.Marco? = nil }

extension EnvironmentValues {
    /// El botón de la Cámara del menú del que sale el Morph, en puntos de la pantalla (ContentView lo pone al abrir la Cámara
    /// con lo que mandó la página: Puente.swift); nil = la Cámara abre como siempre.
    var morphCamara: MorphCamaraReglas.Marco? {
        get { self[MorphCamaraClave.self] }
        set { self[MorphCamaraClave.self] = newValue }
    }
    var morphObturador: MorphObturador {
        get { self[MorphObturadorClave.self] }
        set { self[MorphObturadorClave.self] = newValue }
    }
}

/// El **Morph** de la Cámara (Juan, 16-dic-2026: «el botón del menú se convierte en el obturador»; eligió el viaje A · «Crece y
/// sube» en el banco; lógica pura en MorphCamaraReglas.swift). La Cámara se presenta sin la subida de siempre y con el fondo
/// transparente: aparece (se funde) detrás de un círculo del tamaño del botón del menú, que crece en su lugar, sube y llega
/// justo sobre el Obturador de goma, mientras su blanco se vuelve la cara del obturador. Al terminar, el círculo se quita y
/// queda el obturador de verdad en ese mismo lugar: sin salto ni doble botón.
///   · El círculo no se toca y el obturador de verdad está sordo hasta que llega: si el dedo sigue apretado, no graba solo.
///   · Un solo bucle de animación (TimelineView), que solo existe mientras dura el viaje.
///   · Con «Reducir movimiento», o si el obturador no dice dónde está a tiempo, no hay viaje: el botón se funde en su lugar.
/// Sin botón de dónde salir (`morphCamara` nil), no hace nada: la Cámara abre como siempre.
private struct MorphCamaraCapa: ViewModifier {
    typealias R = MorphCamaraReglas
    @Environment(\.morphCamara) private var desde
    @Environment(\.accessibilityReduceMotion) private var sinMovimiento
    /// El obturador de verdad: dónde está ahora y si está activo (lo avisa ObturadorMoment).
    @State private var hasta: R.Marco?
    @State private var activo = false
    /// Cuándo empezó y si viaja o solo se funde (se decide una vez, al empezar).
    @State private var empezo: Date?
    @State private var viaja = false
    @State private var camaraALaVista = false
    @State private var termino = false

    /// Hay Morph y todavía no termina.
    private var enCurso: Bool { desde != nil && !termino }

    func body(content: Content) -> some View {
        // Mientras espera o viaja, el obturador de verdad no se ve; hasta terminar, no oye el dedo.
        var pide = MorphObturador(oculto: enCurso && (empezo == nil || viaja), sordo: enCurso)
        if enCurso { pide.avisa = { marco, a in midio(marco, a) } }
        // Con Morph, el fondo de la presentación es transparente: detrás se ve el inicio mientras la Cámara aparece.
        let fondo = desde != nil ? AnyShapeStyle(Color.clear) : AnyShapeStyle(BackgroundStyle())
        return content
            .environment(\.morphObturador, pide)
            .opacity(desde == nil || camaraALaVista ? 1 : 0)
            .overlay { if let desde, !termino { circulo(desde) } }
            .presentationBackground(fondo)
            .onAppear {
                guard desde != nil else { return }
                if sinMovimiento { empezar(viaja: false) }
                withAnimation(.timingCurve(R.curvaCamara.x1, R.curvaCamara.y1, R.curvaCamara.x2, R.curvaCamara.y2, duration: R.camaraEntra)) {
                    camaraALaVista = true
                }
            }
            // Si el obturador no dice dónde está (otro tipo de cámara, un acomodo raro), el botón no se queda esperando.
            .task {
                guard desde != nil else { return }
                try? await Task.sleep(nanoseconds: UInt64(R.esperaMaxima * 1_000_000_000))
                if !Task.isCancelled { empezar(viaja: false) }
            }
            // Al terminar el viaje (o el fundido), el círculo se quita y el obturador de verdad se ve y oye el dedo.
            .task(id: empezo) {
                guard desde != nil, let e = empezo else { return }
                let falta = R.dura(viaja: viaja) - Date().timeIntervalSince(e)
                if falta > 0 { try? await Task.sleep(nanoseconds: UInt64(falta * 1_000_000_000)) }
                if !Task.isCancelled { termino = true }
            }
    }

    /// El obturador avisó dónde está: la meta del viaje (si se mueve a medio viaje, el círculo va a su lugar nuevo) y, la
    /// primera vez, la salida.
    private func midio(_ marco: CGRect, _ a: Bool) {
        activo = a
        guard let m = R.obturador(x: Double(marco.minX), y: Double(marco.minY), ancho: Double(marco.width), alto: Double(marco.height)) else { return }
        hasta = m
        empezar(viaja: R.viaja(hayObturador: true, reducir: sinMovimiento))
    }

    private func empezar(viaja v: Bool) {
        guard empezo == nil else { return }
        viaja = v
        empezo = Date()
    }

    /// El círculo que viaja, en puntos de la pantalla (los mismos de `desde` y del marco del obturador).
    private func circulo(_ desde: R.Marco) -> some View {
        GeometryReader { geo in
            let origen = geo.frame(in: .global).origin
            TimelineView(.animation) { ctx in
                let meta = viaja ? hasta : nil
                let c = R.cuadro(t: empezo.map { ctx.date.timeIntervalSince($0) } ?? 0, desde: desde, hasta: meta)
                ZStack {
                    // El botón del menú: la píldora blanca con el icono de la Cámara.
                    RoundedRectangle(cornerRadius: CGFloat(c.radio), style: .circular)
                        .fill(Color.white)
                        .shadow(color: .black.opacity(0.3), radius: 10, y: 6)
                        .opacity(1 - c.cara)
                    Image(systemName: "camera")
                        .font(.system(size: 20))
                        .foregroundStyle(Color.almaCoral)
                        .opacity(c.icono)
                    // El obturador en que se convierte: el mismo ObturadorMoment, quieto, del tamaño del círculo.
                    if let meta {
                        ObturadorMoment(grabando: false, avance: 0, segundos: 0, marca: nil, activo: activo,
                                        apretar: {}, soltar: {}, marcar: {})
                            .environment(\.morphObturador, MorphObturador())
                            .scaleEffect(CGFloat(c.w / meta.w))
                            .opacity(c.cara)
                    }
                }
                .frame(width: CGFloat(c.w), height: CGFloat(c.h))
                .opacity(c.circulo)
                .position(x: CGFloat(c.x) - origen.x, y: CGFloat(c.y) - origen.y)
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

// MARK: - Estilo

/// Los colores y las letras de la Cámara (los del banco y del Estudio).
enum EstiloCamara {
    static let negro = Color(red: 0x12 / 255, green: 0x12 / 255, blue: 0x11 / 255)
    static let cuerpo = Color(red: 0x2E / 255, green: 0x2D / 255, blue: 0x2C / 255)
    static let boton = Color(red: 0x3A / 255, green: 0x39 / 255, blue: 0x37 / 255)
    static let crema = Color(red: 0xF3 / 255, green: 0xE7 / 255, blue: 0xD0 / 255)
    static let ambar = Color(red: 0xF0 / 255, green: 0xA6 / 255, blue: 0x4A / 255)
    static let tinta = Color(red: 0xED / 255, green: 0xE8 / 255, blue: 0xE1 / 255)
    static let gris = Color(red: 0xA7 / 255, green: 0xA1 / 255, blue: 0x9A / 255)
    static let verde = Color(red: 0x7F / 255, green: 0xD6 / 255, blue: 0xA2 / 255)
    static let rojo = Color(red: 0xFF / 255, green: 0x4D / 255, blue: 0x3D / 255)
    static let raya = Color.white.opacity(0.1)

    static func serif(_ t: CGFloat) -> Font { .custom("Cormorant Garamond", size: t) }
    static func texto(_ t: CGFloat, _ w: Font.Weight = .medium) -> Font { .custom("Montserrat", size: t).weight(w) }
    static func mono(_ t: CGFloat) -> Font { .system(size: t, weight: .semibold, design: .monospaced) }
}

/// Un botón grueso de la cámara: oscuro, o crema si está elegido. Con su línea chica debajo si la tiene.
struct BotonCamara: View {
    let titulo: String
    var detalle: String = ""
    var elegido = false
    let accion: () -> Void

    var body: some View {
        Button(action: accion) {
            VStack(spacing: 4) {
                Text(titulo).font(EstiloCamara.texto(17, .semibold))
                if !detalle.isEmpty { Text(detalle).font(EstiloCamara.texto(12)).opacity(0.7) }
            }
            .frame(maxWidth: .infinity, minHeight: detalle.isEmpty ? 54 : 66)
            .foregroundStyle(elegido ? EstiloCamara.negro : EstiloCamara.tinta)
            .background(RoundedRectangle(cornerRadius: 16).fill(elegido ? EstiloCamara.crema : EstiloCamara.boton))
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(EstiloCamara.raya))
            .shadow(color: .black.opacity(0.4), radius: 0, y: 3)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(elegido ? .isSelected : [])
    }
}

/// El botón principal (ámbar), como el del banco.
struct BotonPrincipalCamara: View {
    let titulo: String
    var icono: String? = nil
    var activo = true
    let accion: () -> Void

    var body: some View {
        Button(action: accion) {
            HStack(spacing: 10) {
                if let icono { Image(systemName: icono) }
                Text(titulo)
            }
            .font(EstiloCamara.texto(18, .bold))
            .foregroundStyle(EstiloCamara.negro)
            .frame(maxWidth: .infinity, minHeight: 60)
            .background(RoundedRectangle(cornerRadius: 18).fill(EstiloCamara.ambar))
            .opacity(activo ? 1 : 0.4)
        }
        .buttonStyle(.plain)
        .disabled(!activo)
    }
}

// MARK: - Tus rollos (el chip de la cámara)

/// «Tus rollos», desde el chip de arriba de la cámara: empezar un rollo nuevo o seguir uno anterior (los que tienen tomas), sin
/// cerrar la cámara. Borrar uno: deslizando o con el dedo apretado. «Recopilado» abre RecopiladoVista: escoger Moments de
/// cualquier rollo y armar con ellos un rollo nuevo (Moments, R1).
struct ElegirRolloCamara: View {
    typealias R = CamaraReglas
    /// El rollo abierto en la cámara (lleva la palomita).
    let abierto: UUID
    /// nil = «Rollo nuevo».
    let elegir: (UUID?) -> Void
    @Environment(\.dismiss) private var cerrar
    @ObservedObject private var rollos = RollosCamara.shared
    @State private var porBorrar: R.Rollo?
    @State private var recopilando = false

    var body: some View {
        let lista = R.paraSeguir(rollos.rollos)
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Tus rollos").font(EstiloCamara.serif(34)).foregroundStyle(EstiloCamara.tinta)
                Text("SOLO EN ESTE TELÉFONO").font(EstiloCamara.mono(12)).foregroundStyle(EstiloCamara.gris)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 22).padding(.top, 22).padding(.bottom, 12)

            HStack(spacing: 10) {
                BotonPrincipalCamara(titulo: "Rollo nuevo", icono: "plus") { elegir(nil); cerrar() }
                BotonPrincipalCamara(titulo: "Recopilado", icono: "film.stack") { recopilando = true }
            }
            .padding(.horizontal, 18).padding(.bottom, 10)

            if lista.isEmpty {
                Spacer()
                Text("Todavía no hay rollos anteriores.\nLo que grabes queda en este rollo.")
                    .font(EstiloCamara.texto(15)).multilineTextAlignment(.center).foregroundStyle(EstiloCamara.gris)
                    .padding(.horizontal, 30)
                Spacer()
            } else {
                Text("SEGUIR UN ROLLO ANTERIOR").font(EstiloCamara.mono(11)).foregroundStyle(EstiloCamara.gris)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 22).padding(.top, 4)
                List {
                    ForEach(lista) { r in
                        Button { elegir(r.id); cerrar() } label: { FilaRolloCamara(rollo: r, abierto: r.id == abierto) }
                            .buttonStyle(.plain)
                            .listRowBackground(Color.clear)
                            .listRowSeparator(.hidden)
                            .listRowInsets(EdgeInsets(top: 6, leading: 18, bottom: 6, trailing: 18))
                            .swipeActions { Button("Borrar", role: .destructive) { porBorrar = r } }
                            .contextMenu { Button("Borrar rollo", systemImage: "trash", role: .destructive) { porBorrar = r } }
                    }
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
            }
        }
        .background(EstiloCamara.negro.ignoresSafeArea())
        .fullScreenCover(isPresented: $recopilando) { RecopiladoVista() }
        .confirmationDialog(porBorrar.map { "¿Borrar el " + R.nombre($0) + "?" } ?? "", isPresented: Binding(get: { porBorrar != nil }, set: { if !$0 { porBorrar = nil } }), titleVisibility: .visible) {
            Button("Borrar rollo", role: .destructive) {
                if let r = porBorrar {
                    rollos.borrar(r.id)
                    if r.id == abierto { elegir(nil) }   // se borró el abierto: la cámara sigue con uno nuevo
                }
                porBorrar = nil
            }
            Button("Cancelar", role: .cancel) { porBorrar = nil }
        } message: { Text("Se borran sus tomas de la app. Lo que está en tu carrete no se toca.") }
    }
}

struct FilaRolloCamara: View {
    typealias R = CamaraReglas
    let rollo: R.Rollo
    var abierto = false

    var body: some View {
        HStack(spacing: 14) {
            Group {
                if let t = rollo.tomas.first { MiniaturaToma(rollo: rollo, toma: t) }
                else { Image(systemName: "film").font(.system(size: 22)).foregroundStyle(EstiloCamara.gris) }
            }
            .frame(width: 58, height: 78)
            .background(EstiloCamara.negro)
            .clipShape(RoundedRectangle(cornerRadius: 10))
            VStack(alignment: .leading, spacing: 4) {
                Text(R.nombre(rollo)).font(EstiloCamara.serif(28)).foregroundStyle(EstiloCamara.tinta)
                Text(R.sello(numero: rollo.numero, fecha: rollo.creado).replacingOccurrences(of: "ROLLO " + R.dos(rollo.numero) + " · ", with: "")
                     + " · " + R.cuantas(rollo.tomas.count).uppercased())
                    .font(EstiloCamara.mono(12)).foregroundStyle(EstiloCamara.gris)
            }
            Spacer()
            Image(systemName: abierto ? "checkmark.circle.fill" : "chevron.right").foregroundStyle(abierto ? EstiloCamara.ambar : EstiloCamara.gris)
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 20).fill(EstiloCamara.cuerpo))
        .overlay(RoundedRectangle(cornerRadius: 20).stroke(EstiloCamara.raya))
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(abierto ? .isSelected : [])
    }
}

/// La miniatura de una toma (con su recorte, en un video).
struct MiniaturaToma: View {
    let rollo: CamaraReglas.Rollo
    let toma: CamaraReglas.Toma
    @State private var img: UIImage?

    var body: some View {
        ZStack {
            EstiloCamara.negro
            if let img { Image(uiImage: img).resizable().scaledToFill() }
        }
        .clipped()
        .task(id: toma.id.uuidString + "\(Int(toma.inicio * 10))" + (toma.neutro == true ? "\(rollo.look)\(String(describing: rollo.retoque))" : "")) { img = await RollosCamara.shared.miniatura(rollo, toma) }
    }
}

// MARK: - El rollo: visor, tira y recorte

struct RolloCamaraVista: View {
    typealias R = CamaraReglas
    let id: UUID
    /// «Cámara» vuelve a la cámara en vivo (la de abajo, con este mismo rollo abierto).
    let camara: () -> Void
    let cerrarRollo: () -> Void
    @ObservedObject private var rollos = RollosCamara.shared
    @State private var elegida: UUID?
    @State private var seleccion: [PhotosPickerItem] = []
    @State private var borrarToma = false
    @Environment(\.dismiss) private var volver

    private var rollo: R.Rollo? { rollos.rollo(id) }
    private var toma: R.Toma? {
        guard let r = rollo else { return nil }
        return r.tomas.first { $0.id == elegida } ?? r.tomas.first
    }

    var body: some View {
        GeometryReader { g in
            let horizontal = g.size.width > g.size.height
            Group {
                if horizontal {
                    HStack(spacing: 14) {
                        visor.frame(maxWidth: g.size.width * 0.42)
                        VStack(spacing: 12) { Spacer(minLength: 0); recorte; tira; cerrar }
                    }
                } else {
                    VStack(spacing: 12) { visor; recorte; tira; cerrar }
                }
            }
            .padding(.horizontal, 16).padding(.bottom, 10)
        }
        .background(EstiloCamara.negro.ignoresSafeArea())
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) {
                Text(rollo.map { R.nombre($0).uppercased() + " · " + R.dos($0.tomas.count) } ?? "")
                    .font(EstiloCamara.mono(15)).foregroundStyle(EstiloCamara.tinta)
            }
        }
        .toolbarBackground(EstiloCamara.negro, for: .navigationBar)
        .toolbarColorScheme(.dark, for: .navigationBar)
        .onChange(of: seleccion) { _, nuevos in
            guard !nuevos.isEmpty else { return }
            let items = nuevos
            seleccion = []
            Task { await rollos.importar(items, a: id) }
        }
        .confirmationDialog("¿Borrar esta toma del rollo?", isPresented: $borrarToma, titleVisibility: .visible) {
            Button("Borrar toma", role: .destructive) {
                if let t = toma { rollos.borrarToma(id, t.id); elegida = nil }
            }
            Button("Cancelar", role: .cancel) {}
        } message: { Text("En tu carrete sigue igual.") }
        .onAppear { if rollo == nil { volver() } }
    }

    // El visor: la toma elegida (un video corre en su recorte, en silencio).
    private var visor: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 26).fill(EstiloCamara.cuerpo)
            if let r = rollo, let t = toma {
                VisorToma(rollo: r, toma: t).clipShape(RoundedRectangle(cornerRadius: 20)).padding(8)
            } else {
                VStack(spacing: 14) {
                    Image(systemName: "photo.on.rectangle.angled").font(.system(size: 40)).foregroundStyle(EstiloCamara.gris)
                    Text("Graba con la cámara o trae fotos y videos de tu carrete").font(EstiloCamara.texto(15))
                        .multilineTextAlignment(.center).foregroundStyle(EstiloCamara.gris).padding(.horizontal, 20)
                    HStack(spacing: 12) {
                        Button { camara() } label: {
                            Label("Cámara", systemImage: "camera.fill").font(EstiloCamara.texto(16, .bold)).foregroundStyle(EstiloCamara.negro)
                                .padding(.horizontal, 22).padding(.vertical, 14).background(Capsule().fill(EstiloCamara.ambar))
                        }
                        .buttonStyle(.plain)
                        PhotosPicker(selection: $seleccion, maxSelectionCount: nil, selectionBehavior: .ordered, matching: .any(of: [.images, .videos])) {
                            Text("Importar").font(EstiloCamara.texto(16, .bold)).foregroundStyle(EstiloCamara.tinta)
                                .padding(.horizontal, 22).padding(.vertical, 14).background(Capsule().fill(EstiloCamara.boton))
                        }
                    }
                }
            }
            if let t = rollos.importando {
                Text(t).font(EstiloCamara.texto(14, .semibold)).foregroundStyle(EstiloCamara.tinta)
                    .padding(.horizontal, 16).padding(.vertical, 10).background(Capsule().fill(.black.opacity(0.75)))
            }
        }
        .frame(maxHeight: .infinity)
    }

    // El recorte de la toma elegida (o lo que dura una foto) y borrar la toma.
    @ViewBuilder private var recorte: some View {
        if let t = toma {
            HStack(spacing: 12) {
                if t.tipo == .video {
                    BarraRecorteCamara(duracion: t.duracion, inicio: t.inicio, fin: t.fin) { i, f in
                        rollos.cambiar(id) { r in
                            if let k = r.tomas.firstIndex(where: { $0.id == t.id }) { r.tomas[k] = R.recortar(r.tomas[k], inicio: i, fin: f) }
                        }
                    }
                } else {
                    Text("FOTO · " + R.segundos(R.duracionFoto).uppercased() + " · ACERCAMIENTO SUAVE")
                        .font(EstiloCamara.mono(12)).foregroundStyle(EstiloCamara.gris)
                        .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
                }
                // El original tal como salió de la cámara (el RAW o el ProRes, si se tomó así). Un Moment sale con su video.
                if let r = rollo, t.momento != true {
                    ShareLink(item: RollosCamara.archivo(r, t.raw ?? t.archivo)) {
                        Image(systemName: "square.and.arrow.up").font(.system(size: 17, weight: .semibold)).frame(width: 48, height: 48)
                            .background(RoundedRectangle(cornerRadius: 14).fill(EstiloCamara.boton))
                    }
                    .buttonStyle(.plain).foregroundStyle(EstiloCamara.tinta)
                    .accessibilityLabel(t.raw == nil ? "Compartir el original" : "Compartir el RAW")
                }
                Button { borrarToma = true } label: {
                    Image(systemName: "trash").font(.system(size: 17, weight: .semibold)).frame(width: 48, height: 48)
                        .background(RoundedRectangle(cornerRadius: 14).fill(EstiloCamara.boton))
                }
                .buttonStyle(.plain).foregroundStyle(EstiloCamara.tinta)
                .accessibilityLabel("Borrar esta toma")
            }
        }
    }

    // La tira del rollo: Cámara · Importar · las tomas (se reordenan arrastrando una sobre otra).
    private var tira: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                Button { camara() } label: {
                    VStack(spacing: 4) {
                        Image(systemName: "camera.fill").font(.system(size: 20, weight: .bold))
                        Text("Cámara").font(EstiloCamara.texto(12, .semibold))
                    }
                    .foregroundStyle(EstiloCamara.negro)
                    .frame(width: 76, height: 96)
                    .background(RoundedRectangle(cornerRadius: 14).fill(EstiloCamara.ambar))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Abrir la cámara: foto, video o Moment")
                PhotosPicker(selection: $seleccion, maxSelectionCount: nil, selectionBehavior: .ordered, matching: .any(of: [.images, .videos])) {
                    VStack(spacing: 4) {
                        Image(systemName: "plus").font(.system(size: 20, weight: .bold))
                        Text("Importar").font(EstiloCamara.texto(12, .semibold))
                    }
                    .foregroundStyle(EstiloCamara.tinta)
                    .frame(width: 76, height: 96)
                    .background(RoundedRectangle(cornerRadius: 14).fill(EstiloCamara.boton))
                }
                .accessibilityLabel("Importar fotos y videos del carrete")
                if let r = rollo {
                    ForEach(r.tomas) { t in
                        CuadroTira(rollo: r, toma: t, elegida: t.id == toma?.id)
                            .onTapGesture { elegida = t.id }
                            .draggable(t.id.uuidString) { MiniaturaToma(rollo: r, toma: t).frame(width: 72, height: 96).clipShape(RoundedRectangle(cornerRadius: 12)) }
                            .dropDestination(for: String.self) { ids, _ in
                                guard let s = ids.first, let desde = r.tomas.firstIndex(where: { $0.id.uuidString == s }),
                                      let hacia = r.tomas.firstIndex(where: { $0.id == t.id }) else { return false }
                                rollos.cambiar(id) { $0.tomas = R.mover($0.tomas, desde: desde, hacia: hacia) }
                                return true
                            }
                    }
                }
            }
            .padding(.vertical, 4)
        }
        .frame(height: 104)
    }

    private var cerrar: some View {
        BotonPrincipalCamara(titulo: "Cerrar rollo", icono: "film.stack", activo: !(rollo?.tomas.isEmpty ?? true)) { cerrarRollo() }
    }
}

/// Una toma en la tira: su miniatura, F (foto), V (video) o M (Moment) y lo que dura en el video.
struct CuadroTira: View {
    typealias R = CamaraReglas
    let rollo: R.Rollo
    let toma: R.Toma
    let elegida: Bool

    var body: some View {
        ZStack(alignment: .topLeading) {
            MiniaturaToma(rollo: rollo, toma: toma)
            Text(toma.tipo == .foto ? "F" : toma.momento == true ? "M" : "V").font(EstiloCamara.mono(11)).foregroundStyle(EstiloCamara.ambar)
                .frame(width: 20, height: 20).background(Circle().fill(.black.opacity(0.8))).padding(5)
            VStack {
                Spacer()
                Text(R.segundos(R.duracionUtil(toma))).font(EstiloCamara.mono(11)).foregroundStyle(EstiloCamara.tinta)
                    .frame(maxWidth: .infinity).padding(.vertical, 3).background(.black.opacity(0.65))
            }
        }
        .frame(width: 72, height: 96)
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(elegida ? EstiloCamara.ambar : EstiloCamara.raya, lineWidth: elegida ? 3 : 1))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel((toma.tipo == .foto ? "Foto, " : toma.momento == true ? "Moment, " : "Video, ") + R.segundos(R.duracionUtil(toma)))
        .accessibilityAddTraits(elegida ? [.isButton, .isSelected] : .isButton)
    }
}

/// Las dos manijas de inicio y fin de una toma de video. Se guarda al soltar.
struct BarraRecorteCamara: View {
    typealias R = CamaraReglas
    let duracion: Double
    let inicio: Double
    let fin: Double
    let cambio: (Double, Double) -> Void
    @State private var vivo: (Double, Double)?

    var body: some View {
        let (i, f) = vivo ?? (inicio, fin)
        VStack(alignment: .leading, spacing: 6) {
            Text("RECORTE · " + R.segundos(i).uppercased() + " A " + R.segundos(f).uppercased() + " · DURA " + R.segundos(f - i).uppercased())
                .font(EstiloCamara.mono(11)).foregroundStyle(EstiloCamara.gris)
            GeometryReader { g in
                let w = max(1, g.size.width)
                let d = max(0.01, duracion)
                let x0 = CGFloat(i / d) * w, x1 = CGFloat(f / d) * w
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 10).fill(EstiloCamara.boton)
                    RoundedRectangle(cornerRadius: 8).fill(EstiloCamara.ambar.opacity(0.28))
                        .overlay(RoundedRectangle(cornerRadius: 8).stroke(EstiloCamara.ambar, lineWidth: 2))
                        .frame(width: max(4, x1 - x0)).offset(x: x0)
                    manija.offset(x: x0 - 11)
                        .gesture(DragGesture(minimumDistance: 0, coordinateSpace: .named("barra")).onChanged { v in
                            vivo = (max(0, min(Double(v.location.x / w) * d, f - R.recorteMinimo)), f)
                        }.onEnded { _ in soltar() })
                        .accessibilityLabel("Inicio")
                    manija.offset(x: x1 - 11)
                        .gesture(DragGesture(minimumDistance: 0, coordinateSpace: .named("barra")).onChanged { v in
                            vivo = (i, min(d, max(Double(v.location.x / w) * d, i + R.recorteMinimo)))
                        }.onEnded { _ in soltar() })
                        .accessibilityLabel("Fin")
                }
                .coordinateSpace(name: "barra")
            }
            .frame(height: 44)
        }
    }

    private var manija: some View {
        RoundedRectangle(cornerRadius: 6).fill(EstiloCamara.crema).frame(width: 22, height: 44)
            .overlay(Capsule().fill(EstiloCamara.negro.opacity(0.5)).frame(width: 3, height: 18))
            .contentShape(Rectangle().inset(by: -12))
    }

    private func soltar() {
        if let v = vivo { cambio(v.0, v.1) }
        vivo = nil
    }
}

/// El visor de la toma elegida: la foto, o el video corriendo en su recorte, sin sonido.
struct VisorToma: View {
    let rollo: CamaraReglas.Rollo
    let toma: CamaraReglas.Toma
    @StateObject private var rep = ReproductorCamara()
    @State private var foto: UIImage?

    var body: some View {
        ZStack {
            EstiloCamara.negro
            if toma.tipo == .video {
                CapaVideo(player: rep.player, llenar: false)
            } else if let foto {
                Image(uiImage: foto).resizable().scaledToFit()
            }
        }
        .task(id: "\(toma.id)-\(toma.inicio)-\(toma.fin)-\(toma.neutro == true ? "\(rollo.look)-\(String(describing: rollo.retoque))" : "")") {
            let u = RollosCamara.archivo(rollo, toma.archivo)
            if toma.tipo == .video {
                let item = AVPlayerItem(url: u)
                // Un Moment guardado sin color encima se ve con el look del rollo, como saldrá en el video.
                if let p = ReveladoCamara.plan(rollo, toma) { item.videoComposition = await ReveladoCamara.video(item.asset, p) }
                if Task.isCancelled { return }
                rep.poner(item, desde: toma.inicio, hasta: toma.fin, mudo: true)
                rep.play()
            } else {
                rep.pause()
                foto = await Task.detached(priority: .userInitiated) { CamaraImagen.reducida(u, lado: 1600).map { UIImage(cgImage: $0) } }.value
            }
        }
        .onDisappear { rep.pause() }
    }
}

// MARK: - Reproductor

/// Un AVPlayer con vuelta al inicio (una toma en su recorte, o el video entero en la edición) y el tiempo para la pantalla.
/// `cuadroListo` dice si el video que se puso ya tiene su primer cuadro en la capa (Moments v3, T1): cambiar de video deja la
/// capa en negro un instante, y la revisión del Moment tapa ese instante con el cuadro quieto hasta que esto sea true.
final class ReproductorCamara: ObservableObject {
    let player = AVPlayer()
    @Published private(set) var tiempo: Double = 0
    @Published private(set) var sonando = false
    @Published private(set) var cuadroListo = false
    /// Al llegar al final (la edición lo usa para terminar de grabar la voz).
    var alTerminar: (() -> Void)?
    private var desde: Double = 0
    private var limite: Any?
    private var periodico: Any?
    private var finItem: NSObjectProtocol?
    private var estadoItem: NSKeyValueObservation?
    /// Lo último que dijo la capa (CapaVideo con alCambiarListo) y si, desde que se puso el video, ya la vio sin cuadro (así
    /// un «listo» que llega tarde del video anterior no cuenta).
    private var capaConCuadro = false
    private var capaSinCuadro = false

    init() {
        player.actionAtItemEnd = .pause
        periodico = player.addPeriodicTimeObserver(forInterval: CMTime(value: 1, timescale: 15), queue: .main) { [weak self] t in
            guard let self else { return }
            self.tiempo = t.seconds
            self.sonando = self.player.rate != 0
            // Por si la capa no avisa: si el video ya corre un rato desde donde se puso, ya se está viendo.
            if !self.cuadroListo, self.player.rate != 0, self.player.currentItem?.status == .readyToPlay, t.seconds > self.desde + 0.15 {
                self.cuadroListo = true
            }
        }
    }

    deinit {
        if let periodico { player.removeTimeObserver(periodico) }
        if let limite { player.removeTimeObserver(limite) }
        if let finItem { NotificationCenter.default.removeObserver(finItem) }
        estadoItem?.invalidate()
    }

    /// La capa de video avisa si ya tiene un cuadro para mostrar (AVPlayerLayer.isReadyForDisplay), en el hilo principal.
    func capaLista(_ lista: Bool) {
        capaConCuadro = lista
        if !lista { capaSinCuadro = true }
        revisarListo()
    }

    private func revisarListo() {
        guard !cuadroListo, capaConCuadro, capaSinCuadro, player.currentItem?.status == .readyToPlay else { return }
        cuadroListo = true
    }

    var mudo: Bool {
        get { player.isMuted }
        set { player.isMuted = newValue }
    }

    func poner(_ item: AVPlayerItem, desde: Double = 0, hasta: Double? = nil, mudo: Bool) {
        if let limite { player.removeTimeObserver(limite); self.limite = nil }
        if let finItem { NotificationCenter.default.removeObserver(finItem); self.finItem = nil }
        self.desde = desde
        cuadroListo = false
        capaSinCuadro = false
        estadoItem?.invalidate()
        estadoItem = item.observe(\.status, options: [.new]) { [weak self] _, _ in
            DispatchQueue.main.async { self?.revisarListo() }
        }
        player.replaceCurrentItem(with: item)
        player.isMuted = mudo
        player.seek(to: CMTime(seconds: desde, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
        if let hasta {
            limite = player.addBoundaryTimeObserver(forTimes: [NSValue(time: CMTime(seconds: hasta, preferredTimescale: 600))], queue: .main) { [weak self] in
                self?.alFinal()
            }
        }
        finItem = NotificationCenter.default.addObserver(forName: .AVPlayerItemDidPlayToEndTime, object: item, queue: .main) { [weak self] _ in
            self?.alFinal()
        }
    }

    private func alFinal() {
        if let f = alTerminar { alTerminar = nil; f(); pause(); irA(desde); return }
        irA(desde)
        player.play()
    }

    func play() { player.play(); sonando = true }
    func pause() { player.pause(); sonando = false }
    func alternar() { sonando ? pause() : play() }
    func irA(_ s: Double) { player.seek(to: CMTime(seconds: s, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero) }
}

/// La capa de video del AVPlayer para SwiftUI. Con `alCambiarListo`, avisa (en el hilo principal) cada vez que la capa tiene
/// o deja de tener un cuadro para mostrar (ReproductorCamara.capaLista).
struct CapaVideo: UIViewRepresentable {
    let player: AVPlayer
    var llenar = false
    var alCambiarListo: ((Bool) -> Void)? = nil

    final class Vista: UIView {
        override class var layerClass: AnyClass { AVPlayerLayer.self }
        var capa: AVPlayerLayer { layer as! AVPlayerLayer }
        var listo: NSKeyValueObservation?
        deinit { listo?.invalidate() }
    }

    func makeUIView(context: Context) -> Vista {
        let v = Vista()
        v.backgroundColor = .black
        v.capa.player = player
        v.capa.videoGravity = llenar ? .resizeAspectFill : .resizeAspect
        if let avisar = alCambiarListo {
            v.listo = v.capa.observe(\.isReadyForDisplay, options: [.initial, .new]) { capa, _ in
                let l = capa.isReadyForDisplay
                DispatchQueue.main.async { avisar(l) }
            }
        }
        return v
    }

    func updateUIView(_ v: Vista, context: Context) {
        if v.capa.player !== player { v.capa.player = player }
    }
}
