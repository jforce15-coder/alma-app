import Foundation

/// La única lista de lo delicado: lo que actúa sobre una cuenta, una reserva o el dinero. La usan las manos al tocar (el texto
/// del botón y la dirección del enlace; ManosAlma.script, `riesgo`) y la pestaña prestada al abrir una dirección
/// (PrestamoReglas). Palabras en minúscula, sin acentos y separadas por un espacio; cada renglón se une con «|».
/// Los casos de los dos lados están en Pruebas/Manos/delicado.json: los corren Pruebas/NavegadorIsla (Swift) y
/// Pruebas/Manos/pagina.mjs (Chromium).
/// `accion`, `campo` y las rutas de EntrarReglas.entradaRE son las mismas del Hub (pideclaro.js y sesiones.js): .github/listas-del-hub.py
/// guarda su huella. Si cambias una, cambia la del Hub y la huella en los dos.
enum DelicadoReglas {
    /// En un botón, en un enlace y en una dirección.
    static let accion = #"""
salir|sair|exit|log ?out|log ?off|sign ?out|sign ?off|se deconnecter|deconnexion|desconectar(?:me|se)?
(?:cerrar|cierra|encerrar|close|terminar|terminate|end) ?(?:(?:las?|los|mis?|tus?|sus?|my|your|the|a|all|tod[ao]s?|other|otras?|demas|every|activas?|active|abiertas?|open) ){0,5}(?:sesion|sesiones|sessao|sessoes|cuentas?|accounts?|sessions?)|(?:cuenta|account) (?:cerrar|close)
borrar\w*|borra|eliminar\w*|elimina|delete|remove|erase|destroy|supprimer|excluir
cancelar\w*|cancela|cancel|annuler|anular|anula|revocar|revoke
confirmar\w*|confirma|confirm|estoy segur[oa]|i ?(?:m|am) sure|proceder|proceed
pagar|paga|pay|comprar|buy|place ?order|(?:realizar|hacer) (?:el |mi |un )?pedido|order (?:new|create|confirm|place|pay)|contratar|firmar
enviar|envia|send|submit|publicar|publica|publish
transferir|transfiere|transfer|reembolsar|reembolso|refund|withdraw|donar|donate
unsubscribe|unsuscribe|desuscribir\w*|desuscribe|dar(?:me|se|te)? de baja
desactivar\w*|desactiva|deactivate|disable|desativar
aceptar|acepta|accept|approve|aprobar|aprueba|autorizar|authorize|rechazar|rechaza|reject|decline
(?:connect|link|conectar?|conecta|vincular?|vincule) (?:(?:la|el|tu|mi|your|my|a|the|un|una|with|con) ){0,2}(?:crypto )?(?:wallets?|billeteras?|monederos?|metamask|walletconnect)
sign (?:(?:the|this|a|in with) )?(?:messages?|transactions?|requests?|typed data)|signature request|firma (?:(?:el|la|este|esta|un|una) )?(?:mensaje|transaccion)
(?:vincular?|vincule|link|pair|emparejar?|enlazar?|asociar?|conectar?|connect|registrar?|register|add|agregar?|anadir|anade|trust) (?:(?:la|el|un|una|tu|mi|your|my|a|an|this|the|new|este|otro|another|nuevo) ){0,3}(?:dispositivos?|devices?)
(?:instalar?|instale|install) (?:(?:la|el|un|una|tu|mi|your|my|a|the|this|este|new|nuevo|config\w*|mdm|de) ){0,3}(?:perfil|perfiles|profiles?|certificados?|certificates?)
"""#
    /// Un campo que solo llena Juan, por su nombre (`sensible` en ManosAlma.script): claves, tokens y códigos.
    static let campo = #"""
claves?|tokens?
nips?|e ?pin|cvv ?2?|cvc ?2?|clave (?:dinamica|digital|bancaria|unica|temporal|telefonica|del banco|de la tarjeta)|token (?:digital|dinamico|bancario|movil|fisico|del? (?:mi |tu )?banco)|(?:bank|banking|hardware|soft|digital) token
codigos? (?:(?:de|del|para|la|el|tu|su) ){0,3}(?:activ|vincul|autori[zc]|emparej|enla[zc]|asoci|conect|conex)\w*|(?:activation|activate|linking|link|pairing|pair|authori[sz]\w+|device|user|enrol?lment) (?:codes?|pins?)|codes? (?:to|for) (?:activat|link|pair|authori|verif|confirm|sign|log)\w*
"""#
    /// Lo que contesta que sí, sin decir a qué: cuenta si la pregunta de al lado es delicada.
    static let responde = #"""
si|yes|ok|okay|ja|oui|sim|claro|vale|adelante|de acuerdo|entendido|got it|seguro|continuar|continue|listo|done
"""#
    /// Solo en una dirección: en un texto también nombran algo que se lee («Payments», «Deleted items»).
    static let ruta = #"""
delete\w*|remove\w*|logout\w*|checkout\w*|purchase\w*|payments?|pago|borrado|unsubscribe\w*|deactivate\w*|cerrarsesion
"""#
    /// Esto pide tal cual, en cualquier parte de una dirección: también el sitio («checkout.…»), un ancla o un guion de la página.
    static let siempre = #"""
checkout|/pay\b|/pago\b|payment|purchase|/delete|/remove|/borrar|/eliminar|unsubscribe|place-?order
/order/(?:new|create|confirm|place|pay)\b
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

