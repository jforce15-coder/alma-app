import Foundation

/// El Mapa del Coordinador: las reglas sin pantalla (Hub Decisión 079; Juan, 14-dic-2026 eligió «C · Carril» en la prueba
/// pjmxmayhmb134; 17-dic-2026: «que se mire el coordinador como destello, que se mire cómo le manda información a uno de los
/// buscadores o al navegador»). Son las mismas de js/alma-cuatro-mapa.js del Hub (pantallas, envios, necesita, coordDe): si
/// cambias una, cambia la otra. Los datos llegan en la vista del latido (vista["mapa"], cuatroMapa_ del Hub).
enum Los4MapaReglas {
    /// Las filas, en orden: Buscador (1), Navegador (2) y Revisor (3).
    static let orden = ["buscador", "navegador", "revisor"]
    static let aparatos = ["ipad": "iPad", "iphone": "iPhone", "safari": "Safari"]

    enum Estado: String { case listo, trabaja, cola, toca, vacia }
    struct Pantalla: Equatable { var sitio: String; var titulo: String; var e: Estado; var parte: String }
    struct Envio: Equatable { var k: String; var rol: String }   // k: a-c | c-<rol> | b-n | n-r
    struct Coord: Equatable { var texto: String; var piensa: Bool; var quieto: Bool }

