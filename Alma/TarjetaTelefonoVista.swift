import AVFoundation
import SwiftUI
import UIKit
import VisionKit

/// Ajustes → Los 4 Fantásticos → Tarjeta de Alma → «Tu tarjeta» (Puente: accion "tarjetaAlma"). Solo pinta: lo que sirve lo
/// dice TarjetaTelefonoReglas y la guarda TarjetaTelefono. El aspecto se puede cambiar entero sin tocar esos dos.
struct TarjetaTelefonoVista: View {
    @ObservedObject private var tarjeta = TarjetaTelefono.shared
    @Environment(\.dismiss) private var cerrar
    @Environment(\.scenePhase) private var fase
    @State private var numero = ""
    @State private var vence = ""
    @State private var codigo = ""
    @State private var escribiendo = false
    @State private var camara = false
    @State private var aviso = ""
    @State private var quitar = false
    @State private var grabando = UIScreen.main.isCaptured
    @FocusState private var foco: Campo?
    private enum Campo { case numero, vence, codigo }
    typealias R = TarjetaTelefonoReglas

    /// Con la app a medio salir (el selector de apps le toma una foto) o la pantalla grabándose, no se ve lo escrito.
    private var tapada: Bool { fase != .active || grabando }

    var body: some View {
        NavigationStack {
            List {
                Section { cabeza.listRowBackground(Color.clear).listRowInsets(EdgeInsets(top: 8, leading: 4, bottom: 8, trailing: 4)) }
                if escribiendo { formulario } else { inicio }
            }
            .scrollContentBackground(.hidden)
            .background(FondoAtardecer())
            .foregroundStyle(Tinta.tinta)
            .toolbar(.hidden, for: .navigationBar)
        }
        .tint(Tinta.tinta)
        .overlay {
            if tapada, escribiendo {
                ZStack {
                    FondoAtardecer().ignoresSafeArea()
                    Text(grabando ? "Deja de grabar la pantalla para ver tu tarjeta." : "").font(Tipo.sans(15)).foregroundStyle(Tinta.tinta).padding(24)
                }
            }
        }
        .fullScreenCover(isPresented: $camara) {
            LectorTarjeta { l in camara = false; leida(l) } cancelar: { camara = false }.ignoresSafeArea()
        }
        .confirmationDialog("¿Quitar tu tarjeta de este aparato?", isPresented: $quitar, titleVisibility: .visible) {
            Button("Quitar", role: .destructive) { tarjeta.borrar() }
            Button("Cancelar", role: .cancel) {}
        }
        .onReceive(NotificationCenter.default.publisher(for: UIScreen.capturedDidChangeNotification)) { _ in grabando = UIScreen.main.isCaptured }
        .onDisappear { limpiar() }
    }

