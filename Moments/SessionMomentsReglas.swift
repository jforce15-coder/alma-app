import Foundation

/// Las **Sessions** de Moments (Juan, 1-ene-2027): los Moments de una misma salida son un solo evento, y ese evento se vuelve un
/// video editorial con un toque. Lógica pura, sin iOS: se prueba sola en Pruebas/SessionMoments (testflight.yml, «Probar las
/// Sessions de Moments»). No son las sesiones de
/// Los 4 (Alma/SesionesReglas.swift).
///   · Session = los Moments seguidos de una misma salida. Se agrupan solos por la hora en que se grabaron: una pausa de más de
///     60 min abre otra. Sin ubicación y sin ningún permiso.
///   · Lo que la persona corrige (unir, separar, quitar, el nombre) se guarda por Moment: las Sessions se vuelven a calcular
///     cada vez y sus correcciones siguen ahí aunque lleguen Moments nuevos. Nada de esto mueve ni borra un Moment.
///   · El video: hasta 15 Moments repartidos por toda la salida, en su orden, sin dos casi iguales seguidos, máximo 45 s, con el
///     Look y la plantilla Editorial. Es un rollo Recopilado (CamaraRollos.recopilar): se afina con la edición de siempre.
enum SessionMomentsReglas {
    typealias C = CamaraReglas

    /// La pausa que abre otra Session: más de una hora sin grabar.
    static let pausa: TimeInterval = 60 * 60
    static let nombreMaximo = 40

    /// Un Moment, con lo que hace falta para agruparlo.
    struct Grabado: Equatable {
        var id: UUID
        var creado: Date
        var duracion: Double
        var zona: String? = nil
    }

    /// Lo que la persona cambió a mano.
    struct Ajustes: Codable, Equatable {
        /// Este Moment sigue en la Session de antes aunque hubo una pausa larga.
        var unidas: Set<UUID> = []
        /// Este Moment empieza una Session aunque no hubo pausa.
        var cortes: Set<UUID> = []
        /// Este Moment no va en su Session (sigue entre todos los Moments).
        var fuera: Set<UUID> = []
        /// El nombre puesto a mano, en cada Moment de la Session.
        var nombres: [String: String] = [:]
        /// El rollo del video ya hecho, en cada Moment de la Session.
        var videos: [String: UUID] = [:]

        init() {}

        init(from d: Decoder) throws {
            let c = try d.container(keyedBy: CodingKeys.self)
            unidas = try c.decodeIfPresent(Set<UUID>.self, forKey: .unidas) ?? []
            cortes = try c.decodeIfPresent(Set<UUID>.self, forKey: .cortes) ?? []
            fuera = try c.decodeIfPresent(Set<UUID>.self, forKey: .fuera) ?? []
            nombres = try c.decodeIfPresent([String: String].self, forKey: .nombres) ?? [:]
            videos = try c.decodeIfPresent([String: UUID].self, forKey: .videos) ?? [:]
        }
    }

    struct Session: Identifiable, Equatable {
        /// Todos los de la salida, también los que se quitaron, del primero al último.
        var todos: [UUID]
        /// Los que se ven, del primero al último. Nunca vacío.
        var moments: [Grabado]
        var nombre: String?
        var video: UUID?
        var id: UUID { todos[0] }
    }

    // MARK: - Agrupar

    /// Las Sessions, la más nueva primero. Las horas son instantes: cruzar la medianoche o cambiar de país no parte una salida.
    /// Una donde se quitaron todos sus Moments no sale.
    static func agrupar(_ lista: [Grabado], _ a: Ajustes = Ajustes()) -> [Session] {
        var grupos: [[Grabado]] = []
        for g in enOrden(lista) {
            if let antes = grupos.last?.last, !a.cortes.contains(g.id), a.unidas.contains(g.id) || g.creado.timeIntervalSince(antes.creado) <= pausa {
                grupos[grupos.count - 1].append(g)
            } else {
                grupos.append([g])
            }
        }
        return grupos.reversed().compactMap { grupo -> Session? in
            let ven = grupo.filter { !a.fuera.contains($0.id) }
            guard !ven.isEmpty else { return nil }
            let claves = grupo.map(\.id.uuidString)
            return Session(todos: grupo.map(\.id), moments: ven,
                           nombre: claves.lazy.compactMap { a.nombres[$0] }.first, video: claves.lazy.compactMap { a.videos[$0] }.first)
        }
    }

    /// Del primero al último; con la misma hora, como venían (la lista llega con el más nuevo primero).
    private static func enOrden(_ lista: [Grabado]) -> [Grabado] {
        lista.enumerated().sorted { x, y in
            x.element.creado != y.element.creado ? x.element.creado < y.element.creado : x.offset > y.offset
        }.map(\.element)
    }

