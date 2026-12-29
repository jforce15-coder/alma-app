import SwiftUI
import UIKit

@main struct CapturaApp: App {
    var body: some Scene { WindowGroup { Fondo() } }
}
struct Fondo: View {
    var body: some View {
        VStack(spacing: 14) {
            Text("Página de prueba").font(.title2)
            RoundedRectangle(cornerRadius: 12).fill(.gray.opacity(0.2)).frame(height: 180)
            RoundedRectangle(cornerRadius: 12).fill(.gray.opacity(0.2)).frame(height: 60)
            Spacer()
        }
        .padding(24)
        .onAppear {
            let a = ProcessInfo.processInfo.arguments
            let host = a.contains("largo") ? "pagos.seguro.checkout.una-tienda-con-nombre-largo.com.gt" : "www.campero.com"
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                HojaLlenar.shared.pedir(TarjetaReglas.Permiso(aut: "tjaprueba", sitio: host, monto: a.contains("largo") ? 1240.5 : 14, moneda: "USD", hasta: Date().addingTimeInterval(600), host: host)) { si, no in
                    print(si == nil ? "no: " + (no ?? "") : "si")
                }
            }
        }
    }
}
