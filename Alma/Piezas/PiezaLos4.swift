import SwiftUI

/// LA PIEZA DE LOS 4 (Una pieza por cosa, Hub Decisión 136, docs/decisiones/136-una-pieza-por-cosa.md). Juan, 18-dic-2026:
/// «Los mismos Cuatro Fantásticos que vemos en el navegador, en el área de fotos, en la isla, en Pendientes: exactamente los
/// mismos en todas las pantallas. Cada uno con su personalidad, características y color, pero unificar diseño». Uno de Los 4
/// suelto en una pantalla: SU DIBUJO DE SIEMPRE (LosCuatroIsla.punto, el mini universo con la chispa, Decisión 062) del lado
/// de la escala común (PiezasReglas.Tam: pequeño 16, mediano 24, grande 44) y con el aro de su estado (PiezasReglas.Estado:
/// descansa, en cola, trabaja, te toca, listo, trabado; los mismos de SAPiezas.los4 en la web). Un solo reloj por pieza
/// (TimelineView); con «Reducir movimiento», quieta. Ninguna pantalla pinta a Los 4 con un Circle de su color: lo revisa
/// python3 .github/revisar-local.py --piezas.
struct PiezaLos4: View {
    let rol: SesionesReglas.Rol
    var tam: PiezasReglas.Tam = .pequeno
    var estado: PiezasReglas.Estado = .descansa
    /// Lo de atrás es claro: su borde y su aro en su tono hondo (Rol.claroHex).
    var claro = true
    @Environment(\.accessibilityReduceMotion) private var quieto

    var body: some View {
        let lado = tam.lado, e = estado.tokens
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: quieto)) { ctx in
            Canvas { gc, size in
                let i = rol.indice
                let t = ctx.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 3600)
                let c = CGPoint(x: size.width / 2, y: size.height / 2)
                // la chispa (su resplandor llena la caja por su escala del estado), como ChispaCuatro
                var g = gc
                g.opacity = e.opacidad
                let radio = Double(min(size.width, size.height)) / 2 * e.escala
                let rad = radio / (LosCuatroIslaReglas.Chispa.lado * LosCuatroIslaReglas.Chispa.porRadio)
                LosCuatroIsla.punto(&g, i, en: c, escala: rad / (5.5 * LosCuatroIslaReglas.Num.tamano), claro: claro, t: t, quieto: quieto, grande: e.borde)
                // el aro de su estado (en cola, punteado; te toca, late)
                if let col = PiezasReglas.aro(estado, rol: i, claro: claro) {
                    let d = PiezasReglas.aroDiametro(lado: lado), w = PiezasReglas.aroAncho(lado: lado)
                    let l = PiezasReglas.latido(estado, t: t, quieto: quieto), r = (d - w) / 2 * CGFloat(l.escala)
                    let aro = Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2))
                    var a = gc
                    a.opacity = e.opacidad * l.opacidad
                    a.stroke(aro, with: .color(Color(hex: col)), style: StrokeStyle(lineWidth: w, lineCap: .round, dash: e.punteado ? [w * 1.4, w * 1.6] : []))
                }
            }
        }
        .frame(width: lado, height: lado)
        .accessibilityHidden(true)
    }
}

/// LA PÍLDORA DE LOS 4: los 4 en pequeño, juntos, y «Los 4» (el botón del navegador; antes un ícono de destellos que no era
/// ninguno de ellos). Alto PiezasReglas.Pildora.alto, 44 de toque. trabajando: los 4 con su estado de trabajo.
struct PildoraLos4: View {
    var trabajando = false
    var body: some View {
        HStack(spacing: 8) {
            HStack(spacing: PiezasReglas.Pildora.encima) {
                ForEach(SesionesReglas.Rol.allCases, id: \.self) { r in
                    PiezaLos4(rol: r, tam: .pequeno, estado: trabajando ? .trabaja : .descansa, claro: true)
                }
            }
            Text(PiezasReglas.Pildora.texto)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Color.almaTinta)
        }
        .padding(.horizontal, 12)
        .frame(height: PiezasReglas.Pildora.alto)
        .background(Capsule().fill(Color.white))
        .overlay(Capsule().stroke(Color.almaTinta.opacity(0.15), lineWidth: 0.5))
        .shadow(color: .black.opacity(0.22), radius: 8, y: 3)
        .frame(minHeight: PiezasReglas.Pildora.toque)
        .contentShape(Rectangle())
    }
}

extension SesionesReglas.Rol {
    /// Su lugar en el orden de Los 4 (0 Coordinador · 1 Buscador · 2 Navegador · 3 Revisor).
    var indice: Int { SesionesReglas.Rol.allCases.firstIndex(of: self) ?? 0 }
    /// El color de punto de cada uno (Hub js/alma-cuatro-colores.js, una sola fuente: SesionesReglas.Rol.colorHex). Solo para
    /// teñir lo que es suyo (un borde, un camino); a él se lo dibuja con PiezaLos4.
    var color: Color { Color(hex: colorHex) }
}

extension RocaAlma {
    /// La roca en la escala común (Decisión 136): la misma piedra, con un tamaño de la escala o uno de sus usos
    /// (PiezasReglas.rocaLado: pequeño = chat 38; mediano = bandeja 46 o botón 74; grande = llamada 180).
    static func tam(_ t: PiezasReglas.Tam, uso: String? = nil) -> RocaAlma { RocaAlma(diametro: PiezasReglas.rocaLado(t, uso: uso)) }
}
