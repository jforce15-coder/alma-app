import Photos
import PhotosUI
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
/// T4: buscar con palabras («recibo de luz», «cocina», «playa») y «Crear con lo encontrado». T5: en una categoría tuya, las
/// fotos de ejemplo (el selector de Fotos), «Importar todas las coincidencias» con su línea de avance y Parar, y «Quitar» en
/// lo que Alma trajo. Con P1 · A (Juan, 16-dic-2026) todo eso agrega: la pieza sigue también en su categoría de antes.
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
    /// Buscar con palabras (T4).
    @State private var consulta = ""
    @State private var encontradas: [String] = []
    /// Fotos de ejemplo e importar (T5).
    @ObservedObject private var coinc = CoincidenciasFotos.shared
    @State private var elegidas: [PhotosPickerItem] = []

    private var vista: C.Vista { C.vista(vistaGuardada) }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let p = pieza {
                PiezaVista(pieza: p, categoria: categoria(abierta), quien: C.quienEn(p, abierta, g.estado), viendoOrigen: $viendoOrigen,
                           otras: abierta == nil ? [] : C.visibles(g.estado).filter { $0.id != abierta && !(p.en.contains($0.id)) },
                           mover: { a in mover(p.id, a: a) }) { cerrarPieza() }
            } else if let c = abierta, let cat = categoria(c) {
                cabezaCategoria(cat)
                filtros
                ejemplosBarra(cat)
                ScrollView { celdas(c) }
                soltarEn(c)
            } else {
                cabeza
                filtros
                buscador
                ScrollView { if C.terminos(consulta).isEmpty { inicio } else { resultados } }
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
        .task(id: consulta) {
            // Buscar con palabras (T4): un respiro mientras escribe y el índice de fotos, leído una vez fuera del hilo principal.
            let q = consulta
            guard !C.terminos(q).isEmpty else { encontradas = []; return }
            try? await Task.sleep(nanoseconds: 250_000_000)
            if Task.isCancelled { return }
            let v = await g.indiceParaBuscar()
            if Task.isCancelled { return }
            encontradas = C.buscar(q, en: g.estado, vistas: v)
        }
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

    /// T4 · Crear con lo encontrado: una categoría nueva con la búsqueda de nombre; con P1 · A las piezas siguen también en la
    /// suya. Después se abre la nueva.
    private func crearConLoEncontrado(_ ids: [String]) {
        if let e = g.cambiar(.crearCon(nombre: consulta, piezas: ids)) { noSePudo = e; return }
        let nueva = g.estado.categorias.last?.id
        consulta = ""
        encontradas = []
        if let n = nueva { abrir(n) }
    }

    /// T5 · Las fotos de ejemplo que eligió en el selector de Fotos (solo sus identificadores: nada sale del teléfono).
    private func meterEjemplos(_ items: [PhotosPickerItem], en c: String) {
        guard !items.isEmpty else { return }
        let ids = items.compactMap { $0.itemIdentifier }
        elegidas = []
        guard !ids.isEmpty else { noSePudo = "Para usarlas de ejemplo, Alma necesita ver tus fotos (Ajustes › Alma › Fotos)."; return }
        if let e = g.cambiar(.meterEjemplos(categoria: c, piezas: CoincidenciasFotos.piezas(ids))) { noSePudo = e }
    }

    /// T5 · Quitar lo que Alma trajo (una o todas): sale de esta categoría y de su álbum, queda «no va» y se puede deshacer.
    private func quitar(_ ids: [String], de c: String) {
        if let e = g.cambiar(.quitarTraidas(categoria: c, piezas: ids)) { noSePudo = e }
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
                            Text(CategoriasReglas.nombreCompleto(c, CategoriasGuardadas.shared.estado)).font(Tipo.sans(13, .medium)).lineLimit(1)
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
            Text("Categorías").font(Tipo.serif(28)).lineLimit(1).minimumScaleFactor(0.7).accessibilityAddTraits(.isHeader)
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
                Text(CategoriasReglas.nombreCompleto(c, CategoriasGuardadas.shared.estado)).font(Tipo.serif(26)).lineLimit(2).accessibilityAddTraits(.isHeader)
                Text(C.textoPiezas(grupo.total) + (grupo.total > 0 ? " · " + C.cuantas(grupo) : ""))
                    .font(Tipo.sans(12)).foregroundStyle(Tinta.suave)
            }
            Spacer()
            Menu {
                Button { nombreEscrito = c.nombre; renombrando = c } label: { Label("Renombrar", systemImage: "pencil") }
                Menu {
                    ForEach(C.visibles(g.estado).filter { $0.id != c.id }) { otra in
                        Button(CategoriasReglas.nombreCompleto(otra, CategoriasGuardadas.shared.estado)) {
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

    // MARK: - Buscar con palabras (T4)

    private var buscador: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").font(.system(size: 13, weight: .medium)).foregroundStyle(Tinta.suave)
            TextField("Buscar: recibo de luz, cocina, playa", text: $consulta)
                .font(Tipo.sans(14))
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.search)
            if !consulta.isEmpty {
                Button { consulta = "" } label: {
                    Image(systemName: "xmark.circle.fill").font(.system(size: 15)).foregroundStyle(Tinta.suave)
                }
                .buttonStyle(.plain).accessibilityLabel("Limpiar la búsqueda")
            }
        }
        .padding(.horizontal, 12).padding(.vertical, 9)
        .background(Capsule().fill(Color.white.opacity(0.7)))
        .overlay(Capsule().stroke(Tinta.tinta.opacity(0.12), lineWidth: 1))
    }

    /// Lo encontrado (con el filtro de fecha), vengan de la categoría que vengan, y «Crear con lo encontrado».
    @ViewBuilder private var resultados: some View {
        let hoy = Date()
        let ids = encontradas.filter { g.estado.piezas[$0].map { C.pasa($0.fecha, filtro.fecha, hoy: hoy) } ?? false }
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Text(C.textoEncontradas(ids.count)).font(Tipo.sans(13, .semibold)).monospacedDigit()
                Spacer(minLength: 4)
                if !ids.isEmpty {
                    Button { crearConLoEncontrado(ids) } label: {
                        Label("Crear con lo encontrado", systemImage: "plus.rectangle.on.folder")
                            .font(Tipo.sans(13, .semibold)).foregroundStyle(Color.white)
                            .padding(.horizontal, 14).padding(.vertical, 9)
                            .background(Capsule().fill(Tinta.tinta))
                    }
                    .buttonStyle(.plain)
                }
            }
            if ids.isEmpty {
                Text("Prueba con otra palabra: lo que se ve en la foto («cocina», «playa») o lo que está escrito en una captura.")
                    .font(Tipo.sans(13)).foregroundStyle(Tinta.suave).padding(.top, 20)
            } else {
                Text("Al crear la categoría, siguen también en su categoría de antes.").font(Tipo.sans(11)).foregroundStyle(Tinta.suave)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 100), spacing: 10)], spacing: 14) {
                    ForEach(ids, id: \.self) { id in
                        if let p = g.estado.piezas[id] {
                            Button { animar { pieza = p } } label: { CeldaPieza(pieza: p) }.buttonStyle(.plain)
                        }
                    }
                }
            }
        }
        .padding(.bottom, 20)
    }

    // MARK: - Fotos de ejemplo e «Importar todas las coincidencias» (T5)

    /// En una categoría tuya: «Mete 5 fotos de ejemplo» (con el selector de Fotos) hasta tener 3; luego el botón «Importar
    /// todas las coincidencias», su línea de avance con Parar y «Quitar todas las que trajo». Las de fábrica no lo llevan:
    /// ya las arma Alma por lo que ve.
    @ViewBuilder private func ejemplosBarra(_ c: C.Categoria) -> some View {
        if !c.deFabrica {
            let n = CoincidenciasReglas.ejemplos(de: c.id, g.estado).count
            let traidas = C.traidas(de: c.id, g.estado)
            let mia = coinc.categoria == c.id
            let importando = mia && coinc.trabajando
            VStack(alignment: .leading, spacing: 8) {
                if importando {
                    HStack(spacing: 10) {
                        ProgressView().controlSize(.small)
                        Text(coinc.texto ?? "").font(Tipo.sans(13)).monospacedDigit().lineLimit(2)
                        Spacer(minLength: 4)
                        Button("Parar") { coinc.detener() }
                            .font(Tipo.sans(13, .semibold)).foregroundStyle(Tinta.tinta)
                            .padding(.horizontal, 14).padding(.vertical, 8)
                            .background(Capsule().fill(Tinta.tinta.opacity(0.07)))
                    }
                } else if CoincidenciasReglas.puedeImportar(n) {
                    Button { coinc.importar(c.id) } label: {
                        Label("Importar todas las coincidencias", systemImage: "sparkles")
                            .font(Tipo.sans(14, .semibold)).foregroundStyle(Color.white)
                            .frame(maxWidth: .infinity).padding(.vertical, 12)
                            .background(Capsule().fill(Tinta.tinta))
                    }
                    .buttonStyle(.plain)
                    if mia, let t = coinc.texto { Text(t).font(Tipo.sans(12)).foregroundStyle(Tinta.suave) }
                } else {
                    Text(CoincidenciasReglas.textoEjemplos(n)).font(Tipo.sans(14, .semibold))
                    Text("Con 3 o más, Alma busca en tu teléfono las fotos parecidas y las trae. Nada sale del teléfono.")
                        .font(Tipo.sans(11)).foregroundStyle(Tinta.suave)
                }
                if !importando {
                    HStack(spacing: 8) {
                        PhotosPicker(selection: $elegidas, maxSelectionCount: CoincidenciasReglas.ejemplosPedidos,
                                     matching: .images, photoLibrary: .shared()) {
                            Label(CoincidenciasReglas.puedeImportar(n) ? "Meter más ejemplos" : "Elegir fotos de ejemplo",
                                  systemImage: "photo.badge.plus")
                                .font(Tipo.sans(12, .semibold)).foregroundStyle(Tinta.tinta)
                                .padding(.horizontal, 12).padding(.vertical, 8)
                                .background(Capsule().fill(Tinta.tinta.opacity(0.07)))
                        }
                        Spacer(minLength: 4)
                        if !traidas.isEmpty {
                            Button("Quitar todas las que trajo (\(traidas.count))") { quitar(traidas, de: c.id) }
                                .font(Tipo.sans(12, .semibold)).foregroundStyle(Tinta.tinta)
                                .padding(.horizontal, 12).padding(.vertical, 8)
                                .background(Capsule().fill(Tinta.tinta.opacity(0.07)))
                        }
                    }
                }
            }
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 18).fill(Color.white.opacity(0.7)))
            .onChange(of: elegidas) { _, nuevas in meterEjemplos(nuevas, en: c.id) }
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
        let traidas = g.estado.traidas[c] ?? []
        if ps.isEmpty {
            Text("Vacía.").font(Tipo.sans(14)).foregroundStyle(Tinta.suave)
                .frame(maxWidth: .infinity).multilineTextAlignment(.center).padding(.top, 40)
        } else {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 100), spacing: 10)], spacing: 14) {
                ForEach(Array(ps.enumerated()), id: \.element.id) { i, p in
                    celda(p, i, en: c, traida: traidas.contains(p.id))
                }
            }
            .padding(.bottom, 20)
            .onAppear {
                guard !desplegado else { return }
                withAnimation(.spring(response: 0.5, dampingFraction: 0.74)) { desplegado = true }
            }
        }
    }

    /// Una pieza de la categoría abierta: tocar la abre, mantener la lleva a otra y, si Alma la trajo, «Quitar» (T5).
    private func celda(_ p: C.Pieza, _ i: Int, en c: String, traida: Bool) -> some View {
        Button { animar { pieza = p } } label: { CeldaPieza(pieza: p, traida: traida) }
            .buttonStyle(.plain)
            .overlay(alignment: .topTrailing) {
                // T5: lo que Alma trajo lleva «Quitar» (sale de aquí, queda «no va» y no vuelve).
                if traida {
                    Button { quitar([p.id], de: c) } label: {
                        Image(systemName: "xmark").font(.system(size: 10, weight: .bold)).foregroundStyle(Tinta.tinta)
                            .frame(width: 26, height: 26)
                            .background(Circle().fill(Color.white.opacity(0.92)))
                    }
                    .buttonStyle(.plain).padding(4).accessibilityLabel("Quitar: no va")
                }
            }
            .draggable(p.id) { MiniaturaPieza(pieza: p, lado: 72) }
            .contextMenu {
                if traida {
                    Button { quitar([p.id], de: c) } label: { Label("Quitar: no va", systemImage: "xmark") }
                }
                Menu("Mover a…") {
                    ForEach(C.visibles(g.estado).filter { $0.id != c && !p.en.contains($0.id) }) { otra in
                        Button(CategoriasReglas.nombreCompleto(otra, CategoriasGuardadas.shared.estado)) { mover(p.id, a: otra.id) }
                    }
                }
            }
            // Pilas: el montoncito se abre en abanico con un resorte (solo las primeras; con Reducir movimiento, nada viaja).
            .rotationEffect(.degrees(desplegado || i >= 12 ? 0 : Double(i % 3 - 1) * 9))
            .scaleEffect(desplegado || i >= 12 ? 1 : 0.72)
            .opacity(desplegado || i >= 12 ? 1 : 0)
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
                Text(CategoriasReglas.nombreCompleto(grupo.categoria, CategoriasGuardadas.shared.estado)).font(Tipo.sans(15, .semibold)).lineLimit(2)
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
                Text(CategoriasReglas.nombreCompleto(grupo.categoria, CategoriasGuardadas.shared.estado)).font(Tipo.sans(14, .semibold)).lineLimit(2)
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
    /// T5: Alma la trajo a esta categoría (dice «Alma la trajo»).
    var traida = false
    var body: some View {
        VStack(spacing: 5) {
            MiniaturaPieza(pieza: pieza, lado: 96)
            HStack(spacing: 3) {
                Image(systemName: pieza.clase == .archivo ? "doc" : "photo").font(.system(size: 10))
                Text(CategoriasReglas.titulo(pieza)).font(Tipo.sans(11)).lineLimit(2)
            }
            .foregroundStyle(Tinta.tinta)
            if traida {
                Text(CategoriasReglas.Quien.importada.texto).font(Tipo.sans(10, .semibold)).foregroundStyle(Tinta.suave)
            }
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
    /// Quién la puso en ESTA categoría (CategoriasReglas.quienEn): «Alma la trajo» solo donde Alma la importó.
    let quien: C.Quien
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
            Text(C.textoPieza(pieza, en: categoria, quien: quien)).font(Tipo.sans(13)).foregroundStyle(Tinta.suave)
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
                    ForEach(otras) { c in Button(CategoriasReglas.nombreCompleto(c, CategoriasGuardadas.shared.estado)) { mover(c.id) } }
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
