import Foundation

/// La Ficha del teclado (Hub teclado.js, acción tecladoFicha; TecladoAlmaReglas.swift): la app, con la sesión del principal,
/// le pide al Hub una llave que solo sirve para que el Teclado de Alma mejore textos, y la deja en el llavero compartido
/// (TecladoLlavero) junto con la dirección del Hub. Así el teclado nunca tiene la sesión. Se pide al abrir Alma con sesión
/// (VozNativa.configurar) si no hay ficha o si vence en menos de 7 días. En la misma llamada va la medida que anotó el
/// teclado (cuántas veces salió la barrita, con o sin teclado físico): la manda la app, no el teclado.
/// Si quien abrió la app no es el principal, el Hub dice que no y no queda nada guardado.
enum TecladoFicha {
    private static var pidiendo = false

    static func alDia() {
        DispatchQueue.main.async {
            guard !pidiendo, let url = Llave.leer("voz_url"), let token = Llave.leer("voz_token"), let sesion = Llave.leer("voz_sesion"),
                  let u = TecladoAlmaReglas.urlValida(url) else { return }
            let vence = TecladoLlavero.leer("vence").flatMap(Double.init)
            let tiene = TecladoAlmaReglas.fichaValida(TecladoLlavero.leer("ficha"))
            let renovar = TecladoAlmaReglas.renovarFicha(tiene: tiene, vence: vence, ahora: Date().timeIntervalSince1970)
            let medida = TecladoLlavero.medida()
            let enviar = TecladoAlmaReglas.hayQueEnviar(medida)
            guard renovar || enviar else { return }
            var b: [String: Any] = ["hub": 1, "action": "tecladoFicha", "token": token, "session": sesion, "app": "alma", "renovar": renovar]
            if enviar, let d = try? JSONEncoder().encode(medida), let o = try? JSONSerialization.jsonObject(with: d) { b["medida"] = o }
            guard let cuerpo = try? JSONSerialization.data(withJSONObject: b) else { return }
            pidiendo = true
            var r = URLRequest(url: u)
            r.httpMethod = "POST"; r.timeoutInterval = 20; r.httpBody = cuerpo
            r.setValue("text/plain;charset=utf-8", forHTTPHeaderField: "Content-Type")
            URLSession.shared.dataTask(with: r) { d, _, _ in
                let j = d.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
                DispatchQueue.main.async {
                    pidiendo = false
                    guard let j, (j["ok"] as? Bool) == true else { return }
                    if let f = j["ficha"] as? String, TecladoAlmaReglas.fichaValida(f) {
                        TecladoLlavero.guardar("url", u.absoluteString)
                        TecladoLlavero.guardar("ficha", f)
                    }
                    if let v = (j["vence"] as? NSNumber)?.doubleValue { TecladoLlavero.guardar("vence", String(v / 1000)) }
                    if enviar {
                        var m = TecladoLlavero.medida()
                        m.enviadas = medida.veces
                        TecladoLlavero.guardarMedida(m)
                    }
                }
            }.resume()
        }
    }
}
