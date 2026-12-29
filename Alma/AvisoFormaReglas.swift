import Foundation

/// Las tres formas del aviso (Hub Decisión 103; Juan, 17-dic-2026, en el banco «Avisos desde la isla»: «Serían todas las
/// opciones, dependiendo del uso o el momento. Primero la píldora en la isla: la quiero cuando estamos en algunas pantallas,
/// por ejemplo en reuniones […] en cualquier otra pantalla, el banner tipo B, y que al hacer tap en ese banner se abra el
/// tipo A […] este mismo estilo de banner es el que tenemos que usar para las notificaciones de Alma cuando estamos fuera de
/// la app […] Alma va a aparecer del otro lado de la isla animada […] y si es posible, poner a Los 4 presentes»).
///
/// Una sola regla, la misma tabla que `forma` en js/sa-destino.js (la página del inicio, que pinta los avisos dentro de la app):
///   · A · la isla crece: solo cuando Juan toca (el banner, el número o la notificación).
///   · C · la píldora: en un momento de no molestar (una reunión, una llamada o el modo conferencia) nada sale solo; la isla
///     dice el número.
///   · B · el banner: en cualquier otra pantalla, la decisión que sale sola cuelga de la isla.
///   · Lo informativo nunca sale solo dentro de la app (Hub Decisión 099).
/// Fuera de la app, la notificación de Alma va en la isla del iPhone, en la Actividad en vivo de Alma que esté viva: en
/// la forma chica entra unos segundos con un ícono y una palabra, y vuelven Los 4 con el número de pendientes; en la media va
/// su texto. En no molestar, solo el número. Sin una Actividad viva, queda la notificación del sistema (iOS no deja dibujar su banner a nuestro modo).
/// Lógica pura, sin iOS: la usan IslaActividades (la única que pone el aviso en la isla) y la extensión IslaAlma (cómo se
/// ve), y se prueba sola (Pruebas/AvisoForma).
enum AvisoFormaReglas {
    typealias A = ActividadReglas

    enum Forma: String, Equatable {
        /// C: solo el número en la isla.
        case pildora
        /// B: el banner angosto que cuelga de la isla (dentro) o el aviso en la isla del iPhone (fuera).
        case banner
        /// A: la isla crece (solo al tocar, dentro de la app).
        case isla
        /// Fuera de la app y sin una Actividad de Alma viva: la notificación de siempre.
        case sistema
    }

    /// Lo que pasa ahora. reunion: una pantalla de reunión (en el Hub, data-no-molestar).
    struct Momento: Equatable {
        var conferencia = false
        var llamada = false
        var reunion = false
    }

    /// No molestar: una reunión, una llamada o el modo conferencia (lo mismo que noMolestar en js/sa-destino.js).
    static func noMolestar(_ m: Momento) -> Bool { m.conferencia || m.llamada || m.reunion }

    /// hay: hay un mensaje; decide: espera una decisión; sola: dentro de la app, abreSola lo dejó salir (Decisión 099);
    /// tocado: Juan lo pidió. Fuera de la app (appAbierta false) no hay toque: tocar abre la app y ahí es A.
    static func forma(hay: Bool, decide: Bool, sola: Bool = false, tocado: Bool = false, momento: Momento,
                      appAbierta: Bool = true, actividadViva: Bool = true) -> Forma {
        if !appAbierta {
            guard actividadViva else { return .sistema }
            if !hay || noMolestar(momento) { return .pildora }
            return .banner
        }
        if tocado && hay { return .isla }
        if noMolestar(momento) { return .pildora }
        if sola && hay && decide { return .banner }
        return .pildora
    }

    // MARK: - Fuera de la app: el aviso en la isla del iPhone

