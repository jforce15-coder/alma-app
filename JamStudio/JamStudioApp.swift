import SwiftUI
import WebKit

/// Jam Studio, la primera App aparte del Ecosistema de Alma (Juan, 16-dic-2026; Hub: Decisión 065; las reglas: JamReglas.swift).
/// Es una Cáscara: abre la página de Jam Studio del Hub a pantalla completa, sin barras, con la misma pantalla de página
/// completa de la Sala (Alma/PaginaCompleta.swift, compartida). La página es una sola, la del Hub: aquí no hay copia.
///   · Nada de Alma: sin sesión, sin llaves, sin roles, sin datos del negocio, sin puente con la página, sin Los 4 ni la
///     llamada. Lo que la página puede cargar lo dice JamReglas.contenido; lo demás no entra.
///   · El micrófono se pide una sola vez (la pregunta de iOS): la página no vuelve a preguntar, porque la app se lo da solo a
///     Jam Studio (JamReglas.concedeMicrofono). Suena aunque el iPhone esté en silencio: la página pone su sonido en modo
///     reproducción y aquí suena sin toque previo.
///   · Sin internet la página no abre (viene del Hub): sale «No se pudo abrir» con «Reintentar».
@main
struct JamStudioApp: App {
    var body: some Scene {
        WindowGroup { JamVista() }
    }
}

struct JamVista: View {
    @Environment(\.scenePhase) private var fase
    @State private var estado: PaginaCompleta.Estado = .cargando
    @State private var intento = 0

    var body: some View {
        ZStack {
            Color(red: 0x0E / 255, green: 0x0E / 255, blue: 0x0D / 255).ignoresSafeArea()
            PaginaCompleta(direccion: JamReglas.pagina, reglas: JamVista.reglas, alEstado: { estado = $0 })
                .id(intento)
                .ignoresSafeArea()
                .opacity(estado == .fallo ? 0 : 1)
            if estado == .fallo {
                VStack(spacing: 14) {
                    Text(JamReglas.nombre)
                        .font(.system(size: 30, weight: .regular, design: .serif))
                        .foregroundStyle(.white.opacity(0.92))
                    Text("No se pudo abrir. Revisa tu conexión a internet.")
                        .font(.system(size: 15))
                        .foregroundStyle(.white.opacity(0.6))
                        .multilineTextAlignment(.center)
                    Button { reintentar() } label: {
                        Text("Reintentar")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(.black)
                            .padding(.horizontal, 26).padding(.vertical, 12)
                            .background(Capsule().fill(Color.white.opacity(0.92)))
                    }
                    .padding(.top, 6)
                }
                .padding(.horizontal, 32)
            }
        }
        .statusBarHidden(true)
        .persistentSystemOverlays(.hidden)
        .preferredColorScheme(.dark)
        // Al volver a la app después de un fallo (ya hay internet), se intenta de nuevo sola.
        .onChange(of: fase) { _, nueva in
            if nueva == .active, estado == .fallo { reintentar() }
            if nueva == .active { rotarIcono() }
        }
        .onAppear { rotarIcono() }
    }

    /// El ícono de la semana (JamReglas.instrumento: trompeta, saxofón y piano en rotación; Juan, 16-dic-2026). Solo se
    /// cambia si no es el que ya tiene: iOS avisa con su mensajito, así que pasa una vez por semana como mucho.
    private func rotarIcono() {
        let app = UIApplication.shared
        guard app.supportsAlternateIcons,
              let quiere = JamReglas.cambiaIcono(actual: app.alternateIconName, en: Date()) else { return }
        app.setAlternateIconName(quiere) { _ in }
    }

    private func reintentar() {
        estado = .cargando
        intento += 1
    }

    /// Las reglas de Jam Studio para la página completa: todo sale de JamReglas. Solo su página; nada se abre fuera; el
    /// micrófono solo para ella; sin mensajes de la página a la app; y lo que la página carga pasa por la lista de JamReglas.
    static var reglas: PaginaCompleta.Reglas {
        PaginaCompleta.Reglas(
            agente: JamReglas.agente,
            dominio: JamReglas.dominio,
            navegacion: { u, principal in JamReglas.navegacion(u, principal: principal) == .sigue ? .sigue : .nada },
            abreVentanasFuera: false,
            concedeMedios: { protocolo, host, principal, tipo in
                JamReglas.concedeMicrofono(protocolo: protocolo, host: host, principal: principal, medio: JamVista.medio(tipo))
            },
            contenido: PaginaCompleta.Contenido(id: JamReglas.contenidoID, json: JamReglas.contenidoJSON))
    }

    /// Lo que pide la página, en palabras de JamReglas. Lo que no se conoce cuenta como «los dos» (no se da).
    static func medio(_ tipo: WKMediaCaptureType) -> JamReglas.Medio {
        switch tipo {
        case .microphone: return .microfono
        case .camera: return .camara
        case .cameraAndMicrophone: return .ambos
        @unknown default: return .ambos
        }
    }
}
