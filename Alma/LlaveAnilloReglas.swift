import Foundation

/// La llave del anillo (Juan, 14-dic-2026, proyecto pjmxnprl8n409), la parte pura. Sin iOS: se prueba sola en
/// Pruebas/LlaveAnillo («Probar la llave del anillo» en testflight.yml). El Bluetooth, el llavero y la pantalla están en
/// LlaveAnillo.swift.
/// · Con el anillo emparejado de ESTE iPhone conectado y cerca, Alma se abre sin pedir Face ID ni sesión. Si el anillo se
///   aleja o se desconecta, Alma se cierra y dice «Dejaste el teléfono». Siempre se puede entrar con Face ID.
/// · Es solo dentro de Alma: iOS no deja que una app desbloquee la pantalla del iPhone.
/// · Cerca o lejos sale de la señal (RSSI, en dBm) suavizada con una media móvil y con histéresis: para subir de nivel basta
///   pasar el umbral; para bajar hay que caer `histeresis` dB por debajo. Así un pico suelto no abre ni cierra nada.
/// · El anillo se reconoce por el identificador que iOS le da en este iPhone (guardado en el llavero al encender la llave),
///   nunca solo por el nombre: otro anillo igual no abre.
/// · En segundo plano iOS no deja leer la señal seguido; solo avisa cuando el anillo se desconecta del todo (didDisconnect).
///   Por eso afuera el aviso sale por la desconexión, y al volver después de `fueraMaximo` hay que abrir otra vez.
enum LlaveAnilloReglas {
    /// Apagada de fábrica (lo más seguro): la enciende Juan en Ajustes → Dispositivos → Anillo, con el anillo conectado y
    /// confirmando con Face ID. Aunque el anillo ya esté emparejado, no se enciende sola.
    static let deFabrica = false

    // MARK: - Umbrales (dBm de la media) y tiempos (segundos)

    /// Pegado: el anillo en la mano que sostiene el teléfono.
    static let umbralPegado = -60.0
    /// Cerca: el teléfono en la mesa de al lado o en el bolsillo.
    static let umbralCerca = -78.0
    /// Para bajar de nivel hay que caer esto por debajo del umbral.
    static let histeresis = 6.0
    /// Lecturas en la media móvil.
    static let muestras = 5
    /// Abrir solo con «pegado o cerca» sostenido al menos esto.
    static let abrirTras = 2.0
    /// Cerrar con «lejos» o «sin señal» sostenido al menos esto.
    static let bloquearTras = 15.0
    /// Sin una lectura de señal en este tiempo (con la app a la vista) es «sin señal».
    static let silencio = 6.0
    /// Cada cuánto se pide la señal con la app a la vista.
    static let cadaLectura = 0.5
    /// En segundo plano más de esto: al volver, Alma se abre otra vez (con el anillo o con Face ID).
    static let fueraMaximo = 15.0

    // MARK: - Niveles

    enum Nivel: Int, Comparable {
        case sinSenal = 0, lejos, cerca, pegado
        static func < (a: Nivel, b: Nivel) -> Bool { a.rawValue < b.rawValue }
        /// ¿Este nivel abre Alma (sostenido `abrirTras`)?
        var abre: Bool { self >= .cerca }
        var texto: String {
            switch self {
            case .pegado: return "Pegado"
            case .cerca: return "Cerca"
            case .lejos: return "Lejos"
            case .sinSenal: return "Sin señal"
            }
        }
    }

    /// ¿Es una lectura de verdad? iOS da 127 cuando no la tiene.
    static func valida(_ rssi: Int) -> Bool { rssi < 0 && rssi > -120 }

    /// Media móvil de las últimas `muestras` lecturas válidas.
    struct Media: Equatable {
        private(set) var valores: [Double] = []
        mutating func sumar(_ rssi: Int) {
            guard LlaveAnilloReglas.valida(rssi) else { return }
            valores.append(Double(rssi))
            if valores.count > LlaveAnilloReglas.muestras { valores.removeFirst(valores.count - LlaveAnilloReglas.muestras) }
        }
        mutating func vaciar() { valores = [] }
        var valor: Double? { valores.isEmpty ? nil : valores.reduce(0, +) / Double(valores.count) }
    }

    /// El nivel de una media, sabiendo en qué nivel estaba (histéresis). Sin media: sin señal.
    static func nivel(_ media: Double?, antes: Nivel) -> Nivel {
        guard let m = media else { return .sinSenal }
        let crudo: Nivel = m >= umbralPegado ? .pegado : m >= umbralCerca ? .cerca : .lejos
        if crudo >= antes { return crudo }
        let conMargen: Nivel = m >= umbralPegado - histeresis ? .pegado : m >= umbralCerca - histeresis ? .cerca : .lejos
        return Swift.min(antes, conMargen)
    }

