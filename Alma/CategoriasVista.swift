import Photos
import SwiftUI
import UIKit

/// Ordenar el teléfono › Categorías (Juan, 16-dic-2026, tras el banco pv:1QymtIguV9MaKdAJw0CJxWVbpQ6yluo05: «En la vista de
/// las fotos escogí C, pero también me gustaría que fuese posible con algún toggle cambiarlo a la vista tipo B»). Arriba los
/// filtros Fecha y Categorías (combinados); C · Lista de fábrica (una fila por categoría con 3 miniaturas, su nombre,
/// cuántas y sus fechas) o B · Pilas (montoncitos que se abren con un resorte), y el cambio se recuerda en este iPhone. Al
/// tocar una pieza: su título, su fecha, quién la puso y «Ver de dónde salió» (una foto se ve grande aquí, con sus álbumes y
/// «Abrir Fotos»: iOS no deja abrir una foto exacta en Fotos; un archivo se abre en Archivos). La lógica es
/// CategoriasReglas; lo guardado, CategoriasGuardadas (esta vista nunca escribe el archivo). Sin reloj de animación: solo
/// resortes de SwiftUI, que se pueden interrumpir; con «Reducir movimiento» nada viaja.
struct CategoriasVista: View {
    typealias C = CategoriasReglas
    @ObservedObject private var g = CategoriasGuardadas.shared
    @Environment(\.accessibilityReduceMotion) private var quieto
    @AppStorage(CategoriasReglas.claveVista) private var vistaGuardada = CategoriasReglas.vistaDeFabrica.rawValue
    @State private var filtro = C.Filtro()
    @State private var abierta: String?
    @State private var pieza: C.Pieza?
    @State private var viendoOrigen = false
    @State private var desplegado = true
    /// Cambiar a mano (T3): las preguntas con nombre (Nueva categoría, Renombrar) y el porqué si no se pudo.
    @State private var pidiendoNueva = false
    @State private var renombrando: C.Categoria?
    @State private var nombreEscrito = ""
    @State private var noSePudo: String?