    /// Letras de otros alfabetos que se ven como las nuestras, cada una con la suya, y las que no se ven.
    static let letras = "аaвbеeкkмmнhоoрpсcтtуyхxіiјjѕsԁdһhӏlɡgɑaıiαaβbεeζzνvιiκkμmοoρpτtυuχx"
    static let ocultas = "[\\u00ad\\u034f\\u061c\\u115f\\u1160\\u17b4\\u17b5\\u180b-\\u180e\\u200b-\\u200f\\u202a-\\u202e\\u2060-\\u206f\\u3164\\ufe00-\\ufe0f\\ufeff\\uffa0]"

    static func patron(_ s: String) -> String { s.split(separator: "\n").joined(separator: "|") }
    /// Lo que va antes de las manos, en el mismo mundo: la lista, sin copiarla.
    static var js: String {
        let d = ["accion": patron(accion), "campo": patron(campo), "responde": patron(responde), "ruta": patron(ruta), "lectura": patron(lectura), "busca": patron(busca), "siempre": patron(siempre), "letras": letras, "ocultas": ocultas]
        let j = (try? JSONSerialization.data(withJSONObject: d)).flatMap { String(data: $0, encoding: .utf8) } ?? "null"
        return "\n;var DELICADO = " + j + ";\n"
    }

    /// Lo que dice una dirección que hace algo con solo abrirla, o nil. Cuentan la ruta, lo que va después de «?» y una ruta
    /// después de «#»; el sitio y un ancla, solo con lo de `siempre`. La misma cuenta que `enRuta` en ManosAlma.script.
    static func enRuta(_ url: String) -> String? {
        if let x = primero("(?i)" + patron(siempre), url) { return voces(x) }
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
        claro(s).replacingOccurrences(of: "([a-z])([A-Z])", with: "$1 $2", options: .regularExpression)
            .lowercased().folding(options: .diacriticInsensitive, locale: Locale(identifier: "es"))
            .replacingOccurrences(of: "[^a-z0-9]+", with: " ", options: .regularExpression).trimmingCharacters(in: .whitespaces)
    }
    /// Como se ve: sin letras ocultas y con las de otro alfabeto cambiadas por las nuestras.
    static func claro(_ s: String) -> String {
        let l = Array(letras), par = Dictionary(stride(from: 0, to: l.count, by: 2).map { (l[$0], l[$0 + 1]) }, uniquingKeysWith: { a, _ in a })
        let t = s.replacingOccurrences(of: ocultas, with: "", options: .regularExpression).precomposedStringWithCompatibilityMapping
        return String(t.flatMap { c -> [Character] in
            if let x = par[c] { return [x] }
            if let m = String(c).lowercased().first, let x = par[m] { return Array(String(x).uppercased()) }
            return [c]
        })
    }
    private static func primero(_ patron: String, _ t: String) -> String? { t.range(of: patron, options: .regularExpression).map { String(t[$0]) } }
}
