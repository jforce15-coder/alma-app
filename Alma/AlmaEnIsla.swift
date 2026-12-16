import SwiftUI
import UIKit

/// Alma en la isla del navegador (Hub Decisión 059 (docs/decisiones/059-alma-vive-en-la-isla.md)): la píldora negra con la
/// roca chiquita, como en el banco «Sala de Alma» (B · Isla). Toda la forma sale de AlmaEnIslaReglas (los mismos números
/// que la isla del Hub); aquí solo se pinta y se cuentan los toques.
///   · escucha: la roca junto a la cámara y un punto coral que late (con la voz, un poco más); del tamaño de la isla.
///   · acompaña: la roca y una línea (el título de la página o «Leyendo contigo»); crece poco hacia los lados.
/// Tocarla hace lo mismo que tocar la roca del navegador (1: la llamada o el inicio, Alma grande · 2: el chat · 3: captura).
/// Solo la píldora recibe toques: la página de abajo sigue igual. Con «reducir movimiento», sin viaje ni latido.
struct AlmaEnIslaVista: View {
    let modo: AlmaEnIslaReglas.Modo
    let ap: AlmaEnIslaReglas.Aparato
    let titulo: String
    /// El brillo de la roca (0…1) cuando no lo manda la voz: al escoger un Moment sube con el dedo. nil: el nivel de la voz.
    var nivel: CGFloat? = nil
    /// Sobre la Cámara (Moments v3, T6; MomentsConsejo.swift) Alma solo dice su línea: la isla no recibe toques.
    var soloDice = false
    let alToques: (Int) -> Void
    @ObservedObject private var voz = VozNativa.shared
    @Environment(\.accessibilityReduceMotion) private var quieto
    @State private var toques = 0
    @State private var espera: DispatchWorkItem?
    @State private var late = false

    private var linea: String { AlmaEnIslaReglas.linea(titulo: titulo) }
    /// Lo que mide la línea con la letra de la isla (11 pt, seminegrita); escuchando no cuenta.
    private var mide: CGFloat {
        guard modo == .acompana else { return 0 }
        let letra = UIFont.systemFont(ofSize: AlmaEnIslaReglas.Tam.letra, weight: .semibold)
        return (linea as NSString).size(withAttributes: [.font: letra]).width
    }

    var body: some View {
        let f = AlmaEnIslaReglas.forma(modo, ap, texto: mide)
        let r = AlmaEnIslaReglas.rocaEn(f, ap)
        let d = AlmaEnIslaReglas.derecha(f, ap)
        let enLlamada = voz.estado == .hablando || voz.estado == .conectando
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: f.radio, style: .continuous)
                .fill(Color.black)
                .frame(width: f.rect.width, height: f.rect.height)
                .contentShape(RoundedRectangle(cornerRadius: f.radio, style: .continuous))
                .onTapGesture { tocar() }
                .allowsHitTesting(!soloDice)
                .accessibilityElement()
                .accessibilityLabel(soloDice ? "Alma: " + linea : AlmaEnIslaReglas.etiqueta(modo, linea: linea))
                .accessibilityAddTraits(soloDice ? [] : .isButton)
                .accessibilityAction { alToques(1) }
                .position(x: f.rect.midX, y: f.rect.midY)
            RocaAlma(diametro: r.diametro, nivel: nivel ?? voz.nivel, enLlamada: enLlamada, claudio: voz.agente == .claudio)
                .frame(width: r.diametro, height: r.diametro)
                .position(x: r.centro.x, y: r.centro.y)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            derecha
                .frame(width: d.ancho, height: f.rect.height, alignment: modo == .escucha ? .trailing : .leading)
                .position(x: d.x + d.ancho / 2, y: f.rect.midY)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .ignoresSafeArea()
        .animation(quieto ? (ap.simulada ? IslaSimuladaVista.suave : nil) : (ap.simulada ? IslaSimuladaVista.muelle : Animation.spring(response: 0.42, dampingFraction: 0.84)), value: f.rect.width)
        .onAppear { late = true }
    }

    /// Lo de la derecha: el punto que late (escucha) o la línea (acompaña).
    @ViewBuilder private var derecha: some View {
        if modo == .escucha {
            Circle().fill(Color.almaCoral)
                .frame(width: AlmaEnIslaReglas.Tam.pulso, height: AlmaEnIslaReglas.Tam.pulso)
                .scaleEffect(quieto ? 1 : (late ? 1 : 0.72) + voz.nivel * 0.35)
                .opacity(quieto ? 1 : (late ? 1 : 0.55))
                .animation(quieto ? nil : .easeInOut(duration: 0.7).repeatForever(autoreverses: true), value: late)
        } else {
            Text(linea)
                .font(.system(size: AlmaEnIslaReglas.Tam.letra, weight: .semibold))
                .foregroundStyle(Color.white.opacity(0.86))
                .lineLimit(1)
                .truncationMode(.tail)
        }
    }

    /// Cuenta los toques como la roca del navegador: espera un momento por otro y luego avisa cuántos fueron.
    private func tocar() {
        toques += 1
        espera?.cancel()
        let w = DispatchWorkItem {
            let n = AlmaEnIslaReglas.toques(toques)
            toques = 0
            alToques(n)
        }
        espera = w
        DispatchQueue.main.asyncAfter(deadline: .now() + AlmaEnIslaReglas.entreToques, execute: w)
    }
}

