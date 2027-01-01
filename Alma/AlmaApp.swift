import SwiftUI
import UIKit

/// Alma · navegador con Alma integrada.
/// Abre cualquier página (las apps de Spacio AM, GitHub, Google…) y tiene a Alma a un toque, con la página como contexto.
@main
struct AlmaApp: App {
    @StateObject private var navegador = Navegador()
    // Responderle a Alma por Siri (Juan, 10-dic-2026, RespuestaSiri.swift): la respuesta de Juan a un aviso anunciado llega
    // al delegado (application(_:handlerFor:)) aunque la app esté cerrada.
    @UIApplicationDelegateAdaptor(AlmaDelegado.self) private var delegado

    init() {
        EscaneoModelo.limpiaRestos()   // fotos a medias de un escaneo que se cortó
        // Con un anillo ya conectado antes, se retoma la conexión desde el arranque (también si iOS despierta la app por él).
        if Anillo.hayGuardado { _ = Anillo.shared; _ = AnilloAlma.shared }   // AnilloAlma: lo que Alma sabe del anillo (batería, pasos, ritmo)
        // Llave del anillo (LlaveAnillo.swift): encendida, Alma empieza cerrada y se abre con el anillo cerca o con Face ID.
        if LlaveAnillo.encendidaGuardada { _ = LlaveAnillo.shared }
        // Servicio del estabilizador (EstabilizadorServicio.swift): con un DJI Osmo ya guardado por el explorador, Alma lo busca
        // sola y aplica el reposo y el Sport automáticos y el giro de la pantalla con M ×2.
        if EstabilizadorServicio.hayGuardado { _ = EstabilizadorServicio.shared }
        // Notificaciones push (Ticket #28, PushAlma.swift): si el Hub ya dio con qué registrarse, OneSignal arranca desde el inicio.
        PushAlma.shared.arrancar()
        // «Alma con el anillo»: la app queda lista para que dos toques del anillo enciendan o apaguen el modo conferencia, también con el teléfono bloqueado.
        VozNativa.shared.arrancarSiHaceFalta()
        // El porqué de un cierre (guardia 21-nov-2026, FalloApp.swift): el informe de fallo de iOS y la excepción que tumbó la
        // app llegan al registro de la voz y al Hub apenas se vuelve a abrir.
        FalloApp.shared.empezar()
        // El audio de una reunión que quedó a medias (la app se cerró) se borra al abrir (Conferencia.swift).
        Conferencia.borrarAudioViejo()
        // Voz de respaldo (Hub #657, Senal.swift): la señal de internet se vigila desde el inicio; lo guardado sin internet se manda.
        Senal.shared.empezar()
        // Lo de hoy en el teléfono (Hub Decisión 173, LoDeHoy.swift): al volver al frente pide al Hub la copia cifrada para usar sin internet.
        LoDeHoy.shared.empezar()
        // Modo compañero con sonido (Hub #727, Retransmision.swift): si está encendido en este dispositivo, busca la llamada del otro.
        Retransmision.shared.arrancar()
        // Una voz a la vez (Hub vivo.js, Companero.swift): el iPhone avisa al Hub que está activo; el iPad no abre otra por voz.
        Companero.shared.arrancar()
        // Sesiones de los 4 (SesionAgente.swift, Hub sesiones.js): con la app abierta, late para que el Hub sepa qué aparato
        // corre los pasos de las pestañas de agente (el iPad si está abierto; si no, el iPhone).
        SesionesAgentes.shared.arrancar()
    }

