import SwiftUI
import UIKit

/// Las Sessions de Moments en el teléfono (lógica en SessionMomentsReglas.swift): guarda lo que la persona corrige, en un archivo
/// privado junto a los rollos y fuera del respaldo de iCloud, y hace el video de una Session. No arma video por su cuenta: hace
/// un Recopilado (RollosCamara.recopilar) con la receta Editorial, y lo arma y exporta CamaraVideo, como cualquier rollo.
@MainActor
final class SessionMoments: ObservableObject {
    static let shared = SessionMoments()
    typealias S = SessionMomentsReglas

    @Published private(set) var ajustes: S.Ajustes

    private static var archivo: URL { RollosCamara.raiz.deletingLastPathComponent().appendingPathComponent("sessions.json") }

    private init() {
        ajustes = (try? Data(contentsOf: Self.archivo)).flatMap { try? JSONDecoder().decode(S.Ajustes.self, from: $0) } ?? S.Ajustes()
    }

    /// Aplica lo corregido y dice si quedó escrito en el teléfono.
    @discardableResult
    func cambiar(_ n: S.Ajustes) -> Bool {
        guard n != ajustes else { return true }
        guard let data = try? JSONEncoder().encode(n) else { return false }
        ajustes = n
        var u = Self.archivo
        try? FileManager.default.createDirectory(at: u.deletingLastPathComponent(), withIntermediateDirectories: true)
        guard (try? data.write(to: u, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])) != nil else { return false }
        var v = URLResourceValues()
        v.isExcludedFromBackup = true
        try? u.setResourceValues(v)
        return true
    }

    /// Mientras se hace el archivo, la pantalla no se apaga: apagada, iOS lo corta. Al terminar queda como estaba.
    private(set) var despierta = false
    private var antes = false

    func ponerDespierta(_ on: Bool) {
        guard despierta != on else { return }
        if on { antes = UIApplication.shared.isIdleTimerDisabled }
        despierta = on
        UIApplication.shared.isIdleTimerDisabled = on || antes
    }

    nonisolated static func grabado(_ e: RecopiladoReglas.Elegible) -> S.Grabado {
        S.Grabado(id: e.id, creado: e.creado, duracion: e.toma.duracion, zona: e.toma.zona)
    }

    /// El rollo del video ya hecho de una Session, si todavía existe.
    func video(_ s: S.Session) -> UUID? { s.video.flatMap { RollosCamara.shared.rollo($0)?.id } }

    /// Un toque: escoge, ordena, recorta y viste. Devuelve el rollo del video, o nil si no se pudo juntar o no quedó escrito.
    func hacerVideo(_ s: S.Session, de todos: [RecopiladoReglas.Elegible]) async -> VideoDeSession? {
        let porId = Dictionary(todos.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        // Solo se miran los que se grabaron casi seguidos; con la miniatura, que ya está hecha para la cuadrícula.
        var huellas: [UUID: [Double]] = [:]
        for id in S.porMirar(s) {
            if let e = porId[id], let img = await RollosCamara.shared.miniatura(e.rollo, e.toma)?.cgImage { huellas[id] = Self.huella(img) }
        }
        let eleccion = S.elegir(s, huellas: huellas)
        let titulo = S.portada(s)
        guard let r = await RollosCamara.shared.recopilar(eleccion.ids.compactMap { porId[$0] }, minimo: 1, vestir: { S.vestir($0, titulo: titulo) }) else { return nil }
        cambiar(S.conVideo(s, r.id, ajustes))
        return VideoDeSession(id: r.id, aviso: S.aviso(eleccion, sinLeer: eleccion.ids.count - r.tomas.count))
    }

    /// La imagen en 8 × 8 puntos de color, de 0 a 1.
    private static func huella(_ img: CGImage) -> [Double] {
        let n = 8
        var px = [UInt8](repeating: 0, count: n * n * 4)
        let listo = px.withUnsafeMutableBytes { b -> Bool in
            guard let espacio = CGColorSpace(name: CGColorSpace.sRGB),
                  let c = CGContext(data: b.baseAddress, width: n, height: n, bitsPerComponent: 8, bytesPerRow: n * 4, space: espacio,
                                    bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return false }
            c.interpolationQuality = .high
            c.draw(img, in: CGRect(x: 0, y: 0, width: n, height: n))
            return true
        }
        return listo ? px.indices.filter { $0 % 4 != 3 }.map { Double(px[$0]) / 255 } : []
    }
}

/// El video de una Session, para abrirlo: su rollo y lo que hay que decir de lo que se escogió.
struct VideoDeSession: Identifiable, Hashable {
    let id: UUID
    var aviso: String? = nil
}
