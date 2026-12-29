import Foundation

/// Actividades en vivo de Alma (Juan, 14-dic-2026: «Alma tiene que tener por defecto activado Live Activities para dar
/// mensajes cuando Alma está cerrado a través del Island Bar […] tiene que tener movimiento […] animarse con Los 4, con un
/// aviso o un pedido»). Hub specs «Isla › Avisos del día», rebanada T2. Con la app cerrada, la isla del iPhone (y la
/// pantalla bloqueada) solo muestra Actividades en vivo: aquí se decide qué dice cada una, cómo se ve en pastilla (ícono a
/// la izquierda, dato a la derecha), cuándo avisa con alerta, cuándo vence y cuándo se quita. Lógica pura, sin iOS: la usan
/// la app (IslaActividades.swift, la única que empieza, cambia y termina una) y la extensión de la isla (IslaAlma), y se
/// prueba sola (Pruebas/Actividad).
///
/// Lo que Apple no deja (y por eso no está aquí):
///   · Una sugerencia («¿Pongo música?») nunca es Actividad en vivo: es para algo que está pasando (HIG Live Activities,
///     «Don't use a Live Activity to display ads or promotions»; App Review 4.5.3).
///   · No corren bucles propios: se animan cuando cambia su contenido (máximo 2 s por animación) y con los relojes del
///     sistema (cuenta atrás y tiempo que sube), que sí avanzan solos.
///   · La app solo puede empezar una en primer plano; con la app cerrada, la empieza un push (push-to-start, T3).
///   · Duran como mucho 8 h en la isla (12 h en la pantalla bloqueada) y todo su contenido cabe en 4 KB.
enum ActividadReglas {

    enum Tipo: String, Codable, CaseIterable {
        /// Un encargo de Los 4 en curso: paso, avance y «Te toca a ti» con alerta.
        case encargo
        /// La limpieza de un apartamento en curso (la manda el Hub): paso n de m.
        case limpieza
        /// El Moment del día: la cuenta atrás de 5:00.
        case moment
        /// Música que suena desde Alma (Música del Tablero, nunca la de Spotify: esa tiene su propio control del sistema).
        case musica
        /// Jam Studio En vivo · Grabando, con participantes.
        case jam
        /// Una llamada con Alma abierta.
        case llamada
        /// Alma en segundo plano (Juan, 16-dic-2026): a la izquierda Alma viva, a la derecha Los 4 (en fila descansando, en
        /// círculo girando cuando trabajan). Lo decide IslaFondoReglas; la pone solo la app.
        case fondo
        /// Los pedidos fijados en la Isla (Progreso de cada pedido, Hub Decisión 100): la etapa del que toca, con el mini
        /// universo del de Los 4 que la hace; si hay varios, rotan. La pone solo la app (ProgresoReglas.actividad).
        case progreso
        /// Alma usa el iPhone por ti (Alma Control, Alma/MandoEnAlma.swift): cada paso, quién lo hace y el botón de parar. La
        /// pone solo la app.
        case mando
        /// Alma está escuchando en el modo conferencia o tomando notas de una reunión (NotasReunionReglas): nace y muere con la
        /// escucha, con «Terminar» a la mano. La pone solo la app (Conferencia).
        case notas

        /// Las que puede poner una página del Hub. El encargo y la llamada los pone solo la app (los sabe ella).
        var dePagina: Bool { [.limpieza, .moment, .musica, .jam].contains(self) }
    }

    /// Un punto de Los 4 en la barra (su color y si tiene el encargo abierto).
    struct Punto: Codable, Hashable {
        var color: UInt32
        var on: Bool
    }