    var body: some Scene {
        WindowGroup {
            RaizCaptura()
                .environmentObject(navegador)
                // alma://abrir?u=<enlace> (atajo de Compartir de iOS) o alma://https://… · alma://calle?on=1|0 (Modo calle) · alma://alice (Modo Alice) · alma://camara (Cámara de Alma) · alma://clubs (Clubs)
                // Un archivo («Compartir» o «Abrir en Alma» desde Archivos, Mail…): queda cargado en el chat del inicio (ArchivosEntrada.swift)
                // alma://spotify-login (la vuelta de Spotify al dar permiso) · alma://spotify (Ajustes → Música → Spotify en la app)
                // alma://ordenar (Ordenar el teléfono: fotos y archivos, OrdenarVista.swift) · alma://isla?tipo=… (un toque en la isla)
                // Enlace universal (Juan, 5-dic-2026): https://hub.spacioam.com/alma/… tocado en Mensajes, WhatsApp, Mail o Notas
                // llega aquí (iOS lo manda a .onOpenURL) y se abre en esa página; otro dominio o ruta se ignora (EnlaceUniversalReglas).
                // La Sala de Alma (SalaVista.swift): alma://sala?s=… o alma://abrir?u=<enlace de la sala> abre la pantalla Sala, sin barras.
                .onOpenURL { u in AlmaApp.abrirEnlace(u, navegador) }
                // Un control de Alma en el Centro de control (ControlesAbre.swift): la acción de su ficha (ControlesReglas).
                .onReceive(NotificationCenter.default.publisher(for: .controlAlma)) { n in
                    if let a = n.object as? ControlesReglas.Accion { ControlesAbre.hacer(a, navegador) }
                }
                // Cuando Alma vuelve al frente se borran las fotos a medias de un escaneo cortado; nunca con uno en curso (EscaneoVista.swift).
                .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in EscaneoModelo.limpiaRestos() }
        }
    }
}

extension AlmaApp {
    /// Un enlace que llega a la app (.onOpenURL), o el de un control del Centro de control (ControlesAbre): un solo camino.
    @MainActor
    static func abrirEnlace(_ u: URL, _ navegador: Navegador) {
        if let s = SalaReglas.desdeEnlace(u) { NotificationCenter.default.post(name: .abrirSala, object: nil, userInfo: ["url": s]) }   // la pantalla Sala (SalaVista.swift)
        else if let d = EnlaceUniversalReglas.destino(u) { navegador.abrir(texto: d.absoluteString) }
        // Una figura propia (.almafigura) abre en Health y se queda en el teléfono: nunca va al chat, que manda al Hub lo que recibe.
        else if u.isFileURL, CuerpoPropioReglas.esFigura(u.lastPathComponent) {
            guard SaludCuenta.puede else {   // Health es solo de Juan: con otra cuenta no se lee, y la copia que iOS dejó se borra
                if u.path.contains("/Inbox/") { try? FileManager.default.removeItem(at: u) }
                return
            }
            NotificationCenter.default.post(name: .manosAlma, object: nil)
            NotificationCenter.default.post(name: .abrirSalud, object: nil)
            CuerpoPropioModelo.shared.trae(u)
        }
        else if u.isFileURL { AlmaApp.recibirArchivo(u, navegador) }
        else if SpotifyReglas.esRedirect(u) { SpotifyAlma.shared.abrir(u) }
        else if SpotifyReglas.esPantalla(u) { NotificationCenter.default.post(name: .abrirSpotify, object: nil) }
        else if u.host?.lowercased() == "calle" { ModoCalle.shared.abrirEnlace(u) }
        else if u.host?.lowercased() == "alice" { NotificationCenter.default.post(name: .abrirAlice, object: nil) }   // Modo Alice (Hub #988)
        else if u.host?.lowercased() == "camara" {   // Cámara de Alma (CamaraVista.swift): directo a la cámara en vivo
            // alma://camara?tipo=moments (el control «Moment»): la cámara abre en ese tipo, lista para grabar.
            CamaraEnVivo.tipoAlAbrir = ControlesReglas.tipoCamara(u).flatMap { MomentsReglas.Tipo(rawValue: $0) }
            // alma://camara?tipo=moments&grabar=1 (Grabar un Moment, Juan 22-dic-2026): además graba sola, como un toque.
            if AccionRapidaReglas.pideGrabar(u) { CamaraEnVivo.tipoAlAbrir = .moments; CamaraEnVivo.grabarAlAbrir = Date() }
            NotificationCenter.default.post(name: .abrirCamara, object: nil)
        }
        else if u.host?.lowercased() == "salud-escena" {   // La cámara baja a Health: se prende o se apaga para probarla (Health/EscenaSalud.swift)
            guard SaludCuenta.puede else { return }
            UserDefaults.standard.set(!EscenaSalud.prendida, forKey: EscenaSalud.llave)
            EscenaSalud.shared.corta()
            navegador.webDelInicio.reload()
        }
        else if u.host?.lowercased() == "clubs" { NotificationCenter.default.post(name: .abrirClubs, object: nil) }   // Clubs (Alma/ClubsEnAlma.swift, Hub Decisión 067)
        else if ActividadReglas.esIsla(u) { IslaActividades.abrir(u, navegador) }   // un toque en la isla (Actividades en vivo, IslaAlma)
        else if OrdenarReglas.esPantalla(u) { NotificationCenter.default.post(name: .abrirOrdenar, object: nil) }   // Ordenar el teléfono (OrdenarVista.swift)
        else if ProgresoReglas.esPantalla(u) {   // Progreso de cada pedido (ProgresoVista.swift): el toque en un fijado de la isla
            NotificationCenter.default.post(name: .abrirProgreso, object: nil, userInfo: ProgresoReglas.idDe(u).map { ["id": $0] })
        }
        // Alma como navegador por defecto (Juan, 17-dic-2026; PestanasReglas.entrante): un enlace web de otra app va directo a
        // esa dirección, en una pestaña nueva (o en la de Alma si es de Spacio AM). Llega solo si iOS tiene a Alma como
        // navegador por defecto (permiso com.apple.developer.web-browser, interruptor NAVEGADOR_POR_DEFECTO en testflight.yml).
        else if let e = PestanasReglas.entrante(u) { NotificationCenter.default.post(name: .manosAlma, object: nil); navegador.abrirEntrante(e) }
        else { navegador.abrir(desdeEnlace: u) }
    }

