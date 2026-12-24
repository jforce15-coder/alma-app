import AVFoundation
import SwiftUI
import UIKit

/// Modo creador de la Cámara (CreadorCamaraReglas): la página del Hub a pantalla completa. Si se abre desde un rollo, sus tomas
/// van primero como cuadros clave chicos (Tu material); el video completo se queda en el teléfono.
struct CreadorCamaraVista: View {
    typealias C = CreadorCamaraReglas
    let rolloId: UUID
    @Environment(\.dismiss) private var cerrar
    @State private var material: String?

    var body: some View {
        ZStack(alignment: .topTrailing) {
            if let material {
                PanelWeb(url: C.direccion, material: material)
                    .ignoresSafeArea(edges: .bottom)
            } else {
                VStack(spacing: 10) {
                    ProgressView().tint(EstiloCamara.ambar)
                    Text("Preparando tu material…").font(EstiloCamara.mono(13)).foregroundStyle(EstiloCamara.gris)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            Button { cerrar() } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 16, weight: .semibold))
                    .frame(width: 44, height: 44)
                    .background(.ultraThinMaterial, in: Circle())
            }
            .foregroundStyle(Color.white)
            .accessibilityLabel("Cerrar el Modo creador")
            .padding(.trailing, 14)
            .padding(.top, 6)
        }
        .background(EstiloCamara.negro.ignoresSafeArea())
        .preferredColorScheme(.dark)
        .task { material = await Self.cuadros(RollosCamara.shared.rollo(rolloId)) }
    }

    /// Las tomas del rollo, hechas cuadros clave JPEG de 384 px con su segundo (dentro del recorte de cada toma).
    static func cuadros(_ r: CamaraReglas.Rollo?) async -> String {
        guard let r else { return "[]" }
        var lista: [C.Material] = []
        var nv = 0, nf = 0
        for t in r.tomas.prefix(C.maxMaterial) {
            let u = RollosCamara.archivo(r, t.archivo)
            if t.tipo == .foto {
                nf += 1
                let d = await Task.detached(priority: .utility) { CamaraImagen.reducida(u, lado: C.lado).flatMap { UIImage(cgImage: $0).jpegData(compressionQuality: C.calidad) } }.value
                if let d { lista.append(C.Material(tipo: "foto", nombre: C.nombreToma(nf, video: false), dur: 0, cuadros: [C.Cuadro(s: 0, jpeg: d)])) }
            } else {
                nv += 1
                let dur = max(0, t.fin - t.inicio)
                let g = AVAssetImageGenerator(asset: AVURLAsset(url: u))
                g.appliesPreferredTrackTransform = true
                g.maximumSize = CGSize(width: C.lado, height: C.lado)
                let revelado = ReveladoCamara.plan(r, t)   // un Moment sin color encima va con el look del rollo
                var cs: [C.Cuadro] = []
                for s in C.segundosClave(dur) {
                    if let cg = try? await g.image(at: CMTime(seconds: t.inicio + s, preferredTimescale: 600)).image,
                       let d = UIImage(cgImage: revelado.map { ReveladoCamara.imagen(cg, $0) } ?? cg).jpegData(compressionQuality: C.calidad) { cs.append(C.Cuadro(s: s, jpeg: d)) }
                }
                if !cs.isEmpty { lista.append(C.Material(tipo: "video", nombre: C.nombreToma(nv, video: true), dur: dur, cuadros: cs)) }
            }
        }
        return C.json(lista)
    }
}