    /// Lo que cambia (el ContentState de la Actividad). Corto: todo cabe muy por debajo de 4 KB (lo revisa la prueba).
    struct Estado: Codable, Hashable {
        /// Arriba: quién o qué («Navegador», «Tu Moment», «Jam Studio», «Limpieza»).
        var titulo: String
        /// Una sola línea: lo que pasa ahora.
        var linea: String
        /// El color de acento (el del agente, el coral de Alma…), 0xRRGGBB.
        var color: UInt32
        /// Pasos hechos y total (0 = sin total conocido).
        var hechos: Int = 0
        var total: Int = 0
        /// Cuenta atrás hasta aquí (Moment).
        var fin: Date? = nil
        /// Reloj que sube desde aquí (llamada, grabando).
        var desde: Date? = nil
        /// Las barras del ecualizador (0…1), como mucho `barrasMax`.
        var niveles: [Double] = []
        /// El giro del disco holográfico (grados): cambia en cada actualización y la isla lo anima.
        var giro: Double = 0
        /// Uno de Los 4 necesita a Juan.
        var teToca: Bool = false
        /// Los 4 (sus colores y quién trabaja).
        var puntos: [Punto] = []
        /// Cuántos hay en la Jam.
        var gente: Int = 0
        /// Terminó (se queda un rato con su resumen).
        var listo: Bool = false
        /// A dónde lleva un toque: alma://isla?…
        var enlace: String = ""
        /// Solo la de Alma en segundo plano: el aro de Alma, Los 4 y su forma (IslaFondoReglas.Fondo). nil en las demás.
        var fondo: IslaFondoReglas.Fondo? = nil
        /// Solo la de los pedidos fijados (ProgresoReglas.Isla). nil en las demás.
        var progreso: ProgresoReglas.Isla? = nil
        /// Un mensaje de Alma que llegó con la app fuera de la vista (Hub Decisión 103, AvisoFormaReglas): mientras esté, la
        /// isla lo muestra como el banner B (el mensaje a un lado, Alma viva del otro). nil casi siempre.
        var aviso: Aviso? = nil
        /// Solo las notas de una reunión que pidieron hablando: lleva «Seguir tomando notas» (sin ese toque se apagan solas).
        var seguir: Bool = false
    }

    /// El aviso en la isla (AvisoFormaReglas.aviso lo arma; IslaActividades lo pone en la Actividad viva).
    struct Aviso: Codable, Hashable {
        /// «Decisión» o «Alma».
        var de: String
        var titulo: String
        var linea: String
        var decide: Bool
        /// Es de un trámite de Los 4: salen en la isla, con el que lo lleva (rol 0…3) resaltado.
        var los4: Bool
        var rol: Int?
        /// En no molestar (reunión, llamada, conferencia): solo el número.
        var pildora: Bool
        /// Está entrando: la forma chica dice su palabra. Después (entraHasta) vuelven Los 4 con el número de pendientes.
        var entra: Bool
        var entraHasta: Date
        /// Se lee solo con el iPhone desbloqueado (Hub Decisión 150): la pantalla bloqueada no dice de qué es.
        var reservado: Bool = false
        var cuantos: Int
        /// Hasta cuándo se queda.
        var hasta: Date
        /// La página que abre ESE mensaje (/alma/inicio.html?ver=noti:…), o "".
        var ruta: String
    }

    /// El coral de Alma (Color.almaCoral): «Te toca a ti» y la llamada.
    static let coral: UInt32 = 0xE9826A
    static let barrasMax = 12
    static let lineaMax = 60
    static let tituloMax = 28
    /// Apple: lo estático y lo que cambia, juntos, no pasan de 4 KB.
    static let bytesMax = 4096

    // MARK: - La pastilla (ícono a la izquierda, dato a la derecha)

    /// El dato de la derecha de la pastilla compacta.
    enum Dato: Equatable {
        /// La barra de avance (o «Te toca»).
        case progreso
        /// El ecualizador de barras de colores.
        case ecualizador
        /// La cuenta atrás del sistema (avanza sola).
        case cuenta
        /// El reloj que sube del sistema (avanza solo).
        case reloj
        /// Los 4 (en fila o en círculo girando: IslaFondoReglas).
        case los4
        /// La línea de 7 puntos del pedido fijado (ProgresoReglas.puntos).
        case etapas
    }

    static func dato(_ t: Tipo) -> Dato {
        switch t {
        case .encargo, .limpieza, .mando: return .progreso
        case .musica, .jam: return .ecualizador
        case .moment: return .cuenta
        case .llamada, .notas: return .reloj
        case .fondo: return .los4
        case .progreso: return .etapas
        }
    }

    /// El ícono de la izquierda: «roca» (la roca de Alma con sus ojos Λ), «almaViva» (la misma roca con su aro que da la
    /// vuelta y respira: IslaFondoReglas), «disco» (el disco holográfico) o un SF Symbol.
    static func icono(_ t: Tipo) -> String {
        switch t {
        case .encargo, .llamada, .mando: return "roca"
        case .fondo: return "almaViva"
        case .musica: return "disco"
        case .jam: return "record.circle"
        case .moment: return "camera.aperture"
        case .limpieza: return "bubbles.and.sparkles"
        case .progreso: return "los4uno"
        case .notas: return "mic.fill"
        }
    }

    // MARK: - El avance (de la salida a la meta)

