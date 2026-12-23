import AppIntents
import UIKit

/// App Intents de Alma (#396 T4): así Siri, el botón de acción y la app Atajos le hablan a Alma.
/// · «Pregúntale a Alma»: abre la app y empieza la voz (con texto, ese es el primer mensaje y Alma responde a eso).
/// · «Modo calle»: enciende o apaga el Modo calle (ModoCalle.swift). Sin decir cuál, lo cambia.
/// · «Mándale a Alma»: le escribe a Alma en tu chat, como el cuadro de texto de la app (opEnviar, canal «app»), y te dice
///   en corto lo que contestó.
/// · «Nuevo centro»: el centro del estabilizador donde mira ahora la pantalla (EstabilizadorServicio, CentroReglas.swift).
/// · «Abrir la Cámara de Alma»: abre la app en su Cámara (AccionRapida.swift), como alma://camara.
/// · «Grabar un Moment»: abre la Cámara en Moments y graba al instante, como un toque: 5 s solos (AccionRapida.swift).
/// · «Modo Alice»: abre la app y enciende el Modo Alice (AccionRapida.swift), como alma://alice. Para el botón de Acción.
/// Con el Modo calle encendido Siri no lee nada en voz alta (su voz es otra, de hombre en el teléfono de Juan): el diálogo
/// queda vacío y, si hay respuesta, la dice el Modo calle con la voz de Alma.
struct PreguntarleAAlma: AppIntent {
    static var title: LocalizedStringResource = "Pregúntale a Alma"
    static var description = IntentDescription("Abre Alma y empieza a hablar con ella por voz. Si escribes la pregunta, Alma responde a eso de una vez.")
    static var openAppWhenRun: Bool = true

    @Parameter(title: "Pregunta")
    var texto: String?

    @MainActor
    func perform() async throws -> some IntentResult {
        // La app recién se abre: un momento para que quede activa (el micrófono solo se abre con la app a la vista).
        if UIApplication.shared.applicationState != .active { try? await Task.sleep(nanoseconds: 800_000_000) }
        Self.hablar(texto)
        return .result()
    }

    /// Empieza la voz con Alma: sin texto, te escucha; con texto, ese es el primer mensaje. También la usan los controles
    /// «Alma» y «Nota rápida» del Centro de control (ControlesAbre.swift).
    @MainActor
    static func hablar(_ texto: String?) {
        let v = VozNativa.shared
        // Sin sesión guardada, la app queda abierta en el inicio (ahí se entra) y no se llama.
        guard v.puedeHablar else { return }
        let t = (texto ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if t.isEmpty { v.hablarDesdePantalla() } else { v.hablarAlOir(t) }
    }
}

struct ModoCalleAlma: AppIntent {
    static var title: LocalizedStringResource = "Modo calle"
    static var description = IntentDescription("Enciende o apaga el Modo calle de Alma: con audífonos y el teléfono bloqueado, dices «Alma» y una frase.")
    static var openAppWhenRun: Bool = true

    @Parameter(title: "Encender")
    var encender: Bool?

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        if UIApplication.shared.applicationState != .active { try? await Task.sleep(nanoseconds: 800_000_000) }
        let m = ModoCalle.shared
        let on = encender ?? !m.encendido
        m.poner(on, por: .siri)
        // Encender pide permisos y carga el detector: se espera un poco para decir lo que de verdad pasó.
        if on { try? await Task.sleep(nanoseconds: 1_500_000_000) }
        let frase: String
        // Ya escucha «Alma»: lo confirma Alma con su voz (cuando Siri suelta el audio); Siri no dice nada con la suya.
        if on, m.encendido { _ = m.decirDeFuera("Modo calle encendido."); return .result(dialog: "") }
        if m.encendido == on { frase = "Modo calle apagado." }
        else { frase = on ? "Estoy encendiendo el Modo calle; si no queda, ábrelo en Alma." : "No pude apagar el Modo calle; ábrelo en Alma." }
        return .result(dialog: "\(frase)")
    }
}

struct MandaleAAlma: AppIntent {
    static var title: LocalizedStringResource = "Mándale a Alma"
    static var description = IntentDescription("Le escribe a Alma en tu chat, como si lo escribieras en la app, y te dice lo que contestó.")

    @Parameter(title: "Mensaje", requestValueDialog: "¿Qué le mando a Alma?")
    var texto: String

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let r = await ChatAlma.enviar(texto)
        // Con el Modo calle encendido, la respuesta la dice Alma con su voz (al soltar Siri el audio), no Siri.
        if await MainActor.run(body: { ModoCalle.shared.decirDeFuera(r) }) { return .result(dialog: "") }
        return .result(dialog: "\(r)")
    }
}

