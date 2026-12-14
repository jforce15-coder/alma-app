import Foundation

/// Carpeta de archivos · Ordenar todo (Juan, 14-dic-2026: «Ordenar fotos y archivos no debe vivir solo en Ajustes… cada cierto
/// tiempo debería ordenar solo, o salir una notificación para que el usuario la toque y ordene»). Juan eligió B · Ordenar todo
/// en el banco «Carpeta de archivos › Ordenar»: en la Carpeta del inicio (Hub alma/inicio.html, #arch-panel) una sola tarjeta
/// con Fotos · Archivos · Correos, en ese orden, cada una con lo nuevo, su ritmo y un botón «Ordenar ahora»; abajo, los
/// Archivos en órbita como hoy. El botón abre el MISMO Ordenar el teléfono (OrdenarVista, C · Río): aquí no hay otro motor.
/// Esta es la lógica pura (sin PhotoKit, archivos ni notificaciones): el ritmo y cuándo toca, los textos de cada fuente y de
/// los avisos, lo que pide la página y cómo arranca la pantalla. OrdenarRitmo.swift lo lleva al iPhone. Pruebas:
/// Pruebas/Carpeta/main.swift (testflight.yml, «Probar Carpeta de archivos»).
/// Lo que sale de aquí hacia la página son números y textos armados aquí: ningún nombre de foto ni de archivo.
enum CarpetaReglas {

    // MARK: - El ritmo (vive en el iPhone, UserDefaults; no en una hoja del Hub)

    enum Ritmo: String, CaseIterable, Equatable {
        case dos = "2", tres = "3", semana = "7", avisa = "avisa"

        /// Cada cuántos días toca. «Solo avísame» avisa cada 3 días.
        var dias: Int {
            switch self {
            case .dos: return 2
            case .tres, .avisa: return 3
            case .semana: return 7
            }
        }

        /// Con ritmo, Alma ordena sola de noche (con el iPhone cargando); con «Solo avísame», nunca: solo avisa.
        var ordenaSola: Bool { self != .avisa }

        var nombre: String {
            switch self {
            case .dos: return "Cada 2 días"
            case .tres: return "Cada 3 días"
            case .semana: return "Cada semana"
            case .avisa: return "Solo avísame"
            }
        }

        /// La línea azul bajo «Ordenar todo».
        var linea: String {
            ordenaSola ? "Ordena sola \(nombre.lowercased()), de noche" : "Solo te avisa cada \(dias) días a las \(CarpetaReglas.horaTexto)"
        }
    }

    /// De fábrica (Juan, 14-dic-2026): Cada 3 días, con el aviso a las 9:00.
    static let deFabrica: Ritmo = .tres
    static func ritmo(_ s: String?) -> Ritmo { s.flatMap { Ritmo(rawValue: $0) } ?? deFabrica }

    /// La hora del aviso de respaldo (UNCalendarNotificationTrigger: lo único con hora fiable) y desde qué hora de la noche
    /// anterior puede ordenar sola (BGProcessingTask: iOS decide, solo con el iPhone cargando y sin usar).
    static let horaAviso = 9
    static let horaNoche = 22
    static var horaTexto: String { "\(horaAviso):00" }

    // Claves de UserDefaults (solo en este iPhone).
    static let claveRitmo = "ordenar_ritmo"
    static let claveUltimo = "ordenar_ultimo"
    static let claveUltimoFotos = "ordenar_ultimo_fotos"
    static let clavePospuesto = "ordenar_pospuesto"
    static let claveFotos = "ordenar_incluir_fotos"
    static let claveArchivos = "ordenar_incluir_archivos"

    // Identificadores: la tarea de noche (el mismo en project.yml, BGTaskSchedulerPermittedIdentifiers; hay un check), los
    // dos avisos y la categoría con sus botones Ordenar · Mañana.
    static let tareaNoche = "com.spacioam.alma.ordenar.noche"
    static let idAviso = "alma.ordenar.aviso"
    static let idAnoche = "alma.ordenar.anoche"
    static let categoria = "alma.ordenar"
    static let accionOrdenar = "alma.ordenar.ya"
    static let accionManana = "alma.ordenar.manana"

    /// El ritmo corre desde que se ordenó una vez o desde que Juan eligió uno: nadie recibe avisos de algo que nunca usó.
    static func activo(ultimo: Date?, elegido: Bool) -> Bool { ultimo != nil || elegido }

