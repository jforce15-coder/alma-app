import PDFKit
import PhotosUI
import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// LA CARPETA DEL GRUPO (T18; elección de Juan, 16-dic-2026). Lo que el grupo sube, ya clasificado por la Ventanilla (con
/// Ordenar, dentro de Alma) y con las reglas de ClubsCarpetaReglas (las prueba Pruebas/ClubsCarpeta):
///   · En la pantalla del grupo, detrás de cada persona, un abanico con las últimas 3 cosas que subió (miniatura si es foto,
///     iconito si es archivo) y su número (ClubsAbanico, en ClubsOrbitasVista). Tocarlo abre la carpeta ya filtrada a esa persona.
///   · El botón Carpeta, al lado de la Cámara (ClubsGrabarBarra), abre la carpeta en la vista B (lista, de fábrica): la fila
///     «Todos» + caras, las Fotos del grupo (el collage), y Archivos o Fotos compartidas con categoría y fecha.
///   · La carpeta «Todos» (o «Ver en círculos», arriba) pasa a la vista A: cada persona con su abanico; tocar una vuelve a B
///     filtrada a lo suyo.
///   · Va encima del grupo y DENTRO de él (ClubsHojaCarpeta trae su propia ClubsPrivado; nunca una .sheet).
///   · Se mira sin sacar: las fotos y las páginas de un PDF se ven como imagen (sin texto para seleccionar, sin compartir).
struct ClubsHojaCarpeta: View {
    @ObservedObject var estado: ClubsGrupoEstado
    @Environment(\.accessibilityReduceMotion) private var quieto

    var body: some View {
        ZStack {
            if estado.carpetaAbierta {
                ClubsPrivado(alCapturar: { [estado] in estado.capturaron() }) {
                    ClubsCarpetaVista(estado: estado)
                }
                .transition(quieto ? .opacity : .move(edge: .bottom))
            }
        }
        .animation(quieto ? nil : .spring(response: 0.36, dampingFraction: 0.86), value: estado.carpetaAbierta)
    }
}

struct ClubsCarpetaVista: View {
    typealias R = ClubsCarpetaReglas
    @ObservedObject var estado: ClubsGrupoEstado
    @Environment(\.colorScheme) private var esquema
    @Environment(\.accessibilityReduceMotion) private var quieto
    @State private var viendo: ClubsPieza?
    @State private var carrete = false
    @State private var elegida: PhotosPickerItem?
    @State private var documentos = false

