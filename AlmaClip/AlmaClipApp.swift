import SwiftUI
import StoreKit

/// El App Clip de la Sala (Juan, 15-dic-2026; las reglas: Alma/ClipReglas.swift). Quien toca el enlace de la Sala sin tener la
/// app ve la tarjeta «Abrir» de Apple y entra aquí: la misma pantalla Sala de la app (SalaVista, compartida), a pantalla
/// completa, sin barras y con la isla de la Sala. Al salir de la llamada queda una pantalla oscura con «Volver a entrar» y,
/// discreto, «Obtener Alma» (el aviso de Apple para instalar la app).
@main
struct AlmaClipApp: App {
    var body: some Scene {
        WindowGroup { ClipVista() }
    }
}

struct ClipVista: View {
    @State private var fase: ClipReglas.Fase = .abriendo
    @State private var direccion: URL?
    @State private var enSala = false

    var body: some View {
        ZStack {
            Color(red: 0x0E / 255, green: 0x0E / 255, blue: 0x0D / 255).ignoresSafeArea()
            if fase == .salio {
                VStack(spacing: 18) {
                    Text("Saliste de la Sala")
                        .font(.system(size: 26, weight: .regular, design: .serif))
                        .foregroundStyle(.white.opacity(0.92))
                    Button { entrar(direccion) } label: {
                        Text("Volver a entrar")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(.black)
                            .padding(.horizontal, 26).padding(.vertical, 12)
                            .background(Capsule().fill(Color.white.opacity(0.92)))
                    }
                }
                if ClipReglas.muestraObtener(fase) {
                    VStack {
                        Spacer()
                        Button("Obtener Alma") { obtenerAlma() }
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(.white.opacity(0.6))
                            .padding(.bottom, 28)
                    }
                }
            }
        }
        .preferredColorScheme(.dark)
        .statusBarHidden(true)
        // La Sala a pantalla completa: la misma de la app. «Salir» en la página o la X de la entrada la cierran.
        .fullScreenCover(isPresented: $enSala, onDismiss: { fase = .salio }) {
            if let d = direccion { SalaVista(direccion: d).id(d) }
        }
        // La dirección con que abrieron el Clip (el enlace de la Sala o el de Apple). Llega también con el Clip ya abierto.
        .onContinueUserActivity(NSUserActivityTypeBrowsingWeb) { a in entrar(ClipReglas.sala(a.webpageURL)) }
        .task {
            // Si iOS no pasó ninguna dirección (abierto desde TestFlight sin enlace), una sala nueva, como la web.
            try? await Task.sleep(nanoseconds: UInt64(ClipReglas.esperaInvocacion * 1_000_000_000))
            if fase == .abriendo { entrar(ClipReglas.sala(nil)) }
        }
    }

    private func entrar(_ d: URL?) {
        let d = d ?? ClipReglas.sala(nil)
        if enSala, d == direccion { return }
        direccion = d
        fase = .enSala
        enSala = true
    }

    /// «Obtener Alma»: el aviso de Apple con la app completa (solo después de salir de la llamada).
    private func obtenerAlma() {
        guard let escena = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first else { return }
        SKOverlay(configuration: SKOverlay.AppClipConfiguration(position: .bottom)).present(in: escena)
    }
}
