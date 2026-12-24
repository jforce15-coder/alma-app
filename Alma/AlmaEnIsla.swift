import SwiftUI
import UIKit

/// Alma en la isla del navegador (Hub Decisión 059 (docs/decisiones/059-alma-vive-en-la-isla.md)): la píldora negra con la
/// roca chiquita, como en el banco «Sala de Alma» (B · Isla). Toda la forma sale de AlmaEnIslaReglas (los mismos números
/// que la isla del Hub); aquí solo se pinta y se cuentan los toques.
///   · escucha: la roca junto a la cámara y un punto coral que late (con la voz, un poco más); del tamaño de la isla.
///   · presente: solo la roca, igual de chica (un chat en el iPhone de pie).
///   · acompaña: la roca y una línea que cabe entera (el título de la página o «Leyendo contigo»); crece poco hacia los lados.
///   · navega: en el navegador, la roca y la flecha de abrir; dice una frase y se va (NavegadorIsla). Tocarla abre el campo.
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
    /// navega: lo que dice ahora (vacío: nada), si la página es segura y si Alma escucha (la llamada abajo o la conferencia).
    struct Navegando: Equatable { var frase = ""; var segura = true; var escucha = false }
    var navegando = Navegando()
    let alToques: (Int) -> Void
    @ObservedObject private var voz = VozNativa.shared
    @Environment(\.accessibilityReduceMotion) private var quieto
    @State private var toques = 0
    @State private var espera: DispatchWorkItem?
    @State private var late = false

    /// Nunca cortada: si el título no cabe entero en esta isla, dice algo que sí.
    private var linea: String { soloDice ? AlmaEnIslaReglas.linea(titulo: titulo) : AlmaEnIslaReglas.lineaQueCabe(titulo: titulo, ap, mide: ancho) }
    /// Lo que mide la línea con la letra de la isla (11 pt, seminegrita); sin línea no cuenta.
    private var mide: CGFloat { modo == .acompana ? ancho(linea) : 0 }
    private func ancho(_ t: String) -> CGFloat {
        let letra = UIFont.systemFont(ofSize: AlmaEnIslaReglas.Tam.letra, weight: .semibold)
        return (t as NSString).size(withAttributes: [.font: letra]).width
    }

    @ViewBuilder var body: some View { if modo == .navega { navega } else { deSiempre } }

    /// La isla del navegador: la misma píldora y la misma roca, con la flecha de abrir al otro lado.
    private var navega: some View {
        let dice = !navegando.frase.isEmpty
        let f = AlmaEnIslaReglas.formaNavega(ap, frase: dice), r = AlmaEnIslaReglas.rocaNavega(f, ap)
        let c = AlmaEnIslaReglas.derechaNavega(f, ap), t = AlmaEnIslaReglas.textoNavega(f, ap), adentro = AlmaEnIslaReglas.fraseAdentro(ap)
        let z = AlmaEnIslaReglas.toqueNavega(f, ap, frase: dice), globo = AlmaEnIslaReglas.globoNavega(ap)
        return ZStack(alignment: .topLeading) {
            if let g = globo {   // la frase sale de la cámara y vuelve a ella
                let r = dice ? g.rect : ap.isla.insetBy(dx: 10, dy: 10)
                RoundedRectangle(cornerRadius: dice ? g.radio : r.height / 2, style: .continuous).fill(Color.black)
                    .frame(width: r.width, height: r.height)
                    .position(x: r.midX, y: r.midY)
            }
            RoundedRectangle(cornerRadius: f.radio, style: .continuous).fill(Color.black)
                .frame(width: f.rect.width, height: f.rect.height)
                .position(x: f.rect.midX, y: f.rect.midY)
            RocaAlma(diametro: r.diametro, nivel: nivel ?? voz.nivel, enLlamada: navegando.escucha, claudio: voz.agente == .claudio)
                .frame(width: r.diametro, height: r.diametro)
                .position(x: r.centro.x, y: r.centro.y)
            Group {
                if navegando.escucha { Circle().fill(Color.almaCoral).frame(width: AlmaEnIslaReglas.Tam.pulso, height: AlmaEnIslaReglas.Tam.pulso) }
                else {
                    Image(systemName: AlmaEnIslaReglas.senalNavega(segura: navegando.segura)).font(.system(size: 11, weight: .bold))
                        .foregroundStyle(navegando.segura ? Color.white.opacity(0.86) : Color.yellow)
                }
            }
            .frame(width: AlmaEnIslaReglas.Navega.senal, height: AlmaEnIslaReglas.Navega.senal)
            .position(x: c.x, y: c.y)
            if dice || adentro {
                Text(dice ? navegando.frase : titulo)
                    .font(.system(size: adentro ? 12 : 13, weight: .semibold))
                    .foregroundStyle(Color.white).lineLimit(1).minimumScaleFactor(0.8).truncationMode(.tail)
                    .frame(width: t.width, height: t.height)
                    .position(x: t.midX, y: t.midY)
                    .id(navegando.frase)
                    .transition(.opacity)
            }
            // Se toca en 44 o más, aunque la píldora sea más baja.
            Color.clear.contentShape(Rectangle())
                .frame(width: z.width, height: z.height)
                .onTapGesture { alToques(1) }
                .onLongPressGesture { alToques(3) }   // hablar con Alma de esta página
                .accessibilityElement()
                .accessibilityLabel(AlmaEnIslaReglas.etiqueta(.navega, linea: titulo, segura: navegando.segura))
                .accessibilityAddTraits(.isButton)
                .accessibilityAction { alToques(1) }
                .accessibilityAction(named: "Hablar con Alma de esta página") { alToques(3) }
                .position(x: z.midX, y: z.midY)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .ignoresSafeArea()
        .animation(quieto ? .easeOut(duration: 0.15) : .timingCurve(0.32, 0.72, 0, 1, duration: 0.34), value: navegando)
    }

    private var deSiempre: some View {
        let f = AlmaEnIslaReglas.forma(modo, ap, texto: mide)
        let r = AlmaEnIslaReglas.rocaEn(f, ap, modo)
        let d = AlmaEnIslaReglas.derecha(f, ap, modo)
        let enLlamada = voz.estado == .hablando || voz.estado == .conectando
        return ZStack(alignment: .topLeading) {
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
                .position(x: d.x + d.ancho / 2, y: r.centro.y)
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
        } else if modo == .acompana {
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

/// Un toque arriba con la página ya arriba abre el campo (AlmaEnIslaReglas.puertaArriba). En la barra de estado, iOS puede no
/// entregar el toque y avisar solo «subir al inicio», a la única lista que lo acepta: mientras la página está arriba es esta
/// (no se ve ni se mueve); en cuanto baja, vuelve a ser la página y sube como siempre.
struct PuertaDeArriba: UIViewRepresentable {
    let pagina: UIScrollView
    let enTope: Bool
    let alTocar: () -> Void

    func makeCoordinator() -> Guia { Guia() }
    func makeUIView(context: Context) -> Lista {
        let v = Lista()
        v.delegate = context.coordinator
        v.backgroundColor = .clear
        v.showsVerticalScrollIndicator = false; v.showsHorizontalScrollIndicator = false
        v.contentInsetAdjustmentBehavior = .never
        v.isAccessibilityElement = false; v.accessibilityElementsHidden = true
        return v
    }
    func updateUIView(_ v: Lista, context: Context) {
        let g = context.coordinator
        if g.pagina !== pagina { g.pagina?.scrollsToTop = true; g.pagina = pagina }
        g.alTocar = alTocar
        pagina.scrollsToTop = !enTope
        v.scrollsToTop = enTope
    }
    static func dismantleUIView(_ v: Lista, coordinator g: Guia) { g.pagina?.scrollsToTop = true }

    /// Siempre un punto abajo: iOS solo le pide subir a una lista que puede subir.
    final class Lista: UIScrollView {
        override func layoutSubviews() {
            super.layoutSubviews()
            let alto = CGSize(width: bounds.width, height: bounds.height + 1)
            if contentSize != alto { contentSize = alto }
            if contentOffset.y != 1 { contentOffset = CGPoint(x: 0, y: 1) }
        }
    }
    final class Guia: NSObject, UIScrollViewDelegate {
        weak var pagina: UIScrollView?
        var alTocar: () -> Void = {}
        func scrollViewShouldScrollToTop(_ scrollView: UIScrollView) -> Bool { alTocar(); return false }
    }
}
