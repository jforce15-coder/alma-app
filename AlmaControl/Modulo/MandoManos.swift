#if canImport(CellUseRuntime)
import CellUse
import CellUseRuntime
import CoreGraphics
import DeviceHubClient
import DeviceHubCore
import DeviceHubLive
import Foundation
import MandoC

/// Las manos: la única parte que conoce las piezas de afuera (CellUse, CellUseRuntime y CellUseTunnel). Conecta con el
/// propio teléfono, entrega la última foto de la pantalla y hace una acción a la vez.
@MainActor final class MandoManos {
    struct Fallo: Error { let texto: String }
    struct Foto: @unchecked Sendable { let imagen: CGImage; let cuando: Date }

    private let conexion: CellUseConnection
    private(set) var foto: Foto?
    var alCambiar: ((PhoneConnectionState) -> Void)? {
        get { conexion.onStateChange }
        set { conexion.onStateChange = newValue }
    }
    var estado: PhoneConnectionState { conexion.state }
    var lista: Bool { conexion.state.isReady }

    init() throws {
        let paquete = Bundle.main.bundleIdentifier ?? "com.spacioam.alma"
        conexion = try CellUseConnection(
            configuration: .init(appName: "Alma", providerBundleIdentifier: paquete + ".tunel",
                                 pairingService: paquete + ".mando.vinculo"),
            nativeSessions: try .deviceHubLive(probeScreenshots: true))
        conexion.onFrame = { [weak self] f in
            guard f.metadata.orientation == .portrait else { return }
            self?.foto = Foto(imagen: f.image, cuando: f.metadata.receivedAt)
        }
    }

    func conectar(aparato: String? = nil) { Self.borrarError(); conexion.connect(deviceID: aparato) }
    func vincular() { Self.borrarError(); conexion.pair() }
    /// El nombre del último error, para el diagnóstico (MandoDiagnostico). Sin datos: solo su nombre o su número.
    static var error: String { CellUseConnection.almaError }
    private static func borrarError() { CellUseConnection.almaBorrarError() }
    /// Las piezas de Apple ya están y se puede tocar: falta la foto.
    var alPreparar: (() -> Void)? {
        get { conexion.almaPreparado }
        set { conexion.almaPreparado = newValue }
    }
    func desconectar() async { await conexion.disconnect(); foto = nil }

    /// `sigue` se pregunta antes de cada parte del gesto: si alguien tocó «Parar», el dedo se levanta a la mitad.
    func hacer(_ accion: MandoAccion, sobre foto: Foto?, sigue: @MainActor () -> Bool) async throws {
        guard sigue() else { throw CancellationError() }
        guard lista, let sesion = conexion.almaSession else { throw Fallo(texto: "Se cortó la conexión con la pantalla.") }
        switch accion {
        case .esperar(let s): try await Task.sleep(for: .seconds(s))
        case .inicio: try await sesion.command(.buttonTap(.home))
        case .abrir(let app): try await abrir(app, sigue: sigue)
        case .tocar(let x, let y): try await entregar(.tap(x: x, y: y), foto, sesion, sigue)
        case .escribir(let t): try await entregar(.typeText(t), foto, sesion, sigue)
        case .deslizar(let hacia):
            let gesto: PhoneAction = switch hacia {
            case .arriba: .swipe(fromX: 0.5, fromY: 0.72, toX: 0.5, toY: 0.32, duration: 0.35)
            case .abajo: .swipe(fromX: 0.5, fromY: 0.32, toX: 0.5, toY: 0.72, duration: 0.35)
            case .izquierda: .swipe(fromX: 0.8, fromY: 0.5, toX: 0.25, toY: 0.5, duration: 0.3)
            case .derecha: .swipe(fromX: 0.2, fromY: 0.5, toX: 0.75, toY: 0.5, duration: 0.3)
            }
            try await entregar(gesto, foto, sesion, sigue)
        }
    }

    private func entregar(_ gesto: PhoneAction, _ foto: Foto?, _ sesion: DeviceSession, _ sigue: @MainActor () -> Bool) async throws {
        guard let foto else { throw Fallo(texto: "No tengo una foto de la pantalla.") }
        let ancho = foto.imagen.width, alto = foto.imagen.height
        try await PhoneInputDelivery.deliver(gesto, settleVertical: true, contextIsValid: {
            // La pantalla tiene que seguir viva y del mismo tamaño; una foto vieja no autoriza un toque.
            guard sigue(), self.lista, let ultima = self.foto else { return false }
            return ultima.imagen.width == ancho && ultima.imagen.height == alto && Date().timeIntervalSince(ultima.cuando) < 3
        }, send: { evento in
            try await sesion.command(CellUseRuntime.nativeCommand(evento, width: ancho, height: alto))
        })
    }

    /// Trae al frente una app de la lista. Adaptado de PairedLauncher (skydive-ios, Apache 2.0). Nunca repite un pedido.
    private func abrir(_ app: MandoApp, sigue: @MainActor () -> Bool) async throws {
        guard skydive_launch_available() else { throw Fallo(texto: "Este iPhone no me deja abrir apps todavía. Desconecta y conecta otra vez.") }
        let pedido = skydive_launch_begin(app.numero)
        guard pedido != 0 else { throw Fallo(texto: "No pude pedir que se abra \(app.nombre).") }
        defer { _ = skydive_launch_poll(pedido, true) }
        let tope = ContinuousClock.now.advanced(by: .seconds(4))
        while ContinuousClock.now < tope {
            guard sigue() else { throw CancellationError() }
            switch skydive_launch_poll(pedido, false) {
            case 1: return
            case 0: try await Task.sleep(for: .milliseconds(20))
            case -3: throw Fallo(texto: "\(app.nombre) no se abrió. ¿Está instalada en este iPhone?")
            default: throw Fallo(texto: "\(app.nombre) no se abrió. Prueba otra vez.")
            }
        }
        throw Fallo(texto: "\(app.nombre) tardó demasiado en abrir.")
    }
}
#endif