    /// El día que toca: `dias` después del último orden, a las 9:00.
    static func vence(ultimo: Date, ritmo: Ritmo) -> Date {
        let c = calendario
        let dia = c.date(byAdding: .day, value: ritmo.dias, to: c.startOfDay(for: ultimo)) ?? ultimo
        return a(horaAviso, de: dia)
    }

    /// Cuándo sale el aviso de respaldo: el día que toca a las 9:00; si ya pasó sin ordenar, el siguiente del mismo ritmo
    /// (nunca más de uno por vuelta); nunca ordenado, la próxima 9:00. «Mañana» (pospuesto) manda si todavía no llegó.
    static func proximoAviso(ultimo: Date?, ritmo: Ritmo, ahora: Date, pospuesto: Date? = nil) -> Date {
        if let p = pospuesto, p > ahora { return p }
        guard let u = ultimo else { return siguiente(horaAviso, desde: ahora) }
        var f = vence(ultimo: u, ritmo: ritmo)
        var vueltas = 0
        while f <= ahora && vueltas < 400 {
            f = calendario.date(byAdding: .day, value: ritmo.dias, to: f) ?? ahora.addingTimeInterval(86_400)
            vueltas += 1
        }
        return f
    }

    /// La noche antes de un aviso, a las 22:00: desde ahí iOS puede dejarla ordenar sola.
    static func noche(antesDe aviso: Date) -> Date {
        let c = calendario
        let ayer = c.date(byAdding: .day, value: -1, to: c.startOfDay(for: aviso)) ?? aviso
        return a(horaNoche, de: ayer)
    }

    /// Desde cuándo se le pide a iOS la tarea de noche: la noche antes del día que toca; si ya tocaba, desde ya.
    static func inicioNoche(ultimo: Date?, ritmo: Ritmo, ahora: Date) -> Date {
        guard let u = ultimo else { return max(ahora, noche(antesDe: siguiente(horaAviso, desde: ahora))) }
        return max(ahora, noche(antesDe: vence(ultimo: u, ritmo: ritmo)))
    }

    /// ¿Le toca ordenar sola ahora? Solo con ritmo (nunca con «Solo avísame») y desde la noche antes del día que toca.
    static func tocaOrdenarSola(ultimo: Date?, elegido: Bool, ritmo: Ritmo, ahora: Date) -> Bool {
        guard ritmo.ordenaSola, activo(ultimo: ultimo, elegido: elegido) else { return false }
        guard let u = ultimo else { return true }   // eligió el ritmo y nunca ordenó: la primera noche
        return ahora >= noche(antesDe: vence(ultimo: u, ritmo: ritmo))
    }

    /// «Mañana» en el aviso: mañana a las 9:00.
    static func manana(_ ahora: Date) -> Date {
        let c = calendario
        return a(horaAviso, de: c.date(byAdding: .day, value: 1, to: c.startOfDay(for: ahora)) ?? ahora)
    }

    /// La próxima vez que el reloj marca `hora` en punto.
    static func siguiente(_ hora: Int, desde ahora: Date) -> Date {
        let hoy = a(hora, de: ahora)
        if hoy > ahora { return hoy }
        return a(hora, de: calendario.date(byAdding: .day, value: 1, to: calendario.startOfDay(for: ahora)) ?? ahora)
    }

    private static func a(_ hora: Int, de dia: Date) -> Date {
        calendario.date(bySettingHour: hora, minute: 0, second: 0, of: dia) ?? dia
    }

    // MARK: - Lo que dice cada fuente en la tarjeta

    /// El permiso de Fotos, como lo pinta la página.
    enum Permiso: String { case si, limitado, no, sinPreguntar }

    /// «84 nuevas desde el lunes» · «Todo en orden» · «2 345 fotos, nunca ordenadas».
    static func textoFotos(nuevas n: Int, desde: Date?, hoy: Date, permiso: Permiso) -> String {
        switch permiso {
        case .no: return "Sin permiso: Ajustes › Alma › Fotos"
        case .sinPreguntar: return "Al ordenar, Alma te pide permiso"
        case .si, .limitado: break
        }
        var t: String
        if let d = desde {
            if n == 0 { t = "Todo en orden" }
            else { t = "\(miles(n)) \(n == 1 ? "nueva" : "nuevas") desde \(dia(d, hoy: hoy))" }
        } else {
            t = n == 0 ? "Sin fotos todavía" : "\(miles(n)) \(n == 1 ? "foto" : "fotos"), nunca ordenadas"
        }
        if permiso == .limitado { t += " (solo las que le diste)" }
        return t
    }