    /// ¿El anillo conectado es el emparejado para la llave? Por el identificador de este iPhone, nunca por el nombre.
    static func esElEmparejado(conectado: String?, guardado: String?) -> Bool {
        guard let c = conectado?.trimmingCharacters(in: .whitespaces), let g = guardado?.trimmingCharacters(in: .whitespaces),
              !c.isEmpty, !g.isEmpty, UUID(uuidString: c) != nil else { return false }
        return c.uppercased() == g.uppercased()
    }

    // MARK: - El estado de la llave

    /// Por qué Alma está cerrada.
    enum Motivo: String, Equatable {
        case alAbrir = "al_abrir"      // recién abierta o volvió de segundo plano: hay que abrirla
        case lejos                      // el anillo se alejó
        case sinSenal = "sin_senal"    // el anillo se desconectó
    }

    enum Cambio: Equatable {
        case abrir(porAnillo: Bool)
        case bloquear(Motivo)
    }

    enum Evento: Equatable {
        case senal(Int)                          // una lectura de RSSI del anillo conectado
        case conectado(esElEmparejado: Bool)
        case desconectado
        case segundoPlano
        case primerPlano
        case faceID                              // Face ID (o el código del iPhone) pasó
        case reloj                               // cada `cadaLectura` con la app a la vista
    }

    struct Estado: Equatable {
        /// Hay un anillo emparejado para la llave (su identificador está en el llavero).
        var encendida = false
        var abierta = true
        var motivo: Motivo = .alAbrir
        var media = Media()
        var nivel: Nivel = .sinSenal
        /// Desde cuándo el nivel abre (o no abre) sin cortar.
        var cercaDesde: Double?
        var lejosDesde: Double?
        var ultimaLectura: Double?
        /// El anillo estuvo cerca con Alma abierta: si ahora se va, Alma se cierra. Tras entrar con Face ID con el anillo
        /// lejos, no se arma hasta que el anillo vuelva a estar cerca (si no, se cerraría a los 15 s).
        var armada = false
        var conectadoEl = false
        var alFrente = true
        var fueraDesde: Double?
        /// Hasta cuándo la página de entrar puede usar la llave sola (una vez por apertura con el anillo).
        var entradaSolaHasta: Double?

        /// Recién abierta la app (o recién encendida la llave sin anillo cerca).
        static func inicial(encendida: Bool) -> Estado {
            var e = Estado(); e.encendida = encendida; e.abierta = !encendida; return e
        }
    }

    /// Lo que la página de entrar puede usar sin Face ID durante esto, después de abrir con el anillo.
    static let entradaSolaDura = 60.0

    /// Un paso: aplica el evento y devuelve el cambio (abrir o cerrar), si lo hay.
    static func paso(_ e: inout Estado, _ ev: Evento, t: Double) -> Cambio? {
        guard e.encendida else { e.abierta = true; return nil }
        switch ev {
        case .senal(let r):
            guard e.conectadoEl, valida(r) else { return nil }
            e.media.sumar(r); e.ultimaLectura = t
            e.nivel = nivel(e.media.valor, antes: e.nivel)
        case .conectado(let ok):
            guard ok != e.conectadoEl else { break }
            e.conectadoEl = ok
            e.media.vaciar(); e.ultimaLectura = ok ? t : nil
            if !ok { e.nivel = .sinSenal }
        case .desconectado:
            e.conectadoEl = false; e.media.vaciar(); e.ultimaLectura = nil; e.nivel = .sinSenal
        case .segundoPlano:
            e.alFrente = false; e.fueraDesde = t; e.media.vaciar()
            return evaluar(&e, t: t)
        case .primerPlano:
            e.alFrente = true
            let fuera = e.fueraDesde.map { t - $0 } ?? 0
            e.fueraDesde = nil
            // Cerrada: para abrir hacen falta lecturas nuevas (lo de antes de salir no cuenta).
            if !e.abierta { e.media.vaciar(); e.nivel = .sinSenal; e.cercaDesde = nil }
            // Conectado ahora: la distancia se sabe con las lecturas nuevas (un rato para la primera); si se desconectó
            // afuera y no volvió, la cuenta de «sin señal» sigue desde la desconexión.
            if e.conectadoEl { e.ultimaLectura = t; e.lejosDesde = nil }
            if let c = evaluar(&e, t: t) { return c }
            if fuera > fueraMaximo, e.abierta {
                // Una apertura nueva: hace falta el anillo cerca otra vez (lecturas nuevas, 2 s) o Face ID.
                e.abierta = false; e.armada = false; e.motivo = .alAbrir
                e.media.vaciar(); e.nivel = .sinSenal; e.cercaDesde = nil; e.lejosDesde = t
                return .bloquear(.alAbrir)
            }
            return nil
        case .faceID:
            let estaba = e.abierta
            e.abierta = true; e.armada = e.nivel.abre && e.conectadoEl
            return estaba ? nil : .abrir(porAnillo: false)
        case .reloj:
            if e.alFrente, let u = e.ultimaLectura, t - u > silencio { e.media.vaciar(); e.nivel = .sinSenal; e.ultimaLectura = nil }
            if e.alFrente, e.conectadoEl == false { e.nivel = .sinSenal }
        }
        return evaluar(&e, t: t)
    }

