import SwiftUI
import UIKit

/// CLUBS: LA LISTA DE GRUPOS (historia 1 del spec; Hub Decisión 067). Se abre a pantalla completa desde el menú de Alma o con
/// alma://clubs (Alma/ClubsEnAlma.swift). Cada grupo dice cuántas notas nuevas tiene; el de ejemplo va marcado «Ejemplo».
/// Arriba, «‹ ALMA» (lo que diga la Ventanilla) vuelve a donde estabas. Al salir, el servidor de ejemplo borra lo grabado.
struct ClubsVista: View {
    let ventanilla: ClubsVentanilla
    @State private var servidor: ClubsServidor
    @State private var fichas: [ClubsFicha] = []
    @State private var cargando = true
    @State private var abierto: ClubsGrupo?
    /// Tu foto de perfil de Clubs (la Ventanilla) y su hoja.
    @State private var miFoto: UIImage?
    @State private var hojaFoto = false
    /// Tus grupos o Descubre (los clubes abiertos, como revista).
    @State private var descubre = false
    @Environment(\.dismiss) private var cerrar
    @Environment(\.colorScheme) private var esquema

    init(ventanilla: ClubsVentanilla, servidor: ClubsServidor = ClubsServidores.elegido()) {
        self.ventanilla = ventanilla
        _servidor = State(initialValue: servidor)
    }