    private var vista: C.Vista { C.vista(vistaGuardada) }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let p = pieza {
                PiezaVista(pieza: p, categoria: categoria(abierta), viendoOrigen: $viendoOrigen,
                           otras: C.visibles(g.estado).filter { $0.id != abierta && !(p.en.contains($0.id)) },
                           mover: { a in mover(p.id, a: a) }) { cerrarPieza() }
            } else if let c = abierta, let cat = categoria(c) {
                cabezaCategoria(cat)
                filtros
                ScrollView { celdas(c) }
                soltarEn(c)
            } else {
                cabeza
                filtros
                ScrollView { inicio }
            }
        }
        .padding(.horizontal, 16)
        .foregroundStyle(Tinta.tinta)
        .safeAreaInset(edge: .bottom) { avisoCambio }
        .alert("Nueva categoría", isPresented: $pidiendoNueva) {
            TextField("Nombre", text: $nombreEscrito)
            Button("Crear") { probar(g.cambiar(.crearVacia(nombre: nombreEscrito))) }
            Button("Cancelar", role: .cancel) {}
        } message: { Text("Después mantén una pieza y suéltala en ella.") }
        .alert("Renombrar", isPresented: Binding(get: { renombrando != nil }, set: { if !$0 { renombrando = nil } })) {
            TextField("Nombre", text: $nombreEscrito)
            Button("Guardar") { if let c = renombrando { probar(g.cambiar(.renombrar(categoria: c.id, nombre: nombreEscrito))) } }
            Button("Cancelar", role: .cancel) {}
        } message: { Text("Su álbum en Fotos también cambia de nombre.") }
        .alert("No se pudo", isPresented: Binding(get: { noSePudo != nil }, set: { if !$0 { noSePudo = nil } })) {
            Button("Bien", role: .cancel) {}
        } message: { Text(noSePudo ?? "") }
        .task(id: g.aviso) {
            // El aviso del cambio se va solo a los 6 s (Deshacer sigue en el menú «…»).
            guard g.aviso != nil else { return }
            try? await Task.sleep(nanoseconds: 6_000_000_000)
            if !Task.isCancelled { g.quitarAviso() }
        }
    }

    private func probar(_ error: String?) { noSePudo = error }

    /// Mover a mano saca la pieza de la categoría abierta (tinta de Juan) y queda «Tú lo moviste».
    private func mover(_ id: String, a: String) {
        guard let de = abierta else { return }
        if let e = g.cambiar(.mover(pieza: id, de: de, a: a)) { noSePudo = e; return }
        animar { pieza = nil; viendoOrigen = false }
    }

    @ViewBuilder private var avisoCambio: some View {
        if let t = g.aviso {
            HStack(spacing: 10) {
                Text(t).font(Tipo.sans(13)).foregroundStyle(Tinta.tinta).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 4)
                if !g.historial.isEmpty && !t.hasPrefix("Deshecho") {
                    Button("Deshacer") { g.deshacer() }
                        .font(Tipo.sans(13, .semibold)).foregroundStyle(Tinta.tinta)
                        .padding(.horizontal, 14).padding(.vertical, 8)
                        .background(Capsule().fill(Tinta.tinta.opacity(0.07)))
                }
            }
            .padding(14)
            .background(RoundedRectangle(cornerRadius: 20).fill(Color.white.opacity(0.95)))
            .padding(.horizontal, 16).padding(.bottom, 8)
            .transition(.opacity)
        }
    }

    /// Mantén una pieza (~0,4 s) y suéltala en otra categoría.
    @ViewBuilder private func soltarEn(_ abierta: String) -> some View {
        let otras = C.visibles(g.estado).filter { $0.id != abierta }
        if !otras.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                Text("Mantén una pieza y suéltala en otra categoría").font(Tipo.sans(11)).foregroundStyle(Tinta.suave)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(otras) { c in
                            Text(c.nombre).font(Tipo.sans(13, .medium)).lineLimit(1)
                                .padding(.horizontal, 12).padding(.vertical, 9)
                                .background(Capsule().fill(Color.white.opacity(0.8)))
                                .overlay(Capsule().stroke(Tinta.tinta.opacity(0.12), style: StrokeStyle(lineWidth: 1, dash: [4, 3])))
                                .dropDestination(for: String.self) { ids, _ in
                                    guard let id = ids.first else { return false }
                                    mover(id, a: c.id)
                                    return true
                                }
                        }
                    }
                }
            }
            .padding(.bottom, 6)
        }
    }

    private func categoria(_ id: String?) -> C.Categoria? {
        guard let id else { return nil }
        return g.estado.categorias.first { $0.id == id }
    }

    private func animar(_ cambio: () -> Void) {
        if quieto { cambio() } else { withAnimation(.spring(response: 0.42, dampingFraction: 0.82), cambio) }
    }

    private func abrir(_ id: String) {
        desplegado = quieto || vista == .lista
        animar { abierta = id }
    }

    private func cerrarPieza() { animar { pieza = nil; viendoOrigen = false } }

    // MARK: - Arriba

    private var cabeza: some View {
        HStack(alignment: .center, spacing: 10) {
            Text("Categorías").font(Tipo.serif(28)).accessibilityAddTraits(.isHeader)
            Text(C.textoPiezas(C.cuantasPiezas(g.estado, filtro, hoy: Date())))
                .font(Tipo.sans(12, .semibold)).monospacedDigit()
                .padding(.horizontal, 10).padding(.vertical, 5)
                .background(Capsule().fill(Tinta.peach.opacity(0.16)))
                .overlay(Capsule().stroke(Tinta.peach.opacity(0.7), lineWidth: 1))
            Spacer()
            Picker("Vista", selection: Binding(get: { vista }, set: { v in animar { vistaGuardada = v.rawValue } })) {
                Image(systemName: "list.bullet").accessibilityLabel("Lista").tag(C.Vista.lista)
                Image(systemName: "square.stack.3d.up").accessibilityLabel("Pilas").tag(C.Vista.pilas)
            }
            .pickerStyle(.segmented)
            .frame(width: 96)
            BotonCirculo(simbolo: "plus", etiqueta: "Nueva categoría") { nombreEscrito = ""; pidiendoNueva = true }
        }
    }

    private func cabezaCategoria(_ c: C.Categoria) -> some View {
        let ps = C.piezas(de: c.id, g.estado, fecha: filtro.fecha, hoy: Date())
        var grupo = C.Grupo(categoria: c)
        grupo.total = ps.count
        grupo.archivos = ps.filter { $0.clase == .archivo }.count
        grupo.fotos = ps.count - grupo.archivos
        return HStack(spacing: 10) {
            BotonCirculo(simbolo: "chevron.left", etiqueta: "Volver a las categorías") { animar { abierta = nil } }
            VStack(alignment: .leading, spacing: 1) {
                Text(c.nombre).font(Tipo.serif(26)).lineLimit(2).accessibilityAddTraits(.isHeader)
                Text(C.textoPiezas(grupo.total) + (grupo.total > 0 ? " · " + C.cuantas(grupo) : ""))
                    .font(Tipo.sans(12)).foregroundStyle(Tinta.suave)
            }
            Spacer()
            Menu {
                Button { nombreEscrito = c.nombre; renombrando = c } label: { Label("Renombrar", systemImage: "pencil") }
                Menu {
                    ForEach(C.visibles(g.estado).filter { $0.id != c.id }) { otra in
                        Button(otra.nombre) {
                            if let e = g.cambiar(.juntar(c.id, en: otra.id)) { noSePudo = e } else { animar { abierta = otra.id } }
                        }
                    }
                } label: { Label("Juntar con…", systemImage: "arrow.triangle.merge") }
                Button { nombreEscrito = ""; pidiendoNueva = true } label: { Label("Nueva categoría", systemImage: "plus") }
                if !g.historial.isEmpty {
                    Button { g.deshacer() } label: { Label("Deshacer", systemImage: "arrow.uturn.backward") }
                }
            } label: {
                Image(systemName: "ellipsis").font(.system(size: 15, weight: .medium)).frame(width: 40, height: 40)
                    .background(Circle().fill(Tinta.tinta.opacity(0.06)))
            }
            .accessibilityLabel("Cambiar esta categoría")
        }
    }

    private var filtros: some View {
        HStack(spacing: 8) {
            Menu {
                Button { filtro.fecha = .todo } label: { etiqueta("Todo", filtro.fecha == .todo) }
                Button { filtro.fecha = .esteMes } label: { etiqueta("Este mes", filtro.fecha == .esteMes) }
                Button { filtro.fecha = .esteAnio } label: { etiqueta("Este año", filtro.fecha == .esteAnio) }
                let anios = C.anios(g.estado)
                if !anios.isEmpty {
                    Section("Elegir un año") {
                        ForEach(anios, id: \.self) { a in
                            Button { filtro.fecha = .anio(a) } label: { etiqueta(String(a), filtro.fecha == .anio(a)) }
                        }
                    }
                }
            } label: { PildoraFiltro(nombre: "Fecha", valor: C.textoFecha(filtro.fecha)) }
            if abierta == nil {
                Menu {
                    Button { filtro.categorias = [] } label: { etiqueta("Todas", filtro.categorias.isEmpty) }
                    ForEach(C.visibles(g.estado)) { c in
                        Button {
                            if filtro.categorias.contains(c.id) { filtro.categorias.remove(c.id) } else { filtro.categorias.insert(c.id) }
                        } label: { etiqueta(c.nombre, filtro.categorias.contains(c.id)) }
                    }
                } label: { PildoraFiltro(nombre: "Categorías", valor: C.textoCategorias(filtro.categorias, g.estado)) }
                .menuActionDismissBehavior(.disabled)
            }
            Spacer(minLength: 0)
        }
    }

    @ViewBuilder private func etiqueta(_ t: String, _ elegido: Bool) -> some View {
        if elegido { Label(t, systemImage: "checkmark") } else { Text(t) }
    }

    // MARK: - Lista (C, de fábrica) y Pilas (B)

    @ViewBuilder private var inicio: some View {
        let grupos = C.grupos(g.estado, filtro, hoy: Date())
        if grupos.isEmpty {
            Text(g.estado.piezas.isEmpty ? "Aún no hay categorías. Toca «Ordenar» en Fotos y Alma las arma sola, con lo que ve en cada foto."
                                         : "Nada con este filtro. Prueba con «Fecha: Todo».")
                .font(Tipo.sans(14)).foregroundStyle(Tinta.suave)
                .frame(maxWidth: .infinity).multilineTextAlignment(.center).padding(.top, 40)
        } else if vista == .lista {
            LazyVStack(spacing: 0) {
                ForEach(grupos) { gr in
                    Button { abrir(gr.id) } label: { FilaCategoria(grupo: gr) }.buttonStyle(.plain)
                    Divider().opacity(0.5)
                }
            }
            .padding(.bottom, 20)
        } else {
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)], spacing: 16) {
                ForEach(grupos) { gr in
                    Button { abrir(gr.id) } label: { PilaCategoria(grupo: gr) }.buttonStyle(.plain)
                }
            }
            .padding(.bottom, 20)
        }
    }

    // MARK: - Una categoría abierta

    @ViewBuilder private func celdas(_ c: String) -> some View {
        let ps = C.piezas(de: c, g.estado, fecha: filtro.fecha, hoy: Date())
        if ps.isEmpty {
            Text("Vacía.").font(Tipo.sans(14)).foregroundStyle(Tinta.suave)
                .frame(maxWidth: .infinity).multilineTextAlignment(.center).padding(.top, 40)
        } else {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 100), spacing: 10)], spacing: 14) {
                ForEach(Array(ps.enumerated()), id: \.element.id) { i, p in
                    Button { animar { pieza = p } } label: { CeldaPieza(pieza: p) }
                        .buttonStyle(.plain)
                        .draggable(p.id) { MiniaturaPieza(pieza: p, lado: 72) }
                        .contextMenu {
                            Menu("Mover a…") {
                                ForEach(C.visibles(g.estado).filter { $0.id != c && !p.en.contains($0.id) }) { otra in
                                    Button(otra.nombre) { mover(p.id, a: otra.id) }
                                }
                            }
                        }
                        // Pilas: el montoncito se abre en abanico con un resorte (solo las primeras; con Reducir movimiento, nada viaja).
                        .rotationEffect(.degrees(desplegado || i >= 12 ? 0 : Double(i % 3 - 1) * 9))
                        .scaleEffect(desplegado || i >= 12 ? 1 : 0.72)
                        .opacity(desplegado || i >= 12 ? 1 : 0)
                }
            }
            .padding(.bottom, 20)
            .onAppear {
                guard !desplegado else { return }
                withAnimation(.spring(response: 0.5, dampingFraction: 0.74)) { desplegado = true }
            }
        }
    }
}

