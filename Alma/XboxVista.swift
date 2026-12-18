import SwiftUI
import UIKit
import WebKit

extension Notification.Name {
    /// Abre la pantalla de Xbox (el cuadro Xbox de Entretenimiento; Puente.swift, EntretenimientoReglas).
    static let abrirXbox = Notification.Name("alma.xbox.abrir")
}

/// El Xbox de Entretenimiento sobre la app: a pantalla completa y la llamada se baja. ContentView lo pone con un solo
/// .modifier para que su cuerpo no crezca: con dos líneas más el compilador ya no alcanzaba a revisarlo a tiempo.
struct XboxCubierta: ViewModifier {
    @Binding var llamadaOculta: Bool
    @State private var abierta = false

    func body(content: Content) -> some View {
        content
            .background { Color.clear.fullScreenCover(isPresented: $abierta) { XboxVista() } }
            .onReceive(NotificationCenter.default.publisher(for: .abrirXbox)) { _ in llamadaOculta = true; abierta = true }
            .onChange(of: abierta) { _, a in PantallasEncima.shared.poner("xbox", a) }   // tapa el inicio (Hub Decisión 142, IslaTapada)
    }
}

/// XBOX A PANTALLA COMPLETA (Entretenimiento; Juan, 17-dic-2026). Xbox Cloud Gaming en la página completa del Núcleo común
/// (PaginaCompleta) con el user script Better xCloud ya puesto y la nueva URL corregida. Todo lo que decide sale de
/// XboxReglas (Pruebas/Xbox); aquí solo se baja y se guarda el script, y se dibuja la pantalla.
///   · El script se guarda en el aparato (Application Support/Entretenimiento, protegido y fuera de la copia de seguridad) tal
///     cual llega de su fuente oficial, con su aviso de licencia; esa versión queda fija hasta «Buscar versión nueva».
///   · La página no tiene puente con la app (sin mensajes), no recibe cámara ni micrófono y lo que no es de Xbox o de
///     Microsoft se abre en Safari. Juan entra él mismo a su cuenta: la app no ve ni guarda contraseñas.
///   · «‹ Alma» cierra; «⋯» abre Xbox en Safari (si el mando no responde aquí) o busca la versión nueva del script.
struct XboxVista: View {
    @Environment(\.dismiss) private var cerrar
    @StateObject private var x = XboxEstado()

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.black.ignoresSafeArea()
            if let js = x.script {
                PaginaCompleta(direccion: XboxReglas.inicio, reglas: x.reglas(js), alEstado: { x.cargando = $0 == .cargando; if $0 == .fallo { x.aviso = "Xbox no abrió. Revisa la conexión y vuelve a entrar." } })
                    .id(x.version)
                    .ignoresSafeArea()
            } else {
                VStack(spacing: 12) {
                    ProgressView().tint(.white)
                    Text("Preparando Xbox…").font(.subheadline).foregroundStyle(.white.opacity(0.7))
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    Button { cerrar() } label: {
                        Label("Alma", systemImage: "chevron.left")
                            .font(.system(size: 13, weight: .semibold))
                            .padding(.horizontal, 12).frame(height: 32)
                            .background(Capsule().fill(Color.white.opacity(0.14)))
                    }
                    .accessibilityLabel("Volver con Alma")
                    Menu {
                        Button { UIApplication.shared.open(XboxReglas.inicio) } label: { Label("Abrir en Safari", systemImage: "safari") }
                        Button { Task { await x.preparar(otraVez: true) } } label: { Label("Buscar versión nueva de Better xCloud", systemImage: "arrow.down.circle") }
                    } label: {
                        Image(systemName: "ellipsis")
                            .font(.system(size: 14, weight: .bold))
                            .frame(width: 32, height: 32)
                            .background(Circle().fill(Color.white.opacity(0.14)))
                    }
                    .accessibilityLabel("Más")
                }
                .foregroundStyle(.white.opacity(0.9))
                if let a = x.aviso {
                    Text(a)
                        .font(.footnote)
                        .foregroundStyle(.white)
                        .padding(.horizontal, 12).padding(.vertical, 8)
                        .background(RoundedRectangle(cornerRadius: 12).fill(Color.black.opacity(0.75)))
                        .frame(maxWidth: 420, alignment: .leading)
                        .onTapGesture { x.aviso = nil }
                        .transition(.opacity)
                }
            }
            .padding(.leading, 14)
            .padding(.top, 8)
        }
        .animation(.easeOut(duration: 0.2), value: x.aviso)
        .task { await x.preparar(otraVez: false) }
        .statusBarHidden(true)
        .persistentSystemOverlays(.hidden)
        .preferredColorScheme(.dark)
    }
}

