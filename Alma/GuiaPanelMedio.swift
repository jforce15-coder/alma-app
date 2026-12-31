import CoreLocation
import SwiftUI

/// Los colores de la pantalla de la Guía de camino (el prototipo que eligió Juan, 20-nov-2026): piedra clara, tinta
/// cálida, el coral de Alma y el azul de la ruta. Salen de EstiloMapaReglas, la única fuente de colores de los mapas.
enum GuiaColor {
    static let fondo = EstiloMapa.Panel.fondo.color
    static let fondo2 = EstiloMapa.Panel.fondo2.color
    static let tarjeta = EstiloMapa.Panel.tarjeta.color
    static let tinta = EstiloMapa.Panel.tinta.color
    static let tinta2 = EstiloMapa.Panel.tinta2.color
    static let tinta3 = EstiloMapa.Panel.tinta3.color
    static let linea = EstiloMapa.Panel.linea.color
    static let coral = Color.almaCoral
    static let azul = EstiloMapa.azul.color
    static let gris = EstiloMapa.Panel.gris.color
    static let sombra = EstiloMapa.Panel.sombra.color
    static let limite = EstiloMapa.Panel.limite.color
    /// La meta en el mapa 2D.
    static let meta = EstiloMapa.meta.color
}

/// Las piezas que van encima de la Guía de camino 3D (prototipo aprobado por Juan el 23-nov-2026; MapaCamino.swift las
/// acomoda según la vista): el selector del medio (carro · bici · bus · metro · a pie, con «bajar»), la velocidad en
/// grande (con el límite de la calle en carro y el ritmo a pie), el selector de vista y la fuente de lo gris.
enum GuiaPanelMedio {
    static func icono(_ m: String) -> String {
        switch m {
        case "carro": return "car"
        case "bici": return "bicycle"
        case "bus": return "bus"
        case "metro": return "tram"
        default: return "figure.walk"
        }
    }

    static func nombre(_ m: String) -> String {
        switch m {
        case "carro": return "Carro"
        case "bici": return "Bici"
        case "bus": return "Bus"
        case "metro": return "Metro"
        default: return "A pie"
        }
    }

    /// «te llevo …»
    static func dicho(_ m: String) -> String {
        switch m {
        case "carro": return "en carro"
        case "bici": return "en bici"
        case "bus": return "en bus"
        case "metro": return "en metro"
        default: return "a pie"
        }
    }
}

/// El selector del medio, con «bajar el mapa» al final. Con `nombres`, el ícono y su nombre debajo (vertical) o al lado
/// (acostado, `fila`); sin nombres, solo íconos.
struct SelectorMedio: View {
    @ObservedObject var guia: GuiaCamino
    var nombres = true
    var fila = false
    var bajar: () -> Void

    private var medio: String { guia.medio.isEmpty ? GuiaPantalla.medioVisto(hub: guia.modo, elegido: "") : guia.medio }

