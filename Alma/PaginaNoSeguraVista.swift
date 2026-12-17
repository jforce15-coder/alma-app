import SwiftUI
import UIKit

/// El aviso de un sitio no seguro en Find by ALMA (Hub Decisión 097). Juan eligió «B · Pantalla completa» en la prueba del
/// 17-dic-2026 (banco «Página no segura»): tapa toda la página antes de cargarla, dice el sitio y sus riesgos en simple y da
/// dos salidas, «Volver a lo seguro» (la fuerte) y «Entiendo los riesgos, entrar». Los textos y la regla viven en
/// SitioSeguroReglas; aquí solo se dibuja. La presenta Navegador.preguntarSitio.
struct PaginaNoSeguraVista: View {
    let juicio: SitioSeguroReglas.Juicio
    var volver: () -> Void
    var entrar: () -> Void

    // Los colores del banco (fijos: el aviso se ve igual de día y de noche).
    private let fondo = Color(red: 0xFB / 255, green: 0xED / 255, blue: 0xE8 / 255)
    private let peligro = Color(red: 0xA8 / 255, green: 0x43 / 255, blue: 0x2F / 255)
    private let tinta = Color(red: 0x2E / 255, green: 0x2D / 255, blue: 0x2C / 255)
    private let gris = Color(red: 0x77 / 255, green: 0x71 / 255, blue: 0x6C / 255)
    private let alma = Color(red: 0xB3 / 255, green: 0x55 / 255, blue: 0x3E / 255)

    var body: some View {
        ZStack {
            fondo.ignoresSafeArea()
            VStack(alignment: .leading, spacing: 12) {
                Image(systemName: "exclamationmark.triangle")
                    .font(.system(size: 26, weight: .semibold)).foregroundStyle(peligro)
                    .frame(width: 56, height: 56).background(Circle().fill(Color.white))
                    .accessibilityHidden(true)
                HStack(spacing: 6) {
                    RocaAlma(diametro: 14, glifo: false, fija: true).frame(width: 14, height: 14)
                    Text(SitioSeguroReglas.firma.uppercased()).font(.system(size: 12, weight: .semibold)).tracking(1.4).foregroundStyle(alma)
                }
                Text(SitioSeguroReglas.tituloAviso).font(.system(size: 28, weight: .semibold)).foregroundStyle(tinta)
                Text(juicio.sitio).font(.system(size: 15, weight: .semibold)).foregroundStyle(peligro).textSelection(.enabled)
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(juicio.riesgos, id: \.self) { r in
                        HStack(alignment: .top, spacing: 10) {
                            Circle().fill(peligro).frame(width: 8, height: 8).padding(.top, 6)
                            Text(r).font(.system(size: 16)).foregroundStyle(tinta).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                Text(SitioSeguroReglas.notaAviso).font(.system(size: 14)).foregroundStyle(gris)
                Spacer(minLength: 12)
                Button(action: volver) {
                    Text(SitioSeguroReglas.botonVolver).font(.system(size: 17, weight: .semibold)).foregroundStyle(.white)
                        .frame(maxWidth: .infinity).frame(height: 52)
                        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(tinta))
                }
                Button(action: entrar) {
                    Text(SitioSeguroReglas.botonEntrar).font(.system(size: 15, weight: .semibold)).foregroundStyle(peligro)
                        .frame(maxWidth: .infinity).frame(height: 48)
                        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Color(red: 0xE6 / 255, green: 0xE0 / 255, blue: 0xD9 / 255), lineWidth: 1))
                }
            }
            .padding(.horizontal, 22).padding(.top, 40).padding(.bottom, 20)
            .frame(maxWidth: 520)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(SitioSeguroReglas.aviso(juicio))
    }
}
