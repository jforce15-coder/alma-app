import SwiftUI
import UIKit

extension Notification.Name {
    /// Ordenar el teléfono: Ajustes de Alma (Puente: accion "ordenar"), alma://ordenar o Siri («Ordena mi teléfono con Alma»).
    static let abrirOrdenar = Notification.Name("alma.ordenar.abrir")
}

/// Ordenar el teléfono (Juan, 14-dic-2026: la memoria del iPhone está llena). Arriba, lo que se puede liberar; abajo dos
/// tarjetas, Fotos y Archivos, cada una con Analizar → plan → Ordenar. Analizar no cambia nada. Alma nunca borra sola: las
/// fotos van a «Eliminado» solo con el toque de Juan y la confirmación de iOS; los archivos nunca se borran.
struct OrdenarVista: View {
    @ObservedObject private var fotos = OrdenarFotos.shared
    @ObservedObject private var archivos = OrdenarArchivos.shared
    @Environment(\.dismiss) private var cerrar
    @State private var eligiendoCarpeta = false
    @State private var confirmarEliminar = false
    @State private var confirmarMover = false
    typealias R = OrdenarReglas

    var body: some View {
        NavigationStack {
            List {
                encabezado
                espacio
                TarjetaFotosOrdenar(confirmarEliminar: $confirmarEliminar)
                TarjetaArchivosOrdenar(eligiendoCarpeta: $eligiendoCarpeta, confirmarMover: $confirmarMover)
            }
            .scrollContentBackground(.hidden)
            .background(FondoAtardecer())
            .foregroundStyle(Tinta.tinta)
            .toolbar(.hidden, for: .navigationBar)
            .sheet(isPresented: $eligiendoCarpeta) {
                SelectorCarpeta { u in archivos.elegida(u) }.ignoresSafeArea()
            }
            .confirmationDialog("¿Mover \(fotos.aEliminar.count) a Eliminado?", isPresented: $confirmarEliminar, titleVisibility: .visible) {
                Button("Mover a eliminados", role: .destructive) { fotos.moverAEliminados() }
                Button("Cancelar", role: .cancel) {}
            } message: {
                Text("Quedan en Fotos › Álbumes › Eliminado 30 días; ahí puedes recuperarlas. iOS te va a preguntar otra vez. Si usas Fotos de iCloud, también se van de tus otros aparatos.")
            }
            .confirmationDialog("¿Ordenar \(archivos.plan.count) archivos?", isPresented: $confirmarMover, titleVisibility: .visible) {
                Button("Ordenar") { archivos.ordenar() }
                Button("Cancelar", role: .cancel) {}
            } message: {
                Text("Se mueven y se renombran dentro de «\(archivos.carpetaNombre ?? "la carpeta")». No se borra nada y lo puedes deshacer.")
            }
        }
        .tint(Tinta.peach)
    }

    private var encabezado: some View {
        Section {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Etiqueta("Alma · Ajustes")
                    Spacer()
                    Button { cerrar() } label: {
                        Image(systemName: "xmark").font(.system(size: 15, weight: .medium)).frame(width: 40, height: 40)
                            .background(Circle().fill(Tinta.tinta.opacity(0.06)))
                    }.buttonStyle(.plain).accessibilityLabel("Cerrar")
                }
                VStack(alignment: .leading, spacing: 0) {
                    Text("Ordenar")
                    Text("el teléfono").italic()
                }.font(Tipo.serif(44)).lineSpacing(-4).accessibilityAddTraits(.isHeader)
                Text("Alma ordena tus fotos y archivos por tipo y por año, y te muestra lo que sobra. Todo pasa en tu teléfono: nada sale de él. Nunca borra sin tu sí.")
                    .font(Tipo.sans(13)).foregroundStyle(Tinta.suave)
            }
            .listRowBackground(Color.clear).listRowInsets(EdgeInsets(top: 8, leading: 4, bottom: 8, trailing: 4))
        }
    }

    /// Arriba: lo que se puede liberar (fotos sugeridas + archivos para revisar).
    private var espacio: some View {
        Section {
            VStack(alignment: .leading, spacing: 4) {
                Text(R.texto(bytes: fotos.liberable + archivos.bytesRevisar)).font(Tipo.serif(40, .medium))
                Text(fotos.analizado || !archivos.plan.isEmpty ? "se pueden liberar" : "Analiza tus fotos y archivos para saber cuánto puedes liberar.")
                    .font(Tipo.sans(13)).foregroundStyle(Tinta.suave)
                if fotos.analizado && !archivos.plan.isEmpty {
                    Text("Fotos: \(R.texto(bytes: fotos.liberable)) · Archivos para revisar: \(R.texto(bytes: archivos.bytesRevisar))")
                        .font(Tipo.sans(12)).foregroundStyle(Tinta.suave)
                }
            }
            .accessibilityElement(children: .combine)
        }
    }
}