/// La Isla simulada en reposo (Hub Decisión 069, docs/decisiones/069-isla-simulada.md; Juan, 16-dic-2026: «en mi iPad ya no
/// viene el Island Bar… vamos a hacer un Island Bar simulado para las pantallas que no lo tienen… siempre arriba en el
/// centro… súper elástico… siempre regresa a su estado original, que es la barrita»). En los aparatos sin isla de verdad
/// (iPad, iPhone con muesca, acostado) y fuera del inicio (ahí la pinta la página, js/alma-isla.js), la barrita negra arriba
/// al centro: su forma sale de AlmaEnIslaReglas.barrita (la isla misma) y su resorte de AlmaEnIslaReglas.Elastica (el de la
/// roca, al máximo). Nace de un punto, se estira y rebota hasta ser la barrita; cuando Alma entra a la isla (AlmaEnIslaVista)
/// la barrita le deja su lugar. Con «reducir movimiento», aparece suave, sin rebote. No recibe toques: la página sigue igual.
struct IslaSimuladaVista: View {
    let ap: AlmaEnIslaReglas.Aparato
    @Environment(\.accessibilityReduceMotion) private var quieto
    @Environment(\.colorScheme) private var esquema
    @State private var nacio = false

    /// El resorte de la isla simulada (AlmaEnIslaReglas.Elastica: rigidez y amortiguación, de masa 1).
    static var muelle: Animation { .interpolatingSpring(stiffness: AlmaEnIslaReglas.Elastica.rigidez, damping: AlmaEnIslaReglas.Elastica.amortiguacion) }
    /// Con «reducir movimiento»: cambia de tamaño suave, sin rebote.
    static var suave: Animation { .easeInOut(duration: AlmaEnIslaReglas.Elastica.suaveS) }

    var body: some View {
        let f = AlmaEnIslaReglas.barrita(ap)
        let w = nacio || quieto ? f.rect.width : f.rect.height
        RoundedRectangle(cornerRadius: f.radio, style: .continuous)
            .fill(Color.black)
            .overlay(RoundedRectangle(cornerRadius: f.radio, style: .continuous)
                .strokeBorder(Color.white.opacity(esquema == .dark ? AlmaEnIslaReglas.Simulada.filo : 0), lineWidth: 0.5))
            .frame(width: w, height: f.rect.height)
            .opacity(nacio || !quieto ? 1 : 0)
            .position(x: f.rect.midX, y: f.rect.midY)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .ignoresSafeArea()
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .onAppear { withAnimation(quieto ? IslaSimuladaVista.suave : IslaSimuladaVista.muelle) { nacio = true } }
    }
}