    /// 0…1. Con total, hechos / total. Sin total, se acerca a la meta sin llegar (cada paso avanza un poco menos) hasta que
    /// termina. Nunca sale de 0…1.
    static func avance(hechos: Int, total: Int, listo: Bool) -> Double {
        if listo { return 1 }
        let h = Double(max(0, hechos))
        if total > 0 { return min(1, h / Double(total)) }
        return min(0.92, 1 - 1 / (1 + h * 0.35))
    }

    /// Lo más que una página del Hub puede contar como pasos (dePagina). Con un total mayor ya no son pasos sino cosas
    /// (las fotos de Ordenar el teléfono): la isla dice «2 473 de 8 300», sin «Paso».
    static let pasosMax = 999

    /// «Paso 3 de 5», «Paso 3», «Empezando» o «Listo». Con más de `pasosMax`, «2 473 de 8 300».
    static func textoPaso(hechos: Int, total: Int, listo: Bool) -> String {
        if listo { return "Listo" }
        if total > pasosMax { return "\(miles(min(max(0, hechos), total))) de \(miles(total))" }
        if hechos <= 0 { return "Empezando" }
        return total > 0 ? "Paso \(min(hechos, total)) de \(total)" : "Paso \(hechos)"
    }

    /// «8 300», «2 473», «412»: miles con espacio duro (no se parte en dos líneas). Sin NumberFormatter: igual en todo idioma.
    static func miles(_ n: Int) -> String {
        let s = String(abs(n))
        var r = ""
        for (i, c) in s.enumerated() {
            if i > 0 && (s.count - i) % 3 == 0 { r.append("\u{00A0}") }
            r.append(c)
        }
        return (n < 0 ? "-" : "") + r
    }

    // MARK: - Ordenar el teléfono (la limpieza de fotos con Los 4)

    /// Ordenar el teléfono (OrdenarFotos, Juan eligió C · Río el 14-dic-2026): la Actividad de limpieza mientras Alma ordena
    /// las fotos. Arriba «Los 4», abajo «Ordenando tus fotos · 2 473 de 8 300» (o «En pausa · …»), la barra con su avance,
    /// los puntos de Los 4 trabajando y el toque abre la pantalla (alma://ordenar). Al terminar, «Listo · 8 300 en su lugar».
    static func ordenar(hechos: Int, total: Int, pausado: Bool = false, listo: Bool = false, colores: [UInt32]) -> Estado {
        let t = max(0, total), h = listo ? t : min(max(0, hechos), t)
        let cuenta = "\(miles(h)) de \(miles(t))"
        let linea = listo ? "Listo · \(miles(t)) en su lugar" : (pausado ? "En pausa · " : "Ordenando tus fotos · ") + cuenta
        return Estado(titulo: "Los 4", linea: linea, color: coral, hechos: h, total: t,
                      puntos: colores.prefix(4).map { Punto(color: $0, on: !listo && !pausado) }, listo: listo,
                      enlace: enlaceOrdenar)
    }

    /// El toque en la Actividad de Ordenar abre su pantalla (AlmaApp.onOpenURL, OrdenarReglas.esPantalla).
    static let enlaceOrdenar = "alma://ordenar"

    // MARK: - Alma usa el iPhone por ti (Alma Control)

    /// Como Los 4 cuando navegan: arriba quién (Navegador), abajo el paso («Abro Reloj»), y su punto encendido. Si espera el
    /// sí, «Te toca a ti» con su alerta y sin decir de qué es (la pantalla bloqueada la ve cualquiera). El toque vuelve a
    /// Alma, y volver la detiene.
    static func mando(paso: String, hechos: Int, espera: Bool, quien: String, color: UInt32, puntos: [Punto]) -> Estado {
        if espera {
            return Estado(titulo: "Te toca a ti", linea: "Toca para ver qué va a hacer", color: coral, hechos: max(0, hechos),
                          teToca: true, puntos: puntos, enlace: enlaceMando)
        }
        let p = limpio(paso)
        return Estado(titulo: limpio(quien, max: tituloMax), linea: p.isEmpty ? "Usando tu iPhone" : p, color: color,
                      hechos: max(0, hechos), puntos: puntos, enlace: enlaceMando)
    }

    /// El toque abre la pantalla de la función (AlmaApp.onOpenURL).
    static let enlaceMando = "alma://control"

    // MARK: - Lo que se lee (sin datos privados en la pantalla bloqueada)