    private var cabeza: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Etiqueta("Alma · Ajustes")
                Spacer()
                Button { cerrar() } label: {
                    Image(systemName: "xmark").font(.system(size: 15, weight: .medium)).frame(width: 44, height: 44)
                        .background(Circle().fill(Tinta.tinta.opacity(0.06)))
                }.buttonStyle(.plain).accessibilityLabel("Cerrar")
            }
            VStack(alignment: .leading, spacing: 0) {
                Text("Tu")
                Text("tarjeta").italic()
            }.font(Tipo.serif(44)).lineSpacing(-4).accessibilityElement(children: .combine).accessibilityAddTraits(.isHeader)
            Text("Alma paga con ella lo que le pides. Queda guardada solo en este aparato y cada pago pide Face ID.")
                .font(Tipo.sans(13)).foregroundStyle(Tinta.suave)
        }
    }

    @ViewBuilder private var inicio: some View {
        if let r = tarjeta.resumen {
            Section {
                HStack(spacing: 12) {
                    Image(systemName: "creditcard").font(.system(size: 20)).foregroundStyle(Tinta.peach).frame(width: 30)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(r.nombre).font(Tipo.sans(15, .medium)).accessibilityLabel(r.marca + " terminada en " + r.ultimos4)
                        Text(tarjeta.sirve ? "Vence " + r.vence : "Venció " + r.vence + ": agrega la nueva").font(Tipo.sans(12)).foregroundStyle(Tinta.suave)
                    }
                }
            }
        }
        Section {
            if DataScannerViewController.isSupported {
                Button { abrirCamara() } label: { Label(tarjeta.resumen == nil ? "Tomarle una foto" : "Cambiarla con una foto", systemImage: "camera").font(Tipo.sans(15, .medium)).frame(minHeight: 44) }
            }
            Button { limpiar(); escribiendo = true; foco = .numero } label: { Label(tarjeta.resumen == nil ? "Escribirla" : "Escribir otra", systemImage: "keyboard").font(Tipo.sans(15, .medium)).frame(minHeight: 44) }
            if tarjeta.resumen != nil {
                Button(role: .destructive) { quitar = true } label: { Label("Quitarla", systemImage: "trash").font(Tipo.sans(15, .medium)).frame(minHeight: 44) }
            }
        } footer: {
            Text(aviso.isEmpty ? "La foto se lee aquí mismo: no se guarda ni sale de tu teléfono." : aviso).font(Tipo.sans(12)).foregroundStyle(Tinta.suave)
        }
    }

    private var formulario: some View {
        Group {
            Section {
                TextField("Número de la tarjeta", text: $numero)
                    .keyboardType(.numberPad).textContentType(.creditCardNumber).focused($foco, equals: .numero)
                    .onChange(of: numero) { _, n in let g = R.agrupar(n); if g != n { numero = g } }
                TextField("Vence (mes/año)", text: $vence)
                    .keyboardType(.numbersAndPunctuation).textContentType(.creditCardExpiration).focused($foco, equals: .vence)
                    .onChange(of: vence) { antes, n in if n.count > antes.count { let g = R.conBarra(n); if g != n { vence = g } } }
                SecureField("Código de seguridad", text: $codigo)
                    .keyboardType(.numberPad).textContentType(.creditCardSecurityCode).focused($foco, equals: .codigo)
                    .onChange(of: codigo) { _, n in let g = String(R.cifras(n).prefix(4)); if g != n { codigo = g } }
            } footer: {
                Text(aviso.isEmpty ? "El código son las cifras chicas de atrás (en American Express, las 4 de adelante)." : aviso)
                    .font(Tipo.sans(12)).foregroundStyle(aviso.isEmpty ? Tinta.suave : Tinta.tinta)
            }
            .font(Tipo.sans(17)).autocorrectionDisabled().textInputAutocapitalization(.never).privacySensitive()
            Section {
                Button { guardar() } label: { Text("Guardar").font(Tipo.sans(16, .semibold)).frame(maxWidth: .infinity, minHeight: 44) }
                Button { limpiar() } label: { Text("Cancelar").font(Tipo.sans(15)).frame(maxWidth: .infinity, minHeight: 44) }
            }
        }
    }

    private func abrirCamara() {
        aviso = ""
        AVCaptureDevice.requestAccess(for: .video) { si in
            DispatchQueue.main.async {
                if si, DataScannerViewController.isAvailable { camara = true } else { aviso = "La cámara no está disponible. Dale permiso en Ajustes del iPhone › Alma, o escríbela." }
            }
        }
    }

    private func leida(_ l: R.Lectura) {
        limpiar()
        numero = R.agrupar(l.numero ?? ""); vence = l.vence ?? ""
        aviso = l.completa ? "Revisa que esté bien y escribe el código de seguridad." : "Leí el número. Revisa que esté bien y escribe lo que falta."
        escribiendo = true
        foco = l.completa ? .codigo : .vence
    }

    private func guardar() {
        let (t, no) = R.armar(numero: numero, vence: vence, codigo: codigo)
        guard let t else { decir(no ?? R.noGuardo); return }
        if let error = tarjeta.guardar(t) { decir(error); return }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        limpiar()
        decir("Listo: tu tarjeta quedó en este aparato.")
    }

    private func decir(_ t: String) {
        aviso = t
        UIAccessibility.post(notification: .announcement, argument: t)
    }

    private func limpiar() { numero = ""; vence = ""; codigo = ""; aviso = ""; escribiendo = false; foco = nil }
}

