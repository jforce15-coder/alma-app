import SwiftUI

/// Ninguna pantalla sin salida (SalidaReglas): lo que se ve cuando una página no abre. Una sola tarjeta para los dos lugares:
/// encima de la pestaña que no abrió y arriba de la lista de pestañas, a donde lleva el botón Navegador en ese caso.
struct TarjetaNoAbrio: View {
    let sitio: String
    let motivo: SalidaReglas.Motivo
    /// Lo que hace el primer botón: «Cerrar» la pestaña o «Ir al inicio». Sin nada, no va (el inicio que no cargó).
    var salir: (nombre: String, hacer: () -> Void)?
    let otraVez: () -> Void

    var body: some View {
        AvisoTema { t in
            VStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(SalidaReglas.titulo(sitio, motivo)).font(Tema.letra(TemaReglas.cuerpo, .seminegrita)).foregroundStyle(t.principal)
                        .lineLimit(2).truncationMode(.middle)
                    Text(SalidaReglas.texto(motivo)).font(Tema.letra(TemaReglas.cuerpo)).foregroundStyle(t.suave)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityElement(children: .combine)
                HStack(spacing: 10) {
                    if let salir { boton(salir.nombre, t.principal, salir.hacer) }
                    boton("Probar otra vez", t.acento, otraVez)
                }
            }
            .padding(16).frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(maxWidth: 420)
    }

    private func boton(_ nombre: String, _ color: Color, _ hacer: @escaping () -> Void) -> some View {
        Button(action: hacer) {
            Text(nombre).font(Tema.letra(TemaReglas.cuerpo, .seminegrita)).foregroundStyle(color).lineLimit(1).minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity, minHeight: 44)
                .overlay(Capsule().stroke(color.opacity(0.45), lineWidth: 1))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}

/// Encima de la pestaña que se ve y no abrió. La página está en blanco: no tapa nada.
struct NoAbrioAqui: View {
    @EnvironmentObject private var nav: Navegador
    let alInicio: () -> Void

    var body: some View {
        if let m = nav.noAbrio {   // hay motivo: la pestaña existe
            TarjetaNoAbrio(sitio: NavegadorReglas.sitioPestana(nav.pestanas[nav.actual].url), motivo: m, salir: salir) { nav.otraVez(nav.actual) }
                .padding(.horizontal, 20)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .transition(.opacity)
        }
    }

    private var salir: (nombre: String, hacer: () -> Void)? {
        if nav.actual > 0 { return (nombre: "Cerrar", hacer: { nav.cerrarPestana(nav.actual) }) }
        return nav.esElInicio ? nil : (nombre: "Ir al inicio", hacer: alInicio)
    }
}

/// Arriba de la lista de pestañas: cuál no abrió, para cerrarla o probarla otra vez.
struct NoAbrioEnLista: View {
    @EnvironmentObject private var nav: Navegador
    let cerrarLista: () -> Void

    var body: some View {
        if let p = nav.queNoAbrio, let m = p.motivo {
            TarjetaNoAbrio(sitio: NavegadorReglas.sitioPestana(p.url), motivo: m, salir: (nombre: "Cerrar", hacer: { con(p) { nav.cerrarPestana($0) } })) {
                con(p) { nav.otraVez($0) }
                cerrarLista()
            }
            .padding(.horizontal, 16).padding(.top, 10)
        }
    }

    private func con(_ p: Navegador.Pestana, _ hacer: (Int) -> Void) {
        if let i = nav.pestanas.firstIndex(where: { $0.id == p.id }) { hacer(i) }
    }
}
