import SwiftUI

/// El tema insignia en SwiftUI (las reglas están en TemaReglas.swift): el color por su hex, la letra de la escala del Hub y
/// las dos piezas únicas de los avisos. Lo comparten la app y la extensión de la isla (IslaAlma).
///   · AvisoTema: todo aviso o tarjeta flotante (el recorrido de Macro, «Para copiar», «Te toca a ti», lo que Alma dice
///     junto al cuadro de texto). Pinta el fondo y le pasa a su contenido las tintas legibles de ese fondo: la letra nunca
///     lleva un color fijo sobre un fondo que cambia (el vidrio sigue al modo oscuro del iPhone).
///   · PildoraTitulo: el título en una píldora, al centro, en una línea; se encoge un poco y luego corta con «…».
enum Tema {
    static func color(_ h: UInt32, _ alfa: Double = 1) -> Color {
        let k = TemaReglas.canales(h)
        return Color(.sRGB, red: k.r, green: k.g, blue: k.b, opacity: alfa)
    }

    /// La letra de la escala (Montserrat; donde no está, como en la isla, la del sistema).
    static func letra(_ e: TemaReglas.Estilo, _ peso: TemaReglas.Peso? = nil) -> Font {
        Font.custom(TemaReglas.fuente(e.familia), size: CGFloat(TemaReglas.tam(e))).weight(grosor(peso ?? e.peso))
    }

    /// Un rótulo en mayúsculas, con la A del logo (Λ). La letra trae 400 y 500: va siempre en 500.
    static func rotulo(_ t: CGFloat = CGFloat(TemaReglas.rotulo.tam)) -> Font {
        Font.custom(TemaReglas.fuente(.rotulos), size: t).weight(grosor(TemaReglas.rotulo.peso))
    }

    /// Un título, con la letra del logo de Alma. `t` es el tamaño de diseño (TemaReglas.tamTitulo lo ajusta).
    static func titular(_ t: CGFloat, _ peso: Font.Weight? = nil, relativo: Font.TextStyle = .body) -> Font {
        Font.custom(TemaReglas.letraTitulos, size: CGFloat(TemaReglas.tamTitulo(Double(t))), relativeTo: relativo).weight(peso ?? grosor(TemaReglas.pesoTitulo))
    }

    /// Un número grande: la misma letra, más ligera.
    static func numero(_ t: CGFloat, relativo: Font.TextStyle = .body) -> Font { titular(t, grosor(TemaReglas.pesoNumero), relativo: relativo) }

    static func grosor(_ p: TemaReglas.Peso) -> Font.Weight {
        switch p {
        case .regular: return .regular
        case .medio: return .medium
        case .seminegrita: return .semibold
        case .negrita: return .bold
        }
    }

    /// Las letras que se leen sobre un fondo: la principal, la suave y el coral (o su coral de letra).
    struct Tintas {
        let principal: Color
        let suave: Color
        let acento: Color
    }

    static func tintas(sobre f: UInt32) -> Tintas {
        Tintas(principal: color(TemaReglas.tintaSobre(f)), suave: color(TemaReglas.suaveSobre(f)),
               acento: color(TemaReglas.acentoSobre(TemaReglas.coral, f)))
    }

    /// Un acento como letra sobre un fondo (TemaReglas.acentoSobre).
    static func acento(_ a: UInt32, sobre f: UInt32) -> Color { color(TemaReglas.acentoSobre(a, f)) }
}

/// Un aviso o tarjeta flotante. Sin `fondo`, es de vidrio: el material del sistema con el velo claro u oscuro según el
/// iPhone (TemaReglas.fondoAviso); con `fondo`, ese color lleno. El contenido recibe sus tintas legibles.
struct AvisoTema<Contenido: View>: View {
    enum Forma { case tarjeta, capsula }
    let fondo: UInt32?
    let forma: Forma
    let contenido: (Tema.Tintas) -> Contenido
    @Environment(\.colorScheme) private var esquema

    init(fondo: UInt32? = nil, forma: Forma = .tarjeta, @ViewBuilder contenido: @escaping (Tema.Tintas) -> Contenido) {
        self.fondo = fondo
        self.forma = forma
        self.contenido = contenido
    }

    var body: some View {
        let oscuro = esquema == .dark
        let base = fondo ?? TemaReglas.fondoAviso(oscuro: oscuro)
        let figura = RoundedRectangle(cornerRadius: forma == .capsula ? 999 : 18, style: .continuous)
        contenido(Tema.tintas(sobre: base))
            .background {
                ZStack {
                    if fondo == nil { figura.fill(.ultraThinMaterial) }
                    figura.fill(Tema.color(base, fondo == nil ? TemaReglas.velo : 1))
                }
            }
            .overlay(figura.stroke(Tema.color(TemaReglas.bordeAviso(oscuro: oscuro)), lineWidth: fondo == nil ? 0.5 : 0))
    }
}

/// El título en una píldora: al centro, en una línea, se encoge hasta el 75 % y luego corta con «…». La letra sale de
/// tintaSobre(fondo). Con `punto`, un punto de color a la izquierda; con `icono`, un símbolo a la derecha.
struct PildoraTitulo: View {
    let texto: String
    var fondo: UInt32 = TemaReglas.blanco
    var alfa: Double = 1
    var estilo: TemaReglas.Estilo = TemaReglas.cuerpo
    var peso: TemaReglas.Peso = .seminegrita
    var punto: UInt32? = nil
    var icono: String? = nil
    var ancha = false
    var alto: CGFloat = 44

    var body: some View {
        let t = Tema.tintas(sobre: fondo)
        HStack(spacing: 8) {
            if let p = punto { Circle().fill(Tema.color(p)).frame(width: 7, height: 7) }
            Text(TemaReglas.pildoraTexto(texto))
                .font(Tema.letra(estilo, peso))
                .lineLimit(TemaReglas.pildoraLineas)
                .minimumScaleFactor(CGFloat(TemaReglas.pildoraReduce))
                .truncationMode(.tail)
                .multilineTextAlignment(.center)
            if let i = icono { Image(systemName: i).font(.system(size: CGFloat(estilo.tam) * 0.9, weight: .bold)) }
        }
        .foregroundStyle(t.principal)
        .padding(.horizontal, 16)
        .frame(maxWidth: ancha ? .infinity : nil, minHeight: alto)
        .background(Capsule().fill(Tema.color(fondo, alfa)))
    }
}