    /// LA ISLA SOLO PIDE ALGO O MUESTRA EL AVANCE (Hub Decisión 117; Juan, 18-dic-2026: «solo deberíamos de poner
    /// notificaciones que necesiten nuestra acción o ver el progreso de alguna solicitud… Todas las notificaciones de quedó
    /// pedido, ya está en proceso, esas no son necesarias»). Un push va a la isla del iPhone solo si pide algo: una decisión
    /// o lo que el Hub marcó «accion» (mensajeIsla_). El avance va en la Actividad «progreso» (ProgresoReglas); lo demás se
    /// queda en la notificación de siempre.
    static func vaEnIsla(decide: Bool, isla: String) -> Bool { decide || isla == "accion" }

    /// Cuánto sigue pendiente el aviso en la isla si Juan no abre la app: en la forma media con su texto y, en la chica, como un
    /// número junto a Los 4. Después queda en Notificaciones.
    static let dura: TimeInterval = 2 * 60 * 60

    // MARK: - Entra, se queda poco y se va (Juan, 24-dic-2026)

    /// «Ya nunca se miran los 4 fantásticos porque siempre está en notificación»: el aviso ocupaba la forma chica 30 min y cada
    /// uno nuevo empezaba la cuenta otra vez. Ahora dice su palabra `entraS` segundos y vuelven Los 4.
    static let entraS: TimeInterval = 10
    /// Entre una entrada y la siguiente, como mucho una en este tiempo: las demás solo suman al número. Lo urgente, siempre.
    static let entreEntradas: TimeInterval = 10 * 60

    /// Lo que espera a Juan mientras no abre la app: cada cosa una vez.
    struct Pendientes: Equatable {
        struct Uno: Equatable { var id: String; var texto: String }
        var lista: [Uno] = []
        var ultimaEntrada: Date?
    }

    /// El mismo aviso otra vez: el mismo id sin su hora («av:q2:1797000000» → «av:q2») o el mismo texto.
    static func sinHora(_ id: String) -> String {
        id.replacingOccurrences(of: ":[0-9]{9,}$", with: "", options: .regularExpression)
    }

    /// Llega un aviso: los iguales se juntan (no suman) y entra solo si toca. En no molestar no entra nada, ni lo urgente.
    static func llega(_ p: Pendientes, id: String, texto: String, urgente: Bool, momento: Momento, ahora: Date) -> (pendientes: Pendientes, entra: Bool) {
        var x = p
        let uno = Pendientes.Uno(id: sinHora(id), texto: texto.trimmingCharacters(in: .whitespacesAndNewlines).lowercased())
        let igual = x.lista.firstIndex { $0.id == uno.id || (!uno.texto.isEmpty && $0.texto == uno.texto) }
        if let i = igual { x.lista[i] = uno } else { x.lista.append(uno) }
        let hueco = x.ultimaEntrada.map { ahora.timeIntervalSince($0) >= entreEntradas } ?? true
        let entra = !noMolestar(momento) && (urgente || (igual == nil && hueco))
        if entra { x.ultimaEntrada = ahora }
        return (x, entra)
    }

    /// Lo urgente, como lo marca el push (aps «interruption-level»).
    static func urgente(nivel: String) -> Bool { nivel == "time-sensitive" || nivel == "critical" }

    // MARK: - La forma chica: un ícono y una palabra que cabe entera, o Los 4

    /// Lo único que la forma chica puede decir con letras: nunca una frase, así que nunca sale cortada.
    enum Palabra: String, CaseIterable, Equatable { case decide = "Decide", teToca = "Te toca", paraTi = "Para ti" }
    /// Lo que mide cada lado de la forma chica en el iPhone más angosto con isla (Apple, HIG › Live Activities: 52,33 pt en
    /// pantallas de 393; 62,33 en las de 430). iOS acomoda la señal al lado: más ancho la quita.
    static let ladoChico = 52.33
    static let letraPalabra = 13.0, letraNumero = 10.0
    /// Lo más que mide una palabra (13 pt, seminegrita). Pruebas/AvisoForma la mide en la Mac con la letra del iPhone.
    static let palabraMax = 50.0