    /// Una línea limpia: sin saltos ni espacios dobles, sin correos ni números largos (códigos, teléfonos, tarjetas), y
    /// cortada a `max` con «…». La pantalla bloqueada la ve cualquiera.
    static func limpio(_ s: String, max: Int = lineaMax) -> String {
        var t = s.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
        t = t.replacingOccurrences(of: "[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\\.[A-Za-z]{2,}", with: "…", options: .regularExpression)
        t = t.replacingOccurrences(of: "\\+?\\d[\\d \\-]{3,}\\d", with: "…", options: .regularExpression)
        t = t.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.count > max { t = String(t.prefix(Swift.max(1, max - 1))).trimmingCharacters(in: .whitespaces) + "…" }
        return t
    }

    // MARK: - Los 4

    /// Lo que la app sabe de cada uno de Los 4 (SesionesAgentes y TeToca).
    struct Agente: Equatable {
        var rol: String
        var nombre: String
        var color: UInt32
        /// Tiene un encargo abierto (trabajando, durmiendo, trabado o un paso corriendo).
        var activo: Bool
        var trabajando: Bool = false
        var paso: String = ""
    }

    /// Un encargo que sigue abierto aunque Los 4 queden quietos entre paso y paso: termina tras 3 min sin nadie activo
    /// (como SesionesReglas.pasoReciente).
    static let quietoTermina: TimeInterval = 180

    /// La Actividad del encargo, o nil si no hay nada que mostrar. «Te toca» manda (la frase de TeTocaReglas); si no, el que
    /// trabaja (el primero de Los 4 en su orden); si no, el primero que tiene el encargo abierto.
    static func encargo(_ l: [Agente], teToca: (rol: String, frase: String)?, hechos: Int) -> Estado? {
        let puntos = l.map { Punto(color: $0.color, on: $0.activo || $0.rol == teToca?.rol) }
        if let tt = teToca, let a = l.first(where: { $0.rol == tt.rol }) {
            return Estado(titulo: "Te toca a ti", linea: limpio(tt.frase), color: coral, hechos: hechos, teToca: true,
                          puntos: puntos, enlace: enlace(tipo: .encargo, rol: a.rol, teToca: true))
        }
        guard let a = l.first(where: { $0.activo && $0.trabajando }) ?? l.first(where: { $0.activo }) else { return nil }
        let paso = limpio(a.paso)
        return Estado(titulo: limpio(a.nombre, max: tituloMax), linea: paso.isEmpty ? "Trabajando en tu encargo" : paso, color: a.color,
                      hechos: hechos, puntos: puntos, enlace: enlace(tipo: .encargo, rol: a.rol))
    }

    /// El resumen al terminar: se queda 15 min (quedaTrasTerminar) y luego se va.
    static func terminado(_ e: Estado, resumen: String? = nil) -> Estado {
        var x = e
        x.listo = true; x.teToca = false
        x.titulo = "Los 4 terminaron"
        let r = limpio(resumen ?? "")
        x.linea = r.isEmpty ? "Toca para ver lo que hicieron" : r
        x.puntos = x.puntos.map { Punto(color: $0.color, on: false) }
        return x
    }

    /// ¿Termina el encargo? Solo tras `quietoTermina` sin nadie activo (entre paso y paso no se corta).
    static func encargoTermina(quietoDesde: Date?, ahora: Date) -> Bool {
        guard let q = quietoDesde else { return false }
        return ahora.timeIntervalSince(q) >= quietoTermina
    }

    // MARK: - Alertas («Te toca a ti»)

    /// Alerta (enciende la pantalla, suena y abre la isla) solo cuando aparece «Te toca a ti» con la app fuera de la vista.
    /// Nada más alerta: Apple pide alertar solo lo esencial (HIG: «Alert people only for essential updates»).
    static func alerta(antes: Estado?, ahora: Estado, appActiva: Bool) -> Bool {
        guard ahora.teToca, !appActiva else { return false }
        return !(antes?.teToca ?? false)
    }

    /// Al irse la app al fondo con «Te toca» a la vista: una alerta de la Actividad en vez de la notificación (Juan,
    /// 13-dic-2026: con la app en segundo plano, Te toca avisa). Nunca las dos para lo mismo (HIG: «don't use push
    /// notifications alongside Live Activities for the same updates»).
    static func alertaAlFondo(_ e: Estado?) -> Bool { e?.teToca == true && e?.listo == false }

    /// ¿La notificación local de «Te toca» también? Solo si no hay Actividad del encargo viva que lo diga con su alerta
    /// (apagadas en Ajustes, quitada por Juan o no se pudo empezar): entonces, la notificación de siempre.
    static func notificarTambien(actividadViva: Bool) -> Bool { !actividadViva }