    /// Lee el archivo que iOS le pasó a la app (con permiso de acceso si viene de otra app) y lo deja cargado en el chat del
    /// inicio, como soltarlo en la pantalla. Lo que no sirve (tipo, tamaño) se dice en el chat. La copia de iOS se borra.
    static func recibirArchivo(_ u: URL, _ nav: Navegador) {
        let acceso = u.startAccessingSecurityScopedResource()
        defer { if acceso { u.stopAccessingSecurityScopedResource() } }
        let nombre = u.lastPathComponent
        let js: String
        if let d = try? Data(contentsOf: u, options: .mappedIfSafe) {
            switch ArchivosEntrada.js(nombre: nombre, datos: d) {
            case .listo(let j): js = j
            case .noSirve(let t): js = ArchivosEntrada.jsAviso(t)
            }
        } else { js = ArchivosEntrada.jsAviso("No pude leer «\(nombre)».") }
        if u.path.contains("/Inbox/") { try? FileManager.default.removeItem(at: u) }   // la copia que iOS dejó en la app
        NotificationCenter.default.post(name: .manosAlma, object: nil)   // si la pantalla de la llamada estaba encima, se baja
        nav.alInicio(js)
    }
}

extension Color {
    /// Colores de la marca (Spacio AM · design system).
    static let almaCoral = Color(red: 0xE9 / 255, green: 0x82 / 255, blue: 0x6A / 255)
    static let almaTinta = Color(red: 0x3E / 255, green: 0x3F / 255, blue: 0x3F / 255)
    static let almaFondo = Color(red: 0xF5 / 255, green: 0xF3 / 255, blue: 0xF0 / 255)
    static let almaBorde = Color(red: 0xD8 / 255, green: 0xD4 / 255, blue: 0xCE / 255)
}

/// Solo en la rama de capturas (nunca en main): abre directo la pantalla que dice CAPTURA, en el simulador.
private struct RaizCaptura: View {
    var body: some View {
        pantalla.onAppear {
            // Como si Alma dejara de estar al frente: lo del cuerpo se tapa.
            if ProcessInfo.processInfo.environment["CAPTURA_TAPA"] == "1" { Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { _ in NotificationCenter.default.post(name: UIApplication.willResignActiveNotification, object: nil) } }
        }
    }
    @ViewBuilder private var pantalla: some View {
        switch ProcessInfo.processInfo.environment["CAPTURA"] {
        case "salud": SaludVista()
        case "figura": SaludVista().onAppear {
            let e = ProcessInfo.processInfo.environment
            CuerpoPropioModelo.shared.trae(URL(fileURLWithPath: e["CAPTURA_FIGURA"] ?? ""))
            if e["CAPTURA_USA"] == "1" { Task { while CuerpoPropioModelo.shared.nueva == nil { try? await Task.sleep(for: .seconds(1)) }; try? await Task.sleep(for: .seconds(2)); CuerpoPropioModelo.shared.usa() } }
        }
        case "hoja": SaludVista().sheet(isPresented: .constant(true)) { CuerpoPropioHoja() }
        case "acostado": SaludVista().onAppear {
            for e in UIApplication.shared.connectedScenes { (e as? UIWindowScene)?.requestGeometryUpdate(.iOS(interfaceOrientations: .landscapeRight)) { _ in } }
        }
        case "escena", "escena-acostado":
            let e = ProcessInfo.processInfo.environment
            ZStack {
                LinearGradient(colors: [Color(red: 0.35, green: 0.44, blue: 0.58), Color(red: 0.66, green: 0.52, blue: 0.47)], startPoint: .top, endPoint: .bottom).ignoresSafeArea()
                Circle().fill(.white).frame(width: 250).offset(y: -70 - 844 * CGFloat(Double(e["CAPTURA_USA"] ?? "") ?? 0))
                VStack { Spacer(); Capsule().fill(.white.opacity(0.5)).frame(height: 58).padding(.horizontal, 16).padding(.bottom, 8) }
                EscenaSaludCapa(enInicio: true)
            }.onAppear {
                if e["CAPTURA"] == "escena-acostado" { for s in UIApplication.shared.connectedScenes { (s as? UIWindowScene)?.requestGeometryUpdate(.iOS(interfaceOrientations: .landscapeRight)) { _ in } } }
                EscenaSalud.shared.captura(Double(e["CAPTURA_USA"] ?? "") ?? 1, acostado: e["CAPTURA"] == "escena-acostado")
            }
        case "mejorar": EscaneoVista()
        case "masdatos", "detalle": DatosCaptura()
        case "cuenta", "cuenta-escena": CambiaCuenta()
        default: ContentView()
        }
    }
}

