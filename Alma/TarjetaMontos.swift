import Foundation

/// Los montos de la Tarjeta de Alma en la hoja «Tarjeta» (TarjetaTelefonoVista.swift). Son del Hub (Decisión 071): aquí se
/// leen al abrir y se guardan solos poco después del último toque en − o +. Si el Hub no los guardó, vuelven los de antes.
final class TarjetaMontos: ObservableObject {
    static let shared = TarjetaMontos()
    typealias R = TarjetaTelefonoReglas

    /// Los que se ven (nil: todavía no llegan del Hub).
    @Published private(set) var montos: R.Montos?
    @Published private(set) var aviso = ""
    /// Los últimos que confirmó el Hub.
    private(set) var delHub: R.Montos?
    private var espera: DispatchWorkItem?
    /// Sube con cada toque: una respuesta de antes no pisa lo que se tocó después.
    private var toque = 0

    func cargar() {
        aviso = ""
        let mio = toque
        SesionesAgentes.shared.tarjetaMontos { [weak self] m, error in
            guard let self, self.toque == mio else { return }
            if let m { self.confirmar(m) } else { self.aviso = error ?? "No pude leer los montos: revisa tu conexión." }
        }
    }

    func mover(_ cual: R.Cual, mas: Bool) {
        guard let m = montos else { return }
        toque += 1
        aviso = ""
        montos = R.mover(m, cual, mas: mas)
        espera?.cancel()
        let t = DispatchWorkItem { [weak self] in self?.guardarYa() }
        espera = t
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8, execute: t)
    }

    /// Al cerrar la hoja no se espera: lo pendiente sale ya.
    func guardarYa() {
        guard espera != nil else { return }
        espera?.cancel()
        espera = nil
        guard let m = montos, m != delHub else { return }
        let mio = toque
        SesionesAgentes.shared.tarjetaMontos(guardar: m) { [weak self] r, error in
            guard let self, self.toque == mio else { return }
            if let r, error == nil { self.confirmar(r); return }
            self.montos = self.delHub
            self.aviso = error ?? "No se guardaron los montos: revisa tu conexión y prueba otra vez."
        }
    }

    private func confirmar(_ m: R.Montos) {
        delHub = m
        montos = m
        NotificationCenter.default.post(name: TarjetaTelefono.cambio, object: nil)
    }
}