/// La cámara que lee la tarjeta: VisionKit reconoce el texto en vivo, en el teléfono. No se toma ni se guarda ninguna imagen;
/// de aquí solo salen el número y el vencimiento. Con el número y sin fecha a la vista espera 2 s y sigue.
struct LectorTarjeta: UIViewControllerRepresentable {
    let listo: (TarjetaTelefonoReglas.Lectura) -> Void
    let cancelar: () -> Void

    func makeUIViewController(context: Context) -> UINavigationController {
        let s = DataScannerViewController(recognizedDataTypes: [.text()], qualityLevel: .accurate, recognizesMultipleItems: true,
                                          isHighFrameRateTrackingEnabled: false, isHighlightingEnabled: false)
        s.delegate = context.coordinator
        s.navigationItem.title = "Apunta a tu tarjeta"
        s.navigationItem.leftBarButtonItem = UIBarButtonItem(systemItem: .cancel, primaryAction: UIAction { _ in cancelar() })
        DispatchQueue.main.async { try? s.startScanning() }
        return UINavigationController(rootViewController: s)
    }
    func updateUIViewController(_ vc: UINavigationController, context: Context) {}
    static func dismantleUIViewController(_ vc: UINavigationController, coordinator: Coordinador) {
        (vc.viewControllers.first as? DataScannerViewController)?.stopScanning()
    }
    func makeCoordinator() -> Coordinador { Coordinador(self) }

    @MainActor final class Coordinador: NSObject, DataScannerViewControllerDelegate {
        private let padre: LectorTarjeta
        private var visto = TarjetaTelefonoReglas.Lectura()
        private var hecho = false, esperando = false
        init(_ p: LectorTarjeta) { padre = p }
        func dataScanner(_ s: DataScannerViewController, didAdd items: [RecognizedItem], allItems: [RecognizedItem]) { mirar(s, allItems) }
        func dataScanner(_ s: DataScannerViewController, didUpdate items: [RecognizedItem], allItems: [RecognizedItem]) { mirar(s, allItems) }

        private func mirar(_ s: DataScannerViewController, _ items: [RecognizedItem]) {
            guard !hecho else { return }
            let textos: [String] = items.compactMap { i in
                if case .text(let t) = i { return t.transcript }
                return nil
            }
            visto = visto.con(TarjetaTelefonoReglas.leer(textos))
            if visto.completa { terminar(s); return }
            guard visto.numero != nil, !esperando else { return }
            esperando = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self, weak s] in if let s { self?.terminar(s) } }
        }

        private func terminar(_ s: DataScannerViewController) {
            guard !hecho else { return }
            hecho = true
            s.stopScanning()
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            padre.listo(visto)
        }
    }
}

/// La hoja sobre el inicio (ContentView): una línea allá y aquí todo lo demás. Se anota en PantallasEncima (Hub Decisión 142).
struct TarjetaTelefonoHoja: ViewModifier {
    let alAbrir: () -> Void
    @State private var abierta = false
    func body(content: Content) -> some View {
        content
            .background { Color.clear.sheet(isPresented: $abierta) { TarjetaTelefonoVista().presentationDragIndicator(.visible).presentationCornerRadius(28) } }
            .onReceive(NotificationCenter.default.publisher(for: .abrirTarjetaTelefono)) { _ in alAbrir(); abierta = true }
            .onChange(of: abierta) { _, a in PantallasEncima.shared.poner("tarjetaTelefono", a) }
    }
}

extension Notification.Name {
    /// Ajustes → «Tu tarjeta» (Puente: accion "tarjetaAlma").
    static let abrirTarjetaTelefono = Notification.Name("alma.tarjetaTelefono.abrir")
}