    static func sinPunto(_ t: String?) -> String {
        var s = (t ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        while s.hasSuffix(".") { s.removeLast() }
        return s
    }
    static func agente(_ v: [String: Any], _ rol: String) -> [String: Any]? {
        ((v["agentes"] as? [[String: Any]]) ?? []).first { ($0["rol"] as? String) == rol }
    }
    static func mapa(_ v: [String: Any]?) -> [String: Any]? { v?["mapa"] as? [String: Any] }
    private static func partes(_ m: [String: Any]?) -> [[String: Any]] { (m?["partes"] as? [[String: Any]]) ?? [] }
    private static func s(_ x: Any?) -> String { x as? String ?? "" }

    /// ¿Necesita a Juan? → la frase simple, o "".
    static func necesita(_ a: [String: Any]?) -> String {
        guard let a else { return "" }
        if let p = a["pide"] as? [String: Any] { let q = sinPunto(s(p["que"])); return q.isEmpty ? "Necesita tu sí" : "Necesita tu sí: " + q }
        if let p = a["pausa"] as? [String: Any] { let t = sinPunto(s(p["aviso"])); return t.isEmpty ? "Te toca a ti" : "Te toca a ti: " + t }
        // Una compra es solo un diccionario: `compra: null` llega como NSNull, que no es nil (Juan, 17-dic-2026: los cuatro
        // «pedían pagar» a la vez). El pago dice qué se paga, cuánto y dónde (Los4PantallaReglas.detallePago).
        if let c = a["compra"] as? [String: Any] { let d = pagoDetalle(c); return "Necesita tu sí para pagar" + (d.isEmpty ? "" : ": " + d) }
        if s(a["espera"]) == "pago" { return "Necesita tu sí para pagar" }
        if s(a["espera"]) == "aprobacion" { return "Necesita tu sí" }
        if s(a["espera"]) == "persona" { return "Espera algo de ti" }
        return ""
    }

    /// «Lámpara · US$ 14 · en tienda.com» (la misma que Los4PantallaReglas.detallePago y pagoDetalle del Hub).
    static func pagoDetalle(_ c: [String: Any]) -> String {
        let m = (c["monto"] as? NSNumber)?.doubleValue ?? 0, mon = s(c["moneda"]).isEmpty ? "USD" : s(c["moneda"])
        let cifra = m == m.rounded() ? String(Int(m)) : String(format: "%.2f", m)
        return [sinPunto(s(c["que"])), m > 0 ? (mon == "USD" ? "US$" : mon) + " " + cifra : "", s(c["sitio"]).isEmpty ? "" : "en " + s(c["sitio"])]
            .filter { !$0.isEmpty }.joined(separator: " · ")
    }

    private static let deParte: [String: Estado] = ["hecha": .listo, "cerrada": .listo, "tomada": .trabaja, "trabada": .trabaja, "libre": .cola]

    /// Las 4 pantallas de un rol: sus partes del plan; sin plan, lo último que hizo y lo de ahora.
    static func pantallas(_ v: [String: Any], rol: String) -> [Pantalla] {
        let a = agente(v, rol) ?? [:]
        let mias = partes(mapa(v)).filter { s($0["rol"]) == rol }
        var L: [Pantalla] = mias.enumerated().map { k, x in
            Pantalla(sitio: aparatos[s(x["aparato"])] ?? "Parte \(k + 1)", titulo: s(x["que"]), e: deParte[s(x["estado"])] ?? .cola, parte: s(x["id"]))
        }
        let est = s(a["estado"])
        let activo = ["trabajando", "durmiendo", "trabado"].contains(est) || (a["corriendo"] as? Bool) == true
        if L.isEmpty {
            let hist = ((a["hist"] as? [[String: Any]]) ?? []).filter { !s($0["que"]).trimmingCharacters(in: .whitespaces).isEmpty }
            for x in hist.prefix(activo ? 3 : 4).reversed() {
                let tipo = s(x["tipo"]).trimmingCharacters(in: .whitespaces)
                L.append(Pantalla(sitio: tipo.isEmpty ? "Hecho" : tipo, titulo: s(x["que"]).trimmingCharacters(in: .whitespaces), e: .listo, parte: ""))
            }
            if activo {
                let paso = sinPunto(s(a["paso"]))
                L.append(Pantalla(sitio: !s(a["sitio"]).isEmpty ? s(a["sitio"]) : aparatos[s(a["aparato"])] ?? "Ahora", titulo: paso.isEmpty ? "Trabajando" : paso, e: .trabaja, parte: ""))
            }
        }
        // la ventana de 4: lo primero sin terminar a la vista, con lo último que terminó a su izquierda
        if L.count > 4 {
            let primero = L.firstIndex { $0.e != .listo } ?? L.count
            let ini = max(0, min(primero - 1, L.count - 4))
            L = Array(L[ini..<(ini + 4)])
        }
        let ahora = L.firstIndex { $0.e == .trabaja }
        if let k = ahora, !s(a["sitio"]).isEmpty, !L[k].parte.isEmpty { L[k].sitio = s(a["sitio"]) }
        if !necesita(a).isEmpty {
            if let k = ahora ?? (L.isEmpty ? nil : L.count - 1) { L[k].e = .toca }
            else { L.append(Pantalla(sitio: s(a["sitio"]).isEmpty ? "Ahora" : s(a["sitio"]), titulo: sinPunto(s(a["paso"])), e: .toca, parte: "")) }
        }
        while L.count < 4 { L.append(Pantalla(sitio: "", titulo: "", e: .vacia, parte: "")) }
        return L
    }

    /// Lo que dice cada fila bajo su nombre.
    static func ahora(_ a: [String: Any]?) -> String {
        guard let a else { return "Libre" }
        let n = necesita(a); if !n.isEmpty { return n }
        if s(a["estado"]) == "trabajando" || (a["corriendo"] as? Bool) == true { let p = sinPunto(s(a["paso"])); return p.isEmpty ? "Trabajando" : p }
        return ["durmiendo": "Esperando", "trabado": "Trabado", "terminado": "Terminó"][s(a["estado"])] ?? "Libre"
    }

    /// Los destellos que tocan al pasar de una vista a otra.
    static func envios(antes: [String: Any]?, ahora: [String: Any]?) -> [Envio] {
        guard let m1 = mapa(ahora) else { return [] }
        let m0 = mapa(antes)
        let nuevo = m0 == nil || s(m0?["pedido"]) != s(m1["pedido"])
        var out: [Envio] = []
        let alma1 = (m1["alma"] as? [Any])?.count ?? 0, alma0 = nuevo ? 0 : ((m0?["alma"] as? [Any])?.count ?? 0)
        if alma1 > alma0 { out.append(Envio(k: "a-c", rol: "coordinador")) }
        var prev: [String: String] = [:]
        if !nuevo { for x in partes(m0) { prev[s(x["id"])] = s(x["estado"]) } }
        for x in partes(m1) {
            let rol = s(x["rol"]), e = s(x["estado"]); guard orden.contains(rol) else { continue }
            let p = prev[s(x["id"])]
            if p == nil && (e == "libre" || e == "tomada") { out.append(Envio(k: "c-" + rol, rol: rol)) }
            else if p == "libre" && e == "tomada" { out.append(Envio(k: "c-" + rol, rol: rol)) }
            else if let p, p != "hecha", e == "hecha" {
                if rol == "buscador" { out.append(Envio(k: "b-n", rol: "navegador")) }
                else if rol == "navegador" { out.append(Envio(k: "n-r", rol: "revisor")) }
            }
        }
        return out
    }

    /// El destello del Coordinador: piensa (sin plan), reparte (con plan) o descansa.
    static func coord(_ v: [String: Any]) -> Coord {
        guard let m = mapa(v) else { return Coord(texto: "Libre", piensa: false, quieto: true) }
        if s(m["plan"]).isEmpty {
            let suyo = ((m["coord"] as? [String: Any])?["suyo"] as? Bool) == true
            return Coord(texto: suyo ? "Pensando el plan" : "Leyendo el pedido", piensa: true, quieto: false)
        }
        let paso = s(agente(v, "coordinador")?["paso"])
        let t = sinPunto(paso.hasPrefix("Plan:") ? "" : paso)
        return Coord(texto: t.isEmpty ? "Reparte el trabajo" : t, piensa: false, quieto: false)
    }

    /// Las decisiones del Coordinador que se ven (en el iPhone, solo la última).
    static func decisiones(_ v: [String: Any], esPad: Bool) -> [(t: String, rol: String, alma: Bool)] {
        let d = ((mapa(v)?["decisiones"] as? [[String: Any]]) ?? []).map { (t: s($0["t"]), rol: s($0["rol"]), alma: s($0["de"]) == "alma") }
        return esPad ? Array(d.suffix(6)) : Array(d.suffix(1))
    }

    /// ¿Pide el primer turno ya? (el arranque rápido: el Hub lo dice en vista.mapa.arrancar). Una vez por minuto.
    static func arrancar(_ v: [String: Any]?, ultimo: Date?, ahora: Date) -> Bool {
        guard (mapa(v)?["arrancar"] as? Bool) == true else { return false }
        guard let u = ultimo else { return true }
        return ahora.timeIntervalSince(u) > 60
    }
}