    /// Los relojes de cerca y lejos, y si toca abrir o cerrar.
    private static func evaluar(_ e: inout Estado, t: Double) -> Cambio? {
        let cerca = e.conectadoEl && e.nivel.abre
        if cerca { if e.cercaDesde == nil { e.cercaDesde = t }; e.lejosDesde = nil }
        else { if e.lejosDesde == nil { e.lejosDesde = t }; e.cercaDesde = nil }
        if !e.abierta, e.alFrente, cerca, let c = e.cercaDesde, t - c >= abrirTras {
            e.abierta = true; e.armada = true; e.entradaSolaHasta = t + entradaSolaDura
            return .abrir(porAnillo: true)
        }
        if e.abierta, cerca { e.armada = true }
        if e.abierta, e.armada, let l = e.lejosDesde, t - l >= bloquearTras {
            e.abierta = false; e.armada = false; e.entradaSolaHasta = nil
            e.motivo = e.nivel == .sinSenal ? .sinSenal : .lejos
            return .bloquear(e.motivo)
        }
        return nil
    }

    // MARK: - Entrar a la sesión sin Face ID

    /// ¿Puede la app dar la llave del login sin Face ID ahora? Solo con la llave encendida, Alma abierta y el anillo
    /// emparejado conectado y cerca en este momento.
    static func llaveSinFaceID(_ e: Estado) -> Bool {
        e.encendida && e.abierta && e.alFrente && e.conectadoEl && e.nivel.abre
    }

    /// ¿La página de entrar puede entrar sola (sin que Juan toque nada)? Una vez por apertura con el anillo, solo si la
    /// pide la pantalla de entrar y dentro de `entradaSolaDura`. Se gasta con cualquier pedido de estado (así, cerrar
    /// sesión después no vuelve a entrar solo).
    static func tomarEntradaSola(_ e: inout Estado, pantallaEntrar: Bool, t: Double) -> Bool {
        defer { e.entradaSolaHasta = nil }
        guard pantallaEntrar, let h = e.entradaSolaHasta, t <= h else { return false }
        return llaveSinFaceID(e)
    }

    // MARK: - El aviso «Dejaste el teléfono»

    static let avisoTitulo = "Dejaste el teléfono"
    static let avisoCuerpo = "Tu anillo se alejó y Alma se cerró. Vuelve por él o entra con Face ID."
    static let avisoId = "alma.llave.dejaste"

    enum Aviso: Equatable { case programar(segundos: Double), cancelar }

    /// En segundo plano: al desconectarse el anillo (con Alma abierta y armada) se programa el aviso para dentro de
    /// `bloquearTras`; si vuelve antes o la app pasa al frente, se cancela. Con la app a la vista no hay notificación: lo
    /// dice la pantalla de Alma cerrada.
    static func aviso(_ ev: Evento, _ e: Estado) -> Aviso? {
        guard e.encendida else { return nil }
        switch ev {
        case .desconectado where !e.alFrente && e.abierta && e.armada: return .programar(segundos: bloquearTras)
        case .conectado(true), .primerPlano: return .cancelar
        default: return nil
        }
    }

    // MARK: - Lo que dice la pantalla de Alma cerrada

    static func titulo(_ e: Estado) -> String {
        e.motivo == .alAbrir ? "Alma está cerrada" : avisoTitulo
    }

    static func detalle(_ e: Estado) -> String {
        switch e.motivo {
        case .lejos: return "Tu anillo se alejó. Acércalo o entra con Face ID."
        case .sinSenal: return "Tu anillo se desconectó. Acércalo o entra con Face ID."
        case .alAbrir:
            if !e.conectadoEl { return "Buscando tu anillo… o entra con Face ID." }
            return e.nivel.abre ? "Abriendo con tu anillo…" : "Acerca tu anillo… o entra con Face ID."
        }
    }

    /// La señal de ahora para Ajustes: «Cerca · −70 dBm».
    static func senal(_ e: Estado) -> String {
        guard e.conectadoEl else { return "Sin señal" }
        guard let m = e.media.valor else { return e.nivel.texto }
        return e.nivel.texto + " · \(Int(m.rounded())) dBm"
    }
}