    var body: some View {
        let oscuro = esquema == .dark
        let fondo = ClubsTema.fondo(oscuro)
        let t = Tema.tintas(sobre: fondo)
        VStack(spacing: 0) {
            cabecera(t: t)
            if estado.vistaCarpeta == .lista {
                lista(t: t, fondo: fondo, oscuro: oscuro)
            } else {
                visual(t: t, fondo: fondo, oscuro: oscuro)
            }
            if let a = estado.aviso {
                Text(a)
                    .font(Tema.letra(TemaReglas.nota))
                    .foregroundStyle(t.suave)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 8)
            }
        }
        .background(Tema.color(fondo).ignoresSafeArea())
        .overlay {
            if let p = viendo {
                ClubsVerPieza(pieza: p, persona: persona(p.de), personas: estado.grupo.personas, tintas: t, fondo: fondo,
                              oscuro: oscuro) { viendo = nil }
                    .transition(.opacity)
            }
        }
        .animation(quieto ? nil : .easeOut(duration: 0.2), value: viendo?.id)
        .animation(quieto ? nil : .spring(response: 0.36, dampingFraction: 0.86), value: estado.vistaCarpeta)
        .photosPicker(isPresented: $carrete, selection: $elegida, matching: .images)
        .onChange(of: elegida) { _, item in
            guard let item else { return }
            elegida = nil
            Task { @MainActor in
                if let datos = try? await item.loadTransferable(type: Data.self) {
                    estado.subirFoto(datos, nombre: "Foto.jpg")
                } else {
                    estado.aviso = R.noSeSubio
                }
            }
        }
        .fileImporter(isPresented: $documentos, allowedContentTypes: [.item]) { r in
            guard case .success(let u) = r else { return }
            let abierto = u.startAccessingSecurityScopedResource()
            defer { if abierto { u.stopAccessingSecurityScopedResource() } }
            if let datos = try? Data(contentsOf: u) {
                estado.subirArchivo(datos, nombre: u.lastPathComponent)
            } else {
                estado.aviso = R.noSeSubio
            }
        }
    }

    private func persona(_ id: String) -> ClubsPersona? { estado.grupo.personas.first { $0.id == id } }

    // MARK: - Arriba: volver, el título, cambiar de vista y subir

    private func cabecera(t: Tema.Tintas) -> some View {
        HStack(spacing: 10) {
            Button { estado.cerrarCarpeta() } label: {
                Text("‹ Grupo")
                    .font(Tema.letra(TemaReglas.nota, .seminegrita))
                    .foregroundStyle(t.suave)
                    .frame(minHeight: 44)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Volver al grupo")
            Text("Carpeta")
                .font(Tema.letra(TemaReglas.subtitulo, .seminegrita))
                .foregroundStyle(t.principal)
            Spacer(minLength: 4)
            Button { estado.vistaCarpeta = R.otra(estado.vistaCarpeta) } label: {
                Text(R.botonVista(estado.vistaCarpeta))
                    .font(Tema.letra(TemaReglas.nota, .seminegrita))
                    .foregroundStyle(t.principal)
                    .padding(.horizontal, 10)
                    .frame(height: 32)
                    .overlay(Capsule().stroke(t.suave.opacity(0.4), lineWidth: 1))
            }
            .buttonStyle(.plain)
            Menu {
                Button { carrete = true } label: { Label("Una foto del carrete", systemImage: "photo") }
                Button { documentos = true } label: { Label("Un archivo", systemImage: "doc") }
            } label: {
                Image(systemName: estado.subiendo ? "arrow.up.circle.fill" : "plus")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Tema.color(TemaReglas.blanco))
                    .frame(width: 32, height: 32)
                    .background(Circle().fill(Tema.color(TemaReglas.coral)))
                    .frame(width: 44, height: 44)
            }
            .disabled(estado.subiendo)
            .accessibilityLabel("Subir a la carpeta")
        }
        .padding(.horizontal, 20)
        .padding(.top, 8)
    }

    // MARK: - Vista B: la lista (de fábrica)

    private func lista(t: Tema.Tintas, fondo: UInt32, oscuro: Bool) -> some View {
        let f = estado.filtroCarpeta
        let ahora = Date()
        let fotos = R.collage(estado.piezas, f, ahora: ahora)
        let lo = R.compartido(estado.piezas, f, ahora: ahora)
        return ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                filaCaras(t: t, fondo: fondo, oscuro: oscuro)
                if !fotos.isEmpty {
                    titulo("Fotos del grupo · \(fotos.count)", t: t)
                    cuadricula(fotos, t: t, fondo: fondo, oscuro: oscuro)
                }
                secciones(t: t, ahora: ahora)
                filtros(t: t, ahora: ahora)
                if lo.isEmpty {
                    Text("Aquí todavía no hay nada.")
                        .font(Tema.letra(TemaReglas.cuerpo))
                        .foregroundStyle(t.suave)
                        .padding(.horizontal, 20)
                } else if f.seccion == .fotos {
                    cuadricula(lo, t: t, fondo: fondo, oscuro: oscuro)
                } else {
                    VStack(spacing: 8) {
                        ForEach(lo) { p in fila(p, t: t, fondo: fondo, oscuro: oscuro) }
                    }
                    .padding(.horizontal, 20)
                }
            }
            .padding(.vertical, 12)
        }
    }

    private func titulo(_ s: String, t: Tema.Tintas) -> some View {
        Text(s.uppercased())
            .font(Tema.letra(TemaReglas.etiqueta, .seminegrita))
            .foregroundStyle(t.suave)
            .padding(.horizontal, 20)
    }

    /// La carpeta «Todos» primero (lleva a la vista A, Juan) y luego quien subió algo; tocar una cara filtra a lo suyo.
    private func filaCaras(t: Tema.Tintas, fondo: UInt32, oscuro: Bool) -> some View {
        let sel = estado.filtroCarpeta.persona
        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(alignment: .top, spacing: 14) {
                Button {
                    estado.filtroCarpeta.persona = nil
                    estado.filtroCarpeta.categoria = nil
                    estado.vistaCarpeta = .visual
                } label: {
                    VStack(spacing: 4) {
                        Image(systemName: "folder.fill")
                            .font(.system(size: 22))
                            .foregroundStyle(Tema.color(TemaReglas.coral))
                            .frame(width: 52, height: 52)
                            .background(Circle().fill(Tema.color(ClubsTema.tarjeta(fondo, oscuro: oscuro))))
                            .overlay(Circle().stroke(sel == nil ? t.principal : t.suave.opacity(0.3), lineWidth: sel == nil ? 2 : 1))
                        Text("Todos")
                            .font(Tema.letra(TemaReglas.etiqueta, .seminegrita))
                            .foregroundStyle(t.principal)
                    }
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Todos: verlo en círculos")
                ForEach(R.quienes(estado.piezas), id: \.self) { id in
                    if let p = persona(id) { cara(p, elegida: sel == id, t: t) }
                }
            }
            .padding(.horizontal, 20)
        }
    }

    private func cara(_ p: ClubsPersona, elegida: Bool, t: Tema.Tintas) -> some View {
        Button {
            estado.filtroCarpeta.persona = elegida ? nil : p.id
            estado.filtroCarpeta.categoria = nil
        } label: {
            VStack(spacing: 4) {
                ClubsCaraVista(persona: p, tam: 52)
                    .overlay(Circle().stroke(elegida ? t.principal : t.suave.opacity(0.3), lineWidth: elegida ? 2 : 1))
                    .overlay(alignment: .topTrailing) { numero(R.cuenta(estado.piezas, de: p.id)) }
                Text(p.nombre)
                    .font(Tema.letra(TemaReglas.etiqueta, .seminegrita))
                    .foregroundStyle(elegida ? t.principal : t.suave)
                    .lineLimit(1)
            }
            .frame(width: 60)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Lo que subió \(p.nombre)")
    }

    @ViewBuilder private func numero(_ n: Int?) -> some View {
        if let n {
            Text("\(n)")
                .font(Tema.letra(TemaReglas.etiqueta, .negrita))
                .foregroundStyle(Tema.color(TemaReglas.blanco))
                .padding(.horizontal, 5)
                .frame(minWidth: 18, minHeight: 18)
                .background(Capsule().fill(Tema.color(TemaReglas.coralLetra)))
        }
    }

    /// Archivos · n y Fotos compartidas · n.
    private func secciones(t: Tema.Tintas, ahora: Date) -> some View {
        HStack(spacing: 8) {
            ForEach(R.Seccion.allCases, id: \.self) { s in
                let si = estado.filtroCarpeta.seccion == s
                let n = R.cuantas(estado.piezas, s, estado.filtroCarpeta, ahora: ahora)
                Button {
                    estado.filtroCarpeta.seccion = s
                    estado.filtroCarpeta.categoria = nil
                } label: {
                    Text("\(s.nombre) · \(n)")
                        .font(Tema.letra(TemaReglas.nota, .seminegrita))
                        .foregroundStyle(si ? t.principal : t.suave)
                        .padding(.horizontal, 12)
                        .frame(height: 34)
                        .background(Capsule().fill(si ? t.suave.opacity(0.16) : Color.clear))
                        .overlay(Capsule().stroke(t.suave.opacity(si ? 0 : 0.35), lineWidth: 1))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 20)
    }

    /// La categoría (en el orden de Ordenar) y la fecha.
    private func filtros(t: Tema.Tintas, ahora: Date) -> some View {
        let cats = R.categorias(estado.piezas, estado.filtroCarpeta, ahora: ahora)
        let cat = estado.filtroCarpeta.categoria
        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                Menu {
                    ForEach(R.fechas.indices, id: \.self) { i in
                        Button(R.fechas[i].nombre) { estado.filtroCarpeta.dias = R.fechas[i].dias }
                    }
                } label: {
                    Label(R.fechas.first(where: { $0.dias == estado.filtroCarpeta.dias })?.nombre ?? "Todo", systemImage: "calendar")
                        .font(Tema.letra(TemaReglas.nota, .seminegrita))
                        .foregroundStyle(t.principal)
                        .padding(.horizontal, 10)
                        .frame(height: 30)
                        .overlay(Capsule().stroke(t.suave.opacity(0.35), lineWidth: 1))
                }
                chip("Todas", si: cat == nil, t: t) { estado.filtroCarpeta.categoria = nil }
                ForEach(cats) { c in
                    chip("\(c.nombre) · \(c.cuantas)", si: cat == c.clave, t: t) {
                        estado.filtroCarpeta.categoria = cat == c.clave ? nil : c.clave
                    }
                }
            }
            .padding(.horizontal, 20)
        }
    }

    private func chip(_ s: String, si: Bool, t: Tema.Tintas, _ accion: @escaping () -> Void) -> some View {
        Button(action: accion) {
            Text(s)
                .font(Tema.letra(TemaReglas.nota, .seminegrita))
                .foregroundStyle(si ? t.principal : t.suave)
                .padding(.horizontal, 10)
                .frame(height: 30)
                .background(Capsule().fill(si ? t.suave.opacity(0.16) : Color.clear))
                .overlay(Capsule().stroke(t.suave.opacity(si ? 0 : 0.3), lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    private func cuadricula(_ ps: [ClubsPieza], t: Tema.Tintas, fondo: UInt32, oscuro: Bool) -> some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 3), spacing: 6) {
            ForEach(ps) { p in
                Button { viendo = p } label: {
                    ClubsPiezaMini(pieza: p, personas: estado.grupo.personas, tintas: t, fondo: fondo, oscuro: oscuro)
                        .aspectRatio(1, contentMode: .fit)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(p.nombre)
            }
        }
        .padding(.horizontal, 20)
    }

    private func fila(_ p: ClubsPieza, t: Tema.Tintas, fondo: UInt32, oscuro: Bool) -> some View {
        Button { viendo = p } label: {
            HStack(spacing: 12) {
                Image(systemName: R.icono(p))
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(t.principal)
                    .frame(width: 40, height: 40)
                    .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(t.suave.opacity(0.12)))
                VStack(alignment: .leading, spacing: 2) {
                    Text(p.nombre)
                        .font(Tema.letra(TemaReglas.cuerpo, .seminegrita))
                        .foregroundStyle(t.principal)
                        .lineLimit(1)
                    Text("\(p.clase.nombreCategoria) · \(R.tamano(p.bytes)) · \(persona(p.de)?.nombre ?? "Alguien")")
                        .font(Tema.letra(TemaReglas.nota))
                        .foregroundStyle(t.suave)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .padding(10)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Tema.color(ClubsTema.tarjeta(fondo, oscuro: oscuro))))
        }
        .buttonStyle(.plain)
    }

    // MARK: - Vista A: en círculos (cada persona con su abanico)

    private func visual(t: Tema.Tintas, fondo: UInt32, oscuro: Bool) -> some View {
        let ids = R.quienes(estado.piezas)
        return ScrollView {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 3), spacing: 26) {
                ForEach(ids, id: \.self) { id in
                    if let p = persona(id) {
                        Button {
                            estado.filtroCarpeta.persona = p.id
                            estado.filtroCarpeta.categoria = nil
                            estado.vistaCarpeta = .lista
                        } label: {
                            VStack(spacing: 6) {
                                ZStack {
                                    ClubsAbanico(piezas: R.abanico(estado.piezas, de: p.id), tam: 64, personas: estado.grupo.personas,
                                                 tintas: t, fondo: fondo, oscuro: oscuro)
                                    ClubsCaraVista(persona: p, tam: 64)
                                        .overlay(Circle().stroke(Tema.color(fondo), lineWidth: 3))
                                }
                                .frame(height: 104, alignment: .bottom)
                                Text("\(p.nombre) · \(R.cuenta(estado.piezas, de: p.id) ?? 0)")
                                    .font(Tema.letra(TemaReglas.nota, .seminegrita))
                                    .foregroundStyle(t.principal)
                                    .lineLimit(1)
                            }
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Lo que subió \(p.nombre)")
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 20)
        }
    }
}

// MARK: - El abanico detrás de una persona

/// Las últimas cosas que subió una persona, en abanico detrás de su círculo: la más nueva adelante.
struct ClubsAbanico: View {
    typealias R = ClubsCarpetaReglas
    let piezas: [ClubsPieza]
    let tam: CGFloat
    let personas: [ClubsPersona]
    let tintas: Tema.Tintas
    let fondo: UInt32
    let oscuro: Bool

    var body: some View {
        let n = piezas.count
        let lado = tam * 0.6
        ZStack {
            ForEach(Array(piezas.enumerated().reversed()), id: \.element.id) { i, p in
                ClubsPiezaMini(pieza: p, personas: personas, tintas: tintas, fondo: fondo, oscuro: oscuro)
                    .frame(width: lado, height: lado * 1.2)
                    .clipShape(RoundedRectangle(cornerRadius: lado * 0.14, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: lado * 0.14, style: .continuous)
                        .stroke(Tema.color(fondo), lineWidth: 1.5))
                    .shadow(color: .black.opacity(0.12), radius: 2, y: 1)
                    .offset(y: -tam * 0.42)
                    .rotationEffect(.degrees(R.anguloAbanico(i, de: n)), anchor: .center)
            }
        }
        .frame(width: tam, height: tam)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// El abanico de una persona en la pantalla del grupo (detrás de su círculo, en las órbitas): tocar las cartas abre la
/// carpeta ya filtrada a lo que subió.
struct ClubsAbanicoDePersona: View {
    @ObservedObject var estado: ClubsGrupoEstado
    let persona: ClubsPersona
    let tam: CGFloat
    let tintas: Tema.Tintas
    let fondo: UInt32
    @Environment(\.colorScheme) private var esquema

    var body: some View {
        let ps = ClubsCarpetaReglas.abanico(estado.piezas, de: persona.id)
        ZStack {
            ClubsAbanico(piezas: ps, tam: tam, personas: estado.grupo.personas, tintas: tintas, fondo: fondo, oscuro: esquema == .dark)
            if !ps.isEmpty {
                Color.clear
                    .frame(width: tam * 0.8, height: tam * 0.5)
                    .contentShape(Rectangle())
                    .offset(y: -tam * 0.6)
                    .onTapGesture { estado.abrirCarpeta(de: persona.id) }
                    .accessibilityElement()
                    .accessibilityLabel("Lo que subió \(persona.nombre)")
                    .accessibilityAddTraits(.isButton)
            }
        }
        .frame(width: tam, height: tam)
    }
}

// MARK: - Una pieza en chico (miniatura o iconito)

struct ClubsPiezaMini: View {
    typealias R = ClubsCarpetaReglas
    let pieza: ClubsPieza
    let personas: [ClubsPersona]
    let tintas: Tema.Tintas
    let fondo: UInt32
    let oscuro: Bool

    var body: some View {
        GeometryReader { g in
            let lado = min(g.size.width, g.size.height)
            ZStack {
                if let img = ClubsCarpetaImagen.foto(pieza) {
                    Image(uiImage: img).resizable().scaledToFill()
                } else if R.miniatura(pieza) {
                    Rectangle().fill(Tema.color(ClubsCarpetaImagen.colorDibujo(pieza.dibujo, oscuro: oscuro)))
                    if let gente = pieza.gente, !gente.isEmpty {
                        ClubsCaras(personas: gente.compactMap { id in personas.first { $0.id == id } }, tam: max(12, lado * 0.3))
                    } else {
                        Image(systemName: R.icono(pieza))
                            .font(.system(size: max(10, lado * 0.32), weight: .medium))
                            .foregroundStyle(Tema.color(TemaReglas.blanco).opacity(0.9))
                    }
                } else {
                    Rectangle().fill(Tema.color(ClubsTema.tarjeta(fondo, oscuro: oscuro)))
                    Image(systemName: R.icono(pieza))
                        .font(.system(size: max(10, lado * 0.36), weight: .medium))
                        .foregroundStyle(tintas.principal)
                }
            }
            .frame(width: g.size.width, height: g.size.height)
            .clipped()
        }
    }
}

/// Las imágenes de la carpeta: la foto guardada (o su miniatura) y el color de los dibujos del ejemplo.
enum ClubsCarpetaImagen {
    static func foto(_ p: ClubsPieza) -> UIImage? {
        guard p.clase.tipo == .foto, let a = p.archivo else { return nil }
        return UIImage(contentsOfFile: a)
    }

    /// Las páginas de un PDF como imágenes (se miran, no se seleccionan ni se copian); como mucho `maximo`.
    static func paginas(_ p: ClubsPieza, ancho: CGFloat, maximo: Int = 12) -> [UIImage] {
        guard let a = p.archivo, let doc = PDFDocument(url: URL(fileURLWithPath: a)) else { return [] }
        var r: [UIImage] = []
        for i in 0..<min(doc.pageCount, maximo) {
            guard let pag = doc.page(at: i) else { continue }
            let caja = pag.bounds(for: .mediaBox)
            guard caja.width > 0 else { continue }
            let alto = ancho * caja.height / caja.width
            r.append(pag.thumbnail(of: CGSize(width: ancho, height: alto), for: .mediaBox))
        }
        return r
    }

    static func colorDibujo(_ d: String?, oscuro: Bool) -> UInt32 {
        let tabla: [String: UInt32] = [
            "gim": 0x8A7F73, "ring": 0xB5654F, "parque": 0x7E9471, "noche": 0x4B5066, "casa": 0xC49A6C,
            "saco": 0x9C5B4A, "guantes": 0xB54D36, "gimnasio": 0x8C8378, "horario": 0x6F7782, "menu": 0xA8916E,
            "batido": 0xC98E7A, "atardecer": 0xD08A5C, "pesas": 0x5F6368,
        ]
        return tabla[d ?? ""] ?? (oscuro ? 0x55575A : 0xB9B4AD)
    }
}

// MARK: - Mirar una pieza (sin sacarla del grupo)

struct ClubsVerPieza: View {
    typealias R = ClubsCarpetaReglas
    let pieza: ClubsPieza
    let persona: ClubsPersona?
    let personas: [ClubsPersona]
    let tintas: Tema.Tintas
    let fondo: UInt32
    let oscuro: Bool
    let cerrar: () -> Void
    /// Las páginas del PDF, hechas imagen una sola vez al abrir.
    @State private var paginas: [UIImage] = []

    var body: some View {
        GeometryReader { g in
            VStack(spacing: 12) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(pieza.nombre)
                            .font(Tema.letra(TemaReglas.cuerpo, .seminegrita))
                            .foregroundStyle(tintas.principal)
                            .lineLimit(1)
                        Text("\(persona?.nombre ?? "Alguien") · \(pieza.clase.nombreCategoria) · \(R.tamano(pieza.bytes))")
                            .font(Tema.letra(TemaReglas.nota))
                            .foregroundStyle(tintas.suave)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 8)
                    Button(action: cerrar) {
                        Image(systemName: "xmark")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(tintas.principal)
                            .frame(width: 44, height: 44)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Cerrar")
                }
                .padding(.horizontal, 20)
                contenido(ancho: max(1, g.size.width - 40))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .padding(.top, 8)
            .frame(width: g.size.width, height: g.size.height)
            .background(Tema.color(fondo))
            .task(id: pieza.id) {
                guard pieza.clase.tipo == .archivo else { return }
                paginas = ClubsCarpetaImagen.paginas(pieza, ancho: max(1, g.size.width - 40))
            }
        }
    }

    @ViewBuilder private func contenido(ancho: CGFloat) -> some View {
        if let img = ClubsCarpetaImagen.foto(pieza) {
            Image(uiImage: img).resizable().scaledToFit()
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .padding(.horizontal, 20)
        } else if !paginas.isEmpty {
            ScrollView {
                VStack(spacing: 10) {
                    ForEach(paginas.indices, id: \.self) { i in
                        Image(uiImage: paginas[i]).resizable().scaledToFit()
                            .background(Color.white)
                            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                    }
                }
                .padding(.horizontal, 20)
            }
        } else {
            ClubsPiezaMini(pieza: pieza, personas: personas, tintas: tintas, fondo: fondo, oscuro: oscuro)
                .frame(width: min(ancho, 320), height: min(ancho, 320))
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
    }
}
