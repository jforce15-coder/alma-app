import Foundation

/// Liberar espacio (Juan, 18-dic-2026: «en lugar de mostrar todos los archivos sueltos, deberíamos de dar sugerencias de
/// opciones de eliminación por categorías, por carpetas o subcarpetas o inclusive el nivel más profundo, digamos, por año»).
/// Lo que sobra (OrdenarReglas.sugerencias: capturas, memes y guardadas, repetidas y ráfagas, borrosas) se muestra en grupos:
/// Clase › carpeta del sistema que eligió el usuario (su categoría, o su tipo) › año. Cada grupo dice cuántas fotos son,
/// cuánto ocupan y una muestra; el usuario confirma un grupo a la vez y iOS pregunta otra vez (OrdenarFotos.moverAEliminados).
/// Alma nunca borra sin ese sí (Decisión 130 del Hub). Una foto protegida (OrdenarReglas.protegida) nunca entra a un grupo:
/// aquí se vuelve a preguntar, aunque ya venga filtrada desde la única puerta (OrdenarReglas.sugerencia). Lógica pura: la
/// prueba es Pruebas/LiberarEspacio/main.swift.
/// Decisión 130 (docs/decisiones/130-alma-nunca-borra-sin-permiso.md, en Hub-Spacioam)
enum LiberarEspacioReglas {
    typealias O = OrdenarReglas

    /// El primer nivel: de qué tipo es lo que sobra (lo que Juan dijo que sí se busca eliminar).
    enum Clase: String, CaseIterable {
        case capturas, guardadas, repetidas, borrosas

        var titulo: String {
            switch self {
            case .capturas: return "Capturas de pantalla"
            case .guardadas: return "Memes y guardadas"
            case .repetidas: return "Repetidas"
            case .borrosas: return "Borrosas o de mala calidad"
            }
        }

        /// Por qué se sugiere, en una línea (la tarjeta del grupo).
        var porQue: String {
            switch self {
            case .capturas: return "Capturas de hace más de \(O.diasCaptura) días."
            case .guardadas: return "Memes, referencias e imágenes guardadas de internet o de una app."
            case .repetidas: return "Copias que sobran: la mejor de cada una se queda."
            case .borrosas: return "Movidas, oscuras o borrosas, sin personas."
            }
        }

        static func de(_ m: O.Motivo) -> Clase {
            switch m {
            case .capturaVieja: return .capturas
            case .descargaVieja, .comprimidoViejo: return .guardadas
            case .duplicado, .rafaga, .repetido: return .repetidas
            case .malaCalidad: return .borrosas
            }
        }
    }

    /// Un grupo sugerido: su ruta (Clase › carpeta › año), sus fotos, lo que ocupan y sus grupos de adentro.
    struct Grupo: Equatable, Identifiable {
        var ruta: [String]
        var ids: [String]
        var bytes: Int64
        var hijos: [Grupo] = []
        var id: String { ruta.joined(separator: " › ") }
        var titulo: String { ruta.last ?? "" }
        var cantidad: Int { ids.count }
        /// Las primeras fotos del grupo, para verlas antes de decir que sí.
        var muestra: [String] { Array(ids.prefix(LiberarEspacioReglas.muestraCantidad)) }
    }

    static let muestraCantidad = 4

    /// Las carpetas de una foto en el sistema que eligió el usuario: Por categorías, su categoría y su subcategoría (las que
    /// él cambió, o las de Alma: `categoriaDe`, foto → [categoría, subcategoría]); con tipo, su tipo; por año (o año y mes)
    /// ninguna (el año ya es el nivel de abajo).
    static func carpetas(_ f: O.Foto, forma: O.Forma, categoriaDe: [String: [String]] = [:]) -> [String] {
        switch forma {
        case .categorias:
            if let c = categoriaDe[f.id], !c.isEmpty { return c }
            return [O.tipo(f).categoria]
        case .anio, .anioMes: return []
        case .anioYTipo, .tipo, .tipoEnAnio: return [O.tipo(f).album]
        }
    }

    /// Los grupos sugeridos (Clase › carpeta › subcarpeta › año). `guardar`: las que el usuario guardó (corazón), no cuentan. Una foto protegida para su motivo
    /// nunca entra (segundo candado, aunque la sugerencia ya pasó por OrdenarReglas.sugerencia); una sugerencia sin su foto
    /// (ya no está) tampoco. Clases en su orden; carpetas de la que más ocupa a la que menos; años del más nuevo al más viejo.
    static func grupos(_ sugerencias: [O.Sugerencia], fotos: [O.Foto], sin guardar: Set<String> = [],
                       carpetas: (O.Foto) -> [String]) -> [Grupo] {
        var porId: [String: O.Foto] = [:]
        for f in fotos { porId[f.id] = f }
        var filas: [(ruta: [String], id: String, bytes: Int64)] = []
        var ya = Set<String>()
        for s in sugerencias {
            guard !guardar.contains(s.id), ya.insert(s.id).inserted, let f = porId[s.id], !O.protegida(f, s.motivo) else { continue }
            let clase = Clase.de(s.motivo)
            var ruta = [clase.titulo]
            // Una captura en la carpeta «Capturas» no repite el nombre.
            let cs = carpetas(f).filter { !$0.isEmpty }
            if !(clase == .capturas && cs == [O.TipoFoto.capturas.categoria]) { ruta += cs }
            ruta.append(O.album(anio: f.fecha))
            filas.append((ruta: ruta, id: f.id, bytes: s.bytes))
        }
        let orden = Clase.allCases.map { $0.titulo }
        return armar(filas, nivel: 0).sorted { (orden.firstIndex(of: $0.titulo) ?? 99) < (orden.firstIndex(of: $1.titulo) ?? 99) }
    }

