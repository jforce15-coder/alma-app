import Foundation

/// La pestaña prestada: un pedido hecho en la isla del navegador lo hace el Navegador de Los 4 en esa misma pestaña, con la
/// sesión que Juan ya tiene ahí (Juan, 23-dic-2026: estar en una página «y a partir de ahí dar el comando»). Los demás
/// pedidos siguen en las pestañas de los agentes, con su almacén aparte. El préstamo es corto y cerrado:
///   · solo para ese pedido, y solo mientras el Hub dice que el Navegador tiene una parte de él;
///   · cada paso dice de qué pedido es (lo pone el Hub, Decisión 189); sin decirlo, va en la pestaña del agente;
///   · solo en ese sitio, el mismo con o sin «www», y nunca en un buscador: se mira al correr y otra vez antes de contestar;
///   · mirar, tocar, escribir y bajar, nunca la tarjeta ni los archivos;
///   · con la misma pausa de privacidad; cada «sí» de Juan vale para su botón y un solo toque (PermisoReglas);
///   · abrir una dirección que dice salir, borrar, pagar o algo así también pide su «sí»;
///   · termina con el pedido, con «Parar», al cerrar la pestaña o al vencer. Ante la duda, no hay préstamo.
/// Lógica pura: Pruebas/NavegadorIsla.
enum PrestamoReglas {
    struct Prestamo: Equatable {
        let pedido: String
        /// El sitio de la pestaña (SesionesReglas.sitio).
        let sitio: String
        let desde: Date
        /// El Hub ya nombró este pedido: desde entonces, dejar de verlo es que terminó.
        var visto = false
        /// Un «abrir» delicado que espera el sí de Juan, y el que ya lo tiene: esa dirección, una vez y por `duraSi`.
        private(set) var pideAbrir: String?
        private(set) var siAbrir: String?
        private(set) var siHasta: Date?
        mutating func pide(_ url: String?) { pideAbrir = url.map(PrestamoReglas.sinAncla) }
        /// `para`: lo que esperaba cuando Juan tocó el botón; si ya pide otra dirección, ese sí no vale.
        mutating func juanDijo(_ si: Bool, para: String?, ahora: Date) {
            guard let para, para == pideAbrir else { return }
            siAbrir = si ? para : nil; siHasta = ahora.addingTimeInterval(PrestamoReglas.duraSi); pideAbrir = nil
        }
        mutating func abrio() { siAbrir = nil; siHasta = nil }
        func puedeAbrir(_ url: String, ahora: Date) -> Bool { siAbrir == PrestamoReglas.sinAncla(url) && (siHasta.map { ahora < $0 } ?? false) }
        init(pedido: String, sitio: String, desde: Date) { self.pedido = pedido; self.sitio = sitio; self.desde = desde }
    }
    static let dura: TimeInterval = 2 * 3600
    /// Lo que se espera a que el Hub empiece a nombrar el pedido.
    static let espera: TimeInterval = 180
    /// Lo que vale el sí a un «abrir».
    static let duraSi: TimeInterval = 30 * 60

    static let pasos: Set<String> = ["abrir", "leer", "atras", "esperar", "enlaces", "tocar", "escribir", "bajar"]

    /// ¿Se presta? Con Los 4 quietos y el pedido recién aceptado: uno en la cola o repetido usa la pestaña del agente.
    static func presta(hecho: [String: Any], quietos: Bool, sitio: String, ahora: Date) -> Prestamo? {
        guard quietos, prestable(sitio), (hecho["ok"] as? Bool) == true, (hecho["ya"] as? Bool) != true, (hecho["en_cola"] as? Bool) != true,
              let p = hecho["pedido"] as? String, !p.isEmpty else { return nil }
        return Prestamo(pedido: p, sitio: sitio, desde: ahora)
    }

    /// Un buscador lleva a todos lados y su cuenta abre mucho más que esa página: ahí no se presta.
    static func prestable(_ sitio: String) -> Bool { !sitio.isEmpty && !NavegadorVozReglas.esBuscador(sitio) }

    private static func mapa(_ vista: [String: Any]) -> [String: Any]? { vista["mapa"] as? [String: Any] }

    /// ¿El paso que acaba de llegar es de este pedido? Lo dice el paso mismo (`pedido`, del Hub), y además el Navegador tiene
    /// tomada una parte de él. Sin decirlo (un Hub de antes, una prueba) o con otro, no.
    static func autoriza(_ vista: [String: Any], pedido: String?, _ p: Prestamo, ahora: Date) -> Bool {
        guard pedido == p.pedido, ahora.timeIntervalSince(p.desde) < dura, let m = mapa(vista), (m["pedido"] as? String) == p.pedido else { return false }
        return ((m["partes"] as? [[String: Any]]) ?? []).contains { ($0["rol"] as? String) == "navegador" && ($0["estado"] as? String) == "tomada" }
    }

    /// El préstamo después de cada latido: nil, terminó.
    static func sigue(_ vista: [String: Any], _ p: Prestamo, ahora: Date) -> Prestamo? {
        let hace = ahora.timeIntervalSince(p.desde)
        guard hace < dura else { return nil }
        if (mapa(vista)?["pedido"] as? String) == p.pedido { var q = p; q.visto = true; return q }
        return p.visto || hace > espera ? nil : p
    }

    /// ¿La dirección es de ese sitio? El mismo, con o sin «www»; otra parte del sitio (otro subdominio) es otro.
    static func enSitio(_ url: String, _ sitio: String) -> Bool { enSitio(URL(string: url), sitio) }
    static func enSitio(_ url: URL?, _ sitio: String) -> Bool {
        guard let u = url, u.scheme?.lowercased() == "https", var h = u.host?.lowercased(), !sitio.isEmpty else { return false }
        if h.hasPrefix("www.") { h = String(h.dropFirst(4)) }
        return h == sitio
    }