    // MARK: - Cuánto dura, cuánto se queda y qué va primero

    /// Cuándo se ve como vieja si la app no la vuelve a tocar (staleDate).
    static func vence(_ t: Tipo, ahora: Date, fin: Date?) -> Date? {
        switch t {
        case .encargo: return ahora.addingTimeInterval(20 * 60)
        case .limpieza: return ahora.addingTimeInterval(60 * 60)
        // Con la app cerrada la pone al día la tarea de fondo (ProgresoReglas.fondoCada); sin ella, se ve vieja a los 40 min.
        case .progreso: return ahora.addingTimeInterval(40 * 60)
        case .moment: return fin ?? ahora.addingTimeInterval(5 * 60)
        case .musica: return ahora.addingTimeInterval(10 * 60)
        case .jam: return ahora.addingTimeInterval(15 * 60)
        case .llamada: return nil
        // Sin la app que la cambie se ve vieja enseguida (la app la quita al soltar el audio o al volver).
        case .fondo: return ahora.addingTimeInterval(2 * 60)
        // Trabaja 5 minutos como mucho (MandoReglas.minutos).
        case .mando: return ahora.addingTimeInterval(6 * 60)
        // La app la vuelve a mandar cada minuto mientras escucha: si la app se cerró, la tarjeta lo dice (alVer).
        case .notas: return ahora.addingTimeInterval(150)
        }
    }

    /// Cuánto se queda en la pantalla bloqueada después de terminar (0 = se va enseguida).
    static func quedaTrasTerminar(_ t: Tipo) -> TimeInterval {
        switch t {
        case .encargo, .limpieza: return 15 * 60
        case .jam: return 5 * 60
        case .moment, .musica, .llamada, .fondo, .progreso, .mando, .notas: return 0
        }
    }

    /// Cuál va primero cuando hay varias (relevanceScore): lo que necesita a Juan, luego lo que tiene reloj. Alma en segundo
    /// plano va antes que la llamada y el encargo (Juan quiere ver a Alma viva y a Los 4 en la isla; la tarjeta del encargo
    /// sigue en la pantalla bloqueada), pero «Te toca» y la cuenta del Moment le ganan.
    static func relevancia(_ t: Tipo, teToca: Bool) -> Double {
        if teToca { return 100 }
        switch t {
        // Alma tiene el teléfono en las manos: su Parar solo cede ante «Te toca» y el micrófono abierto.
        case .mando: return 94
        // El micrófono abierto se ve siempre: solo «Te toca» le gana.
        case .notas: return 95
        case .moment: return 90
        case .fondo: return 85
        case .llamada: return 80
        case .encargo: return 60
        case .jam: return 50
        case .limpieza: return 40
        case .progreso: return 55
        case .musica: return 30
        }
    }

    /// Como mucho 3 de Alma a la vez (una por tipo). Con una nueva y ya 3: se quita la menos importante, o no se empieza la
    /// nueva si es la menos importante. Devuelve la que sobra (o nil si cabe).
    static let maxActivas = 3
    static func sobra(activas: [Tipo], nueva: Tipo) -> Tipo? {
        let otras = activas.filter { $0 != nueva }
        guard otras.count >= maxActivas else { return nil }
        let menos = (otras + [nueva]).min { relevancia($0, teToca: false) < relevancia($1, teToca: false) }
        return menos
    }

    /// Cada cuánto, como mucho, se manda un cambio que es solo movimiento (barras, disco). Lo que cambia el sentido (otra
    /// línea, otro paso, Te toca, terminó) va enseguida. iOS limita las actualizaciones seguidas.
    static func cadaCuanto(_ t: Tipo) -> TimeInterval {
        switch t {
        case .musica, .jam: return 4
        case .fondo: return IslaFondoReglas.cadaGiro - 0.5
        default: return 2
        }
    }

    static func actualizar(antes: Estado?, ahora: Estado, tipo: Tipo, ultima: Date?, reloj: Date) -> Bool {
        guard let a = antes else { return true }
        if a == ahora {   // las notas laten cada minuto para no verse viejas mientras escuchan
            return tipo == .notas && (ultima.map { reloj.timeIntervalSince($0) >= notasLate } ?? true)
        }
        var x = ahora; x.niveles = a.niveles; x.giro = a.giro
        if x != a { return true }   // cambió el sentido
        guard let u = ultima else { return true }
        return reloj.timeIntervalSince(u) >= cadaCuanto(tipo)
    }