    /// Los que se quitaron de su Session, el más nuevo primero.
    static func sueltos(_ lista: [Grabado], _ a: Ajustes) -> [Grabado] { enOrden(lista).filter { a.fuera.contains($0.id) }.reversed() }

    // MARK: - Corregir

    /// Une una Session con la de antes. Queda un nombre: el de la primera, si tiene; si no, el de la otra.
    static func unir(_ s: Session, con antes: Session, _ a: Ajustes) -> Ajustes {
        var n = a
        n.cortes.remove(s.id)
        n.unidas.insert(s.id)
        let todos = antes.todos + s.todos
        ponerNombre(&n, antes.nombre ?? s.nombre, todos)
        for id in todos { n.videos[id.uuidString] = nil }
        return n
    }

    /// Desde este Moment empieza otra Session. El nombre y el video se quedan con la primera parte.
    static func separar(_ s: Session, desde id: UUID, _ a: Ajustes) -> Ajustes {
        guard puedeSeparar(s, desde: id), let i = s.todos.firstIndex(of: id) else { return a }
        var n = a
        n.unidas.remove(id)
        n.cortes.insert(id)
        for x in s.todos[i...] {
            n.nombres[x.uuidString] = nil
            n.videos[x.uuidString] = nil
        }
        return n
    }

    /// El primero ya empieza la suya.
    static func puedeSeparar(_ s: Session, desde id: UUID) -> Bool { s.moments.dropFirst().contains { $0.id == id } }

    static func quitar(_ id: UUID, _ a: Ajustes) -> Ajustes { var n = a; n.fuera.insert(id); return n }
    static func devolver(_ id: UUID, _ a: Ajustes) -> Ajustes { var n = a; n.fuera.remove(id); return n }

    /// El nombre a mano. Vacío: vuelve al de fábrica.
    static func nombrar(_ s: Session, _ texto: String, _ a: Ajustes) -> Ajustes {
        var n = a
        let limpio = texto.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        ponerNombre(&n, limpio.isEmpty ? nil : String(limpio.prefix(nombreMaximo)), s.todos)
        return n
    }

    private static func ponerNombre(_ a: inout Ajustes, _ nombre: String?, _ ids: [UUID]) {
        for id in ids { a.nombres[id.uuidString] = nombre }
    }

    static func conVideo(_ s: Session, _ rollo: UUID, _ a: Ajustes) -> Ajustes {
        var n = a
        for id in s.todos { n.videos[id.uuidString] = rollo }
        return n
    }

    // MARK: - Cómo se llama

    private static let dias = ["domingo", "lunes", "martes", "miércoles", "jueves", "viernes", "sábado"]