struct NuevoCentroAlma: AppIntent {
    static var title: LocalizedStringResource = "Nuevo centro del estabilizador"
    static var description = IntentDescription("Alma fija el centro del estabilizador donde mira ahora la pantalla y lo mantiene ahí.")
    static var openAppWhenRun: Bool = true

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        if UIApplication.shared.applicationState != .active { try? await Task.sleep(nanoseconds: 800_000_000) }
        let s = EstabilizadorServicio.shared
        guard s.estaConectado, s.postura != nil else { return .result(dialog: "El estabilizador no está conectado a Alma.") }
        s.nuevoCentroAhora(por: "Siri")
        if !s.mantener { s.ponerMantener(true) }
        return .result(dialog: "Listo: tu nuevo centro.")
    }
}

/// Ordenar el teléfono (OrdenarVista.swift): abre la pantalla; Juan analiza y decide ahí. Nada se borra desde Siri.
struct OrdenarTelefonoAlma: AppIntent {
    static var title: LocalizedStringResource = "Ordenar mi teléfono"
    static var description = IntentDescription("Abre Ordenar el teléfono en Alma: tus fotos y archivos por categorías, y lo que puedes liberar. Nada se borra sin tu sí.")
    static var openAppWhenRun: Bool = true

    @MainActor
    func perform() async throws -> some IntentResult {
        if UIApplication.shared.applicationState != .active { try? await Task.sleep(nanoseconds: 800_000_000) }
        NotificationCenter.default.post(name: .abrirOrdenar, object: nil)
        return .result()
    }
}

/// La Cámara de Alma desde fuera de la app (Juan, 14-dic-2026): Siri («Cámara de Alma»), la app Atajos (de ahí se pone como
/// ícono propio en la pantalla de inicio) y el Botón de Acción. Abre lo mismo que alma://camara (AccionRapida.swift).
struct AbrirCamaraAlma: AppIntent {
    static var title: LocalizedStringResource = "Abrir la Cámara de Alma"
    static var description = IntentDescription("Abre Alma directo en su Cámara: tus rollos, fotos, videos y Moments.")
    static var openAppWhenRun: Bool = true

    @MainActor
    func perform() async throws -> some IntentResult {
        AccionRapida.pedir(.camara)
        return .result()
    }
}

/// Grabar un Moment al instante (Camino › Capture a moment, Juan 22-dic-2026): Siri («Graba un Moment con Alma»), la app
/// Atajos y el Botón de Acción. Abre la Cámara en Moments y graba sola como un toque: 5 s en cámara lenta; luego se escoge el
/// tramo como siempre. Lo mismo que alma://camara?tipo=moments&grabar=1 (AccionRapida.swift).
struct GrabarMomentAlma: AppIntent {
    static var title: LocalizedStringResource = "Grabar un Moment"
    static var description = IntentDescription("Abre la Cámara de Alma y graba un Moment al instante: 5 segundos en cámara lenta.")
    static var openAppWhenRun: Bool = true

    @MainActor
    func perform() async throws -> some IntentResult {
        AccionRapida.pedir(.moment)
        return .result()
    }
}

/// El Modo Alice desde el botón de Acción del iPhone (Juan, 14-dic-2026: «cuando lo apachemos se activa el modo Alice»):
/// se elige en Ajustes › Botón de Acción › Atajo › Alma › «Modo Alice»; también Siri («Traduce con Alma») y la app Atajos.
/// Abre lo mismo que alma://alice (AccionRapida.swift): la pantalla del Modo Alice, que lo enciende al aparecer
/// (ModoAliceVista, onAppear). Si ya está encendido, solo se pone a la vista; con la app cerrada, espera a que esté lista.
struct ModoAliceAlma: AppIntent {
    static var title: LocalizedStringResource = "Modo Alice: traducir con Alma"
    static var description = IntentDescription("Abre Alma y enciende el Modo Alice: la traducción en vivo al oído.")
    static var openAppWhenRun: Bool = true

    @MainActor
    func perform() async throws -> some IntentResult {
        AccionRapida.pedir(.alice)
        return .result()
    }
}

