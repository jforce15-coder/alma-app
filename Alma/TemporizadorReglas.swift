import Foundation

/// Temporizadores con Alma (Juan, 12-dic-2026: «Me gustaría poder pedirle temporizadores a Alma, y que Alma al terminar el
/// temporizador, dependiendo dónde se lo pida, si se lo pido en casa, el temporizador debería sonar en las bocinas. Y si se
/// lo pido cuando estoy afuera, entonces el temporizador debería ser solamente en el celular»; Hub apps-script/temporizador.js,
/// specs/2026-12-12-temporizadores). Lógica pura, sin red ni iOS: se prueba sola en Pruebas/Temporizador. Lo que habla con
/// iOS, el Hub y la bocina: Temporizadores.swift y BocinaTemporizador.swift.
///   · La lista vive en el Hub (la misma para la voz, el chat, el iPhone y el iPad). Cada temporizador lo cuida su dueño: el
///     aparato que lo pidió.
///   · Dónde se pidió: **en casa** = el teléfono ve tus bocinas de Google Home en su Wi-Fi (la regla de las bocinas de la
///     llamada, BocinasGoogleReglas.swift); **afuera** = no las ve.
///   · En casa la bocina cuenta: se le pasa una cola de silencio que dura justo lo que falta y al final la alarma
///     (temporizador-fin.mp3, 40 s, el sonido de Alma). Así suena aunque el teléfono esté bloqueado o la app cerrada. El
///     celular solo avisa en silencio (celularSuenaEnCasa).
///   · Afuera, o si la bocina no lo tomó: una notificación local con sonido para el fin (suena con la app cerrada); con la
///     app abierta suena adentro, con «Parar».
enum TemporizadorReglas {
    static let herramienta = "temporizador"      // la herramienta de cliente de la voz (Hub apps-script/voz.js, vozTemporizador_)
    static let accionPuente = "temporizador"     // { accion: "temporizador", que: sincronizar · parar · estado } (Puente.swift)
    static let funcionPagina = "AlmaTemporizador.evento"   // js/sa-nav.js del Hub
    static let minimo = 5, maximo = 12 * 3600, cuantos = 5
    /// Cuánto se busca la bocina en el Wi-Fi antes de decidir que estás afuera.
    static let esperaBuscar: TimeInterval = 2.5
    /// Cuánto se espera a que la bocina tome la cola.
    static let esperaBocina: TimeInterval = 10
    /// La alarma dentro de la app: un pitido cada 2,5 s, hasta 2 min (como la de la cocción).
    static let alarmaCada: TimeInterval = 2.5
    static let alarmaDura: TimeInterval = 120
    /// Lo que dura la alarma en la bocina (assets/alma/sonidos/temporizador-fin.mp3 del Hub).
    static let suenaBocina: TimeInterval = 40
    /// En casa, ¿el celular también suena? No: suena la bocina y el celular avisa en silencio (la pregunta para Juan).
    static let celularSuenaEnCasa = false
    /// La bocina cuenta hasta 3 h (una cola de 18 trozos); más largo, el celular.
    static let bocinaHasta: TimeInterval = 3 * 3600
    static let prefijoAviso = "alma.temporizador."
    static let hilo = "alma.temporizador"
    static let sonidos = "https://hub.spacioam.com/assets/alma/sonidos/"
    static let alarmaUrl = sonidos + "temporizador-fin.mp3"
    static let silencioUrl = sonidos + "silencio-10min.mp3"
    static let trozo: Double = 600
    static let tituloCola = "Temporizador de Alma"
    /// Uno que ya sonó se queda 2 min (como en el Hub, TEMPO_GUARDA_S_).
    static let guarda: TimeInterval = 120

    enum Donde: String { case casa, afuera }
    enum Suena: String { case bocina, celular }

    struct Temporizador: Codable, Equatable {
        var id: String
        var nombre: String
        var fin: Date
        var seg: Int
        var dueno: String
        var donde: String
        var suena: String
    }

    static func donde(veBocina: Bool) -> Donde { veBocina ? .casa : .afuera }

    // MARK: - Lo que pide la herramienta

    static func numero(_ x: Any?) -> Double? {
        guard let x else { return nil }
        switch x {
        case let n as Int: return Double(n)
        case let n as Double: return n
        case let n as NSNumber: return n.doubleValue
        case let s as String: return Double(s.replacingOccurrences(of: ",", with: ".").trimmingCharacters(in: .whitespaces))
        default: return nil
        }
    }

    /// Los segundos que pidió (segundos, minutos y horas se suman). nil si no dijo un tiempo.
    static func segundos(_ p: [String: Any]) -> Int? {
        let partes: [(String, Double)] = [("segundos", 1), ("minutos", 60), ("horas", 3600)]
        let v = partes.reduce(0.0) { a, x in a + max(0, numero(p[x.0]) ?? 0) * x.1 }
        let s = Int(v.rounded())
        return s > 0 ? s : nil
    }

