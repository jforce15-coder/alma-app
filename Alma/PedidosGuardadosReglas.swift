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
        /// Salió y el Hub contestó que no quedó (error, sin sesión): se vuelve a preguntar diciendo que no salió.
        var fallo: Date?
    }

    static let maximo = 20, maxTexto = 1500
    /// Después de esto, el pedido dice de cuándo es.
    static let viejo: TimeInterval = 30 * 60
    /// Un «sí» vale 2 min para empezar a salir; mientras la tanda sale sin cortes, sigue valiendo (`renovar`).
    static let vigenciaDelSi: TimeInterval = 120
    /// El mismo texto otra vez en este rato es la misma frase oída dos veces.
    static let repetido: TimeInterval = 600
    static let senalEstable: TimeInterval = 20

    static func idNuevo() -> String { "p" + UUID().uuidString.replacingOccurrences(of: "-", with: "").lowercased() }

    // MARK: - La lista

    enum Guardado: Equatable { case si([Pedido]), lleno, vacio }

    static func agregar(_ l: [Pedido], _ p: Pedido) -> Guardado {
        var n = p; n.texto = String(p.texto.trimmingCharacters(in: .whitespacesAndNewlines).prefix(maxTexto))
        guard !n.texto.isEmpty else { return .vacio }
        if l.contains(where: { $0.id == p.id || ($0.texto == n.texto && $0.de == n.de && abs($0.cuando.timeIntervalSince(n.cuando)) < repetido) }) { return .si(l) }
        guard l.count < maximo else { return .lleno }
        return .si(l + [n])
    }

    /// Siguió hablando mientras Alma decía «Lo guardé»: el mismo pedido, con el texto completo (JuntaVozReglas.unir). nil: ya no
    /// está, ya tiene el sí, ya había salido o no cabe; entonces lo nuevo se guarda aparte.
    static func completar(_ l: [Pedido], id: String, texto: String) -> [Pedido]? {
        guard texto.count <= maxTexto, let i = l.firstIndex(where: { $0.id == id }), l[i].aprobado == nil, l[i].intentado == nil, l[i].fallo == nil else { return nil }
        var r = l; r[i].texto = texto
        return r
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

    /// Exacto: lo de otra cuenta no se ve, tampoco sin sesión; y lo que se guardó sin sesión no es de quien entre después, hasta
    /// que diga que es suyo (`sinDueno`, `adoptar`).
    static func mios(_ l: [Pedido], yo: String) -> [Pedido] { l.filter { $0.de == yo } }
    static func sinDueno(_ l: [Pedido], yo: String) -> [Pedido] { yo.isEmpty ? [] : l.filter { $0.de.isEmpty } }
    static func adoptar(_ l: [Pedido], ids: Set<String>, yo: String) -> [Pedido] {
        l.map { var p = $0; if p.de.isEmpty && ids.contains(p.id) { p.de = yo }; return p }
    }

    static func aprobar(_ l: [Pedido], ids: Set<String>, ahora: Date) -> [Pedido] {
        l.map { var p = $0; if ids.contains(p.id) { p.aprobado = ahora }; return p }
    }
    static func soltar(_ l: [Pedido], id: String) -> [Pedido] { l.map { var p = $0; if p.id == id { p.aprobado = nil }; return p } }
    static func quitar(_ l: [Pedido], ids: Set<String>) -> [Pedido] { l.filter { !ids.contains($0.id) } }

    /// El próximo que sale: solo con un sí reciente.
    static func proximo(_ l: [Pedido], yo: String, ahora: Date) -> Pedido? {
        mios(l, yo: yo).first { vigente($0, ahora: ahora) }
    }
    static func vigente(_ p: Pedido, ahora: Date) -> Bool { p.aprobado.map { ahora.timeIntervalSince($0) < vigenciaDelSi } ?? false }
    /// Los síes que se vencieron sin salir: se sueltan y se pregunta otra vez.
    static func vencidos(_ l: [Pedido], ahora: Date) -> [String] { l.filter { $0.aprobado != nil && !vigente($0, ahora: ahora) }.map { $0.id } }
    /// La tanda sigue saliendo: los que tenían el sí vigente cuando salió el anterior no se vencen por lo que tardó ese.
    static func renovar(_ l: [Pedido], ids: Set<String>, ahora: Date) -> [Pedido] {
        l.map { var p = $0; if p.aprobado != nil && ids.contains(p.id) { p.aprobado = ahora }; return p }
    }

    // MARK: - Preguntar

    /// Con la señal estable, una vez por vuelta de la señal (o por abrir la app).
    static func tocaPreguntar(hay: Int, hayRed: Bool, buenaDesde: Date?, preguntado: Bool, mandando: Bool, noAntes: Date = .distantPast, ahora: Date) -> Bool {
        guard ahora >= noAntes, hay > 0, hayRed, !preguntado, !mandando, let b = buenaDesde else { return false }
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

    /// Lo que se lee en voz alta antes de pedir el sí: de a 3, los más viejos primero, sin los que ya se leyeron.
    static let tanda = 3
    static func proximaTanda(_ l: [Pedido], leidos: Set<String> = []) -> [Pedido] {
        Array(l.filter { !leidos.contains($0.id) }.sorted { $0.cuando < $1.cuando }.prefix(tanda))
    }

    // MARK: - Tras una falla (bordes al confirmar por voz)

    /// Lo que todavía hay que preguntar: sin los que ya tienen un sí vigente (van saliendo; preguntarlos otra vez los
    /// repetiría), sin los que ya se leyeron en esta vuelta y sin los de la pregunta que se acaba de contestar.
    static func porPreguntar(_ l: [Pedido], leidos: Set<String> = [], fuera: Set<String> = [], ahora: Date) -> [Pedido] {
        l.filter { !vigente($0, ahora: ahora) && !leidos.contains($0.id) && !fuera.contains($0.id) }
    }
    /// Salió y no quedó: pierde el sí, nunca el pedido. `perdido`: no llegó la respuesta (puede que ya se haya hecho);
    /// si no, el Hub dijo que no quedó.
    static func fallo(_ l: [Pedido], id: String, perdido: Bool, ahora: Date) -> [Pedido] {
        l.map { (x: Pedido) -> Pedido in
            guard x.id == id else { return x }
            var y = x; y.aprobado = nil
            if perdido { if y.intentado == nil { y.intentado = ahora } } else { y.fallo = ahora }
            return y
        }
    }
    /// En cuántos segundos se vuelve a preguntar tras una falla. nil: no se pregunta por voz. Sin sesión, un sí volvería a
    /// fallar: se espera a que se abra Alma con la cuenta (`alFrente`). Y una sola vez por pedido (`primera`).
    static func preguntarTrasFallo(sinSesion: Bool, primera: Bool) -> TimeInterval? {
        sinSesion || !primera ? nil : 60
    }
    /// Lo que se le pega a cada pedido al leerlo: si ya se intentó, que puede estar hecho; si falló, que no salió.
    private static func estado(_ p: Pedido) -> String {
        p.intentado != nil ? ", que puede que ya se haya hecho" : p.fallo != nil ? ", que no salió" : ""
    }
    private static func otraVez(_ l: [Pedido]) -> Bool { !l.isEmpty && l.allSatisfy { $0.intentado != nil || $0.fallo != nil } }

    private static func leer(_ l: [Pedido], ahora: Date, _ cal: Calendar) -> String {
        l.map { "«" + corto($0.texto) + "»" + (esViejo($0, ahora: ahora) ? ", de " + cuando($0.cuando, ahora: ahora, cal) : "") + estado($0) }.joined(separator: "; ")
    }
    /// La pregunta lee cada pedido: el sí vale solo para estos. `quedan`: cuántos hay en total sin preguntar todavía.
    /// `mas`: es la tanda que sigue a un sí. Tras una falla lo dice: «otra vez», y si no llegó la respuesta, que puede estar hecho.
    static func pregunta(_ l: [Pedido], quedan: Int, mas: Bool = false, ahora: Date, _ cal: Calendar) -> String {
        guard let p = l.first else { return "" }
        let de = esViejo(p, ahora: ahora) ? " de " + cuando(p.cuando, ahora: ahora, cal) : ""
        if l.count == 1, quedan <= 1, !mas {
            if p.intentado != nil { return "No me llegó la respuesta de tu pedido" + de + ": «" + corto(p.texto) + "». Puede que ya se haya hecho; míralo en el chat. ¿Lo mando otra vez?" }
            if p.fallo != nil { return "No salió tu pedido" + de + ": «" + corto(p.texto) + "». ¿Lo mando otra vez?" }
            return "Guardé un pedido" + de + ": «" + corto(p.texto) + "». ¿Lo mando?"
        }
        let fin = (l.count == 1 ? ". ¿Lo mando" : ". ¿Los mando") + (otraVez(l) ? " otra vez?" : "?")
        return (mas ? (quedan == 1 ? "Queda uno." : "Quedan \(quedan).") : "Guardé \(quedan).") + (quedan > l.count ? " Los primeros \(l.count): " : " ") + leer(l, ahora: ahora, cal) + fin
    }
    static func preguntaBorrar(_ l: [Pedido], ahora: Date, _ cal: Calendar) -> String {
        (l.count == 1 ? "Este es el pedido: " : "Son estos \(l.count): ") + leer(l, ahora: ahora, cal) + ". Para borrarlos di: bórralos."
    }

    /// La pregunta que está en el aire. `oida`: cuándo terminó de decirse (nil: todavía la está diciendo).
    struct Pregunta: Equatable {
        var ids: Set<String>
        var borrar = false        // la segunda vuelta («para borrarlos di: bórralos»)
        var repetida = false
        var dicha: Date
        var oida: Date?
    }
    enum Que: Equatable { case mandar, dejar, borrar, paraBorrar, repetir, releer, rendirse, nada }
    /// Se espera la respuesta 20 s desde que terminó de hablar. Después, y por 2 min, un «sí» suelto no va al Hub: se vuelve a leer.
    static let esperaRespuesta: TimeInterval = 20, gracia: TimeInterval = 120

    /// `dijo`: lo entendido (AccionesLocalesReglas.SobreGuardados). nada: habló de otra cosa; siguen guardados y se atiende normal.
    static func responde(_ p: Pregunta, dijo: String, ahora: Date) -> Que {
        if dijo == "otra" || ahora.timeIntervalSince(p.oida ?? p.dicha) > gracia { return .nada }
        if dijo == "dejar" { return .dejar }
        // No la había terminado de decir, o ya pasó: ese sí no vale para lo que no oyó.
        guard let o = p.oida, ahora.timeIntervalSince(o) <= esperaRespuesta else { return .releer }
        switch dijo {
        case "mandar": return p.borrar ? .paraBorrar : .mandar
        case "borrar": return .borrar
        default: return p.repetida ? .rendirse : .repetir
        }
    }
    /// Terminó de decirla: desde ahora corre la espera (la primera vez que se avisa).
    static func oida(_ p: Pregunta?, ahora: Date) -> Pregunta? {
        guard var x = p, x.oida == nil else { return p }
        x.oida = ahora
        return x
    }

    // MARK: - Después del sí

    enum TrasElSi: Equatable { case parar, deAcuerdo, van, nada }
    /// El mismo sí dicho otra vez, en este rato.
    static let mismoSi: TimeInterval = 12
    /// Ya dijo que sí. `saliendo`: queda alguno con el sí o en camino. Un no claro para los que faltan mientras salen; uno dudoso,
    /// solo recién dicho el sí. Solo un sí repetido es «De acuerdo».
    static func trasElSi(dijo: String, claro: Bool, dudoso: Bool, saliendo: Bool, lleva: TimeInterval) -> TrasElSi {
        guard saliendo else { return .nada }
        if claro { return .parar }
        guard lleva <= mismoSi, dijo != "otra" else { return .nada }
        return dudoso ? .parar : dijo == "mandar" ? .deAcuerdo : .van
    }
    /// Pregunta por el grupo que sigue y el primero todavía sale: ¿esto para el primero, o contesta a la pregunta?
    static func frenaElGrupo(frena: Bool, preguntando: Bool, saliendo: Bool) -> Bool { frena && preguntando && saliendo }
    /// Les quita el sí a todos los de `yo`: lo que falta ya no sale, y lo que va en camino no se repite. `faltaban`: sin él.
    static func parar(_ l: [Pedido], yo: String, enCamino: String?) -> (lista: [Pedido], faltaban: Int) {
        let suyos = Set(mios(l, yo: yo).filter { $0.aprobado != nil }.map { $0.id })
        return (l.map { suyos.contains($0.id) ? soltado($0) : $0 }, suyos.filter { $0 != enCamino }.count)
    }
    private static func soltado(_ p: Pedido) -> Pedido { var x = p; x.aprobado = nil; return x }
    static func pare(faltaban: Int, salieron: Int) -> String {
        let ya = salieron == 1 ? "uno ya había salido." : "\(salieron) ya habían salido."
        if faltaban == 0 { return salieron == 0 ? siguenYa : salieron == 1 ? "Ya había salido; no quedaba nada por parar." : "Ya habían salido los \(salieron); no quedaba nada por parar." }
        if salieron == 0 { return faltaban == 1 ? "Lo paré. No salió y sigue guardado." : "Los paré. No salió ninguno y siguen guardados." }
        return (faltaban == 1 ? "Paré el que faltaba" : "Paré los que faltaban") + "; " + ya
    }

    /// El Hub no contestó (o sigue en eso): ¿se pregunta otra vez con el mismo id, y en cuántos segundos? nil: se suelta el sí y se
    /// dice que pudo hacerse. Solo si el Hub conoce los ids (uno viejo lo haría dos veces) y el sí todavía va a valer entonces.
    static func reintento(conoceIds: Bool, sigueEnEso: Bool, aprobado: Date?, intentos: Int, ahora: Date) -> TimeInterval? {
        let espera: TimeInterval = sigueEnEso ? 30 : 10
        guard conoceIds, intentos < 4, let a = aprobado, ahora.timeIntervalSince(a) + espera < vigenciaDelSi else { return nil }
        return espera
    }

    static func esperando(_ p: Pregunta?, ahora: Date) -> Bool {
        guard let p else { return false }
        return p.oida.map { ahora.timeIntervalSince($0) <= esperaRespuesta } ?? (ahora.timeIntervalSince(p.dicha) <= 60)
    }

    /// La lista de la tarjeta: todos, completos, y si pasó de 30 min, de cuándo es (el sí de la tarjeta vale para todos).
    static func lineas(_ l: [Pedido], ahora: Date, _ cal: Calendar) -> String {
        let v = l.map { "• " + $0.texto + (esViejo($0, ahora: ahora) ? " (" + cuando($0.cuando, ahora: ahora, cal) + ")" : "") }
        return v.joined(separator: "\n")
    }

    static func queGuarde(_ l: [Pedido], ahora: Date, _ cal: Calendar) -> String {
        if l.isEmpty { return "No tengo nada guardado." }
        let v = l.prefix(3).map { "«" + corto($0.texto) + "»" + (esViejo($0, ahora: ahora) ? ", de " + cuando($0.cuando, ahora: ahora, cal) : "") }
        return (l.count == 1 ? "Tengo un pedido guardado: " : "Tengo \(l.count) guardados: ") + v.joined(separator: "; ") + (l.count > 3 ? "; y \(l.count - 3) más." : ".")
    }

    static let guardado = "Lo guardé. Cuando vuelva la señal te pregunto si lo mando."
    static let lleno = "Ya hay \(maximo) pedidos guardados y no cabe otro: este no quedó guardado."
    static let noPude = "No pude guardarlo. Repítemelo cuando vuelva la señal."
    static let voy = "Se los paso a Alma."
    static let enLaApp = "Siguen guardados. Te los muestro al abrir Alma, para que digas si los mando."
    /// Lo que se guardó sin sesión: cuántos y de cuándo, nunca qué dicen (pueden ser de otra persona).
    static func deQuien(_ l: [Pedido], ahora: Date, _ cal: Calendar) -> String {
        guard let p = l.min(by: { $0.cuando < $1.cuando }) else { return "" }
        return (l.count == 1 ? "Hay un pedido guardado antes de entrar con tu cuenta, de " : "Hay \(l.count) pedidos guardados antes de entrar con tu cuenta, desde ") + cuando(p.cuando, ahora: ahora, cal) + "."
    }
    static let repite = "¿Mando los guardados, sí o no?"
    static let sinSenal = "Todavía no hay señal. Siguen guardados."
    static let deAcuerdo = "De acuerdo."
    static let van = "Van en camino. Si quieres que los pare, di: para."
    static let siguen = "Siguen guardados. Si quieres que los borre, di: bórralos."
    static let siguenYa = "Siguen guardados."
    static let paraBorrar = "Siguen guardados. Para borrarlos tienes que decir: bórralos."
    static func borrados(_ n: Int) -> String { n == 0 ? "No pude borrarlos." : n == 1 ? "Borré el pedido." : "Borré los \(n)." }

    // MARK: - El Hub

    /// La hora en que lo dijo, con su zona: «2026-12-23T14:05:00-06:00».
    static func iso(_ d: Date, _ z: TimeZone) -> String {
        let f = ISO8601DateFormatter(); f.timeZone = z; f.formatOptions = [.withInternetDateTime]
        return f.string(from: d)
    }

    /// El texto que va al Hub: lo que dijo y, si pasó más de 1 minuto, a qué hora exacta («en 10 minutos» se cuenta desde ahí).
    static func texto(_ p: Pedido, ahora: Date, _ z: TimeZone) -> String {
        guard ahora.timeIntervalSince(p.cuando) > 60 else { return p.texto }
        return p.texto + "\n(Nota de la app: lo pidió sin internet el " + iso(p.cuando, z) + ", hace \(Int(ahora.timeIntervalSince(p.cuando) / 60)) min. «Ahora», «hoy» y «en 10 minutos» se cuentan desde esa hora; si ya pasó, dilo y no lo hagas)"
    }

    /// Lo que se le suma al pedido de la acción calle. guardado: el Hub no le manda nada a un tercero, solo deja el borrador.
    static func campos(_ p: Pedido, ahora: Date, _ z: TimeZone) -> [String: Any] {
        var b: [String: Any] = ["texto": texto(p, ahora: ahora, z), "guardado": true, "pedido_en": iso(p.cuando, z)]
        if let i = p.intentado { b["intentado"] = Int(i.timeIntervalSince1970 * 1000) }
        return b
    }

    /// Cómo quedó lo que el Hub sí recibió. espera: falta que la persona conteste o vea un borrador. sigue: va por detrás.
    enum Clase: Equatable { case hecho, duda, espera, sigue }
    enum Veredicto: Equatable { case hecho(String, Clase), enCurso, falla(String), nada }

    /// ¿El Hub confirmó ESTE pedido? Solo con ok. Si trae un id, tiene que ser el suyo; un Hub sin la mejora no manda id y su
    /// ok contesta a este mismo pedido. Un error («session», otro) no lo borra; sin respuesta (nada), tampoco.
    static func veredicto(_ j: [String: Any]?, id: String) -> Veredicto {
        guard let j else { return .nada }
        if (j["error"] as? String) == "en_curso" { return .enCurso }
        guard (j["ok"] as? Bool) == true else { return .falla(j["error"] as? String ?? "") }
        if let x = j["pedido_id"] as? String, x != id { return .falla("otro pedido") }
        let h = (j["hablar"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines), si = { (k: String) in (j[k] as? Bool) == true }
        return .hecho(h, si("incierto") ? .duda : si("borrador") || si("conversar") || h.hasSuffix("?") ? .espera : si("seguira") ? .sigue : .hecho)
    }

    struct Respuesta: Equatable { var texto: String; var hablar: String; var clase: Clase }
    /// Lo que se cuenta al terminar. "" si no hubo nada que contar. Alma los recibió: decir «mandé» sonaría a que ya salió un mensaje.
    static func resumen(_ l: [Respuesta], fallaron: Int, sinRespuesta: Int = 0, sesion: Bool) -> String {
        var r: [String] = []
        if l.count == 1 { r.append("Le pasé tu pedido a Alma." + (l[0].hablar.isEmpty ? "" : " " + l[0].hablar)) }
        if l.count > 1 {
            r.append("Le pasé tus \(l.count) pedidos a Alma.")
            let hechos = l.filter { $0.clase == .hecho }.count
            if hechos > 0 { r.append(hechos == l.count ? "Quedaron hechos." : hechos == 1 ? "Uno quedó hecho." : "\(hechos) quedaron hechos.") }
            for (c, t) in [(Clase.espera, "Esperan tu respuesta en el chat: "), (.duda, "No sé si quedaron: "), (.sigue, "Siguen en camino: ")] {
                let x = l.filter { $0.clase == c }.map { "«" + corto($0.texto, 50) + "»" }
                if !x.isEmpty { r.append(t + x.joined(separator: "; ") + ".") }
            }
        }
        if fallaron > 0 {
            r.append((fallaron == 1 ? "Uno no salió y sigue guardado." : "\(fallaron) no salieron y siguen guardados.") + (sesion ? " Abre Alma con tu cuenta para mandarlos." : ""))
        }
        if sinRespuesta > 0 {
            r.append(sinRespuesta == 1 ? "De uno no me llegó la respuesta: puede que ya se haya hecho. Sigue guardado; míralo en el chat antes de mandarlo otra vez."
                : "De \(sinRespuesta) no me llegó la respuesta: puede que ya se hayan hecho. Siguen guardados; míralos en el chat antes de mandarlos otra vez.")
        }
        return r.joined(separator: " ")
    }
}