    enum Chica: Equatable {
        /// Está entrando: su ícono a la izquierda y su palabra a la derecha.
        case aviso(Palabra)
        /// El reposo: Los 4, con cuántas cosas esperan (0: ninguna).
        case reposo(pendientes: Int)
    }
    static func palabra(_ a: A.Aviso) -> Palabra { a.decide ? .decide : (a.los4 ? .teToca : .paraTi) }
    static func simbolo(_ p: Palabra) -> String { p == .decide ? "questionmark.circle.fill" : (p == .teToca ? "hand.tap.fill" : "bell.fill") }
    static func chica(_ e: A.Estado) -> Chica {
        if let a = e.aviso, a.entra, !a.pildora { return .aviso(palabra(a)) }
        return .reposo(pendientes: e.aviso?.cuantos ?? (e.teToca ? 1 : 0))
    }
    /// El número junto a Los 4: una sola cifra.
    static func numero(_ n: Int) -> String { n <= 0 ? "" : (n > 9 ? "9+" : String(n)) }
    /// Con un número al lado, Los 4 se achican para que los dos quepan enteros en su lado.
    static let circuloNumero = 14.0, aireNumero = 2.0
    static func escalaLos4(pendientes n: Int) -> Double {
        n <= 0 ? 1 : min(1, (ladoChico - circuloNumero - aireNumero) / IslaFondoReglas.ancho(.compacta))
    }

    /// Las Actividades que llevan a Los 4 a la derecha de la forma chica. Las demás (música, llamada, Moment…) llevan su dato y
    /// el número va sobre su ícono.
    static func conLos4(_ t: A.Tipo) -> Bool { [.fondo, .encargo, .progreso, .mando].contains(t) }

    /// Cómo están Los 4: el avance se cuenta con su animación, no con un aviso. En un encargo giran un cuarto de vuelta por cada
    /// paso hecho; si uno te necesita, o en el avance de un pedido, van en fila con ese encendido.
    struct Los4: Equatable { var modo: IslaFondoReglas.Modo; var encendidos: [Bool]; var giro: Double }
    static func los4(_ t: A.Tipo, _ e: A.Estado) -> Los4 {
        let nadie = [false, false, false, false]
        switch t {
        case .fondo: return Los4(modo: e.fondo?.modo ?? .reposo, encendidos: nadie, giro: e.giro)
        case .encargo, .mando:
            let on = (0 ..< 4).map { $0 < e.puntos.count && e.puntos[$0].on }
            if e.listo { return Los4(modo: .reposo, encendidos: nadie, giro: 0) }
            return e.teToca ? Los4(modo: .reposo, encendidos: on, giro: 0) : Los4(modo: .trabajando, encendidos: on, giro: Double(max(0, e.hechos)) * IslaFondoReglas.pasoGiro)
        case .progreso:
            let rol = e.listo ? -1 : (e.progreso?.actual?.rol ?? -1)
            return Los4(modo: .reposo, encendidos: (0 ..< 4).map { $0 == rol }, giro: 0)
        default: return Los4(modo: .reposo, encendidos: nadie, giro: 0)
        }
    }

    /// Lo que se ve ahora. iOS vuelve a pintar la isla sola en seVeHasta aunque la app esté dormida (staleDate): ahí el aviso
    /// deja de entrar y, a su hora, se va. Así ninguno se queda pegado.
    static func enLaIsla(_ e: A.Estado, vieja: Bool, ahora: Date) -> A.Estado {
        guard var a = e.aviso else { return e }
        var x = e
        if vieja || ahora >= a.entraHasta { a.entra = false }
        x.aviso = vigente(a, ahora: ahora) ? a : nil
        return x
    }
    static let sinDecir = "Alma te dejó un mensaje"
    /// Lo que se lee en la pantalla bloqueada, que la ve cualquiera.
    static func bloqueado(_ a: A.Aviso) -> A.Aviso {
        guard a.reservado else { return a }
        var x = a; x.titulo = sinDecir; x.linea = ""; return x
    }
    static func seVeHasta(_ a: A.Aviso) -> Date { a.entra ? a.entraHasta : a.hasta }
    /// Ya entró: queda pendiente.
    static func yaEntro(_ a: A.Aviso) -> A.Aviso { var x = a; x.entra = false; return x }

