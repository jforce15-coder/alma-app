import SwiftUI
import UIKit

/// Alma usa el iPhone por ti (módulo Alma Control, AlmaControl/; Juan, 26-dic-2026: «una función dentro de Alma, en su propio
/// iPhone, no una app aparte»). Aquí está lo de Alma: si la función cabe en este aparato, la Ventanilla (la isla dice cada
/// paso y quién lo hace) y la pantalla. Lo que mira y toca vive en el módulo, que pide iOS 27 y Alma sigue en iOS 17: por eso
/// Alma no lo enlaza; lo carga solo al abrirlo.
///
/// Apagada de fábrica, con tres llaves:
///   1. La pieza. Solo la lleva la versión que se compila con project-mando.yml. En la de siempre (TestFlight) no está: `cabe`
///      es falso, el Hub no la ofrece y abrirla no hace nada.
///   2. El Hub la ofrece solo al principal (VozNativa le dice a la página si `cabe`; la página pide { accion: "control" }).
///   3. El interruptor de la persona, en su propia pantalla. Apagarlo también la para.
@MainActor final class MandoEnAlma: NSObject, ObservableObject, MandoVentanilla {
    static let shared = MandoEnAlma()
    private static let clave = "mando.encendida"

    @Published private(set) var encendida = UserDefaults.standard.bool(forKey: MandoEnAlma.clave)
    @Published var abierta = false
    private var funcion: (any MandoFuncion)?

    private nonisolated static var pieza: URL? {
        Bundle.main.privateFrameworksURL.map { $0.appendingPathComponent("AlmaMando.framework") }
    }

    /// Un iPhone con iOS 27 y la pieza dentro de la app.
    nonisolated static var cabe: Bool {
        guard #available(iOS 27.0, *), UIDevice.current.userInterfaceIdiom == .phone, let p = pieza else { return false }
        return FileManager.default.fileExists(atPath: p.path)
    }

    /// El número a la vista: así se sabe que quedó la versión especial y no la de TestFlight, que no tiene esta pantalla.
    nonisolated static var version: String { Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "" }

    func encender(_ si: Bool) {
        if !si { funcion?.parar() }
        encendida = si
        UserDefaults.standard.set(si, forKey: Self.clave)
    }

    func abrir() { if Self.cabe { abierta = true } }

    /// Desde la isla (MandoPararIntent) y al apagar.
    func parar() { funcion?.parar() }

    /// La pantalla del módulo. nil si no se pudo cargar.
    fileprivate func pantalla() -> UIViewController? {
        guard encendida, Self.cabe else { return nil }
        if funcion == nil, let p = Self.pieza, let b = Bundle(url: p), b.load() {
            funcion = (NSClassFromString("MandoPuerta") as? NSObject.Type)?.init() as? any MandoFuncion
        }
        return funcion?.pantalla(self)
    }

    // MARK: La Ventanilla

    func mandoDice(_ paso: String, hechos: Int, espera: Bool) -> Bool {
        IslaActividades.shared.mando(paso: paso, hechos: hechos, espera: espera)
    }
    func mandoTermina() { IslaActividades.shared.mandoTermina() }
    func mandoCierra() { abierta = false }
}

/// La función sobre la app, a pantalla completa (como el Xbox: un solo .modifier en ContentView).
struct MandoCubierta: ViewModifier {
    @Binding var llamadaOculta: Bool
    @ObservedObject private var mando = MandoEnAlma.shared

    func body(content: Content) -> some View {
        content
            .background { Color.clear.fullScreenCover(isPresented: $mando.abierta) { MandoHoja() } }
            .onReceive(NotificationCenter.default.publisher(for: .abrirMando)) { _ in
                guard MandoEnAlma.cabe else { return }
                llamadaOculta = true; mando.abrir()
            }
            .onChange(of: mando.abierta) { _, a in PantallasEncima.shared.poner("mando", a) }   // tapa el inicio (Hub Decisión 142, IslaTapada)
            #if targetEnvironment(simulator)
            // Las capturas de la compilación (alma-control.yml): la abre sola, sin un iPhone conectado.
            .task {
                guard let e = ProcessInfo.processInfo.environment["ALMA_CONTROL_ESCENA"], MandoEnAlma.cabe else { return }
                mando.encender(e != "apagada"); mando.abrir()
            }
            #endif
    }
}

/// Apagada: qué hace y el interruptor. Encendida: la pantalla del módulo.
private struct MandoHoja: View {
    @ObservedObject private var mando = MandoEnAlma.shared

    var body: some View {
        if mando.encendida { Dentro().ignoresSafeArea() } else { apagada }
    }

    private var apagada: some View {
        NavigationStack {
            Form {
                Section { LabeledContent("Versión especial", value: MandoEnAlma.version) }
                Section {
                    Text("Le escribes qué quieres y Alma abre la app, toca, desliza y escribe por ti. En la isla ves cada paso y el botón Parar.")
                }
                Section("Antes de encenderla") {
                    Text("Es una prueba y es solo para tu iPhone.")
                    Text("Necesita el Modo de desarrollador. Con él, tu iPhone queda menos protegido: apágalo cuando no la uses.")
                    Text("Nunca toca pantallas de contraseñas, pagos, bancos o llaves. Antes de enviar, comprar o borrar, te pregunta.")
                }
                Section {
                    Button { mando.encender(true) } label: { Text("Encender").font(.headline).frame(maxWidth: .infinity, minHeight: 44) }
                }
            }
            .navigationTitle("Alma usa tu iPhone")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cerrar") { mando.abierta = false } } }
        }
    }

    private struct Dentro: UIViewControllerRepresentable {
        func makeUIViewController(context: Context) -> UIViewController {
            MandoEnAlma.shared.pantalla() ?? UIHostingController(rootView: MandoNoCargo())
        }
        func updateUIViewController(_ v: UIViewController, context: Context) {}
    }
}

private struct MandoNoCargo: View {
    var body: some View {
        VStack(spacing: 16) {
            Text("No pude abrir esta función en tu iPhone.").multilineTextAlignment(.center)
            Button("Cerrar") { MandoEnAlma.shared.mandoCierra() }.frame(minHeight: 44)
        }.padding(24)
    }
}

extension Notification.Name {
    /// Abre «Alma usa tu iPhone» (alma://control o el Puente, { accion: "control" }).
    static let abrirMando = Notification.Name("alma.mando.abrir")
}