    // MARK: - Alma escuchando (el modo conferencia y las notas de una reunión)

    static let notasLate: TimeInterval = 60
    static func notas(titulo: String, linea: String, desde: Date, seguir: Bool) -> Estado {
        Estado(titulo: limpio(titulo, max: tituloMax), linea: limpio(linea), color: coral, desde: desde,
               enlace: enlace(tipo: .notas), seguir: seguir)
    }
    /// Lo que se ve: si la app dejó de latir (se cerró), la tarjeta ya no dice que escucha ni ofrece botones.
    static func alVer(_ t: Tipo, _ e: Estado, vieja: Bool) -> Estado {
        guard t == .notas, vieja else { return e }
        return Estado(titulo: "Alma dejó de escuchar", linea: "Abre Alma para tomar notas otra vez", color: e.color, listo: true, enlace: e.enlace)
    }

    // MARK: - Movimiento (cambia en cada actualización; la isla lo anima)

    /// Las barras del ecualizador: siempre las mismas para la misma semilla (cada actualización trae otra), entre 0,2 y 1,
    /// por el nivel (0…1), con 3 decimales.
    static func ecualizador(semilla: Int, nivel: Double = 1, barras: Int = 7) -> [Double] {
        let n = min(barrasMax, max(1, barras))
        let v = nivel.isFinite ? min(1, max(0, nivel)) : 0
        var x = UInt64(bitPattern: Int64(semilla)) &* 6364136223846793005 &+ 1442695040888963407
        return (0..<n).map { _ in
            x = x &* 6364136223846793005 &+ 1442695040888963407
            let r = Double((x >> 33) % 1000) / 1000
            return ((0.2 + 0.8 * r * (0.35 + 0.65 * v)) * 1000).rounded() / 1000   // 3 decimales: corto y va y vuelve igual
        }
    }

    /// El giro del disco holográfico (grados, 0…360): avanza un trecho en cada actualización.
    static func giro(semilla: Int) -> Double { Double((abs(semilla % 1000) * 47) % 360) }

    /// La música de Alma sí; la de Spotify o Apple Music ya tiene su control del sistema en la isla (no se duplica).
    static func musicaPropia(fuente: String) -> Bool {
        !["spotify", "apple", "applemusic", "sistema"].contains(fuente.lowercased())
    }

    // MARK: - Relojes del sistema (nunca un rango al revés)

    /// El rango de una cuenta atrás que no se rompe aunque ya haya pasado la hora.
    static func rango(desde: Date, hasta: Date) -> ClosedRange<Date> { desde...max(desde, hasta) }

    // MARK: - Lo que manda una página del Hub

    /// { tipo, titulo, linea, hechos, total, fin (ms), segundos, desde (ms), nivel, semilla, gente, fuente, pagina }.
    /// Solo los tipos de página; la hora de fin entre ahora y 8 h; la página, una ruta del Hub (/alma/…). nil si no sirve.
    static func dePagina(_ d: [String: Any], ahora: Date) -> (Tipo, Estado)? {
        guard let t = Tipo(rawValue: d["tipo"] as? String ?? ""), t.dePagina else { return nil }
        if t == .musica, !musicaPropia(fuente: d["fuente"] as? String ?? "") { return nil }
        func num(_ k: String) -> Double? { (d[k] as? NSNumber)?.doubleValue ?? Double(d[k] as? String ?? "") }
        /// Un entero de la página que nunca tumba la app (NaN, infinito o 1e300 no se convierten a Int).
        func entero(_ k: String) -> Int? {
            guard let v = num(k), v.isFinite else { return nil }
            return Int(min(1e9, max(-1e9, v)))
        }
        func fecha(_ k: String) -> Date? {
            guard let ms = num(k), ms.isFinite, ms > 0 else { return nil }
            let f = Date(timeIntervalSince1970: ms / 1000)
            return abs(f.timeIntervalSince(ahora)) <= 8 * 3600 ? f : nil
        }
        let titulos: [Tipo: String] = [.limpieza: "Limpieza", .moment: "Tu Moment", .musica: "Música", .jam: "Jam Studio"]
        let lineas: [Tipo: String] = [.limpieza: "En curso", .moment: "Tienes 5 minutos", .musica: "Sonando con Alma", .jam: "● En vivo · Grabando"]
        let colores: [Tipo: UInt32] = [.limpieza: 0x7FD1C7, .moment: 0xF5C451, .musica: coral, .jam: 0xFF5A5F]
        let semilla = entero("semilla") ?? Int(ahora.timeIntervalSince1970)
        var e = Estado(titulo: limpio(d["titulo"] as? String ?? "", max: tituloMax), linea: limpio(d["linea"] as? String ?? ""),
                       color: colores[t] ?? coral)
        if e.titulo.isEmpty { e.titulo = titulos[t] ?? "Alma" }
        if e.linea.isEmpty { e.linea = lineas[t] ?? "" }
        e.hechos = max(0, entero("hechos") ?? 0)
        e.total = max(0, min(pasosMax, entero("total") ?? 0))
        if e.total > 0 { e.hechos = min(e.hechos, e.total) }
        e.gente = max(0, min(99, entero("gente") ?? 0))
        e.desde = fecha("desde")
        if t == .moment {
            let s = num("segundos").flatMap { $0.isFinite ? min(8 * 3600, max(0, $0)) : nil }
            e.fin = fecha("fin") ?? ahora.addingTimeInterval(s ?? 300)
        }
        if t == .musica || t == .jam {
            e.niveles = ecualizador(semilla: semilla, nivel: num("nivel") ?? 1)
            e.giro = giro(semilla: semilla)
            if t == .jam, e.desde == nil { e.desde = ahora }
        }
        e.enlace = enlace(tipo: t, pagina: d["pagina"] as? String ?? "")
        return (t, e)
    }