/// Las frases de Siri (llevan el nombre de la app). Salen solas en Atajos y en el botón de acción.
struct AtajosDeAlma: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: PreguntarleAAlma(),
                    phrases: ["Pregúntale a \(.applicationName)", "Pregunta a \(.applicationName)", "Habla con \(.applicationName)"],
                    shortTitle: "Pregúntale a Alma", systemImageName: "waveform")
        AppShortcut(intent: ModoCalleAlma(),
                    phrases: ["Modo calle de \(.applicationName)", "Activa el modo calle de \(.applicationName)", "\(.applicationName) modo calle"],
                    shortTitle: "Modo calle", systemImageName: "figure.walk")
        AppShortcut(intent: MandaleAAlma(),
                    phrases: ["Mándale a \(.applicationName)", "Escríbele a \(.applicationName)", "Manda un mensaje a \(.applicationName)"],
                    shortTitle: "Mándale a Alma", systemImageName: "paperplane")
        AppShortcut(intent: NuevoCentroAlma(),
                    phrases: ["Nuevo centro en \(.applicationName)", "Centra el estabilizador en \(.applicationName)", "\(.applicationName) nuevo centro"],
                    shortTitle: "Nuevo centro", systemImageName: "scope")
        AppShortcut(intent: AbrirCamaraAlma(),
                    phrases: ["Cámara de \(.applicationName)", "Abre la cámara de \(.applicationName)", "Abrir la cámara de \(.applicationName)"],
                    shortTitle: "Cámara de Alma", systemImageName: "camera")
        AppShortcut(intent: GrabarMomentAlma(),
                    phrases: ["Graba un Moment con \(.applicationName)", "Moment de \(.applicationName)", "\(.applicationName) graba un Moment"],
                    shortTitle: "Grabar un Moment", systemImageName: "camera.aperture")
        AppShortcut(intent: ModoAliceAlma(),
                    phrases: ["Traduce con \(.applicationName)", "Modo Alice de \(.applicationName)", "Activa el modo Alice de \(.applicationName)", "\(.applicationName) traduce"],
                    shortTitle: "Modo Alice", systemImageName: "translate")
        AppShortcut(intent: OrdenarTelefonoAlma(),
                    phrases: ["Ordena mi teléfono con \(.applicationName)", "Ordenar mi teléfono en \(.applicationName)", "\(.applicationName) ordena mi teléfono"],
                    shortTitle: "Ordenar el teléfono", systemImageName: "folder.badge.gearshape")
    }
}

/// El chat con Alma desde fuera de la pantalla (Mándale a Alma y la respuesta a un aviso por Siri, RespuestaSiri.swift): la
/// misma acción del cuadro de texto de la app. Una sola función manda (mandar); cada uno decide qué decir con el resultado.
enum ChatAlma {
    static func enviar(_ texto: String) async -> String {
        let t = texto.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return "No me dijiste qué mandarle a Alma." }
        switch await mandar(t) {
        case .listo(let alma): return alma.isEmpty ? "Listo, se lo mandé a Alma." : ModoCalle.corto(alma, palabras: 60)
        case .sinSesion: return "Abre Alma una vez con tu sesión para que pueda mandarle mensajes."
        case .fallo: return "No pude mandárselo a Alma ahora. Intenta otra vez."
        // Se cortó la espera, no el pedido: el Hub lo sigue y la respuesta queda en el chat.
        case .tarde: return "Se lo mandé a Alma; te contesta en el chat."
        case .sinRed: return "No pude conectar con Alma. Revisa tu internet."
        }
    }

    /// Manda `texto` al chat de Juan con Alma (opEnviar, canal «app»), con la sesión guardada en el llavero. `extra` se suma al
    /// pedido (la respuesta por Siri: la marca «via» y el tema del aviso, RespuestaSiriReglas.pedido); no pisa lo de siempre.
    static func mandar(_ texto: String, extra: [String: String] = [:]) async -> EnvioAlma {
        let t = texto.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = Llave.leer("voz_url"), let token = Llave.leer("voz_token"), let sesion = Llave.leer("voz_sesion"), let u = URL(string: url) else {
            return .sinSesion
        }
        var b: [String: Any] = ["hub": 1, "action": "opEnviar", "texto": t, "canal": "app", "token": token, "session": sesion, "app": "alma"]
        for (k, v) in extra where b[k] == nil { b[k] = v }
        if let email = correo(sesion) { b["email"] = email }
        var r = URLRequest(url: u); r.httpMethod = "POST"; r.timeoutInterval = 25
        r.setValue("text/plain;charset=utf-8", forHTTPHeaderField: "Content-Type")
        r.httpBody = try? JSONSerialization.data(withJSONObject: b)
        do {
            let (d, _) = try await URLSession.shared.data(for: r)
            let j = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any]
            guard (j?["ok"] as? Bool) == true else { return .fallo }
            return .listo(alma: (j?["alma"] as? [String: Any])?["texto"] as? String ?? "")
        } catch let e as URLError where e.code == .timedOut {
            return .tarde
        } catch {
            return .sinRed
        }
    }

    /// El correo de la sesión firmada (va dentro, en base64), como lo manda el Modo calle.
    private static func correo(_ s: String) -> String? {
        guard let i = s.lastIndex(of: ".") else { return nil }
        var b = String(s[..<i]).replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        while b.count % 4 != 0 { b += "=" }
        guard let d = Data(base64Encoded: b), let j = try? JSONSerialization.jsonObject(with: d) as? [String: Any] else { return nil }
        if let p = j["p"] as? [String: Any], let e = p["email"] as? String, !e.isEmpty { return e }
        return j["e"] as? String
    }
}