    /// «Descargas: 12 nuevos» · «Descargas: todo en orden» · sin carpeta, «Elige una carpeta».
    static func textoArchivos(nuevos n: Int, carpeta: String?) -> String {
        guard let c = carpeta, !c.isEmpty else { return "Elige una carpeta de Archivos" }
        if n == 0 { return "\(c): todo en orden" }
        return "\(c): \(miles(n)) \(n == 1 ? "nuevo" : "nuevos")"
    }

    /// «hoy» · «ayer» · «el lunes» (esta semana) · «el 3 de diciembre».
    static func dia(_ d: Date, hoy: Date) -> String {
        let c = calendario
        let dd = c.dateComponents([.day], from: c.startOfDay(for: d), to: c.startOfDay(for: hoy)).day ?? 0
        if dd <= 0 { return "hoy" }
        if dd == 1 { return "ayer" }
        if dd < 7 { return "el " + dias[(c.component(.weekday, from: d) + 6) % 7] }
        return "el \(c.component(.day, from: d)) de \(meses[c.component(.month, from: d) - 1])"
    }

    static let dias = ["domingo", "lunes", "martes", "miércoles", "jueves", "viernes", "sábado"]
    static let meses = ["enero", "febrero", "marzo", "abril", "mayo", "junio", "julio", "agosto", "septiembre", "octubre", "noviembre", "diciembre"]

    /// «2 345» (espacio fino que no se corta, como ActividadReglas.miles).
    static func miles(_ n: Int) -> String {
        let s = String(abs(n))
        var r = n < 0 ? "-" : ""
        for (i, ch) in s.enumerated() {
            if i > 0 && (s.count - i) % 3 == 0 { r.append("\u{00A0}") }
            r.append(ch)
        }
        return r
    }

    // MARK: - Los avisos

    struct Aviso: Equatable {
        var titulo: String
        var cuerpo: String
    }

    /// El aviso de respaldo (9:00 del día que toca). Se programa días antes, así que no promete un número que ya cambió.
    static func avisoRespaldo(ritmo: Ritmo) -> Aviso {
        if ritmo.ordenaSola {
            return Aviso(titulo: "Tengo fotos nuevas para ordenar",
                         cuerpo: "Anoche iOS no me dio tiempo. Toca Ordenar y lo hago en un minuto. Nunca borro nada.")
        }
        return Aviso(titulo: "Tengo fotos nuevas para ordenar",
                     cuerpo: "Toca Ordenar y las pongo en álbumes y carpetas. Nunca borro nada.")
    }

    /// El aviso de la mañana después de ordenar sola de noche.
    static func avisoAnoche(fotos: Int, archivos: Int, revisar: Int) -> Aviso {
        let f = fotos == 1 ? "1 foto" : "\(miles(fotos)) fotos"
        let a = archivos == 1 ? "1 archivo" : "\(miles(archivos)) archivos"
        let titulo: String
        if fotos > 0 && archivos > 0 { titulo = "Anoche ordené \(f) y \(a)" }
        else if fotos > 0 { titulo = "Anoche ordené \(f)" }
        else if archivos > 0 { titulo = "Anoche ordené \(a)" }
        else { titulo = "Anoche revisé tu teléfono: todo estaba en orden" }
        let cuerpo = revisar > 0 ? "\(miles(revisar)) en Para revisar. Nada se borró." : "Nada se borró."
        return Aviso(titulo: titulo, cuerpo: cuerpo)
    }

    /// Qué hace un toque en un aviso de Ordenar.
    enum Respuesta: Equatable { case nada, ordenar, manana, revisar }

    static func respuesta(id: String, accion: String) -> Respuesta {
        if accion == accionManana { return .manana }
        if accion == "com.apple.UNNotificationDismissActionIdentifier" { return .nada }
        if accion == accionOrdenar { return .ordenar }
        return id == idAnoche ? .revisar : .ordenar   // tocar el aviso: el de respaldo ordena; el de anoche abre Para revisar
    }

    // MARK: - Lo que pide la página (Puente, accion "ordenar")

    enum Pedido: Equatable {
        case abrir                                  // sin «que»: como siempre, abre Ordenar el teléfono (Ajustes › Tú)
        case estado                                 // la Carpeta pide cómo está cada fuente
        case todo(fotos: Bool, archivos: Bool)      // «Ordenar ahora»
        case fotos, archivos, carpeta, revisar
        case ritmo(Ritmo)
        case fuentes(fotos: Bool, archivos: Bool)   // los círculos de cada fuente (también los usa el orden de noche)
    }