    /// nil si se puede poner; si no, por qué no (en simple).
    static func motivo(segundos s: Int, corriendo: Int) -> String? {
        if s < minimo || s > maximo { return "Un temporizador va de \(minimo) segundos a \(maximo / 3600) horas." }
        if corriendo >= cuantos { return "Ya hay \(cuantos) temporizadores corriendo: quita uno primero." }
        return nil
    }

    static func nombre(_ x: Any?) -> String {
        let s = (x as? String ?? "").replacingOccurrences(of: "[<>\\n\\r\\t|\"]", with: " ", options: .regularExpression)
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression).trimmingCharacters(in: .whitespaces)
        return String(s.prefix(40))
    }

    static func accion(_ p: [String: Any]) -> String {
        let a = (p["accion"] as? String ?? "").lowercased().trimmingCharacters(in: .whitespaces)
        if ["poner", "ver", "cancelar"].contains(a) { return a }
        return segundos(p) != nil ? "poner" : "ver"
    }

    /// «45 s», «10 min», «1 h 5 min» (hacia arriba, como el halo y el Hub).
    static func texto(_ segundos: Double) -> String {
        let s = max(0, Int(segundos.rounded()))
        if s < 60 { return "\(s) s" }
        let m = Int((Double(s) / 60).rounded(.up)), h = m / 60, r = m % 60
        return h > 0 ? "\(h) h" + (r > 0 ? " \(r) min" : "") : "\(m) min"
    }

    // MARK: - La lista

    /// La lista que manda el Hub (fin en milisegundos).
    static func desdeHub(_ x: Any?) -> [Temporizador] {
        guard let l = x as? [Any] else { return [] }
        return l.compactMap { e -> Temporizador? in
            guard let d = e as? [String: Any], let id = d["id"] as? String, !id.isEmpty, let fin = numero(d["fin"]), fin > 0 else { return nil }
            return Temporizador(id: id, nombre: nombre(d["nombre"]), fin: Date(timeIntervalSince1970: fin / 1000), seg: Int(numero(d["seg"]) ?? 0),
                                dueno: d["dueno"] as? String ?? "", donde: d["donde"] as? String ?? "", suena: d["suena"] as? String ?? "")
        }.sorted { $0.fin < $1.fin }
    }

    /// Uno que no llegó al Hub (sin internet): vive solo en este aparato, con id «l…».
    static func local(segundos s: Int, nombre n: String, donde: Donde, aparato: String, ahora: Date) -> Temporizador {
        Temporizador(id: "l" + String(Int(ahora.timeIntervalSince1970 * 1000), radix: 36), nombre: n, fin: ahora.addingTimeInterval(TimeInterval(s)),
                     seg: s, dueno: aparato, donde: donde.rawValue, suena: "")
    }

    static func mios(_ l: [Temporizador], aparato: String) -> [Temporizador] { l.filter { $0.dueno == aparato } }
    static func vivos(_ l: [Temporizador], ahora: Date) -> [Temporizador] { l.filter { $0.fin > ahora } }
    static func podar(_ l: [Temporizador], ahora: Date) -> [Temporizador] { l.filter { $0.fin > ahora.addingTimeInterval(-guarda) }.sorted { $0.fin < $1.fin } }

    /// La lista nueva del Hub con lo que sabe este aparato: dónde suenan los suyos (si el Hub todavía no lo anotó) y los
    /// que no llegaron al Hub.
    static func unir(hub: [Temporizador], antes: [Temporizador], aparato: String, ahora: Date) -> [Temporizador] {
        var out = hub.map { t -> Temporizador in
            var x = t
            if x.dueno == aparato, x.suena.isEmpty, let a = antes.first(where: { $0.id == t.id }) { x.suena = a.suena }
            return x
        }
        for a in antes where a.id.hasPrefix("l") && a.dueno == aparato && !out.contains(where: { $0.id == a.id }) { out.append(a) }
        return podar(out, ahora: ahora)
    }

    /// Cuáles quita «cual» (sin internet): «todos», su id o su nombre (sin acentos); sin cual, el único que corre.
    static func cuales(_ l: [Temporizador], cual: String, ahora: Date) -> [Temporizador] {
        let v = vivos(l, ahora: ahora)
        let n = { (s: String) in s.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil).trimmingCharacters(in: .whitespaces) }
        let q = n(cual)
        if ["todos", "todas", "todo"].contains(q) { return v }
        if q.isEmpty { return v.count == 1 ? v : [] }
        let exacto = v.filter { $0.id == cual || n($0.nombre) == q }
        if !exacto.isEmpty { return exacto }
        return v.filter { !n($0.nombre).isEmpty && (n($0.nombre).contains(q) || q.contains(n($0.nombre))) }
    }

    /// Los que se quitaron sin internet y el Hub todavía tiene: no vuelven a la lista y se le pide quitarlos.
    static func sinQuitados(_ hub: [Temporizador], quitados: [String]) -> (quedan: [Temporizador], avisar: [String]) {
        (hub.filter { !quitados.contains($0.id) }, hub.map { $0.id }.filter { quitados.contains($0) })
    }

    /// Lo que se le cuenta al Hub de los míos: dónde suenan.
    static func marcas(_ mios: [Temporizador]) -> [[String: String]] {
        mios.filter { !$0.suena.isEmpty && !$0.id.hasPrefix("l") }.map { ["id": $0.id, "suena": $0.suena] }
    }

    // MARK: - Lo que dice Alma

    static func respuestaPoner(_ t: Temporizador, enCasa: Bool) -> String {
        "Listo: temporizador de \(texto(Double(t.seg)))" + (t.nombre.isEmpty ? "" : " para \(t.nombre)") + ". " +
            (enCasa ? "Al terminar suena en las bocinas de casa." : "Al terminar suena en tu celular.")
    }

    static func respuestaVer(_ l: [Temporizador], ahora: Date) -> String {
        let v = vivos(l, ahora: ahora)
        guard !v.isEmpty else { return "No hay temporizadores corriendo." }
        return v.map { ($0.nombre.isEmpty ? "Temporizador de \(texto(Double($0.seg)))" : $0.nombre) + ": faltan " + texto($0.fin.timeIntervalSince(ahora)) }.joined(separator: ". ") + "."
    }

    static func respuestaCancelar(_ quitados: [Temporizador], quedan: Int) -> String {
        if quitados.isEmpty { return quedan > 0 ? "No sé cuál quitar: pregúntale cuál (o «todos»)." : "No hay temporizadores corriendo." }
        return "Quitado: " + quitados.map { $0.nombre.isEmpty ? "el de \(texto(Double($0.seg)))" : $0.nombre }.joined(separator: ", ") + "."
    }

    /// El aviso de la app cuando termina (con la app abierta).
    static func textoFin(_ l: [Temporizador], enBocina: Bool) -> (titulo: String, cuerpo: String) {
        let n = l.map { $0.nombre }.filter { !$0.isEmpty }
        let titulo = n.isEmpty ? "Temporizador" : "Temporizador · " + n.joined(separator: ", ")
        let de = l.count == 1 ? "Ya pasaron los \(texto(Double(l[0].seg)))." : "Terminaron \(l.count) temporizadores."
        return (titulo, "¡Listo! " + de + (enBocina ? " Suena en la bocina." : ""))
    }

    // MARK: - La notificación (suena con la app cerrada)

    struct Aviso: Equatable {
        let id: String
        let titulo: String
        let cuerpo: String
        let sonido: Bool
        let espera: TimeInterval
    }

    /// Con sonido salvo que la bocina lo tenga (ahí el celular avisa en silencio).
    static func aviso(_ t: Temporizador, ahora: Date) -> Aviso? {
        let espera = t.fin.timeIntervalSince(ahora)
        guard espera > 0.5 else { return nil }
        let enBocina = t.suena == Suena.bocina.rawValue
        let f = textoFin([t], enBocina: enBocina)
        return Aviso(id: prefijoAviso + t.id, titulo: f.titulo, cuerpo: f.cuerpo, sonido: !enBocina || celularSuenaEnCasa, espera: espera)
    }

    static func huellaAviso(_ t: Temporizador) -> String { "\(t.id)|\(Int(t.fin.timeIntervalSince1970))|\(t.suena)" }

    /// Qué notificaciones poner (nuevas o cambiadas) y cuáles quitar (las de los que se cancelaron antes de sonar).
    /// programadas: id → huella de lo que ya está programado.
    static func plan(programadas: [String: String], mios: [Temporizador], ahora: Date) -> (poner: [Temporizador], quitar: [String], olvidar: [String]) {
        let poner = mios.filter { $0.fin > ahora.addingTimeInterval(0.5) && programadas[$0.id] != huellaAviso($0) }
        var quitar: [String] = [], olvidar: [String] = []
        for (id, h) in programadas where !mios.contains(where: { $0.id == id }) {
            let fin = Double(h.split(separator: "|").dropFirst().first ?? "") ?? 0
            if fin > ahora.timeIntervalSince1970 { quitar.append(id) } else { olvidar.append(id) }
        }
        return (poner, quitar.sorted(), olvidar.sorted())
    }

    // MARK: - La bocina cuenta (Google Cast: la cola del receptor de audio de fábrica)

    struct ItemCola: Equatable {
        let url: String
        let inicio: Double
        let alarma: Bool
    }

    /// Los míos que cuenta la bocina: de casa, que la bocina no rechazó, hasta bocinaHasta y hasta que termina su alarma.
    static func paraBocina(_ mios: [Temporizador], ahora: Date) -> [Temporizador] {
        mios.filter { $0.donde == Donde.casa.rawValue && $0.suena != Suena.celular.rawValue && $0.fin > ahora.addingTimeInterval(-suenaBocina)
            && $0.fin.timeIntervalSince(ahora) <= bocinaHasta }
    }

    /// La huella de lo que la bocina tiene en su cola ("" = nada).
    static func huellaCola(_ l: [Temporizador]) -> String { l.map { "\($0.id):\(Int($0.fin.timeIntervalSince1970))" }.sorted().joined(separator: ",") }

    /// La cola: silencio en trozos de 10 min (el primero de cada tramo empieza a la mitad para durar justo lo que falta) y la
    /// alarma al final de cada temporizador. Dos que terminan en el mismo segundo suenan una vez.
    static func colaBocina(_ l: [Temporizador], ahora: Date) -> [ItemCola] {
        let fines = l.map { $0.fin.timeIntervalSince(ahora) }.filter { $0 >= 1 && $0 <= bocinaHasta }.sorted()
        var items: [ItemCola] = [], t = 0.0, ultimo = -10.0
        for f in fines {
            if f - ultimo < 1 { continue }
            ultimo = f
            var falta = f - t
            while falta >= 1 {
                let k = min(trozo, falta)
                items.append(ItemCola(url: silencioUrl, inicio: ((trozo - k) * 10).rounded() / 10, alarma: false))
                falta -= k
            }
            items.append(ItemCola(url: alarmaUrl, inicio: 0, alarma: true))
            t = max(t, f) + suenaBocina
        }
        return items
    }

    /// El pedido QUEUE_LOAD para el receptor de audio de fábrica.
    static func cargarCola(_ items: [ItemCola], pedido: Int) -> [String: Any] {
        let l: [[String: Any]] = items.map { x in
            ["autoplay": true, "startTime": x.inicio, "preloadTime": 20,
             "media": ["contentId": x.url, "contentType": "audio/mpeg", "streamType": "BUFFERED",
                       "metadata": ["metadataType": 0, "title": tituloCola, "subtitle": x.alarma ? "¡Listo!" : "Contando"] as [String: Any]] as [String: Any]]
        }
        return ["type": "QUEUE_LOAD", "requestId": pedido, "startIndex": 0, "repeatMode": "REPEAT_OFF", "items": l]
    }

    enum Receptor: Equatable {
        case libre
        case nuestro(String, String)     // transporte, sesión del receptor de audio
        case ocupado(String)             // otra app (Spotify, YouTube…): no se le quita la bocina
    }

    /// Del RECEIVER_STATUS: libre (nada o la pantalla de reposo), el receptor de audio ya abierto o la bocina ocupada.
    static func receptor(_ o: [String: Any], app: String) -> Receptor? {
        guard o["type"] as? String == "RECEIVER_STATUS", let st = o["status"] as? [String: Any] else { return nil }
        for a in st["applications"] as? [[String: Any]] ?? [] {
            if (a["isIdleScreen"] as? Bool) == true { continue }
            let id = a["appId"] as? String ?? ""
            if id == app {
                if let t = a["transportId"] as? String, let s = a["sessionId"] as? String { return .nuestro(t, s) }
                continue
            }
            return .ocupado(a["displayName"] as? String ?? id)
        }
        return .libre
    }

    /// La bocina para el temporizador: la que elegiste para la llamada, si está; si no, el primer grupo; si no, la primera.
    static func elegirBocina(_ l: [BocinasGoogleReglas.Bocina], preferida: String?) -> BocinasGoogleReglas.Bocina? {
        if let p = preferida, let b = l.first(where: { $0.id == p }) { return b }
        return BocinasGoogleReglas.ordenar(l).first
    }

    // MARK: - Para las páginas (AlmaTemporizador.evento) y el Hub

    static func estadoPagina(_ l: [Temporizador], sonando: Set<String>) -> [String: Any] {
        ["lista": l.map { t -> [String: Any] in
            ["id": t.id, "nombre": t.nombre, "fin": (t.fin.timeIntervalSince1970 * 1000).rounded(), "seg": t.seg, "dueno": t.dueno, "donde": t.donde, "suena": t.suena]
        }, "sonando": sonando.sorted()]
    }

    /// reclamar: «nuevos» si la página acaba de pedir uno por chat; «viejos» desde el iPhone (los de la computadora).
    static func reclamar(pagina: Bool, aparato: String) -> String? { pagina ? "nuevos" : (aparato == "iPhone" ? "viejos" : nil) }
}