// MARK: - Fotos

struct TarjetaFotosOrdenar: View {
    @ObservedObject private var f = OrdenarFotos.shared
    @Binding var confirmarEliminar: Bool
    @State private var verAnios = false
    typealias R = OrdenarReglas

    var body: some View {
        Section {
            estado
            if f.analizado { resumen }
            botones
            if let a = f.aviso {
                Text(a).font(Tipo.sans(12)).foregroundStyle(Tinta.suave)
                if a.contains("Eliminado") || a.contains("Álbumes") {
                    Button { if let u = URL(string: "photos-redirect://") { UIApplication.shared.open(u) } } label: {
                        Label("Abrir Fotos", systemImage: "photo.on.rectangle").font(Tipo.sans(14, .medium))
                    }
                }
            }
        } header: {
            Text("Fotos").font(Tipo.sans(12, .medium))
        } footer: {
            Text("Agregar a un álbum no ocupa espacio ni mueve la foto. Lo borrado va a «Eliminado» 30 días: para liberar el espacio ya, hay que vaciar Eliminado (Fotos › Álbumes › Eliminado).")
                .font(Tipo.sans(11))
        }
    }

    @ViewBuilder private var estado: some View {
        switch f.paso {
        case .inicio:
            Label("Cuenta y pesa tus fotos por tipo y por año, sin cambiar nada.", systemImage: "photo.stack").font(Tipo.sans(14))
        case .sinPermiso:
            VStack(alignment: .leading, spacing: 6) {
                Label("Alma no tiene permiso para ver tus fotos.", systemImage: "lock").font(Tipo.sans(14, .medium))
                Button("Abrir Ajustes › Alma › Fotos") { abrirAjustes() }.font(Tipo.sans(13))
            }
        case .leyendo(let h, let t):
            progreso("Leyendo tus fotos", h, t)
        case .mirando(let h, let t):
            progreso("Mirando de qué es cada foto (en tu teléfono)", h, t)
        case .ordenando(let h, let t):
            progreso("Armando los álbumes", h, t)
        case .listo, .ordenado:
            Label("\(f.resumen.total.cantidad) fotos y videos · \(R.texto(bytes: f.resumen.total.bytes))", systemImage: "checkmark.circle.fill")
                .font(Tipo.sans(14, .medium))
        case .fallo(let t):
            Text(t).font(Tipo.sans(13)).foregroundStyle(.red)
        }
        if f.limitado {
            VStack(alignment: .leading, spacing: 4) {
                Text("Alma solo ve las fotos que le diste. Para ordenarlas todas: Ajustes › Alma › Fotos › Acceso total.").font(Tipo.sans(12)).foregroundStyle(Tinta.suave)
                Button("Abrir Ajustes") { abrirAjustes() }.font(Tipo.sans(12, .medium))
            }
        }
    }

    private func progreso(_ que: String, _ h: Int, _ t: Int) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(t > 0 ? "\(que): \(h) de \(t)" : que + "…").font(Tipo.sans(13))
            ProgressView(value: t > 0 ? Double(h) / Double(t) : 0)
            Button("Cancelar") { f.cancelar() }.font(Tipo.sans(12)).disabled(f.paso == .ordenando(h, t))
        }
    }

    @ViewBuilder private var resumen: some View {
        ForEach(R.TipoFoto.allCases, id: \.self) { t in
            if let c = f.resumen.porTipo[t], c.cantidad > 0 {
                fila(t.album, c)
            }
        }
        if f.resumen.selfies.cantidad > 0 { fila("Selfies (en Personas)", f.resumen.selfies) }
        if f.resumen.live.cantidad > 0 { fila("Live Photos", f.resumen.live) }
        if f.resumen.rafagas.cantidad > 0 { fila("Fotos de ráfagas", f.resumen.rafagas) }
        if f.resumen.videosGrandes.cantidad > 0 { fila("Videos grandes (más de 200 MB)", f.resumen.videosGrandes) }
        DisclosureGroup(isExpanded: $verAnios) {
            ForEach(f.resumen.anios, id: \.self) { a in
                if let c = f.resumen.porAnio[a] { fila(a, c) }
            }
        } label: {
            Text("Por año").font(Tipo.sans(14, .medium))
        }
        NavigationLink {
            RevisarFotosVista()
        } label: {
            VStack(alignment: .leading, spacing: 2) {
                Text("Revisar antes de eliminar").font(Tipo.sans(15, .medium))
                Text("\(f.aEliminar.count) sugeridas · \(R.texto(bytes: f.liberable)) · toca las que quieras guardar")
                    .font(Tipo.sans(12)).foregroundStyle(Tinta.suave)
            }
        }
    }

    private func fila(_ nombre: String, _ c: R.Cuenta) -> some View {
        HStack {
            Text(nombre).font(Tipo.sans(14))
            Spacer()
            Text("\(c.cantidad) · \(R.texto(bytes: c.bytes))").font(Tipo.sans(13)).foregroundStyle(Tinta.suave).monospacedDigit()
        }
    }

    @ViewBuilder private var botones: some View {
        if !f.paso.trabajando {
            Button { f.analizar() } label: {
                Label(f.analizado ? "Analizar otra vez" : "Analizar mis fotos", systemImage: "magnifyingglass").font(Tipo.sans(15, .medium))
            }
            if f.analizado {
                Button { f.ordenar() } label: {
                    Label("Ordenar en álbumes", systemImage: "rectangle.stack.badge.plus").font(Tipo.sans(15, .medium))
                }
                if !f.aEliminar.isEmpty {
                    Button(role: .destructive) { confirmarEliminar = true } label: {
                        Label("Mover a eliminados (\(f.aEliminar.count) · \(R.texto(bytes: f.liberable)))", systemImage: "trash").font(Tipo.sans(15, .medium))
                    }
                }
            }
        }
    }

    private func abrirAjustes() {
        if let u = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(u) }
    }
}

