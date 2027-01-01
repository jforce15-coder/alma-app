import SwiftUI
import UIKit

extension Notification.Name {
    /// Buscar en mi teléfono: la hoja con lo que Alma busca, lo que encontró y cuál usó (BuscarTelefono.swift).
    static let abrirBuscarTelefono = Notification.Name("alma.buscarTelefono.abrir")
}

/// La hoja de Buscar en mi teléfono (Juan, 31-dic-2026): qué está buscando, con «No buscar»; después, la respuesta de Alma, las
/// fotos y los archivos que encontró, cuál usó, cuáles se quedaron en el teléfono y qué no pudo ver, con el botón que lo arregla.
/// Decisión 260 del Hub (docs/decisiones/260-alma-busca-en-tu-telefono.md).
struct BuscarTelefonoVista: View {
    @ObservedObject private var b = BuscarTelefono.shared
    @Environment(\.dismiss) private var cerrar
    @State private var carpetas = false
    private let t = Tema.tintas(sobre: TemaReglas.fondo)

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                cabeza
                if !b.respuesta.isEmpty {
                    Text(b.respuesta).font(Tema.letra(TemaReglas.cuerpo)).foregroundStyle(t.principal).textSelection(.enabled)
                }
                if case .fallo(let e) = b.paso { Text(e).font(Tema.letra(TemaReglas.cuerpo)).foregroundStyle(t.principal) }
                ForEach(b.hallazgos) { HallazgoFila(h: $0, listo: b.paso == .listo) }
                if !b.noPude.isEmpty { loQueNoVio }
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Tema.color(TemaReglas.fondo).ignoresSafeArea())
        .environment(\.colorScheme, .light)
        .sheet(isPresented: $carpetas) { CarpetasBuscarVista().presentationDragIndicator(.visible) }
        .onDisappear { if b.trabajando { b.cancelar() } else { b.limpiar() } }
    }

    private var cabeza: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Text(b.trabajando ? "Buscando en tu iPhone" : "Tu iPhone").font(Tema.letra(TemaReglas.titulo)).foregroundStyle(t.principal)
                if b.trabajando { ProgressView().accessibilityLabel("Buscando") }
                Spacer(minLength: 0)
                Button(b.paso == .buscando ? "No buscar" : "Listo") { cerrar() }
                    .font(Tema.letra(TemaReglas.cuerpo, .seminegrita)).foregroundStyle(t.acento).frame(minHeight: 44)
            }
            if !b.que.isEmpty {
                Text("Lo que busco: " + b.que.joined(separator: ", ")).font(Tema.letra(TemaReglas.cuerpo)).foregroundStyle(t.suave)
            }
            if b.trabajando {
                Text(b.paso == .leyendo ? "Alma está leyendo lo que encontré." : "Busco aquí, en tu teléfono. A Alma solo le mando lo que encaja; no se guarda.")
                    .font(Tema.letra(TemaReglas.nota)).foregroundStyle(t.suave)
            }
        }
    }

    private var loQueNoVio: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Lo que no pude ver").font(Tema.letra(TemaReglas.subtitulo)).foregroundStyle(t.principal)
            ForEach(b.noPude, id: \.self) { n in
                Text(n.frase).font(Tema.letra(TemaReglas.cuerpo)).foregroundStyle(t.suave)
            }
            if b.noPude.contains(.fotosSinPermiso) || b.noPude.contains(.fotosLimitado) {
                boton("Dar acceso a Fotos") { if let u = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(u) } }
            }
            if b.noPude.contains(.archivosSinCarpeta) || b.noPude.contains(.archivosSinPermiso) {
                boton("Elegir mis carpetas") { carpetas = true }
            }
        }
    }

    private func boton(_ s: String, _ f: @escaping () -> Void) -> some View {
        Button(action: f) { Text(s).font(Tema.letra(TemaReglas.cuerpo, .seminegrita)).foregroundStyle(t.acento).frame(minHeight: 44) }
    }
}

/// Pone la hoja en la pantalla principal (ContentView): sale sola cuando la app toma un pedido; la llamada se baja, sigue.
struct HojaBuscarTelefono: ViewModifier {
    @Binding var abierta: Bool
    @Binding var llamadaOculta: Bool