/// «Más datos» o el detalle del ritmo.
private struct DatosCaptura: View {
    @StateObject private var m = SaludModelo()
    var body: some View {
        if ProcessInfo.processInfo.environment["CAPTURA"] == "detalle" { Color.white.sheet(isPresented: .constant(true)) { DetalleVista(m: m, medida: .ritmo, conectar: {}) } } else { SaludMasDatos(m: m) }
    }
}

/// Health abierto con «Mi cuerpo» encima; a los 12 s llega otra cuenta: tiene que quedar solo el fondo. Luego se pide otra vez.
private struct CambiaCuenta: View {
    @State private var salud = false
    @State private var dice = "abriendo"
    private let escena = ProcessInfo.processInfo.environment["CAPTURA"] == "cuenta-escena"
    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(red: 0.35, green: 0.44, blue: 0.58), Color(red: 0.66, green: 0.52, blue: 0.47)], startPoint: .top, endPoint: .bottom).ignoresSafeArea()
            Text(dice).font(.system(size: 40, weight: .bold)).foregroundStyle(.white).multilineTextAlignment(.center)
            EscenaSaludCapa(enInicio: true)
        }
        .fullScreenCover(isPresented: $salud) { SaludVista(cierra: { salud = false }) }
        .onReceive(NotificationCenter.default.publisher(for: .abrirSalud)) { _ in if SaludCuenta.puede, !EscenaSalud.shared.montada { salud = true } }
        .task {
            UserDefaults.standard.set(true, forKey: EscenaSalud.llave)
            if escena { _ = EscenaSalud.shared.pedir(1) } else { NotificationCenter.default.post(name: .abrirSalud, object: nil) }
            try? await Task.sleep(for: .seconds(8))
            let abierta = salud || EscenaSalud.shared.montada
            try? await Task.sleep(for: .seconds(4))
            // Una figura a medio traer justo cuando cambia la cuenta.
            CuerpoPropioModelo.shared.trae(URL(fileURLWithPath: ProcessInfo.processInfo.environment["CAPTURA_FIGURA"] ?? ""))
            let traia = CuerpoPropioModelo.shared.trayendo
            SaludCuenta.falsa = "otra@ejemplo.com"; SaludCuenta.cambio(desde: "uno@ejemplo.com")
            try? await Task.sleep(for: .seconds(3))
            SaludCuenta.falsa = nil
            NotificationCenter.default.post(name: .abrirSalud, object: nil)
            let pudo = EscenaSalud.shared.pedir(1)
            try? await Task.sleep(for: .seconds(2))
            let w = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow?.rootViewController }.first
            let encima = w?.presentedViewController != nil
            let c = CuerpoPropioModelo.shared, disco = FileManager.default.fileExists(atPath: FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("CuerpoPropio/nueva.almafigura").path)
            dice = "traía \(traia)\nen memoria \(c.nueva != nil || c.figura != nil || c.trayendo)\nen disco \(disco)\nabierta \(abierta)\nsigue \(salud || EscenaSalud.shared.montada)\nencima \(encima)\notra cuenta \(pudo)"
        }
    }
}
