import Foundation

/// Los controles de Alma en el Centro de control del iPhone (Juan, 15-dic-2026: «Alma debe tener sus propios botones en el
/// Centro de control»). Aquí, en un solo lugar, qué controles hay, cómo se llaman, su símbolo y qué abre cada uno.
///   · Los dibuja la extensión IslaAlma (IslaAlma/ControlesAlma.swift, iOS 18 o más nuevo): cada uno es un botón con su
///     símbolo, su nombre y lo que hace al tocarlo. La persona elige en el Centro de control cuáles pone, de qué tamaño y
///     dónde; la app no puede elegirlo, ni poner vistas que se muevan ahí, ni meterse en el módulo de la música de Apple.
///   · Al tocarlo se abre la app (ControlAlmaIntent, ControlesIntent.swift) y la app hace lo de su ficha (ControlesAbre.swift),
///     por los mismos caminos de siempre: la voz de «Pregúntale a Alma», los enlaces alma:// de AlmaApp.swift (.onOpenURL),
///     las páginas del Hub en la pestaña de Alma, el botón Navegador del inicio y el chat de Alma (SANav.chat).
///   · «Modo calle» va como botón (cambia de encendido a apagado, como alma://calle) y no como interruptor: un interruptor
///     tiene que leer el estado real, y la extensión no comparte datos con la app (no hay App Group).
/// Lógica pura, sin iOS: se prueba sola en Pruebas/Controles (testflight.yml, «Probar Controles»).
enum ControlesReglas {
    /// Los controles, en el orden en que salen en la galería del Centro de control. El valor va en el intent (su id).
    enum Control: String, CaseIterable, Equatable {
        /// El principal: abre Alma escuchando para hablarle (Juan lo pone grande).
        case alma
        /// La Cámara de Alma lista para grabar un Moment.
        case moment
        /// Jam Studio (el Music Studio del Hub).
        case jam
        /// El Navegador de Alma: la pestaña donde quedaste (Google, si no hay ninguna).
        case navegador
        /// El chat con Alma.
        case mensajes
        /// Encender o apagar el Modo calle.
        case calle
        /// El Modo Alice: la traducción en vivo al oído.
        case traducir
        /// La Sala de Alma, lista para compartir el enlace de la reunión.
        case sala
        /// Ordenar el teléfono.
        case ordenar
        /// Abre Alma con el micrófono listo para dictarle una nota o un pendiente.
        case nota
    }

    /// Lo que hace la app al tocar un control.
    enum Accion: Equatable {
        /// La voz con Alma, como «Pregúntale a Alma»: sin texto, Alma te escucha; con texto, ese es tu primer mensaje.
        case hablar(String?)
        /// Un enlace de la app (alma://…): el mismo camino de .onOpenURL en AlmaApp.swift.
        case enlace(String)
        /// Una página del Hub, en la pestaña de Alma.
        case pagina(String)
        /// El botón Navegador del inicio.
        case navegador
        /// El chat con Alma, en el inicio (chatJS).
        case chat
    }

    /// Cómo se ve y qué hace un control.
    struct Ficha: Equatable {
        /// El nombre que sale en el control (corto).
        let titulo: String
        /// El símbolo: uno de Apple (SF Symbols) o, si `propio`, el del catálogo de la extensión (los ojos Λ de Alma).
        let simbolo: String
        let propio: Bool
        /// Lo que dice la galería de controles al elegirlo.
        let descripcion: String
        let accion: Accion
    }

    /// El símbolo propio de Alma: los dos ojos Λ del monograma (IslaAlma/Assets.xcassets/alma.ojos.symbolset).
    static let simboloAlma = "alma.ojos"

    /// El Hub (las páginas que abren los controles).
    static let hub = "https://hub.spacioam.com"
    /// Jam Studio: el Music Studio del Hub.
    static let jamStudio = hub + "/alma/musica-estudio.html"
    /// La Sala de Alma: sin código, la página arma una sala nueva con su botón «Compartir enlace».
    static let sala = hub + "/sala/"
    /// Lo que Alma oye primero con «Nota rápida»: así sabe que le vas a dictar una nota y te escucha.
    static let notaRapida = "Quiero dictarte una nota rápida."