    private static func calendario(_ zona: TimeZone) -> Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = zona
        return c
    }

    private static func zona(_ s: Session, _ aqui: TimeZone) -> TimeZone { s.moments[0].zona.flatMap { TimeZone(identifier: $0) } ?? aqui }

    /// «por la tarde»: de madrugada hasta las 6, por la mañana hasta las 12, por la tarde hasta las 20 y por la noche.
    static func parte(hora: Int) -> (frase: String, nombre: String) {
        switch hora {
        case ..<6: return ("de madrugada", "madrugada")
        case ..<12: return ("por la mañana", "mañana")
        case ..<20: return ("por la tarde", "tarde")
        default: return ("por la noche", "noche")
        }
    }

    /// Lo que dice el calendario de donde se grabó, al empezar la Session.
    private static func cuando(_ s: Session, aqui: TimeZone) -> (dia: String, numero: Int, mes: String, ano: Int, hora: Int, minuto: Int, parte: (frase: String, nombre: String)) {
        let c = calendario(zona(s, aqui)).dateComponents([.year, .month, .day, .weekday, .hour, .minute], from: s.moments[0].creado)
        let hora = c.hour ?? 0
        return (dias[((c.weekday ?? 1) - 1) % 7], c.day ?? 1, C.meses[((c.month ?? 1) - 1) % 12].lowercased(), c.year ?? 2000, hora, c.minute ?? 0, parte(hora: hora))
    }

    /// Cuántos días hace, contando días del calendario (el de allá y el de aquí), no horas.
    private static func haceDias(_ s: Session, ahora: Date, aqui: TimeZone) -> Int {
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(secondsFromGMT: 0) ?? aqui
        func dia(_ f: Date, _ z: TimeZone) -> Date? { utc.date(from: calendario(z).dateComponents([.year, .month, .day], from: f)) }
        guard let a = dia(s.moments[0].creado, zona(s, aqui)), let b = dia(ahora, aqui) else { return 99 }
        return utc.dateComponents([.day], from: a, to: b).day ?? 99
    }

    /// «Ayer por la tarde»; después, «Jueves 31 de diciembre · tarde» (con el año si ya pasaron muchos meses).
    static func titulo(_ s: Session, ahora: Date, aqui: TimeZone = .current) -> String {
        if let n = s.nombre { return n }
        let c = cuando(s, aqui: aqui), hace = haceDias(s, ahora: ahora, aqui: aqui)
        if hace <= 0 { return "Hoy " + c.parte.frase }
        if hace == 1 { return "Ayer " + c.parte.frase }
        return "\(mayuscula(c.dia)) \(c.numero) de \(c.mes)" + (hace > 300 ? " de \(c.ano)" : "") + " · " + c.parte.nombre
    }

    /// «8 Moments · 1 h 20 min · 17:10».
    static func detalle(_ s: Session, aqui: TimeZone = .current) -> String {
        let c = cuando(s, aqui: aqui), n = s.moments.count
        return ([n == 1 ? "1 Moment" : "\(n) Moments", salida(s), "\(c.hora):" + C.dos(c.minuto)] as [String?]).compactMap { $0 }.joined(separator: " · ")
    }

    /// Lo que duró la salida, del primer Moment al último: «45 min», «1 h 20 min». nil si no llega a un minuto.
    static func salida(_ s: Session) -> String? {
        let m = Int(s.moments[s.moments.count - 1].creado.timeIntervalSince(s.moments[0].creado) / 60)
        guard m > 0 else { return nil }
        if m < 60 { return "\(m) min" }
        return "\(m / 60) h" + (m % 60 > 0 ? " \(m % 60) min" : "")
    }

    private static func mayuscula(_ t: String) -> String { t.prefix(1).uppercased() + t.dropFirst() }

    // MARK: - La portada

    /// El título del video: dos ideas (la segunda va en cursiva) y la fecha. Nunca dice «ayer»: el video se queda.
    static func portada(_ s: Session, aqui: TimeZone = .current) -> C.Titulo {
        let c = cuando(s, aqui: aqui), fecha = "\(c.numero) de \(c.mes)"
        if let n = s.nombre {
            let (a, b) = dosIdeas(n)
            return C.Titulo(plantilla: .editorial, grande: a, cursiva: b, chica: (c.dia + " " + fecha).uppercased())
        }
        return C.Titulo(plantilla: .editorial, grande: mayuscula(c.dia), cursiva: c.parte.frase, chica: fecha.uppercased())
    }

    private static let enlaces: Set<String> = ["a", "al", "con", "de", "del", "desde", "en", "entre", "hacia", "hasta", "para", "por", "sin", "y"]

    /// «Camino al río» → «Camino» y «al río». Sin una palabra de enlace, uno de 1 o 2 palabras va entero y uno más largo, a la mitad.
    static func dosIdeas(_ nombre: String) -> (String, String) {
        let w = C.palabras(nombre)
        let corte = w.indices.dropFirst().dropLast().first { enlaces.contains(w[$0].lowercased()) } ?? (w.count > 2 ? (w.count + 1) / 2 : w.count)
        return (w[..<corte].joined(separator: " "), w[corte...].joined(separator: " "))
    }

    // MARK: - Escoger para el video

    static let videoMaximo = 45.0
    static let fundido = 0.6
    /// Con 15, cada Moment se ve unos 3 s o más dentro de los 45.
    static let maximo = 15

    struct Eleccion: Equatable {
        /// Del primero al último.
        var ids: [UUID]
        var total: Int
        /// Los que quedaron fuera por casi iguales al de antes.
        var parecidos: Int
    }

    /// Escoge solo: quita el que es casi igual al de antes y, si todavía son más de 15, los reparte por toda la salida.
    static func elegir(_ s: Session, huellas: [UUID: [Double]] = [:]) -> Eleccion {
        let n = s.moments.count
        var quedan: [Grabado] = []
        for m in s.moments {
            if let antes = quedan.last, cerca(antes, m), let a = huellas[antes.id], let b = huellas[m.id], parecidas(a, b) { continue }
            quedan.append(m)
        }
        // Una salida de puros parecidos igual lleva dos: el primero y el último.
        if quedan.count < 2, n >= 2 { quedan = [s.moments[0], s.moments[n - 1]] }
        return Eleccion(ids: repartir(quedan, maximo).map(\.id), total: n, parecidos: n - quedan.count)
    }

    /// Solo se comparan los grabados con menos de 3 minutos de diferencia.
    static func cerca(_ a: Grabado, _ b: Grabado) -> Bool { abs(b.creado.timeIntervalSince(a.creado)) < 180 }

    /// Los que hay que mirar para saber si se parecen (los demás no gastan nada).
    static func porMirar(_ s: Session) -> Set<UUID> {
        var r = Set<UUID>()
        for (a, b) in zip(s.moments, s.moments.dropFirst()) where cerca(a, b) { r.insert(a.id); r.insert(b.id) }
        return r
    }

    /// Dos imágenes muy chicas (los mismos puntos de color, de 0 a 1) son casi iguales. Con la duda, son distintas.
    static func parecidas(_ a: [Double], _ b: [Double]) -> Bool {
        guard !a.isEmpty, a.count == b.count else { return false }
        return zip(a, b).reduce(0) { $0 + abs($1.0 - $1.1) } / Double(a.count) < 0.045
    }

    /// `n` repartidos por toda la salida, con el primero y el último: cuenta a la vez la hora y el lugar en la lista, así una
    /// ráfaga no se lleva todo el video ni un rato con un solo Moment se queda sin salir.
    static func repartir(_ l: [Grabado], _ n: Int) -> [Grabado] {
        guard l.count > n, n >= 2 else { return l }
        let t0 = l[0].creado, largo = max(1, l[l.count - 1].creado.timeIntervalSince(t0))
        let lugar: [Double] = l.indices.map { i in
            let orden = Double(i) / Double(l.count - 1), rato = l[i].creado.timeIntervalSince(t0) / largo
            return (orden + rato) / 2
        }
        var r: [Int] = []
        for k in 0 ..< n {
            let meta = Double(k) / Double(n - 1)
            let desde = (r.last ?? -1) + 1, hasta = l.count - (n - k)   // siempre quedan bastantes para los que faltan
            let mejor = (desde ... hasta).min { abs(lugar[$0] - meta) < abs(lugar[$1] - meta) } ?? desde
            r.append(k == n - 1 ? l.count - 1 : mejor)
        }
        return r.map { l[$0] }
    }

    /// Lo que se ve de cada uno: el centro, con un ritmo tranquilo que no es siempre igual. El último dura un poco más (encima
    /// le entra la firma). Todo junto, con sus fundidos, nunca pasa de 45 s.
    static func cortes(_ duraciones: [Double]) -> [(inicio: Double, fin: Double)] {
        let n = duraciones.count
        guard n > 0 else { return [] }
        let respiro = 1.0
        let base = min(n <= 4 ? 5 : 4.2, (videoMaximo - respiro + fundido * Double(n - 1)) / Double(n))
        let ritmo = n <= 4 ? [1.0] : [1, 0.86, 0.94, 0.82]
        var r: [(inicio: Double, fin: Double)] = []
        for (k, d) in duraciones.enumerated() {
            let todo = max(0, d)
            let largo = min(todo, base * ritmo[k % ritmo.count] + (k == n - 1 ? respiro : 0))
            r.append((inicio: (todo - largo) / 2, fin: (todo + largo) / 2))
        }
        return r
    }

    /// La receta del video: Look y plantilla Editorial, fundidos, sin gancho, cada Moment con su corte. Mudo: no lleva voz.
    static func vestir(_ r: C.Rollo, titulo: C.Titulo) -> C.Rollo {
        var n = r
        n.look = .editorial
        n.fundido = fundido
        n.gancho.texto = ""
        n.titulo = titulo
        n.tomas = zip(r.tomas, cortes(r.tomas.map(\.duracion))).map { C.recortar($0, inicio: $1.inicio, fin: $1.fin) }
        return n
    }

    /// Lo que se le dice a la persona cuando no entraron todos; nil si entraron. `sinLeer`: escogidos cuyo archivo no se pudo leer.
    static func aviso(_ e: Eleccion, sinLeer: Int = 0) -> String? {
        let usados = e.ids.count - sinLeer
        guard usados < e.total else { return nil }
        var t = "Usé \(usados) de \(e.total) Moments"
        if e.ids.count < e.total - e.parecidos { t += ", repartidos por toda la salida" }
        t += "."
        if e.parecidos > 0 { t += e.parecidos == 1 ? " Uno quedó fuera por ser casi igual a otro." : " \(e.parecidos) quedaron fuera por ser casi iguales a otros." }
        if sinLeer > 0 { t += sinLeer == 1 ? " Uno no se pudo leer." : " \(sinLeer) no se pudieron leer." }
        return t
    }
}
