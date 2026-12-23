import Foundation

/// La pestaña prestada: un pedido hecho en la isla del navegador lo hace el Navegador de Los 4 en esa misma pestaña, con la
/// sesión que Juan ya tiene ahí (Juan, 23-dic-2026: estar en una página «y a partir de ahí dar el comando»). Los demás
/// pedidos siguen en las pestañas de los agentes, con su almacén aparte. El préstamo es corto y cerrado:
///   · solo para ese pedido, y solo mientras el Hub dice que el Navegador tiene una parte de él;
///   · solo en ese sitio; mirar, tocar, escribir y bajar, nunca la tarjeta ni los archivos;
///   · con la misma pausa de privacidad y los mismos «sí» de Los 4;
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
    }
    static let dura: TimeInterval = 2 * 3600
    /// Lo que se espera a que el Hub empiece a nombrar el pedido.
    static let espera: TimeInterval = 180

    static let pasos: Set<String> = ["abrir", "leer", "atras", "esperar", "enlaces", "tocar", "escribir", "bajar"]

    /// ¿Se presta? Con Los 4 quietos y el pedido recién aceptado: uno en la cola o repetido usa la pestaña del agente.
    static func presta(hecho: [String: Any], quietos: Bool, sitio: String, ahora: Date) -> Prestamo? {
        guard quietos, !sitio.isEmpty, (hecho["ok"] as? Bool) == true, (hecho["ya"] as? Bool) != true, (hecho["en_cola"] as? Bool) != true,
              let p = hecho["pedido"] as? String, !p.isEmpty else { return nil }
        return Prestamo(pedido: p, sitio: sitio, desde: ahora)
    }

    private static func mapa(_ vista: [String: Any]) -> [String: Any]? { vista["mapa"] as? [String: Any] }

    /// ¿El paso que acaba de llegar es de este pedido? El Navegador tiene una parte a la vez: si la de este pedido está tomada,
    /// el paso es suyo.
    static func autoriza(_ vista: [String: Any], _ p: Prestamo, ahora: Date) -> Bool {
        guard ahora.timeIntervalSince(p.desde) < dura, let m = mapa(vista), (m["pedido"] as? String) == p.pedido else { return false }
        return ((m["partes"] as? [[String: Any]]) ?? []).contains { ($0["rol"] as? String) == "navegador" && ($0["estado"] as? String) == "tomada" }
    }

    /// El préstamo después de cada latido: nil, terminó.
    static func sigue(_ vista: [String: Any], _ p: Prestamo, ahora: Date) -> Prestamo? {
        let hace = ahora.timeIntervalSince(p.desde)
        guard hace < dura else { return nil }
        if (mapa(vista)?["pedido"] as? String) == p.pedido { var q = p; q.visto = true; return q }
        return p.visto || hace > espera ? nil : p
    }

    /// ¿La dirección es de ese sitio? Él mismo o algo dentro de él: «es.airbnb.com» sí para «airbnb.com»; al revés, no.
    static func enSitio(_ url: String, _ sitio: String) -> Bool {
        guard let u = URL(string: url), u.scheme?.lowercased() == "https", var h = u.host?.lowercased(), !sitio.isEmpty else { return false }
        if h.hasPrefix("www.") { h = String(h.dropFirst(4)) }
        return h == sitio || h.hasSuffix("." + sitio)
    }

    enum Paso: Equatable { case hacer, yaEstas, no(String) }
    static let fraseNoAqui = "Eso no se hace en la pestaña de Juan: déjalo como «Te toca a ti»."
    static func fraseSitio(_ s: String) -> String { "Estás en la pestaña de Juan, prestada solo para " + s + ". Sigue en ese sitio." }

    /// Qué hacer con un paso en la pestaña prestada. `destino`: la dirección completa de un «abrir».
    static func paso(_ accion: String, destino: String?, actual: String, _ p: Prestamo) -> Paso {
        guard pasos.contains(accion) else { return .no(fraseNoAqui) }
        if accion == "abrir" {
            guard let d = destino, enSitio(d, p.sitio) else { return .no(fraseSitio(p.sitio)) }
            return sinAncla(d) == sinAncla(actual) ? .yaEstas : .hacer   // ya está abierta: recargar perdería lo que Juan tenía
        }
        if accion == "atras" { return .hacer }
        return enSitio(actual, p.sitio) ? .hacer : .no(fraseSitio(p.sitio))
    }
    private static func sinAncla(_ u: String) -> String { u.components(separatedBy: "#")[0] }
}