    /// Una página vuelve a mandar la misma Actividad sin su hora: se queda el reloj que ya corría (la grabación de la Jam no
    /// vuelve a 0:00, la cuenta del Moment no vuelve a 5:00).
    static func conservar(_ nuevo: Estado, antes: Estado?, trajoDesde: Bool, trajoFin: Bool) -> Estado {
        guard let a = antes, !a.listo else { return nuevo }
        var e = nuevo
        if !trajoDesde, let d = a.desde, e.desde != nil { e.desde = d }
        if !trajoFin, let f = a.fin, e.fin != nil { e.fin = f }
        return e
    }

    // MARK: - El toque (alma://isla?…)

    enum Destino: Equatable {
        /// La pestaña del agente que necesita a Juan (TeToca).
        case teToca(String)
        /// La pantalla de Los 4.
        case sesiones
        /// Una página del Hub (ruta /alma/…).
        case pagina(String)
        /// Solo abrir la app (la llamada ya está a la vista).
        case app
    }

    /// Una ruta del Hub que se puede abrir: empieza con /alma/ y no sale de ahí.
    static func rutaHub(_ p: String) -> String? {
        let r = p.trimmingCharacters(in: .whitespaces)
        guard r.hasPrefix("/alma/"), !r.contains(".."), !r.contains("//"), !r.contains("\\"), r.count <= 200,
              r.range(of: "^[A-Za-z0-9/._?=&%:-]+$", options: .regularExpression) != nil else { return nil }
        return r
    }

    static func enlace(tipo: Tipo, rol: String = "", teToca: Bool = false, pagina: String = "") -> String {
        var c = URLComponents()
        c.scheme = "alma"; c.host = "isla"
        var q = [URLQueryItem(name: "tipo", value: tipo.rawValue)]
        if !rol.isEmpty { q.append(URLQueryItem(name: "rol", value: rol)) }
        if teToca { q.append(URLQueryItem(name: "toca", value: "1")) }
        if let p = rutaHub(pagina) { q.append(URLQueryItem(name: "p", value: p)) }
        c.queryItems = q
        return c.string ?? "alma://isla"
    }

    static func esIsla(_ u: URL) -> Bool { u.scheme?.lowercased() == "alma" && u.host?.lowercased() == "isla" }

    static func destino(_ u: URL) -> Destino {
        guard esIsla(u) else { return .app }
        let q = URLComponents(url: u, resolvingAgainstBaseURL: false)?.queryItems ?? []
        func v(_ k: String) -> String { q.first { $0.name == k }?.value ?? "" }
        let t = Tipo(rawValue: v("tipo"))
        if t == .encargo {
            let rol = v("rol")
            if v("toca") == "1", rol.range(of: "^[a-z]{3,20}$", options: .regularExpression) != nil { return .teToca(rol) }
            return .sesiones
        }
        if let p = rutaHub(v("p")) { return .pagina(p) }
        return .app
    }

    // MARK: - Ajustes

    /// Lo que dice Ajustes de Alma si el interruptor «Actividades en vivo» de la app está apagado en Ajustes del iPhone (la
    /// app no lo puede encender: solo la persona).
    static func avisoAjustes(habilitadas: Bool) -> String? {
        habilitadas ? nil : "Las Actividades en vivo de Alma están apagadas. Sin ellas, la isla no muestra a Alma con la app cerrada. Enciéndelas en Ajustes del iPhone › Alma › Actividades en vivo."
    }