    static func pedido(_ d: [String: Any]) -> Pedido {
        let si: (String) -> Bool = { k in (d[k] as? Bool) ?? ((d[k] as? NSNumber)?.boolValue ?? true) }
        switch d["que"] as? String ?? "" {
        case "estado": return .estado
        case "todo": return .todo(fotos: si("fotos"), archivos: si("archivos"))
        case "fotos": return .fotos
        case "archivos": return .archivos
        case "carpeta": return .carpeta
        case "revisar": return .revisar
        case "ritmo": return .ritmo(ritmo(d["ritmo"] as? String))
        case "fuentes": return .fuentes(fotos: si("fotos"), archivos: si("archivos"))
        default: return .abrir
        }
    }

    /// Cómo arranca Ordenar el teléfono cuando lo abre la Carpeta o un aviso.
    struct Arranque: Equatable {
        var pestana = 0                 // 0 Fotos · 1 Archivos
        var ordenarFotos = false
        var ordenarArchivos = false
        var elegirCarpeta = false
        var revisar = false
        /// Cada pedido es otro (dos «Ordenar ahora» seguidos no se confunden con uno).
        var vez = UUID()
    }

    static func arranque(_ p: Pedido, hayCarpeta: Bool) -> Arranque? {
        var a = Arranque()
        switch p {
        case .abrir, .estado, .ritmo, .fuentes:
            return nil
        case .todo(let f, let ar):
            a.pestana = f || !ar ? 0 : 1
            a.ordenarFotos = f
            a.ordenarArchivos = ar && hayCarpeta
            a.elegirCarpeta = ar && !hayCarpeta && !f   // con fotos, la carpeta se elige después (la fila lo dice)
        case .fotos:
            a.ordenarFotos = true
        case .archivos:
            a.pestana = 1
            a.ordenarArchivos = hayCarpeta
            a.elegirCarpeta = !hayCarpeta
        case .carpeta:
            a.pestana = 1
            a.elegirCarpeta = true
        case .revisar:
            a.revisar = true
        }
        return a
    }

    // MARK: - El estado que pinta la Carpeta

    struct Estado {
        var permiso: Permiso
        var fotosNuevas: Int
        var desde: Date?
        var revisar: Int
        var archivosNuevos: Int
        var carpeta: String?
        var ritmo: Ritmo
        var incluirFotos: Bool
        var incluirArchivos: Bool
        var trabajando: Bool
        var proximo: Date?
    }

    /// Lo que recibe la página (AlmaOrdenar.evento): números y textos de aquí; ningún nombre de foto ni de archivo.
    static func paraPagina(_ e: Estado, hoy: Date) -> [String: Any] {
        var r: [String: Any] = [
            "tipo": "estado",
            "fotos": ["nuevas": e.fotosNuevas, "texto": textoFotos(nuevas: e.fotosNuevas, desde: e.desde, hoy: hoy, permiso: e.permiso),
                      "permiso": e.permiso.rawValue, "incluir": e.incluirFotos] as [String: Any],
            "archivos": ["nuevos": e.archivosNuevos, "texto": textoArchivos(nuevos: e.archivosNuevos, carpeta: e.carpeta),
                         "carpeta": e.carpeta != nil, "incluir": e.incluirArchivos] as [String: Any],
            "revisar": e.revisar,
            "ritmo": e.ritmo.rawValue,
            "ritmoTexto": e.ritmo.linea,
            "ritmos": Ritmo.allCases.map { ["k": $0.rawValue, "t": $0.nombre] },
            "trabajando": e.trabajando,
        ]
        if let p = e.proximo { r["proximo"] = proximoTexto(p, hoy: hoy) }
        return r
    }

    /// «Próximo: mañana a las 9:00» · «el jueves a las 9:00».
    static func proximoTexto(_ p: Date, hoy: Date) -> String {
        let c = calendario
        let dd = c.dateComponents([.day], from: c.startOfDay(for: hoy), to: c.startOfDay(for: p)).day ?? 0
        let cuando: String
        if dd <= 0 { cuando = "hoy" }
        else if dd == 1 { cuando = "mañana" }
        else if dd < 7 { cuando = "el " + dias[(c.component(.weekday, from: p) + 6) % 7] }
        else { cuando = "el \(c.component(.day, from: p)) de \(meses[c.component(.month, from: p) - 1])" }
        return "Próximo aviso: \(cuando) a las \(c.component(.hour, from: p)):00"
    }

    // MARK: - Piezas

    static var calendario: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone.current
        return c
    }()
}