/// La cuadrícula de lo sugerido: cada foto con su motivo; un toque la guarda (sale del plan), otro la vuelve a poner.
struct RevisarFotosVista: View {
    @ObservedObject private var f = OrdenarFotos.shared
    typealias R = OrdenarReglas
    private let columnas = [GridItem(.adaptive(minimum: 96), spacing: 4)]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text("Toca una foto para guardarla: sale del plan y no se elimina. Las favoritas nunca se sugieren.")
                    .font(Tipo.sans(13)).foregroundStyle(Tinta.suave)
                HStack {
                    Button("Guardar todas") { f.guardar = Set(f.sugerencias.map { $0.id }) }
                    Spacer()
                    Button("Marcar todas") { f.guardar = [] }
                }.font(Tipo.sans(13, .medium))
                ForEach(motivos, id: \.self) { m in
                    let ids = f.sugerencias.filter { $0.motivo == m }.map { $0.id }
                    VStack(alignment: .leading, spacing: 8) {
                        Text("\(m.texto) · \(ids.count)").font(Tipo.sans(12, .medium)).foregroundStyle(Tinta.suave)
                        LazyVGrid(columns: columnas, spacing: 4) {
                            ForEach(ids, id: \.self) { id in
                                CeldaFotoOrdenar(id: id, guardada: f.guardar.contains(id)) { f.alternar(id) }
                            }
                        }
                    }
                }
                if f.sugerencias.isEmpty {
                    Text("No hay nada sugerido para eliminar.").font(Tipo.sans(14))
                }
            }
            .padding(16)
        }
        .background(FondoAtardecer())
        .navigationTitle("\(f.aEliminar.count) · \(R.texto(bytes: f.liberable))")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var motivos: [R.Motivo] {
        var vistos: [R.Motivo] = []
        for s in f.sugerencias where !vistos.contains(s.motivo) { vistos.append(s.motivo) }
        return vistos
    }
}

struct CeldaFotoOrdenar: View {
    let id: String
    let guardada: Bool
    let tocar: () -> Void
    @State private var imagen: UIImage?

    var body: some View {
        Button(action: tocar) {
            ZStack(alignment: .topTrailing) {
                Color.black.opacity(0.06)
                    .overlay { if let i = imagen { Image(uiImage: i).resizable().scaledToFill() } }
                    .clipped()
                    .opacity(guardada ? 0.45 : 1)
                Image(systemName: guardada ? "heart.circle.fill" : "trash.circle.fill")
                    .font(.system(size: 22))
                    .foregroundStyle(Color.white, guardada ? Tinta.peach : Color.black.opacity(0.55))
                    .padding(5)
            }
            .aspectRatio(1, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: 6))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(guardada ? "Se guarda. Toca para eliminarla." : "Se elimina. Toca para guardarla.")
        .onAppear { MiniaturasFotos.shared.pedir(id, lado: 110) { imagen = $0 } }
    }
}

// MARK: - Archivos

struct TarjetaArchivosOrdenar: View {
    @ObservedObject private var a = OrdenarArchivos.shared
    @Binding var eligiendoCarpeta: Bool
    @Binding var confirmarMover: Bool
    typealias R = OrdenarReglas