    private static func armar(_ filas: [(ruta: [String], id: String, bytes: Int64)], nivel: Int) -> [Grupo] {
        var orden: [String] = []
        var por: [String: [(ruta: [String], id: String, bytes: Int64)]] = [:]
        for f in filas where f.ruta.count > nivel {
            let k = f.ruta[nivel]
            if por[k] == nil { orden.append(k) }
            por[k, default: []].append(f)
        }
        let r = orden.map { k -> Grupo in
            let g = por[k]!
            return Grupo(ruta: Array(g[0].ruta.prefix(nivel + 1)), ids: g.map { $0.id }, bytes: g.reduce(0) { $0 + $1.bytes },
                         hijos: armar(g, nivel: nivel + 1))
        }
        // El año (lo último de la ruta): del más nuevo al más viejo, «Sin fecha» al final. Lo demás: lo que más ocupa primero.
        let esAnio = filas.contains { $0.ruta.count == nivel + 1 }
        if esAnio { return r.sorted { O.antes([$0.titulo], [$1.titulo]) } }
        return r.sorted { $0.bytes != $1.bytes ? $0.bytes > $1.bytes : $0.titulo < $1.titulo }
    }

    /// Lo que de verdad se mueve a Eliminado al confirmar un grupo: sus fotos que siguen sugeridas, sin guardar y sin
    /// protección (todo se vuelve a preguntar justo antes, por si algo cambió desde que se armó el grupo).
    static func aBorrar(_ g: Grupo, sugerencias: [O.Sugerencia], fotos: [O.Foto], sin guardar: Set<String> = []) -> [String] {
        var motivo: [String: O.Motivo] = [:]
        for s in sugerencias where motivo[s.id] == nil { motivo[s.id] = s.motivo }
        var porId: [String: O.Foto] = [:]
        for f in fotos { porId[f.id] = f }
        return g.ids.filter { id in
            guard !guardar.contains(id), let m = motivo[id], let f = porId[id] else { return false }
            return !O.protegida(f, m)
        }
    }

    // MARK: - El mosaico de carpetas (Juan eligió C el 31-dic-2026 en el banco «Liberar espacio por grupos»)

    /// Las celdas del mosaico, como Fotos › Álbumes: cada carpeta (o año) de cada clase, en el orden de los grupos. Solo cambia
    /// cómo se ve: son los MISMOS grupos de `grupos(…)` y juntos tienen las mismas fotos.
    static func celdas(_ gs: [Grupo]) -> [Grupo] { gs.flatMap { $0.hijos.isEmpty ? [$0] : $0.hijos } }

    /// Lo que se abre al tocar una celda: sus carpetas de adentro (subcarpetas o años), si hay más de una; si no, [] y se
    /// abren sus fotos. Una carpeta con una sola adentro no obliga a tocar dos veces lo mismo.
    static func adentro(_ g: Grupo) -> [Grupo] { g.hijos.count == 1 ? adentro(g.hijos[0]) : g.hijos }

    /// El nombre corto de una celda: «Capturas › 2026», «Repetidas › Casa y diseño».
    static func corto(_ g: Grupo) -> String {
        let clase = String((g.ruta.first ?? "").prefix { $0 != " " })
        return g.ruta.count < 2 ? clase : clase + " › " + g.titulo
    }

    /// El grupo de ahora con esa ruta (lo guardado o ya movido sale), o nil si ya no queda nada en él.
    static func buscar(_ id: String, en gs: [Grupo]) -> Grupo? {
        for g in gs {
            if g.id == id { return g }
            if id.hasPrefix(g.id + " › "), let h = buscar(id, en: g.hijos) { return h }
        }
        return nil
    }

    /// Lo que se suma de una lista de grupos (la cabeza de la pantalla).
    static func total(_ gs: [Grupo]) -> (cantidad: Int, bytes: Int64) {
        (gs.reduce(0) { $0 + $1.cantidad }, gs.reduce(0) { $0 + $1.bytes })
    }

    /// «34 fotos · 120 MB».
    static func resumen(_ g: Grupo) -> String {
        (g.cantidad == 1 ? "1 foto" : "\(g.cantidad) fotos") + " · " + O.texto(bytes: g.bytes)
    }

    /// La pregunta de Alma antes de la de iOS: qué grupo, cuántas fotos y cuánto.
    static func pregunta(_ g: Grupo) -> String {
        "¿Mover \(g.cantidad == 1 ? "1 foto" : "\(g.cantidad) fotos") de «\(g.id)» a Eliminado?"
    }

    static let detallePregunta = "Quedan en Fotos › Álbumes › Eliminado 30 días; ahí puedes recuperarlas. iOS te va a preguntar otra vez. Si usas Fotos de iCloud, también se van de tus otros aparatos."

    /// Los nombres de los álbumes de apps (lo que está ahí se guardó, no se tomó con la cámara). Se comparan sin acentos ni
    /// mayúsculas y como comienzo («WhatsApp Images»).
    static let albumesDeApps = ["whatsapp", "telegram", "instagram", "facebook", "messenger", "pinterest", "twitter", "tiktok",
                                "snapchat", "threads", "descargas", "downloads", "saved", "guardadas", "memes", "signal", "line", "wechat"]

    /// Si un álbum es de una app (por su nombre).
    static func esAlbumDeApp(_ titulo: String) -> Bool {
        let t = O.sinAcentos(titulo).lowercased().trimmingCharacters(in: .whitespaces)
        return albumesDeApps.contains { t == $0 || t.hasPrefix($0 + " ") }
    }
}
