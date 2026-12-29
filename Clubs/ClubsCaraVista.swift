import SwiftUI
import UIKit

/// La cara de una persona de Clubs: dibujada en el grupo de ejemplo (nunca una foto de una persona real) o, sin cara, sus
/// iniciales en su color. Tu propia cara («soyYo») es tu foto de perfil de Clubs si pusiste una (la Hoja «Tu foto», por la
/// Ventanilla: clubsMiFoto); la de los demás llega con los grupos de verdad (T8).
struct ClubsCaraVista: View {
    let persona: ClubsPersona
    let tam: CGFloat
    @Environment(\.clubsMiFoto) private var miFoto

    var body: some View {
        ZStack {
            if persona.soyYo, let f = miFoto {
                Image(uiImage: f).resizable().scaledToFill().frame(width: tam, height: tam)
            } else if let c = persona.cara {
                Circle().fill(Tema.color(c.fondo))
                Ellipse()
                    .fill(Tema.color(c.ropa))
                    .frame(width: tam * 0.86, height: tam * 0.5)
                    .offset(y: tam * 0.42)
                ClubsPelo(peinado: c.peinado, color: Tema.color(c.pelo), tam: tam, atras: true)
                Circle()
                    .fill(Tema.color(c.piel))
                    .frame(width: tam * 0.4, height: tam * 0.4)
                    .offset(y: -tam * 0.04)
                ClubsPelo(peinado: c.peinado, color: Tema.color(c.pelo), tam: tam, atras: false)
            } else {
                Circle().fill(Tema.color(persona.color))
                Text(persona.iniciales)
                    .font(.system(size: tam * 0.38, weight: .semibold))
                    .foregroundStyle(Tema.color(TemaReglas.tintaSobre(persona.color)))
            }
        }
        .frame(width: tam, height: tam)
        .clipShape(Circle())
        .overlay(Circle().stroke(Tema.color(TemaReglas.blanco, 0.9), lineWidth: max(1, tam * 0.04)))
        .accessibilityElement()
        .accessibilityLabel(persona.nombre)
    }
}

/// Varias caras encimadas (la lista de grupos).
struct ClubsCaras: View {
    let personas: [ClubsPersona]
    var tam: CGFloat = 34

    var body: some View {
        HStack(spacing: -tam * 0.35) {
            ForEach(personas) { p in ClubsCaraVista(persona: p, tam: tam) }
        }
    }
}

/// El pelo de una cara dibujada: lo de atrás va detrás de la cabeza; lo de adelante, encima.
struct ClubsPelo: View {
    let peinado: ClubsCara.Peinado
    let color: Color
    let tam: CGFloat
    let atras: Bool

    var body: some View {
        let cabeza = tam * 0.4
        ZStack {
            if atras {
                switch peinado {
                case .largo:
                    Capsule().fill(color).frame(width: cabeza * 1.25, height: cabeza * 1.4).offset(y: tam * 0.04)
                case .rizos:
                    Circle().fill(color).frame(width: cabeza * 1.3, height: cabeza * 1.3).offset(y: -tam * 0.09)
                case .mono:
                    Circle().fill(color).frame(width: cabeza * 0.42, height: cabeza * 0.42).offset(y: -tam * 0.27)
                default:
                    EmptyView()
                }
            } else {
                switch peinado {
                case .gorra:
                    Capsule().fill(color).frame(width: cabeza * 1.1, height: cabeza * 0.4).offset(y: -tam * 0.2)
                case .barba:
                    Circle().trim(from: 0.5, to: 1).fill(color).frame(width: cabeza * 1.04, height: cabeza * 1.04).offset(y: -tam * 0.06)
                    Circle().trim(from: 0, to: 0.5).fill(color.opacity(0.85)).frame(width: cabeza * 0.9, height: cabeza * 0.9).offset(y: -tam * 0.01)
                default:
                    Circle().trim(from: 0.5, to: 1).fill(color).frame(width: cabeza * 1.04, height: cabeza * 1.04).offset(y: -tam * 0.06)
                }
            }
        }
    }
}