    var body: some View {
        HStack(spacing: 6) {
            HStack(spacing: 2) {
                ForEach(GuiaPantalla.medios, id: \.self) { m in
                    let si = m == medio
                    Button { if !si { guia.cambiarMedio(m) } } label: {
                        Group {
                            if fila {
                                HStack(spacing: 5) { icono(m, si); if nombres { texto(m, si) } }
                            } else {
                                VStack(spacing: 2) { icono(m, si); if nombres { texto(m, si) } }
                            }
                        }
                        .frame(maxWidth: .infinity).padding(.vertical, fila ? 6 : 7)
                        .background {
                            if si { RoundedRectangle(cornerRadius: 14, style: .continuous).fill(GuiaColor.tarjeta).shadow(color: GuiaColor.sombra.opacity(0.12), radius: 4, y: 2) }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(GuiaPanelMedio.nombre(m))
                    .accessibilityAddTraits(si ? .isSelected : [])
                }
            }
            .padding(4)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .background(Color.white.opacity(0.4), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            Button(action: bajar) {
                Image(systemName: "chevron.down").font(.system(size: 15, weight: .bold)).foregroundStyle(GuiaColor.tinta2)
                    .frame(width: 38, height: 38).background(.ultraThinMaterial, in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Bajar el mapa (la guía sigue por voz)")
        }
        .animation(.easeOut(duration: 0.2), value: medio)
    }

    private func icono(_ m: String, _ si: Bool) -> some View {
        Image(systemName: GuiaPanelMedio.icono(m)).font(.system(size: fila ? 16 : 18, weight: .medium))
            .foregroundStyle(si ? GuiaColor.coral : GuiaColor.tinta3)
    }

    private func texto(_ m: String, _ si: Bool) -> some View {
        Text(GuiaPanelMedio.nombre(m)).font(.custom(TemaReglas.letraTexto, size: 11.5).weight(si ? .bold : .medium))
            .foregroundStyle(si ? GuiaColor.tinta : GuiaColor.tinta2).lineLimit(1).minimumScaleFactor(0.75)
    }
}

/// Tu velocidad en grande sobre la 3D: en carro y bus con el límite de la calle (si OpenStreetMap lo sabe); a pie, el
/// ritmo por km; si no, hacia dónde vas.
struct VelocidadGuia: View {
    @ObservedObject var guia: GuiaCamino
    @ObservedObject var motor = MotorGuia3D.shared
    var grande: CGFloat = 64
    var aLaDerecha = false

    private var ms: Double { max(0, guia.posicion?.speed ?? 0) }
    private var medio: String { guia.medio.isEmpty ? GuiaPantalla.medioVisto(hub: guia.modo, elegido: "") : guia.medio }

    var body: some View {
        VStack(alignment: aLaDerecha ? .trailing : .leading, spacing: 4) {
            HStack(alignment: .lastTextBaseline, spacing: 4) {
                Text(GuiaPantalla.velocidad(ms)).font(Tema.numero(grande))
                    .foregroundStyle(GuiaColor.tinta).monospacedDigit().contentTransition(.numericText())
                Text("km/h").font(.custom(TemaReglas.letraTexto, size: 15).weight(.medium)).foregroundStyle(GuiaColor.tinta2)
            }
            sub
        }
        .shadow(color: .white.opacity(0.95), radius: 8)
        .shadow(color: .white.opacity(0.9), radius: 2)
        .accessibilityElement(children: .combine)
        .animation(.easeOut(duration: 0.3), value: GuiaPantalla.velocidad(ms))
        .allowsHitTesting(false)
    }

    @ViewBuilder private var sub: some View {
        if let l = motor.limite, medio == "carro" || medio == "bus" {
            HStack(spacing: 8) {
                Text("límite").font(.custom(TemaReglas.letraTexto, size: 13.5).weight(.medium)).foregroundStyle(GuiaColor.tinta2)
                Text("\(l)").font(.system(size: 13, weight: .bold)).foregroundStyle(GuiaColor.tinta)
                    .frame(width: 34, height: 34)
                    .background(Circle().fill(Color.white))
                    .overlay(Circle().strokeBorder(GuiaColor.limite, lineWidth: 3.5))
            }
        } else {
            Text(subtitulo).font(.custom(TemaReglas.letraTexto, size: 13.5).weight(.medium)).foregroundStyle(GuiaColor.tinta2).lineLimit(1)
        }
    }

    private var subtitulo: String {
        if medio == "caminando", let r = GuiaPantalla.ritmo(ms) { return "Ritmo " + r + " por km" }
        if medio == "bici" { return "Por la ciclovía" }
        return guia.destino.isEmpty ? " " : "Hacia " + guia.destino
    }
}

/// El selector de vista: 3D + minimapa · Dividida · Mapa · 3D. En vertical va en columna.
struct SelectorVista: View {
    var actual: GuiaPantalla.Vista
    var forma: GuiaPantalla.Forma
    var elegir: (GuiaPantalla.Vista) -> Void

    var body: some View {
        let lista = GuiaPantalla.vistasDelSelector(forma)
        let columna = forma == .vertical
        let botones = ForEach(lista, id: \.self) { v in
            let si = v == actual
            Button { elegir(v) } label: {
                Text(v.nombre).font(.custom(TemaReglas.letraTexto, size: forma == .horizontal ? 12.5 : 13.5).weight(si ? .bold : .medium))
                    .foregroundStyle(si ? GuiaColor.tinta : GuiaColor.tinta2).lineLimit(1)
                    .padding(.horizontal, 12).padding(.vertical, forma == .horizontal ? 6 : 8)
                    .frame(maxWidth: columna ? .infinity : nil)
                    .background {
                        if si { RoundedRectangle(cornerRadius: 11, style: .continuous).fill(Color.white).shadow(color: GuiaColor.sombra.opacity(0.12), radius: 3, y: 1) }
                    }
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Vista " + v.nombre)
            .accessibilityAddTraits(si ? .isSelected : [])
        }
        Group {
            if columna { VStack(spacing: 2) { botones }.fixedSize(horizontal: true, vertical: false) } else { HStack(spacing: 2) { botones } }
        }
        .padding(3)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .background(Color.white.opacity(0.45), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .shadow(color: GuiaColor.sombra.opacity(0.1), radius: 10, y: 4)
    }
}

/// De dónde sale lo gris: hoy la simulación desde el mapa; la cámara, pronto.
struct FuenteChip: View {
    @State private var aviso = false

    var body: some View {
        HStack(spacing: 4) {
            Text("Fuente").font(.custom(TemaReglas.letraTexto, size: 12.5).weight(.medium)).foregroundStyle(GuiaColor.tinta2).padding(.leading, 8)
            Text("Simulación").font(.custom(TemaReglas.letraTexto, size: 12.5).weight(.bold)).foregroundStyle(GuiaColor.tinta)
                .padding(.horizontal, 10).padding(.vertical, 5)
                .background(Color.white, in: Capsule())
            Button { aviso = true } label: {
                Text("Cámara · pronto").font(.custom(TemaReglas.letraTexto, size: 12.5).weight(.medium)).foregroundStyle(GuiaColor.tinta3)
                    .padding(.horizontal, 10).padding(.vertical, 5)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Cámara: llega pronto")
        }
        .padding(3)
        .background(.ultraThinMaterial, in: Capsule())
        .background(Color.white.opacity(0.45), in: Capsule())
        .overlay(alignment: .top) {
            if aviso {
                Text("La cámara llega pronto. Hoy lo gris sale del mapa.")
                    .font(.custom(TemaReglas.letraTexto, size: 13).weight(.medium)).foregroundStyle(.white)
                    .padding(.horizontal, 14).padding(.vertical, 9)
                    .background(GuiaColor.tinta.opacity(0.9), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .fixedSize()
                    .offset(y: -48)
                    .transition(.opacity)
                    .task { try? await Task.sleep(nanoseconds: 2_400_000_000); withAnimation { aviso = false } }
            }
        }
        .animation(.easeOut(duration: 0.2), value: aviso)
    }
}