// MARK: - Piezas de la vista

struct PildoraFiltro: View {
    let nombre: String
    let valor: String
    var body: some View {
        HStack(spacing: 4) {
            (Text(nombre + ": ") + Text(valor).fontWeight(.semibold)).font(Tipo.sans(13)).lineLimit(1)
            Image(systemName: "chevron.down").font(.system(size: 10, weight: .semibold))
        }
        .padding(.horizontal, 12).padding(.vertical, 8)
        .background(Capsule().fill(Color.white.opacity(0.7)))
        .overlay(Capsule().stroke(Tinta.tinta.opacity(0.12), lineWidth: 1))
        .foregroundStyle(Tinta.tinta)
    }
}

struct BotonCirculo: View {
    let simbolo: String
    let etiqueta: String
    let accion: () -> Void
    var body: some View {
        Button(action: accion) {
            Image(systemName: simbolo).font(.system(size: 15, weight: .medium)).frame(width: 40, height: 40)
                .background(Circle().fill(Tinta.tinta.opacity(0.06)))
        }
        .buttonStyle(.plain).accessibilityLabel(etiqueta)
    }
}

/// La miniatura de una pieza: la foto (MiniaturasFotos, en el teléfono y sin internet) o el dibujo de un archivo.
struct MiniaturaPieza: View {
    let pieza: CategoriasReglas.Pieza
    var lado: CGFloat = 60
    @State private var imagen: UIImage?

