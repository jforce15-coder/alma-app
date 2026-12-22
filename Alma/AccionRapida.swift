import UIKit

/// Abrir la Cámara de Alma desde fuera de la app (Juan, 14-dic-2026; reglas en AccionRapidaReglas.swift): la acción rápida
/// del ícono («Cámara») y el atajo de la app «Abrir la Cámara de Alma» (IntentsAlma.swift) pasan por aquí. Se abre igual que
/// alma://camara: la notificación .abrirCamara, que ContentView recibe para poner la Cámara a pantalla completa.
/// El atajo «Modo Alice» (el botón de Acción) también pasa por aquí: .abrirAlice, lo mismo que alma://alice (ContentView pone
/// ModoAliceVista, que enciende el Modo Alice al aparecer).
/// «Grabar un Moment» (la acción rápida y el atajo GrabarMomentAlma) también: abre la Cámara en Moments y graba sola
/// (CamaraEnVivo.grabarAlAbrir), como alma://camara?tipo=moments&grabar=1.
/// Con la app cerrada, la acción queda pendiente hasta que la app está a la vista y su pantalla lista.
/// Los controles del Centro de control (ControlesAbre.swift) esperan igual, con cuandoEsteLista.
@MainActor
enum AccionRapida {
    private static var pendiente: (() -> Void)?
    private static var observador: NSObjectProtocol?
    /// Cuándo se conectó la ventana de la app (EscenaAlma): de ahí se cuenta si la pantalla ya está lista.
    static var ventanaConectada: Date?

    private static var segundosDesdeVentana: Double? { ventanaConectada.map { Date().timeIntervalSince($0) } }

    static func pedir(_ d: AccionRapidaReglas.Destino) {
        cuandoEsteLista {
            // Grabar un Moment (Camino › Capture a moment, Juan 22-dic-2026): la Cámara abre en Moments y graba sola.
            if d == .moment { CamaraEnVivo.tipoAlAbrir = .moments; CamaraEnVivo.grabarAlAbrir = Date() }
            NotificationCenter.default.post(name: d.aviso, object: nil)
        }
    }

    /// Hace `hacer` cuando la app está a la vista y su pantalla lista (ya, si lo está). Lo último pedido gana.
    static func cuandoEsteLista(_ hacer: @escaping () -> Void) {
        let activa = UIApplication.shared.applicationState == .active
        switch AccionRapidaReglas.momento(activa: activa, segundosDesdeVentana: segundosDesdeVentana) {
        case .en(let s): hacerEn(s, hacer)
        case .alActivarse: pendiente = hacer; esperarActiva()
        }
    }

    /// Una acción rápida del ícono; dice si era de Alma.
    @discardableResult
    static func pedir(tipo: String) -> Bool {
        guard let d = AccionRapidaReglas.destino(tipo: tipo) else { return false }
        pedir(d)
        return true
    }

    private static func esperarActiva() {
        guard observador == nil else { return }
        observador = NotificationCenter.default.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { _ in
            Task { @MainActor in
                if let o = observador { NotificationCenter.default.removeObserver(o); observador = nil }
                guard let h = pendiente else { return }
                pendiente = nil
                hacerEn(AccionRapidaReglas.esperaAlActivarse(segundosDesdeVentana: segundosDesdeVentana), h)
            }
        }
    }

    private static func hacerEn(_ s: Double, _ hacer: @escaping () -> Void) {
        if s <= 0 { hacer() } else { DispatchQueue.main.asyncAfter(deadline: .now() + s, execute: hacer) }
    }
}

extension AccionRapidaReglas.Destino {
    /// La notificación que abre cada destino: la misma que manda su enlace alma://<host> (AlmaApp.swift, .onOpenURL).
    var aviso: Notification.Name {
        switch self {
        case .camara, .moment: return .abrirCamara
        case .alice: return .abrirAlice
        }
    }
}

/// La escena de la ventana de Alma (AlmaDelegado la pone en application(_:configurationForConnecting:options:)): SwiftUI
/// sigue armando la ventana; aquí solo llegan las acciones rápidas del ícono. Con la app cerrada, la acción viene al
/// conectarse la ventana; con la app abierta o dormida, en windowScene(_:performActionFor:).
final class EscenaAlma: NSObject, UIWindowSceneDelegate {
    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions) {
        let tipo = connectionOptions.shortcutItem?.type
        Task { @MainActor in
            AccionRapida.ventanaConectada = Date()
            if let tipo { AccionRapida.pedir(tipo: tipo) }
        }
    }

    func windowScene(_ windowScene: UIWindowScene, performActionFor shortcutItem: UIApplicationShortcutItem, completionHandler: @escaping (Bool) -> Void) {
        let tipo = shortcutItem.type
        Task { @MainActor in completionHandler(AccionRapida.pedir(tipo: tipo)) }
    }
}