    /// El JavaScript que abre el chat con Alma en el inicio (SANav.chat de js/sa-nav.js del Hub), en cuanto la página está
    /// lista (cada medio segundo, hasta 15 s), como el chat que abre una notificación (NotifPush.abrirChatJS).
    static let chatJS = "(function(n){function f(){try{if(window.SANav&&SANav.chat&&SANav.chat({}))return}catch(e){}if(--n>0)setTimeout(f,500)}f()})(30)"

    /// El tipo de cámara que pide un enlace alma://camara?tipo=… (foto, video o moments, los de MomentsReglas.Tipo), o nil
    /// (la cámara abre como siempre).
    static let tiposCamara = ["foto", "video", "moments"]
    static func tipoCamara(_ u: URL) -> String? {
        guard u.scheme?.lowercased() == "alma", u.host?.lowercased() == "camara",
              let t = URLComponents(url: u, resolvingAgainstBaseURL: false)?.queryItems?.first(where: { $0.name == "tipo" })?.value?.lowercased(),
              tiposCamara.contains(t) else { return nil }
        return t
    }

    static func ficha(_ c: Control) -> Ficha {
        switch c {
        case .alma:
            return Ficha(titulo: "Alma", simbolo: simboloAlma, propio: true,
                         descripcion: "Abre Alma escuchándote, para hablarle de una vez.", accion: .hablar(nil))
        case .moment:
            return Ficha(titulo: "Moment", simbolo: "camera.aperture", propio: false,
                         descripcion: "Abre la Cámara de Alma lista para grabar un Moment.", accion: .enlace("alma://camara?tipo=moments"))
        case .jam:
            return Ficha(titulo: "Jam Studio", simbolo: "music.mic", propio: false,
                         descripcion: "Abre Jam Studio, el estudio de música de Alma.", accion: .pagina(jamStudio))
        case .navegador:
            return Ficha(titulo: "Find by ALMA", simbolo: "globe", propio: false,   // Hub Decisión 180: su único nombre
                         descripcion: "Abre Find by ALMA donde lo dejaste.", accion: .navegador)
        case .mensajes:
            return Ficha(titulo: "Mensajes", simbolo: "message", propio: false,
                         descripcion: "Abre tu chat con Alma.", accion: .chat)
        case .calle:
            return Ficha(titulo: "Modo calle", simbolo: "figure.walk", propio: false,
                         descripcion: "Enciende o apaga el Modo calle de Alma.", accion: .enlace("alma://calle"))
        case .traducir:
            return Ficha(titulo: "Traducir", simbolo: "translate", propio: false,
                         descripcion: "Abre el Modo Alice: Alma te traduce al oído.", accion: .enlace("alma://alice"))
        case .sala:
            return Ficha(titulo: "Sala", simbolo: "video", propio: false,
                         descripcion: "Abre la Sala de Alma lista para compartir el enlace de la reunión.", accion: .pagina(sala))
        case .ordenar:
            return Ficha(titulo: "Ordenar", simbolo: "folder.badge.gearshape", propio: false,
                         descripcion: "Abre Ordenar el teléfono: tus fotos y archivos por categorías.", accion: .enlace("alma://ordenar"))
        case .nota:
            return Ficha(titulo: "Nota rápida", simbolo: "mic", propio: false,
                         descripcion: "Abre Alma con el micrófono listo para dictarle una nota.", accion: .hablar(notaRapida))
        }
    }

    /// El «kind» de cada control (WidgetKit): fijo, para que un control ya puesto en el Centro de control no se pierda.
    static let prefijoKind = "com.spacioam.alma.control."
    static func kind(_ c: Control) -> String { prefijoKind + c.rawValue }

    /// El control de un id (el que guarda el intent), o nil si no es de Alma (o es de una versión vieja): no se hace nada.
    static func control(id: String?) -> Control? {
        guard let t = id?.trimmingCharacters(in: .whitespacesAndNewlines), !t.isEmpty else { return nil }
        return Control(rawValue: t)
    }
}