    /// La llamada a las manos, con la misma pregunta hecha por la página en ese instante: la dirección que ve la app puede ser
    /// ya la que viene, con la página anterior todavía abierta. Fuera del sitio no corre y vuelve solo «fuera».
    static func conGuardia(_ llamada: String, _ sitio: String) -> String {
        let s = sitio.filter { $0.isLetter || $0.isNumber || $0 == "." || $0 == "-" }
        return "(location.protocol === 'https:' && location.hostname.toLowerCase().replace(/^www\\./, '') === '" + s + "') ? " + llamada + " : '{\"fuera\":true}';"
    }
    static func fuera(_ r: [String: Any]?) -> Bool { (r?["fuera"] as? Bool) == true }

    /// Antes de contestar un paso en la pestaña prestada: nil, se contesta lo que pasó. Si la página quedó fuera del sitio (lo
    /// dijo la página o lo dice la dirección) o el préstamo terminó a medio paso, sale solo este «no», sin nada de lo leído.
    static func noSale(sitio: String, misma: Bool, fuera: Bool, actual: URL?) -> String? {
        if !misma { return fraseTermino }
        return fuera || !enSitio(actual, sitio) ? fraseSitio(sitio) : nil
    }

    /// El primer paso en la pestaña del agente después de un préstamo: los números que tiene son de la página de Juan, así que
    /// antes de tocar algo hay que mirar esta.
    static func trasPrestamo(_ accion: String) -> (corre: Bool, mira: Bool) {
        if ["abrir", "leer", "esperar"].contains(accion) { return (true, true) }
        return (["enlaces", "bandeja", "descargar"].contains(accion), false)
    }

    /// ¿Esa mirada salió bien? Si no, los números siguen siendo los de antes.
    static func yaMiro(_ r: [String: Any]) -> Bool { (r["ok"] as? Bool) == true && r["te_toca"] == nil }

    enum Paso: Equatable { case hacer, yaEstas, no(String), pide(String) }
    static let fraseNoAqui = "Eso no se hace en la pestaña de Juan: déjalo como «Te toca a ti»."
    static func fraseSitio(_ s: String) -> String { "Estás en la pestaña de Juan, prestada solo para " + s + ". Sigue en ese sitio." }
    static let fraseTermino = "La pestaña de Juan ya no está prestada: sigue en la tuya. Abre la página o léela antes de tocar algo."
    static let fraseAtras = "La página anterior no es de este sitio, o no hay: sigue desde aquí o ábrela con abrir."

    /// Qué hacer con un paso en la pestaña prestada. `destino`: la dirección completa de un «abrir»; `atras`: la página anterior.
    static func paso(_ accion: String, destino: String?, actual: String, atras: URL? = nil, ahora: Date = Date(), _ p: Prestamo) -> Paso {
        guard pasos.contains(accion) else { return .no(fraseNoAqui) }
        if accion == "abrir" {
            guard let d = destino, enSitio(d, p.sitio) else { return .no(fraseSitio(p.sitio)) }
            if sinAncla(d) == sinAncla(actual) { return .yaEstas }   // ya está abierta: recargar perdería lo que Juan tenía
            if let que = delicada(d), !p.puedeAbrir(d, ahora: ahora) { return .pide("Abrir una página que dice «" + que + "»") }
            return .hacer
        }
        if accion == "atras" { return enSitio(atras, p.sitio) ? .hacer : .no(fraseAtras) }   // también para volver, si se salió
        return enSitio(actual, p.sitio) ? .hacer : .no(fraseSitio(p.sitio))
    }
    /// Lo que dice una dirección que hace algo con solo abrirla (salir, borrar, eliminar, cancelar, confirmar, pagar, enviar o
    /// publicar; también en inglés), o nil. Cuentan las palabras de la ruta y las de lo que va después de «?», no el sitio.
    static func delicada(_ url: String) -> String? {
        let resto = url.components(separatedBy: "://").dropFirst().joined(separator: "://")
        guard let corte = resto.firstIndex(where: { "/?#".contains($0) }) else { return nil }
        var t = String(resto[corte...])
        guard t.removingPercentEncoding != nil else { return "algo que no se lee" }
        for _ in 0..<2 { t = t.removingPercentEncoding ?? t }   // «%62orrar» también se lee
        t = t.replacingOccurrences(of: "([a-z])([A-Z])", with: "$1 $2", options: .regularExpression)
            .lowercased().folding(options: .diacriticInsensitive, locale: Locale(identifier: "es"))
        let w = t.split { !$0.isLetter && !$0.isNumber }.map(String.init)
        for (i, x) in w.enumerated() {
            if verbos.contains(x) || raices.contains(where: x.hasPrefix) { return x }
            if i + 1 < w.count, ["log", "sign"].contains(x), ["out", "off"].contains(w[i + 1]) { return x + " " + w[i + 1] }
            if i + 1 < w.count, ["cerrar", "cierra"].contains(x), w[i + 1].hasPrefix("sesion") { return x + " sesion" }
        }
        return nil
    }
    private static let verbos: Set<String> = [
        "salir", "exit", "borra", "borrado", "elimina", "remove", "erase", "destroy", "cancel", "cancela", "confirm", "confirma",
        "pagar", "paga", "pago", "pay", "payment", "checkout", "comprar", "buy", "purchase", "enviar", "envia", "send", "submit", "publicar", "publica", "publish",
    ]
    private static let raices = ["borrar", "eliminar", "delete", "cancelar", "confirmar", "logout", "logoff", "signout", "signoff", "cerrarsesion"]
    fileprivate static func sinAncla(_ u: String) -> String { u.components(separatedBy: "#")[0] }
}
