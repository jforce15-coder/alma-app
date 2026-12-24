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
        /// Cuántas veces se preguntó por cada dirección: a la tercera se deja de preguntar.
        private var preguntas: [String: Int] = [:]
        mutating func pregunta(_ url: String) -> Bool { preguntas[url, default: 0] += 1; return (preguntas[url] ?? 0) <= PrestamoReglas.preguntasMax }
        mutating func abrio(_ url: String) { preguntas[url] = nil }
        init(pedido: String, sitio: String, desde: Date) { self.pedido = pedido; self.sitio = sitio; self.desde = desde }
    }
    static let dura: TimeInterval = 2 * 3600
    /// Lo que se espera a que el Hub empiece a nombrar el pedido.
    static let espera: TimeInterval = 180
    static let preguntasMax = 2
    static let fraseYaPregunte = "Ya se preguntó dos veces por esa dirección y no se abrió: déjalo como «Te toca a ti»."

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
    static func paso(_ accion: String, destino: String?, actual: String, atras: URL? = nil, _ p: Prestamo) -> Paso {
        guard pasos.contains(accion) else { return .no(fraseNoAqui) }
        if accion == "abrir" {
            guard let d = destino, enSitio(d, p.sitio) else { return .no(fraseSitio(p.sitio)) }
            if sinAncla(d) == sinAncla(actual) { return .yaEstas }   // ya está abierta: recargar perdería lo que Juan tenía
            if let que = DelicadoReglas.enRuta(d) { return .pide(fraseAbrir(d, que)) }
            return .hacer
        }
        if accion == "atras" { return enSitio(atras, p.sitio) ? .hacer : .no(fraseAtras) }   // también para volver, si se salió
        return enSitio(actual, p.sitio) ? .hacer : .no(fraseSitio(p.sitio))
    }
    /// La pregunta para Juan: el sitio y la ruta que se van a abrir, y la palabra que la hace delicada. Lo que va después de «?»
    /// no se copia. Una ruta larga enseña su principio y su final.
    static func fraseAbrir(_ url: String, _ que: String) -> String {
        let u = URL(string: url), p = u?.path ?? "", ruta = p.count > 80 ? String(p.prefix(35)) + "…" + String(p.suffix(44)) : p
        return "Abrir " + (u?.host ?? "") + ruta + " (dice «" + que + "»)"
    }
    private static func sinAncla(_ u: String) -> String { u.components(separatedBy: "#")[0] }
}