    var body: some View {
        let oscuro = esquema == .dark
        let fondo = ClubsTema.fondo(oscuro)
        let t = Tema.tintas(sobre: fondo)
        NavigationStack {
            VStack(alignment: .leading, spacing: 0) {
                ClubsCabecera(volver: ventanilla.volverA, titulo: "Clubs", detalle: descubre ? "Clubes abiertos para conocer" : "Tus grupos privados", tintas: t) { cerrar() }
                ClubsPestanas(descubre: $descubre, tintas: t)
                    .padding(.horizontal, 20)
                    .padding(.bottom, 6)
                if !descubre, ventanilla.hojaMiFoto({}) != nil {
                    Button { hojaFoto = true } label: { tuFoto(t) }
                        .buttonStyle(.plain)
                        .padding(.horizontal, 20)
                        .padding(.bottom, 4)
                }
                ScrollView {
                    if descubre {
                        ClubsDescubreVista(servidor: servidor, fondo: fondo, oscuro: oscuro)
                            .padding(.horizontal, 20)
                            .padding(.top, 8)
                            .padding(.bottom, 40)
                    } else {
                        VStack(alignment: .leading, spacing: 12) {
                            ForEach(fichas) { f in
                                Button { abierto = f.grupo } label: { ClubsFilaGrupo(ficha: f, fondo: fondo, oscuro: oscuro) }
                                    .buttonStyle(.plain)
                            }
                            if !cargando && fichas.isEmpty {
                                Text("Todavía no estás en ningún grupo.")
                                    .font(Tema.letra(TemaReglas.cuerpo))
                                    .foregroundStyle(t.suave)
                            }
                        }
                        .padding(.horizontal, 20)
                        .padding(.top, 8)
                        .padding(.bottom, 40)
                    }
                }
            }
            .background(Tema.color(fondo).ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(item: $abierto) { g in
                ClubsGrupoVista(grupo: g, servidor: servidor, ventanilla: ventanilla)
            }
        }
        .environment(\.clubsMiFoto, miFoto)
        .sheet(isPresented: $hojaFoto, onDismiss: { miFoto = ventanilla.miFoto() }) { ClubsPrivado {
            ventanilla.hojaMiFoto { miFoto = ventanilla.miFoto() }
        } }
        .task { miFoto = ventanilla.miFoto(); await cargar() }
        .onDisappear { servidor.cerrar() }
    }

    /// «Tu foto»: tu cara de Clubs en chico y para qué es (abre la Hoja «Tu foto»).
    private func tuFoto(_ t: Tema.Tintas) -> some View {
        HStack(spacing: 10) {
            ZStack {
                Circle().fill(t.suave.opacity(0.2))
                if let f = miFoto {
                    Image(uiImage: f).resizable().scaledToFill()
                } else {
                    Image(systemName: "person.crop.circle.badge.plus").font(.system(size: 18)).foregroundStyle(t.suave)
                }
            }
            .frame(width: 34, height: 34)
            .clipShape(Circle())
            VStack(alignment: .leading, spacing: 1) {
                Text("Tu foto").font(Tema.letra(TemaReglas.cuerpo, .medio)).foregroundStyle(t.principal)
                Text(miFoto == nil ? "Ponla y hablará con tu voz" : "Habla con tu voz cuando mandas solo audio")
                    .font(Tema.letra(TemaReglas.nota)).foregroundStyle(t.suave)
            }
            Spacer(minLength: 0)
        }
        .frame(minHeight: 44)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }

    @MainActor
    private func cargar() async {
        fichas = (try? await servidor.grupos()) ?? []
        cargando = false
    }
}

/// Los colores y medidas de Clubs, del Tema insignia del Núcleo común (fondo claro u oscuro como el iPhone).
enum ClubsTema {
    static func fondo(_ oscuro: Bool) -> UInt32 { oscuro ? TemaReglas.avisoOscuro : TemaReglas.fondo }
    /// Una tarjeta sobre el fondo.
    static func tarjeta(_ fondo: UInt32, oscuro: Bool) -> UInt32 {
        TemaReglas.mezcla(TemaReglas.blanco, sobre: fondo, alfa: oscuro ? 0.08 : 0.65)
    }
}

/// La cabecera de Clubs: «‹ VOLVER», el título, una etiqueta («Ejemplo») y una línea de detalle.
struct ClubsCabecera: View {
    let volver: String?
    let titulo: String
    var etiqueta: String? = nil
    var detalle: String? = nil
    let tintas: Tema.Tintas
    let alVolver: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let v = volver {
                Button(action: alVolver) {
                    Text("‹ " + v)
                        .font(Tema.letra(TemaReglas.etiqueta, .seminegrita))
                        .tracking(1.2)
                        .foregroundStyle(tintas.suave)
                        .frame(minHeight: 32)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Volver a " + v.capitalized)
            }
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(titulo)
                    .font(Tema.letra(TemaReglas.titulo))
                    .foregroundStyle(tintas.principal)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                if let e = etiqueta { ClubsChip(texto: e, tintas: tintas) }
            }
            if let d = detalle {
                Text(d)
                    .font(Tema.letra(TemaReglas.nota))
                    .foregroundStyle(tintas.suave)
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 10)
        .padding(.bottom, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Las dos pestañas de Clubs: «Tus grupos» (los Grupos privados) y «Descubre» (los clubes abiertos).
struct ClubsPestanas: View {
    @Binding var descubre: Bool
    let tintas: Tema.Tintas

    var body: some View {
        HStack(spacing: 20) {
            pestana("Tus grupos", elegida: !descubre) { descubre = false }
            pestana("Descubre", elegida: descubre) { descubre = true }
            Spacer(minLength: 0)
        }
    }

    private func pestana(_ texto: String, elegida: Bool, _ accion: @escaping () -> Void) -> some View {
        Button {
            withAnimation(.easeOut(duration: 0.2)) { accion() }
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                Text(texto)
                    .font(Tema.letra(TemaReglas.cuerpo, elegida ? .seminegrita : .regular))
                    .foregroundStyle(elegida ? tintas.principal : tintas.suave)
                Rectangle()
                    .fill(elegida ? tintas.principal : Color.clear)
                    .frame(height: 2)
            }
            .fixedSize()
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(elegida ? .isSelected : [])
    }
}

/// Una etiqueta chica con borde («Ejemplo»).
struct ClubsChip: View {
    let texto: String
    let tintas: Tema.Tintas

    var body: some View {
        Text(texto)
            .font(Tema.letra(TemaReglas.etiqueta))
            .foregroundStyle(tintas.acento)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .overlay(Capsule().stroke(tintas.acento.opacity(0.6), lineWidth: 1))
    }
}

/// Un grupo en la lista: sus caras, su nombre, cuántas personas y cuántas notas nuevas.
struct ClubsFilaGrupo: View {
    let ficha: ClubsFicha
    let fondo: UInt32
    let oscuro: Bool

    var body: some View {
        let tarjeta = ClubsTema.tarjeta(fondo, oscuro: oscuro)
        let t = Tema.tintas(sobre: tarjeta)
        HStack(spacing: 14) {
            ClubsCaras(personas: Array(ficha.grupo.personas.prefix(3)))
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    Text(ficha.grupo.nombre)
                        .font(Tema.letra(TemaReglas.subtitulo))
                        .foregroundStyle(t.principal)
                        .lineLimit(1)
                    if ficha.grupo.esEjemplo { ClubsChip(texto: "Ejemplo", tintas: t) }
                }
                Text("Grupo privado · \(ficha.grupo.personas.count) personas")
                    .font(Tema.letra(TemaReglas.nota))
                    .foregroundStyle(t.suave)
            }
            Spacer(minLength: 8)
            if ficha.nuevas > 0 {
                Text("\(ficha.nuevas)")
                    .font(Tema.letra(TemaReglas.nota, .seminegrita))
                    .foregroundStyle(Tema.color(TemaReglas.tintaSobre(TemaReglas.coralLetra)))
                    .frame(minWidth: 24, minHeight: 24)
                    .background(Circle().fill(Tema.color(TemaReglas.coralLetra)))
                    .accessibilityLabel(ClubsCentroReglas.etiqueta(nuevas: ficha.nuevas))
            }
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Tema.color(tarjeta)))
        .contentShape(Rectangle())
    }
}
