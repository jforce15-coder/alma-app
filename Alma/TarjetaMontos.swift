import Foundation

/// Los montos de la Tarjeta de Alma en la hoja «Tarjeta» (TarjetaTelefonoVista.swift). Son del Hub (Decisión 071): aquí se
/// leen al abrir y se guardan solos poco después del último toque en − o +, uno a la vez (R.Guardado). Si el Hub no los guardó,
/// se quedan a la vista con el aviso y «Probar otra vez».
final class TarjetaMontos: ObservableObject {
    static let shared = TarjetaMontos()
    typealias R = TarjetaTelefonoReglas

    @Published private var g = R.Guardado()
    @Published private(set) var aviso = ""
    private var espera: DispatchWorkItem?

    /// Los que se ven (nil: todavía no llegan del Hub).
    var montos: R.Montos? { g.montos }
    /// Los últimos que confirmó el Hub.
    var delHub: R.Montos? { g.delHub }

    func cargar() {
        guard !g.fallo, !g.enCamino else { return }   // el aviso de un guardado que falló no se borra solo
        aviso = ""
        let antes = delHub
        SesionesAgentes.shared.tarjetaMontos { [weak self] m, error in
            guard let self, !self.g.enCamino, self.delHub == antes else { return }   // se guardó algo mientras tanto: esto ya es viejo
            if let m { self.g.llegaron(m); self.alDia() } else { self.aviso = error ?? "No pude leer los montos: revisa tu conexión." }
        }
    }

    func mover(_ cual: R.Cual, mas: Bool) {
        guard montos != nil else { return }
        aviso = ""
        g.mover(cual, mas: mas)
        espera?.cancel()
        let t = DispatchWorkItem { [weak self] in self?.mandar() }
        espera = t
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8, execute: t)
    }

    /// Al cerrar la hoja no se espera: lo pendiente sale ya.
    func guardarYa() {
        guard espera != nil else { return }
        mandar()
    }

    /// «Probar otra vez»: guardar lo que quedó sin guardar o volver a leerlos.
    func otraVez() { if g.fallo { mandar() } else { cargar() } }

    private func mandar() {
        espera?.cancel()
        espera = nil
        guard let m = g.mandar() else { return }
        aviso = ""
        SesionesAgentes.shared.tarjetaMontos(guardar: m) { [weak self] r, error in
            guard let self else { return }
            let falta = self.g.contesto(error == nil ? r : nil, mandado: m)
            if self.g.fallo { self.aviso = error ?? "No se guardaron los montos: revisa tu conexión."; return }
            self.alDia()
            if falta, self.espera == nil { self.mandar() }   // con un toque reciente, lo manda su propia espera
        }
    }

    private func alDia() { NotificationCenter.default.post(name: TarjetaTelefono.cambio, object: nil) }
}
