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
/// Fuera de la app, la notificación de Alma va en la isla del iPhone con la misma forma B (la Actividad en vivo de Alma que
/// esté viva: el mensaje a un lado y Alma viva del otro, y Los 4 cuando es de un trámite suyo); en no molestar, solo el
/// número. Sin una Actividad viva, queda la notificación del sistema (iOS no deja dibujar su banner a nuestro modo).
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

    /// Cuánto se queda el aviso en la isla si Juan no abre la app (después, la Actividad vuelve a lo suyo).
    static let dura: TimeInterval = 30 * 60

    /// En cuál Actividad viva va el aviso: Alma en segundo plano primero (ahí Alma está viva), luego la que más importa.
    /// nil si no hay ninguna.
    static func donde(vivas: [A.Tipo]) -> A.Tipo? {
        if vivas.contains(.fondo) { return .fondo }
        return vivas.max { A.relevancia($0, teToca: false) < A.relevancia($1, teToca: false) }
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
                      cuantos: Int, ahora: Date) -> A.Aviso {
        let t = A.limpio(titulo, max: A.tituloMax), l = A.limpio(linea)
        let r = rol.flatMap { (0...3).contains($0) ? $0 : nil }
        let f = forma(hay: true, decide: decide, momento: momento, appAbierta: false, actividadViva: true)
        return A.Aviso(de: decide ? "Decisión" : "Alma", titulo: t.isEmpty ? "Alma te dejó un mensaje" : t, linea: l, decide: decide,
                       los4: los4 || r != nil, rol: r, pildora: f == .pildora, cuantos: max(1, min(99, cuantos)),
                       hasta: ahora.addingTimeInterval(dura), ruta: ruta(id: id) ?? "")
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

    /// El texto corto de la pastilla compacta: «Decide» o «Alma» (con el número si hay más de uno).
    static func corto(_ a: A.Aviso) -> String {
        if a.pildora || a.cuantos > 1 { return "\(a.cuantos)" }
        return a.decide ? "Decide" : "Alma"
    }
}