    var body: some View {
        Section {
            Button { eligiendoCarpeta = true } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Label(a.carpetaNombre == nil ? "Elegir una carpeta" : "Carpeta: \(a.carpetaNombre!)", systemImage: "folder").font(Tipo.sans(15, .medium))
                    Text("El mismo selector de Archivos de cuando subes un archivo: iCloud Drive, En mi iPhone o la que quieras.")
                        .font(Tipo.sans(12)).foregroundStyle(Tinta.suave)
                }
            }.disabled(a.paso.trabajando)
            if a.carpetaNombre != nil {
                Toggle("Incluir subcarpetas", isOn: $a.incluirSubcarpetas).font(Tipo.sans(14)).disabled(a.paso.trabajando)
                estado
                if !a.plan.isEmpty { planVista }
                botones
            }
            if let t = a.aviso { Text(t).font(Tipo.sans(12)).foregroundStyle(Tinta.suave) }
        } header: {
            Text("Archivos").font(Tipo.sans(12, .medium))
        } footer: {
            Text("Cada archivo va a Categoría/Año (Documentos/2026, Fotos/2025, Contratos, Facturas, Capturas…) con un nombre claro: AAAA-MM-DD · nombre. Lo repetido, las capturas de más de 30 días y los comprimidos de más de un año van a «Para revisar · eliminar». Nada se borra.")
                .font(Tipo.sans(11))
        }
    }

    @ViewBuilder private var estado: some View {
        switch a.paso {
        case .inicio:
            EmptyView()
        case .analizando:
            HStack { ProgressView(); Text("Analizando la carpeta…").font(Tipo.sans(13)); Spacer(); Button("Cancelar") { a.cancelar() }.font(Tipo.sans(12)) }
        case .ordenando(let h, let t):
            VStack(alignment: .leading, spacing: 6) {
                Text("Moviendo: \(h) de \(t)").font(Tipo.sans(13))
                ProgressView(value: t > 0 ? Double(h) / Double(t) : 0)
            }
        case .listo:
            Label(a.plan.isEmpty ? "Todo está en su lugar (\(a.revisados) archivos)." : "\(a.revisados) archivos · \(a.plan.count) por mover",
                  systemImage: "checkmark.circle.fill").font(Tipo.sans(14, .medium))
            if a.enNube > 0 {
                Text("\(a.enNube) están solo en iCloud y no se tocan. Bájalos en Archivos si quieres ordenarlos.").font(Tipo.sans(12)).foregroundStyle(Tinta.suave)
            }
        case .ordenado:
            EmptyView()
        case .fallo(let t):
            Text(t).font(Tipo.sans(13)).foregroundStyle(.red)
        }
    }

    @ViewBuilder private var planVista: some View {
        if !a.aOrdenar.isEmpty {
            DisclosureGroup {
                ForEach(Array(a.aOrdenar.prefix(300).enumerated()), id: \.offset) { _, m in filaMovimiento(m) }
                if a.aOrdenar.count > 300 { Text("y \(a.aOrdenar.count - 300) más").font(Tipo.sans(12)).foregroundStyle(Tinta.suave) }
            } label: {
                Text("Se ordenan \(a.aOrdenar.count)").font(Tipo.sans(14, .medium))
            }
        }
        if !a.aRevisar.isEmpty {
            DisclosureGroup {
                ForEach(Array(a.aRevisar.prefix(300).enumerated()), id: \.offset) { _, m in filaMovimiento(m) }
                if a.aRevisar.count > 300 { Text("y \(a.aRevisar.count - 300) más").font(Tipo.sans(12)).foregroundStyle(Tinta.suave) }
            } label: {
                Text("Para revisar · eliminar: \(a.aRevisar.count) · \(R.texto(bytes: a.bytesRevisar))").font(Tipo.sans(14, .medium))
            }
        }
    }

    private func filaMovimiento(_ m: R.Movimiento) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text((m.desde as NSString).lastPathComponent).font(Tipo.sans(13)).lineLimit(1)
            Text("→ " + m.hasta).font(Tipo.sans(11)).foregroundStyle(Tinta.suave).lineLimit(2)
            if let mo = m.motivo { Text(mo.texto).font(Tipo.sans(11, .medium)).foregroundStyle(Tinta.peach) }
        }
    }

    @ViewBuilder private var botones: some View {
        if !a.paso.trabajando {
            Button { a.analizar() } label: {
                Label(a.plan.isEmpty && a.paso != .listo ? "Analizar la carpeta" : "Analizar otra vez", systemImage: "magnifyingglass").font(Tipo.sans(15, .medium))
            }
            if !a.plan.isEmpty {
                Button { confirmarMover = true } label: {
                    Label("Ordenar (\(a.plan.count))", systemImage: "folder.badge.gearshape").font(Tipo.sans(15, .medium))
                }
            }
            if !a.hechos.isEmpty {
                Button { a.deshacer() } label: {
                    Label("Deshacer lo último", systemImage: "arrow.uturn.backward").font(Tipo.sans(15, .medium))
                }
            }
        }
    }
}