/// El script de Better xCloud y las vueltas de la nueva URL.
@MainActor final class XboxEstado: ObservableObject {
    /// El script ya envuelto para la página ("" = Xbox sin script: no se pudo bajar y no había uno guardado).
    @Published var script: String?
    /// La versión del script en uso (cambia la página al buscar una versión nueva).
    @Published var version = ""
    @Published var aviso: String?
    @Published var cargando = true
    /// Cuándo se regresó a Xbox al sitio de siempre (XboxReglas.paso).
    private var vueltas: [Date] = []

    private static var archivo: URL? {
        guard let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else { return nil }
        return base.appendingPathComponent("Entretenimiento", isDirectory: true).appendingPathComponent("better-xcloud.user.js")
    }

    /// El guardado si sirve; si no hay (u otraVez), el de la fuente oficial. Sin ninguno, Xbox abre sin script y lo dice.
    func preparar(otraVez: Bool) async {
        let guardado = Self.leer()
        if let g = guardado, !otraVez { usar(g); return }
        if let nuevo = await Self.bajar() {
            Self.guardar(nuevo)
            usar(nuevo)
            if otraVez { aviso = "Better xCloud " + (XboxReglas.cabecera(nuevo)?.version ?? "") + " listo." }
            return
        }
        if let g = guardado {
            usar(g)
            if otraVez { aviso = "No pude buscar la versión nueva. Sigues con la que tenías." }
            return
        }
        script = ""; version = "sin script"
        aviso = "No pude bajar Better xCloud. Xbox funciona igual; vuelve a intentarlo desde ⋯."
    }

    private func usar(_ texto: String) {
        guard let c = XboxReglas.cabecera(texto) else { return }
        script = XboxReglas.envolver(texto, matches: c.matches)
        version = c.version
    }

    func reglas(_ js: String) -> PaginaCompleta.Reglas {
        PaginaCompleta.Reglas(
            agente: Navegador.firmaSafari,
            mensajes: nil,
            dominio: "www.xbox.com",
            navegacion: { [weak self] url, principal in self?.navegar(url, principal) ?? .sigue },
            abreVentanasFuera: true,
            concedeMedios: { _, _, _, _ in false },
            scripts: js.isEmpty ? [] : [js],
            pantallaCompleta: true)
    }

    private func navegar(_ url: URL?, _ principal: Bool) -> PaginaCompleta.Paso {
        let ahora = Date()
        if principal, XboxReglas.insistio(url, vueltas: vueltas, ahora: ahora) { aviso = XboxReglas.insiste }
        switch XboxReglas.paso(url, principal: principal, vueltas: vueltas, ahora: ahora) {
        case .sigue: return .sigue
        case .fuera: return .fuera
        case .nada: return .nada
        case .ir(let otra): vueltas.append(ahora); return .ir(otra)
        }
    }

    private static func leer() -> String? {
        guard let f = archivo, let d = try? Data(contentsOf: f), let t = String(data: d, encoding: .utf8), XboxReglas.usable(t) else { return nil }
        return t
    }

    private static func guardar(_ texto: String) {
        guard let f = archivo else { return }
        var dir = f.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        var fuera = URLResourceValues(); fuera.isExcludedFromBackup = true
        try? dir.setResourceValues(fuera)
        try? Data(texto.utf8).write(to: f, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    /// Solo de XboxReglas.fuente, sin cookies, y solo si es Better xCloud de verdad (XboxReglas.usable).
    private static func bajar() async -> String? {
        var r = URLRequest(url: XboxReglas.fuente, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
        r.httpShouldHandleCookies = false
        guard let res = try? await URLSession.shared.data(for: r) else { return nil }
        let (d, resp) = res
        guard (resp as? HTTPURLResponse)?.statusCode == 200, d.count <= XboxReglas.pesoTope,
              let t = String(data: d, encoding: .utf8), XboxReglas.usable(t) else { return nil }
        return t
    }
}
