import Foundation

/// La ÚNICA salida de Buscar en mi teléfono (BuscarTelefono.swift): la acción telefonoBusca del Hub, con la sesión de Juan.
/// { que: "tomar" } trae qué buscar; { que: "entregar" } manda lo que arma BuscarTelefonoReglas.entrega (pocas cosas,
/// reducidas, nunca con personas) y trae la respuesta de Alma; { que: "soltar" } quita el pedido. Nada queda en el teléfono:
/// sin caché ni cookies. Hay un check en testflight.yml («Probar Buscar en mi teléfono»).
/// Decisión 260 del Hub (docs/decisiones/260-alma-busca-en-tu-telefono.md).
enum BuscarTelefonoHub {
    private static let red: URLSession = {
        let c = URLSessionConfiguration.ephemeral
        c.urlCache = nil
        return URLSession(configuration: c)
    }()

    static func pedir(_ cuerpo: [String: Any], segundos: Double) async -> [String: Any]? {
        guard Senal.shared.hayRed, let url = Llave.leer("voz_url"), let token = Llave.leer("voz_token"), let sesion = Llave.leer("voz_sesion"),
              let u = URL(string: url), u.scheme == "https" else { return nil }
        var b = cuerpo
        b["hub"] = 1; b["action"] = "telefonoBusca"; b["token"] = token; b["session"] = sesion; b["dispositivo"] = "iPhone"
        var r = URLRequest(url: u)
        r.httpMethod = "POST"; r.timeoutInterval = segundos
        r.setValue("text/plain;charset=utf-8", forHTTPHeaderField: "Content-Type")
        r.httpBody = try? JSONSerialization.data(withJSONObject: b)
        guard let (d, _) = try? await red.data(for: r) else { return nil }
        return try? JSONSerialization.jsonObject(with: d) as? [String: Any]
    }
}