    /// En cuál Actividad viva va el aviso: Alma en segundo plano primero (ahí Alma está viva), luego la que más importa.
    /// nil si no hay ninguna.
    static func donde(vivas: [A.Tipo]) -> A.Tipo? {
        if vivas.contains(.fondo) { return .fondo }
        // Nunca encima de «Tomando notas» ni de Alma usando el iPhone: que escucha, o su Parar, no se tapan con un mensaje
        // (queda la notificación de siempre).
        return vivas.filter { $0 != .notas && $0 != .mando }.max { A.relevancia($0, teToca: false) < A.relevancia($1, teToca: false) }
    }

    /// La ruta que abre ESE mensaje en el inicio (SADestino.abrir("noti", id): la forma A). Solo letras, números y «:_.-».
    static func ruta(id: String) -> String? {
        let limpio = String(id.prefix(120))
        guard !limpio.isEmpty, limpio.range(of: "^[A-Za-z0-9:_.-]+$", options: .regularExpression) != nil else { return nil }
        return "/alma/inicio.html?ver=noti:" + limpio
    }

    /// El aviso como lo dibuja la isla. Corto y sin datos privados (la pantalla bloqueada la ve cualquiera: ActividadReglas.limpio).
    /// rol: el índice de Los 4 (0…3) cuando el aviso es de un trámite suyo.
    static func aviso(id: String, titulo: String, linea: String, decide: Bool, los4: Bool, rol: Int?, momento: Momento,
                      cuantos: Int, entra: Bool = true, ahora: Date) -> A.Aviso {
        let t = entero(titulo, max: tituloMax), l = entero(linea, max: lineaMax)
        let r = rol.flatMap { (0...3).contains($0) ? $0 : nil }
        let f = forma(hay: true, decide: decide, momento: momento, appAbierta: false, actividadViva: true)
        return A.Aviso(de: decide ? "Decisión" : "Alma", titulo: t.isEmpty ? sinDecir : t, linea: l, decide: decide,
                       los4: los4 || r != nil, rol: r, pildora: f == .pildora, entra: entra && f == .banner,
                       entraHasta: ahora.addingTimeInterval(entraS), cuantos: max(1, min(99, cuantos)),
                       hasta: ahora.addingTimeInterval(dura), ruta: ruta(id: id) ?? "")
    }

    /// Lo que cabe en la forma media (dos renglones cada uno). Si no cabe se corta entre palabras; al tocar se lee todo en la app.
    static let tituloMax = 70, lineaMax = 92
    static func entero(_ s: String, max: Int) -> String {
        let t = A.limpio(s, max: 1000)
        guard t.count > max else { return t }
        let c = t.prefix(max - 1)
        let hasta = c.lastIndex(of: " ") ?? c.endIndex
        return c[..<hasta].trimmingCharacters(in: CharacterSet(charactersIn: " ,;:.")) + "…"
    }

    /// ¿Sigue en la isla? Hasta su hora (o hasta que Juan abre la app: entonces lo toma la página).
    static func vigente(_ a: A.Aviso?, ahora: Date) -> Bool { a.map { ahora < $0.hasta } ?? false }

    /// La Actividad con el aviso (en la que va) o sin él (las demás, o ya vencido).
    static func conAviso(_ e: A.Estado, _ a: A.Aviso?, ahora: Date) -> A.Estado {
        var x = e
        x.aviso = vigente(a, ahora: ahora) ? a : nil
        return x
    }

    /// A dónde lleva tocar el aviso: abre la app en ESE mensaje (la forma A). Va con el tipo de Alma en segundo plano para
    /// que ActividadReglas.destino lo lleve a la página aunque el aviso esté en la Actividad de Los 4.
    static func enlace(_ a: A.Aviso) -> String { A.enlace(tipo: .fondo, pagina: a.ruta) }
}
