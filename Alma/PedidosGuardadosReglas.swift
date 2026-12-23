import Foundation

/// Lo que se pide sin internet (Juan, 23-dic-2026: «tomar pedidos que quedan guardados»). Lógica pura, con sus pruebas en
/// Pruebas/PedidosGuardados; lo que toca iOS y la red, en PedidosGuardados.swift.
/// · Cada pedido tiene un id único desde que se dice. El Hub no ejecuta dos veces el mismo id (apps-script/pedidounavez.js).
/// · Nada vence callado y nada se tira: solo sale de la lista cuando el Hub confirma ESE pedido o la persona lo borra.
/// · Al volver la señal no se manda solo: Alma pregunta una vez «Guardé N. ¿Los mando?».
enum PedidosGuardadosReglas {

    struct Pedido: Codable, Equatable {
        var id: String
        var texto: String
        var cuando: Date
        /// El correo de quien lo pidió ("" si no había sesión): otra cuenta en el mismo teléfono no lo ve ni lo manda.
        var de: String = ""
        /// Salió hacia el Hub y la respuesta no volvió (se cortó la señal): puede que ya se haya hecho.
        var intentado: Date?
        /// La persona dijo que sí a mandarlo.
        var aprobado: Date?
    }

    static let maximo = 20, maxTexto = 1500
    /// Después de esto, el pedido dice de cuándo es. Y un «sí» dura lo mismo: si no alcanzó a salir, se pregunta otra vez.
    static let viejo: TimeInterval = 30 * 60, vigenciaDelSi: TimeInterval = 30 * 60
    /// El Hub recuerda 6 h los pedidos hechos en vivo; pasado eso, uno que ya había salido lleva la nota de revisar antes.
    static let memoriaDelHub: TimeInterval = 6 * 3600
    static let senalEstable: TimeInterval = 20

    static func idNuevo() -> String { "p" + UUID().uuidString.replacingOccurrences(of: "-", with: "").lowercased() }

    // MARK: - La lista

    enum Guardado: Equatable { case si([Pedido]), lleno, vacio }

    static func agregar(_ l: [Pedido], _ p: Pedido) -> Guardado {
        var n = p; n.texto = String(p.texto.trimmingCharacters(in: .whitespacesAndNewlines).prefix(maxTexto))
        guard !n.texto.isEmpty else { return .vacio }
        if l.contains(where: { $0.id == p.id }) { return .si(l) }
        guard l.count < maximo else { return .lleno }
        return .si(l + [n])
    }

