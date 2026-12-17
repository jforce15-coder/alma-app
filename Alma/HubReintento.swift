import Foundation

/// Una llamada al Hub que, si es una lectura y Google no la corrió o se agotó el tiempo, se pide una vez más tras una espera
/// corta. Qué es lectura y cuándo repetir lo decide HubReintentoReglas; los envíos salen una sola vez, como siempre.
enum HubReintento {
    static func pedir(_ r: URLRequest, _ fin: @escaping (Data?, URLResponse?, Error?) -> Void) {
        let cuerpo = r.httpBody.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] } ?? [:]
        func intentar(_ intento: Int) {
            URLSession.shared.dataTask(with: r) { d, resp, err in
                let texto = d.flatMap { String(data: $0.prefix(4096), encoding: .utf8) }
                if HubReintentoReglas.reintentar(cuerpo: cuerpo, intento: intento, codigo: (err as NSError?)?.code,
                                                 http: (resp as? HTTPURLResponse)?.statusCode, texto: texto) {
                    DispatchQueue.global().asyncAfter(deadline: .now() + HubReintentoReglas.espera) { intentar(intento + 1) }
                    return
                }
                fin(d, resp, err)
            }.resume()
        }
        intentar(0)
    }
}