    func body(content: Content) -> some View {
        content
            .background { Color.clear.sheet(isPresented: $abierta) { BuscarTelefonoVista().presentationDragIndicator(.visible).presentationCornerRadius(28) } }
            .onReceive(NotificationCenter.default.publisher(for: .abrirBuscarTelefono)) { _ in llamadaOculta = true; abierta = true }
    }
}

private struct HallazgoFila: View {
    let h: BuscarTelefono.Hallazgo
    let listo: Bool
    @State private var mini: UIImage?
    private let t = Tema.tintas(sobre: TemaReglas.fondo)

    private var titulo: String {
        switch h.clase {
        case .captura: return "Captura"
        case .documento: return "Documento"
        case .foto: return "Foto"
        case .archivo: return h.nombre
        }
    }
    private var nota: String {
        if !h.salio { return "Se quedó en tu teléfono: puede tener personas." }
        if h.usada { return "Alma usó esta" }
        return listo ? "Alma la vio" : ""
    }

    var body: some View {
        HStack(spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Tema.color(TemaReglas.blanco))
                if let mini { Image(uiImage: mini).resizable().scaledToFill() } else {
                    Image(systemName: h.clase == .archivo ? "doc.text" : "photo").font(.system(size: 24)).foregroundStyle(t.suave)
                }
            }
            .frame(width: 84, height: 108)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(titulo).font(Tema.letra(TemaReglas.cuerpo, .seminegrita)).foregroundStyle(t.principal).lineLimit(2)
                if let f = h.fecha { Text(f.formatted(date: .long, time: .omitted)).font(Tema.letra(TemaReglas.nota)).foregroundStyle(t.suave) }
                if !nota.isEmpty { Text(nota).font(Tema.letra(TemaReglas.nota, h.usada ? .seminegrita : nil)).foregroundStyle(h.usada ? t.acento : t.suave) }
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
        .onAppear {
            guard h.clase != .archivo, mini == nil else { return }
            MiniaturasFotos.shared.pedir(h.id, lado: 108) { if let i = $0 { mini = i } }
        }
    }
}

/// Las carpetas de Archivos donde Alma puede buscar. Se abre desde la hoja de la búsqueda y desde Ordenar › Archivos.
struct CarpetasBuscarVista: View {
    @ObservedObject private var c = CarpetasBuscar.shared
    @State private var eligiendo = false
    private let t = Tema.tintas(sobre: TemaReglas.fondo)

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("Dónde busca Alma").font(Tema.letra(TemaReglas.titulo)).foregroundStyle(t.principal)
                Text("El iPhone solo deja ver las carpetas que tú eliges. Elige iCloud Drive, En mi iPhone o las que quieras, una vez; Alma solo lee ahí cuando le pides buscar algo.")
                    .font(Tema.letra(TemaReglas.cuerpo)).foregroundStyle(t.suave)
                ForEach(Array(c.nombres.enumerated()), id: \.offset) { i, n in
                    HStack {
                        Label(n, systemImage: "folder").font(Tema.letra(TemaReglas.cuerpo)).foregroundStyle(t.principal)
                        Spacer(minLength: 8)
                        Button("Quitar") { c.quitar(i) }.font(Tema.letra(TemaReglas.cuerpo)).foregroundStyle(t.acento).frame(minHeight: 44)
                            .accessibilityLabel("Quitar \(n)")
                    }
                }
                if let o = OrdenarArchivos.shared.carpetaNombre {
                    Text("También la de Ordenar: \(o)").font(Tema.letra(TemaReglas.nota)).foregroundStyle(t.suave)
                }
                Button { eligiendo = true } label: {
                    Text("Agregar una carpeta").font(Tema.letra(TemaReglas.cuerpo, .seminegrita)).foregroundStyle(t.acento).frame(minHeight: 44)
                }
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Tema.color(TemaReglas.fondo).ignoresSafeArea())
        .environment(\.colorScheme, .light)
        .sheet(isPresented: $eligiendo) { SelectorCarpeta { u in c.sumar(u) }.ignoresSafeArea() }
    }
}
