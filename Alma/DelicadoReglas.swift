import Foundation

/// La única lista de lo delicado: lo que actúa sobre una cuenta, una reserva o el dinero. La usan las manos al tocar (el texto
/// del botón y la dirección del enlace; ManosAlma.script, `riesgo`) y la pestaña prestada al abrir una dirección
/// (PrestamoReglas). Palabras en minúscula, sin acentos y separadas por un espacio; cada renglón se une con «|».
/// Los casos de los dos lados están en Pruebas/Manos/delicado.json: los corren Pruebas/NavegadorIsla (Swift) y
/// Pruebas/Manos/pagina.mjs (Chromium).
enum DelicadoReglas {
    /// En un botón, en un enlace y en una dirección.
    static let accion = #"""
salir|sair|exit|log ?out|log ?off|sign ?out|sign ?off|se deconnecter|deconnexion|desconectar(?:me|se)?
(?:cerrar|cierra|encerrar|close) ?(?:la |mi |tu |su |my |your |the |a )?(?:sesion|sesiones|sessao|cuenta|account|session)|(?:cuenta|account) (?:cerrar|close)
borrar\w*|borra|eliminar\w*|elimina|delete|remove|erase|destroy|supprimer|excluir
cancelar\w*|cancela|cancel|annuler|anular|anula|revocar|revoke
confirmar\w*|confirma|confirm
pagar|paga|pay|comprar|buy|place ?order|(?:realizar|hacer) (?:el |mi |un )?pedido|order (?:new|create|confirm|place|pay)|contratar|firmar
enviar|envia|send|submit|publicar|publica|publish
transferir|transfiere|transfer|reembolsar|reembolso|refund|withdraw|donar|donate
unsubscribe|unsuscribe|desuscribir\w*|desuscribe|dar(?:me|se|te)? de baja
desactivar\w*|desactiva|deactivate|disable|desativar
aceptar|acepta|accept|approve|aprobar|aprueba|autorizar|authorize|rechazar|rechaza|reject|decline
"""#
    /// Solo en una dirección: en un texto también nombran algo que se lee («Payments», «Deleted items»).
    static let ruta = #"""
delete\w*|remove\w*|logout\w*|checkout\w*|purchase\w*|payments?|pago|borrado|unsubscribe\w*|deactivate\w*|cerrarsesion
"""#
    /// Un tramo de una dirección que es para leer: un artículo de ayuda o una política.
    static let lectura = #"""
^(?:como|how|what|why|when|cuando|que|por que|guia|guide)(?: \w+){2,}$
\b(?:policy|policies|politica|politicas|terminos|terms|faqs?)\b
"""#
    /// Lo que se escribe en un buscador no cuenta: «?q=como borrar».
    static let busca = #"""
^(?:q|query|search|buscar|busqueda|s|k|keyword|keywords|term)$
"""#

    static func patron(_ s: String) -> String { s.split(separator: "\n").joined(separator: "|") }
    /// Lo que va antes de las manos, en el mismo mundo: la lista, sin copiarla.
    static var js: String {
        let d = ["accion": patron(accion), "ruta": patron(ruta), "lectura": patron(lectura), "busca": patron(busca)]
        let j = (try? JSONSerialization.data(withJSONObject: d)).flatMap { String(data: $0, encoding: .utf8) } ?? "null"
        return "\n;var DELICADO = " + j + ";\n"
    }

    /// Lo que dice una dirección que hace algo con solo abrirla, o nil. Cuentan la ruta, lo que va después de «?» y una ruta
    /// después de «#»; no el sitio ni un ancla. La misma cuenta que `enRuta` en ManosAlma.script.
    static func enRuta(_ url: String) -> String? {
        guard let i = url.range(of: "://") else { return nil }
        let resto = url[i.upperBound...]
        guard let corte = resto.firstIndex(where: { "/?#".contains($0) }) else { return nil }
        let partes = resto[corte...].split(separator: "#", maxSplits: 1, omittingEmptySubsequences: false).map(String.init)
        var v = trozos(partes[0])
        if partes.count > 1, partes[1].hasPrefix("/") || partes[1].hasPrefix("!") { v += trozos(partes[1]) }
        return primero("\\b(?:" + patron(accion) + "|" + patron(ruta) + ")\\b", v.joined(separator: " "))
    }
    private static func trozos(_ r: String) -> [String] {
        let p = r.split(separator: "?", maxSplits: 1, omittingEmptySubsequences: false).map(String.init)
        let camino = descifra(p[0]).split(separator: "/").map { voces(String($0)) }.filter { primero(patron(lectura), $0) == nil }
        guard p.count > 1 else { return camino }
        return camino + p[1].split(whereSeparator: { "&;".contains($0) }).filter {
            primero(patron(busca), voces(descifra(String($0.split(separator: "=", omittingEmptySubsequences: false)[0])))) == nil
        }.map { voces(descifra(String($0))) }
    }
    /// Dos veces: «%62orrar» también se lee. Con algo mal escrito se leen al menos las letras sencillas.
    private static func descifra(_ s: String) -> String {
        var t = s
        for _ in 0..<2 {
            if let d = t.removingPercentEncoding { t = d; continue }
            for c in UInt8(0x20)...UInt8(0x7e) { t = t.replacingOccurrences(of: "%" + String(c, radix: 16), with: String(UnicodeScalar(c)), options: .caseInsensitive) }
        }
        return t
    }
    /// «cerrarSesión» → «cerrar sesion».
    static func voces(_ s: String) -> String {
        s.replacingOccurrences(of: "([a-z])([A-Z])", with: "$1 $2", options: .regularExpression)
            .lowercased().folding(options: .diacriticInsensitive, locale: Locale(identifier: "es"))
            .replacingOccurrences(of: "[^a-z0-9]+", with: " ", options: .regularExpression).trimmingCharacters(in: .whitespaces)
    }
    private static func primero(_ patron: String, _ t: String) -> String? { t.range(of: patron, options: .regularExpression).map { String(t[$0]) } }
}