    var body: some View {
        ZStack {
            if pieza.clase == .archivo {
                Color.white
                Image(systemName: "doc.text").font(.system(size: lado * 0.34)).foregroundStyle(Tinta.suave)
            } else {
                Tinta.tinta.opacity(0.06)
                if let i = imagen { Image(uiImage: i).resizable().scaledToFill() }
                if pieza.clase == .video {
                    Image(systemName: "play.fill").font(.system(size: lado * 0.2)).foregroundStyle(Color.white).shadow(radius: 2)
                }
            }
        }
        .frame(width: lado, height: lado)
        .clipShape(RoundedRectangle(cornerRadius: lado * 0.14))
        .overlay(RoundedRectangle(cornerRadius: lado * 0.14).stroke(Tinta.tinta.opacity(0.08), lineWidth: 1))
        .onAppear {
            guard pieza.clase != .archivo, imagen == nil else { return }
            MiniaturasFotos.shared.pedir(pieza.id, lado: lado) { imagen = $0 }
        }
    }
}

/// C · Lista: una fila por categoría.
struct FilaCategoria: View {
    let grupo: CategoriasReglas.Grupo
    typealias C = CategoriasReglas
    var body: some View {
        HStack(spacing: 14) {
            ZStack {
                ForEach(Array(grupo.muestra.enumerated().reversed()), id: \.element.id) { i, p in
                    MiniaturaPieza(pieza: p, lado: 48)
                        .rotationEffect(.degrees(Double(i) * 7 - 7))
                        .offset(x: CGFloat(i) * 7 - 7)
                }
                if grupo.muestra.isEmpty {
                    RoundedRectangle(cornerRadius: 8).stroke(Tinta.tinta.opacity(0.2), style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
                        .frame(width: 48, height: 48)
                }
            }
            .frame(width: 68, height: 60)
            VStack(alignment: .leading, spacing: 3) {
                Text(grupo.categoria.nombre).font(Tipo.sans(15, .semibold)).lineLimit(2)
                Text([C.cuantas(grupo), C.fechas(grupo)].filter { !$0.isEmpty }.joined(separator: " · "))
                    .font(Tipo.sans(12)).foregroundStyle(Tinta.suave).lineLimit(1)
            }
            Spacer(minLength: 6)
            Text("\(grupo.total)").font(Tipo.sans(13, .semibold)).monospacedDigit()
                .padding(.horizontal, 10).padding(.vertical, 4)
                .background(Capsule().fill(Color.white.opacity(0.8)))
        }
        .padding(.vertical, 10)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

/// B · Pilas: un montoncito por categoría.
struct PilaCategoria: View {
    let grupo: CategoriasReglas.Grupo
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ZStack {
                RoundedRectangle(cornerRadius: 22).fill(Color.white.opacity(0.75))
                ForEach(Array(grupo.muestra.enumerated().reversed()), id: \.element.id) { i, p in
                    MiniaturaPieza(pieza: p, lado: 74)
                        .rotationEffect(.degrees(Double(i) * 8 - 8))
                        .offset(x: CGFloat(i) * 16 - 16, y: CGFloat(i % 2) * 4)
                        .shadow(color: Color.black.opacity(0.08), radius: 3, y: 1)
                }
                if grupo.muestra.isEmpty { Image(systemName: "plus").font(.system(size: 22)).foregroundStyle(Tinta.suave) }
            }
            .frame(height: 118)
            HStack(alignment: .top) {
                Text(grupo.categoria.nombre).font(Tipo.sans(14, .semibold)).lineLimit(2)
                Spacer(minLength: 4)
                Text("\(grupo.total)").font(Tipo.sans(12, .semibold)).monospacedDigit()
                    .padding(.horizontal, 9).padding(.vertical, 3)
                    .background(Capsule().fill(Color.white.opacity(0.8)))
            }
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

/// Una pieza en la cuadrícula de una categoría.
struct CeldaPieza: View {
    let pieza: CategoriasReglas.Pieza
    var body: some View {
        VStack(spacing: 5) {
            MiniaturaPieza(pieza: pieza, lado: 96)
            HStack(spacing: 3) {
                Image(systemName: pieza.clase == .archivo ? "doc" : "photo").font(.system(size: 10))
                Text(CategoriasReglas.titulo(pieza)).font(Tipo.sans(11)).lineLimit(2)
            }
            .foregroundStyle(Tinta.tinta)
        }
        .frame(maxWidth: .infinity)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

/// La pieza abierta: su título, su fecha, quién la puso y «Ver de dónde salió».
struct PiezaVista: View {
    typealias C = CategoriasReglas
    let pieza: C.Pieza
    let categoria: C.Categoria?
    @Binding var viendoOrigen: Bool
    /// Las categorías a donde se puede mover (T3) y el movimiento (pasa por CategoriasGuardadas.cambiar).
    let otras: [C.Categoria]
    let mover: (String) -> Void
    let volver: () -> Void
    @State private var imagen: UIImage?
    @State private var albumes: [String] = []

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                BotonCirculo(simbolo: "chevron.left", etiqueta: "Volver") { volver() }
                VStack(alignment: .leading, spacing: 1) {
                    Text(C.titulo(pieza)).font(Tipo.serif(24)).lineLimit(2).accessibilityAddTraits(.isHeader)
                    Text(pieza.clase.nombre + " · " + C.fechaTexto(pieza.fecha)).font(Tipo.sans(12)).foregroundStyle(Tinta.suave)
                }
                Spacer()
            }
            ScrollView {
                VStack(spacing: 14) {
                    grande.frame(maxHeight: viendoOrigen ? 220 : 340)
                    if viendoOrigen { origen } else { tarjeta }
                }
                .padding(.bottom, 20)
            }
        }
        .onAppear {
            guard pieza.clase != .archivo else { return }
            MiniaturasFotos.shared.pedir(pieza.id, lado: 300) { imagen = $0 }
        }
    }

    @ViewBuilder private var grande: some View {
        if pieza.clase == .archivo {
            RoundedRectangle(cornerRadius: 20).fill(Color.white)
                .overlay(Image(systemName: "doc.text").font(.system(size: 64)).foregroundStyle(Tinta.suave))
                .frame(height: 200)
        } else if let i = imagen {
            Image(uiImage: i).resizable().scaledToFit().clipShape(RoundedRectangle(cornerRadius: 20))
        } else {
            RoundedRectangle(cornerRadius: 20).fill(Tinta.tinta.opacity(0.06)).frame(height: 240)
        }
    }

    private var tarjeta: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(C.titulo(pieza)).font(Tipo.sans(16, .semibold))
            Text(C.textoPieza(pieza, en: categoria)).font(Tipo.sans(13)).foregroundStyle(Tinta.suave)
            Button {
                viendoOrigen = true
                if pieza.clase != .archivo { albumes = Self.albumesDe(pieza.id) }
            } label: {
                Label("Ver de dónde salió", systemImage: "arrow.up.forward.square")
                    .font(Tipo.sans(14, .semibold)).foregroundStyle(Color.white)
                    .frame(maxWidth: .infinity).padding(.vertical, 13)
                    .background(Capsule().fill(Tinta.tinta))
            }
            .buttonStyle(.plain)
            if !otras.isEmpty {
                Menu {
                    ForEach(otras) { c in Button(c.nombre) { mover(c.id) } }
                } label: {
                    Text("Mover").font(Tipo.sans(14, .semibold)).foregroundStyle(Tinta.tinta)
                        .frame(maxWidth: .infinity).padding(.vertical, 13)
                        .background(Capsule().fill(Tinta.tinta.opacity(0.07)))
                }
            }
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 22).fill(Color.white.opacity(0.85)))
    }