    /// Lo que guardaba la app de antes ({ texto, cuando } en las preferencias). El id sale de su contenido: si la mudanza se
    /// corta a la mitad y se repite, no quedan dos.
    struct Viejo: Codable { let texto: String; let cuando: Date }
    static func migrar(_ viejos: [Viejo], a l: [Pedido], de yo: String) -> [Pedido] {
        var r = l
        for (i, v) in viejos.enumerated() where !v.texto.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let id = "m\(Int(v.cuando.timeIntervalSince1970 * 1000))x\(i)"
            if !r.contains(where: { $0.id == id }) { r.append(Pedido(id: id, texto: v.texto, cuando: v.cuando, de: yo)) }
        }
        return r
    }

    static func mios(_ l: [Pedido], yo: String) -> [Pedido] { l.filter { $0.de.isEmpty || yo.isEmpty || $0.de == yo } }

    static func aprobar(_ l: [Pedido], ids: Set<String>, ahora: Date) -> [Pedido] {
        l.map { var p = $0; if ids.contains(p.id) { p.aprobado = ahora }; return p }
    }
    static func soltar(_ l: [Pedido], id: String) -> [Pedido] { l.map { var p = $0; if p.id == id { p.aprobado = nil }; return p } }
    static func quitar(_ l: [Pedido], ids: Set<String>) -> [Pedido] { l.filter { !ids.contains($0.id) } }

    /// El próximo que sale: solo con un sí reciente.
    static func proximo(_ l: [Pedido], yo: String, ahora: Date) -> Pedido? {
        mios(l, yo: yo).first { p in p.aprobado.map { ahora.timeIntervalSince($0) < vigenciaDelSi } ?? false }
    }

    // MARK: - Preguntar

    /// Con la señal estable, una vez por vuelta de la señal (o por abrir la app).
    static func tocaPreguntar(hay: Int, hayRed: Bool, buenaDesde: Date?, preguntado: Bool, mandando: Bool, ahora: Date) -> Bool {
        guard hay > 0, hayRed, !preguntado, !mandando, let b = buenaDesde else { return false }
        return ahora.timeIntervalSince(b) >= senalEstable
    }

    static func esViejo(_ p: Pedido, ahora: Date) -> Bool { ahora.timeIntervalSince(p.cuando) > viejo }

    static func cuando(_ d: Date, ahora: Date, _ cal: Calendar) -> String {
        let c = cal.dateComponents([.hour, .minute, .day, .month], from: d)
        let hora = "\(c.hour ?? 0):" + String(format: "%02d", c.minute ?? 0)
        let n = cal.dateComponents([.day], from: cal.startOfDay(for: d), to: cal.startOfDay(for: ahora)).day ?? 0
        let dia = n <= 0 ? "hoy" : n == 1 ? "ayer" : "el \(c.day ?? 1) de " + mes(c.month ?? 1)
        return dia + (c.hour == 1 ? " a la " : " a las ") + hora
    }
    private static func mes(_ m: Int) -> String {
        let l = ["enero", "febrero", "marzo", "abril", "mayo", "junio", "julio", "agosto", "septiembre", "octubre", "noviembre", "diciembre"]
        return l[max(0, min(11, m - 1))]
    }

    static func corto(_ t: String, _ n: Int = 70) -> String {
        let x = t.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression).trimmingCharacters(in: .whitespaces)
        return x.count <= n ? x : String(x.prefix(n - 1)).trimmingCharacters(in: .whitespaces) + "…"
    }

    static func pregunta(_ l: [Pedido], ahora: Date, _ cal: Calendar) -> String {
        guard let p = l.min(by: { $0.cuando < $1.cuando }) else { return "" }
        let v = esViejo(p, ahora: ahora)
        if l.count == 1 { return "Guardé un pedido" + (v ? " de " + cuando(p.cuando, ahora: ahora, cal) : "") + ": «" + corto(p.texto) + "». ¿Lo mando?" }
        return "Guardé \(l.count)." + (v ? " El más viejo es de " + cuando(p.cuando, ahora: ahora, cal) + "." : "") + " ¿Los mando?"
    }

    /// La lista de la tarjeta: cada pedido y, si pasó de 30 min, de cuándo es.
    static func lineas(_ l: [Pedido], ahora: Date, _ cal: Calendar) -> String {
        let v = l.prefix(6).map { "• " + corto($0.texto, 90) + (esViejo($0, ahora: ahora) ? " (" + cuando($0.cuando, ahora: ahora, cal) + ")" : "") }
        return v.joined(separator: "\n") + (l.count > 6 ? "\ny \(l.count - 6) más" : "")
    }

    static func queGuarde(_ l: [Pedido], ahora: Date, _ cal: Calendar) -> String {
        if l.isEmpty { return "No tengo nada guardado." }
        let v = l.prefix(3).map { "«" + corto($0.texto) + "»" + (esViejo($0, ahora: ahora) ? ", de " + cuando($0.cuando, ahora: ahora, cal) : "") }
        return (l.count == 1 ? "Tengo un pedido guardado: " : "Tengo \(l.count) guardados: ") + v.joined(separator: "; ") + (l.count > 3 ? "; y \(l.count - 3) más." : ".")
    }

    static let guardado = "Lo guardé. Cuando vuelva la señal te pregunto si lo mando."
    static let lleno = "Ya hay \(maximo) pedidos guardados y no cabe otro: este no quedó guardado."
    static let noPude = "No pude guardarlo. Repítemelo cuando vuelva la señal."
    static let voy = "Voy a mandarlos."
    static let siguen = "Siguen guardados. Si quieres que los borre, di: bórralos."
    static let siguenYa = "Siguen guardados."
    static let paraBorrar = "Siguen guardados. Para borrarlos tienes que decir: bórralos."
    static func borrados(_ n: Int) -> String { n == 0 ? "No pude borrarlos." : n == 1 ? "Borré el pedido." : "Borré los \(n)." }

    // MARK: - El Hub

    /// El texto que va al Hub: lo que dijo, y en una nota de la app de cuándo es (y si quizá ya se hizo).
    static func texto(_ p: Pedido, ahora: Date, _ cal: Calendar) -> String {
        var n: [String] = []
        if esViejo(p, ahora: ahora) { n.append("lo pidió sin internet " + cuando(p.cuando, ahora: ahora, cal) + "; sus horas y «ahora» son de ese momento") }
        if let i = p.intentado, ahora.timeIntervalSince(i) > memoriaDelHub { n.append("puede que ya se haya hecho: revísalo antes de repetirlo") }
        return p.texto + (n.isEmpty ? "" : "\n(Nota de la app: " + n.joined(separator: ". ") + ")")
    }

    enum Veredicto: Equatable { case hecho(String), enCurso, falla(String), nada }

    /// ¿El Hub confirmó ESTE pedido? Solo con ok. Si trae un id, tiene que ser el suyo; un Hub sin la mejora no manda id y su
    /// ok contesta a este mismo pedido. Un error («session», otro) no lo borra; sin respuesta (nada), tampoco.
    static func veredicto(_ j: [String: Any]?, id: String) -> Veredicto {
        guard let j else { return .nada }
        if (j["error"] as? String) == "en_curso" { return .enCurso }
        guard (j["ok"] as? Bool) == true else { return .falla(j["error"] as? String ?? "") }
        if let x = j["pedido_id"] as? String, x != id { return .falla("otro pedido") }
        return .hecho((j["hablar"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines))
    }

    /// Lo que se cuenta al terminar de mandar. "" si no hubo nada que contar.
    static func resumen(respuestas: [String], fallaron: Int, sesion: Bool) -> String {
        var r: [String] = []
        if respuestas.count == 1 { r.append("Mandé tu pedido." + (respuestas[0].isEmpty ? "" : " " + respuestas[0])) }
        if respuestas.count > 1 { r.append("Mandé \(respuestas.count). Lo que pasó con cada uno está en el chat.") }
        if fallaron > 0 {
            r.append((fallaron == 1 ? "Uno no salió y sigue guardado." : "\(fallaron) no salieron y siguen guardados.") + (sesion ? " Abre Alma con tu cuenta para mandarlos." : ""))
        }
        return r.joined(separator: " ")
    }
}