    /// El tamaño de lo que va a la isla (Apple: 4 KB como mucho, junto con lo estático).
    static func bytes(_ e: Estado, tipo: Tipo) -> Int {
        ((try? JSONEncoder().encode(e))?.count ?? bytesMax) + tipo.rawValue.utf8.count + 16
    }
}

// MARK: - Leer lo que dejó otra versión (24-dic-2026)

/// iOS guarda el estado de una Actividad viva y, al abrir la app ya actualizada, se lo da a la versión nueva. Con el lector que
/// arma Swift, un campo nuevo que falta hace fallar la lectura al arrancar. Aquí ningún campo es obligatorio: lo que falta o
/// cambió de forma toma su valor de siempre. Un campo nuevo se agrega también aquí (lo revisa Pruebas/Actividad).
extension ActividadReglas.Estado {
    init(from decoder: Decoder) throws {
        self.init(titulo: "Alma", linea: "", color: ActividadReglas.coral)
        guard let c = try? decoder.container(keyedBy: CodingKeys.self) else { return }
        titulo = (try? c.decode(String.self, forKey: .titulo)) ?? titulo
        linea = (try? c.decode(String.self, forKey: .linea)) ?? linea
        color = (try? c.decode(UInt32.self, forKey: .color)) ?? color
        hechos = (try? c.decode(Int.self, forKey: .hechos)) ?? hechos
        total = (try? c.decode(Int.self, forKey: .total)) ?? total
        fin = try? c.decode(Date.self, forKey: .fin)
        desde = try? c.decode(Date.self, forKey: .desde)
        niveles = (try? c.decode([Double].self, forKey: .niveles)) ?? niveles
        giro = (try? c.decode(Double.self, forKey: .giro)) ?? giro
        teToca = (try? c.decode(Bool.self, forKey: .teToca)) ?? teToca
        puntos = (try? c.decode([ActividadReglas.Punto].self, forKey: .puntos)) ?? puntos
        gente = (try? c.decode(Int.self, forKey: .gente)) ?? gente
        listo = (try? c.decode(Bool.self, forKey: .listo)) ?? listo
        enlace = (try? c.decode(String.self, forKey: .enlace)) ?? enlace
        fondo = try? c.decode(IslaFondoReglas.Fondo.self, forKey: .fondo)
        progreso = try? c.decode(ProgresoReglas.Isla.self, forKey: .progreso)
        aviso = try? c.decode(ActividadReglas.Aviso.self, forKey: .aviso)
        seguir = (try? c.decode(Bool.self, forKey: .seguir)) ?? seguir
    }
}

extension ActividadReglas.Aviso {
    /// Un aviso de otra versión: ya entró (no vuelve a salir con su palabra) y, sin su hora de irse, se va ya. Si no se sabe si
    /// es reservado, la pantalla bloqueada no dice de qué es.
    init(from decoder: Decoder) throws {
        self.init(de: "Alma", titulo: "", linea: "", decide: false, los4: false, rol: nil, pildora: false, entra: false,
                  entraHasta: .distantPast, reservado: true, cuantos: 1, hasta: .distantPast, ruta: "")
        guard let c = try? decoder.container(keyedBy: CodingKeys.self) else { return }
        de = (try? c.decode(String.self, forKey: .de)) ?? de
        titulo = (try? c.decode(String.self, forKey: .titulo)) ?? titulo
        linea = (try? c.decode(String.self, forKey: .linea)) ?? linea
        decide = (try? c.decode(Bool.self, forKey: .decide)) ?? decide
        los4 = (try? c.decode(Bool.self, forKey: .los4)) ?? los4
        rol = try? c.decode(Int.self, forKey: .rol)
        pildora = (try? c.decode(Bool.self, forKey: .pildora)) ?? pildora
        entra = (try? c.decode(Bool.self, forKey: .entra)) ?? entra
        entraHasta = (try? c.decode(Date.self, forKey: .entraHasta)) ?? entraHasta
        reservado = (try? c.decode(Bool.self, forKey: .reservado)) ?? reservado
        cuantos = (try? c.decode(Int.self, forKey: .cuantos)) ?? cuantos
        hasta = (try? c.decode(Date.self, forKey: .hasta)) ?? hasta
        ruta = (try? c.decode(String.self, forKey: .ruta)) ?? ruta
    }
}