    private var origen: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("DE DÓNDE SALIÓ").font(Tipo.sans(11, .bold)).tracking(1.6).foregroundStyle(Tinta.suave)
            if pieza.clase == .archivo {
                Text(rutaArchivo).font(Tipo.sans(14, .medium))
                Text("Alma lo movió a su carpeta y le dio un nombre claro, pero no lo copió ni lo borró.")
                    .font(Tipo.sans(13)).foregroundStyle(Tinta.suave)
                BotonRio(titulo: "Abrir en Archivos", oscuro: true) { abrirArchivo() }
            } else {
                Text("Fotos › Biblioteca › " + C.fechaTexto(pieza.fecha)).font(Tipo.sans(14, .medium))
                if !albumes.isEmpty {
                    Text("También en: " + albumes.joined(separator: ", ")).font(Tipo.sans(13)).foregroundStyle(Tinta.suave)
                }
                Text("Alma no la movió ni la copió. iOS no deja abrir una foto exacta en Fotos: ábrela y búscala por su fecha.")
                    .font(Tipo.sans(13)).foregroundStyle(Tinta.suave)
                BotonRio(titulo: "Abrir Fotos", oscuro: true) {
                    if let u = URL(string: "photos-redirect://") { UIApplication.shared.open(u) }
                }
            }
            BotonRio(titulo: "Volver a la pieza", oscuro: false) { viendoOrigen = false }
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 22).fill(Color.white.opacity(0.85)))
    }

    private var rutaArchivo: String {
        let carpeta = OrdenarArchivos.shared.carpetaNombre ?? "tu carpeta"
        let partes = pieza.id.split(separator: "/").dropLast().map(String.init)
        return (["Archivos", carpeta] + partes).joined(separator: " › ")
    }

    /// Abre el archivo en la app Archivos (shareddocuments://). En iCloud Drive a veces solo abre su carpeta.
    private func abrirArchivo() {
        guard let raiz = OrdenarArchivos.shared.carpeta() else { return }
        let ruta = raiz.appendingPathComponent(pieza.id).path
        if let p = ruta.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed), let u = URL(string: "shareddocuments://" + p) {
            UIApplication.shared.open(u)
        }
    }

    /// Los álbumes de Fotos donde está la foto (solo los nombres, en el teléfono).
    static func albumesDe(_ id: String) -> [String] {
        guard let a = PHAsset.fetchAssets(withLocalIdentifiers: [id], options: nil).firstObject else { return [] }
        var r: [String] = []
        PHAssetCollection.fetchAssetCollectionsContaining(a, with: .album, options: nil).enumerateObjects { c, _, _ in
            if let t = c.localizedTitle, !t.isEmpty { r.append(t) }
        }
        return r
    }
}
