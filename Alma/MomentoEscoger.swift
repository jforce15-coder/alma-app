import SwiftUI
import UIKit

/// Moments v3, T4: lo mágico de **escoger el Moment** en la revisión (Juan, 16-dic-2026: «El momento en que se selecciona el
/// Moment en la línea del tiempo tiene que verse mágico… Tiene que intervenir Alma y los cuatro fantásticos. Se tiene que
/// sentir como que el tiempo se va deteniendo con el dedo del usuario: mientras el usuario mueve tiene el tiempo, y cuando
/// suelta se empieza a reproducir en slow motion el fragmento que seleccionó»). Lo que RevisarMomentVista pone encima de la
/// revisión, además de Los 4 (que ya sostienen el tramo: LosCuatroIslaReglas, Hub Decisión 062):
///   · AlmaEnRevisionMoment: Alma interviene **desde la isla** (AlmaEnIslaVista, forma acompaña; Hub Decisiones 059 y 061:
///     una sola roca, la de la isla, y una sola isla). Su línea cambia con lo que hace el dedo (MomentsReglas.lineaAlma) y su
///     brillo sube con el movimiento del dedo (MomentsReglas.brilloAlma). Sin isla (un iPhone con muesca o acostado) no
///     aparece: nunca una segunda roca.
///   · PolvoDelMoment: el polvo dorado de grabar, en modo quieto sobre el cuadro detenido; al soltar gira y se va.
///   · DedoEnTramo: lo que el dedo lleva mientras tiene el tramo (los tics de la mano y los relojes cortos).
/// Todo es solo de la pantalla: son capas de la vista, encima del video de la revisión. El Moment se arma y se guarda sin
/// ellas (el armado no las conoce y este archivo no toca el video ni el rollo: hay un check). Con «Reducir movimiento» nada
/// viaja: la isla ya está en su lugar y el polvo solo aparece y se va. Lógica pura: MomentsReglas (tics, línea, brillo) y
/// MomentoEfectosReglas (polvoQuieto).
struct AlmaEnRevisionMoment: View {
    typealias M = MomentsReglas
    let fase: M.FaseAlma
    /// El brillo de su roca (de 0 a 1): MomentsReglas.brilloAlma.
    let brillo: Double

    var body: some View {
        Group {
            if let ap = Self.aparato {
                AlmaEnIslaVista(modo: .acompana, ap: ap, titulo: M.lineaAlma(fase, ancha: ap.ipad), nivel: CGFloat(brillo)) { _ in }
            }
        }
        // Aquí Alma solo acompaña: no recibe toques (la revisión dice lo mismo en su texto, que sí se lee con VoiceOver).
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// Dónde vive la isla en este aparato (nil: sin isla), con la misma regla que en el navegador (AlmaEnIslaReglas.aparato).
    @MainActor static var aparato: AlmaEnIslaReglas.Aparato? {
        guard let v = UIApplication.shared.connectedScenes.compactMap({ ($0 as? UIWindowScene)?.keyWindow }).first else { return nil }
        return AlmaEnIslaReglas.aparato(ancho: v.bounds.width, alto: v.bounds.height, arriba: v.safeAreaInsets.top)
    }

    /// En el iPhone la línea de Alma llega a la hora de iOS: se esconde mientras está la revisión (como en el navegador).
    @MainActor static var ocultaHora: Bool { AlmaEnIslaReglas.ocultaHora(.acompana, aparato) }
}

/// El polvo dorado sobre el cuadro detenido: quieto mientras el dedo tiene el tiempo (`desde`: cuándo tomó el tramo) y, al
/// soltar (`soltado`), gira hacia el centro y se va. Es la misma capa de los efectos al grabar, en modo quieto: sin onda, sin
/// tinte y sin reloj mientras está quieta. Aparece con un fundido corto.
struct PolvoDelMoment: View {
    typealias E = MomentoEfectosReglas
    let desde: Date
    let soltado: Date?
    /// Ancho entre alto de la imagen del Moment (nil: todo el marco).
    let proporcion: CGFloat?
    @State private var visto = false

    var body: some View {
        GeometryReader { g in
            let r = Self.encaja(proporcion, en: g.size)
            MomentoEfectos(desde: desde, soltado: soltado, centro: CGPoint(x: r.midX, y: r.midY), imagen: r, tamano: g.size, quieto: true)
        }
        .opacity(visto ? 1 : 0)
        .onAppear { withAnimation(.easeOut(duration: E.quietoEntra)) { visto = true } }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// Cuánto vive la capa después de soltar (luego la revisión la quita: no queda ningún reloj).
    static func dura(reducir: Bool) -> Double { E.quietoDura(reducir: reducir) }

    /// Dónde cae la imagen dentro del marco (entera, centrada, sin deformarla).
    static func encaja(_ p: CGFloat?, en t: CGSize) -> CGRect {
        guard let p, p.isFinite, p > 0, t.width > 0, t.height > 0 else { return CGRect(origin: .zero, size: t) }
        let w = min(t.width, t.height * p), h = w / p
        return CGRect(x: (t.width - w) / 2, y: (t.height - h) / 2, width: w, height: h)
    }
}

/// Lo que el dedo lleva mientras tiene el tramo. No se pinta: es una clase para que cambiarlo no redibuje la revisión.
///   · El ancla de los tics (MomentsReglas.ticks) y el golpecito de perilla en la mano.
///   · El último aviso del dedo, para saber lo rápido que va el tramo (MomentsReglas.velocidadTramo).
///   · Los relojes cortos de la revisión (el brillo que se calma, «Mira…» que vuelve al reposo, el polvo que se quita): uno
///     por nombre, y el nuevo cancela al anterior.
final class DedoEnTramo {
    typealias M = MomentsReglas
    private var ancla = 0.0
    private var antes: (cuando: Date, inicio: Double)?
    private var relojes: [String: DispatchWorkItem] = [:]
    private let tic = UISelectionFeedbackGenerator()

    /// El dedo toma el tramo, que empieza en `inicio` (segundos de la toma).
    func tomar(_ inicio: Double) {
        ancla = inicio
        antes = nil
        tic.prepare()
    }

    /// El dedo movió el tramo a `inicio`: un tic en la mano si cruzó otra décima de segundo (varias en un mismo aviso se
    /// sienten como una) y lo rápido que va el tramo (segundos de la toma por segundo; 0 en el primer aviso).
    func mover(a inicio: Double, ahora: Date = Date()) -> Double {
        let r = M.ticks(antes: ancla, despues: inicio)
        if r.cuantos > 0 {
            tic.selectionChanged()
            tic.prepare()
        }
        ancla = r.ancla
        let v = antes.map { M.velocidadTramo(antes: $0.inicio, despues: inicio, segundos: ahora.timeIntervalSince($0.cuando)) } ?? 0
        antes = (ahora, inicio)
        return v
    }

    /// El dedo suelta el tramo.
    func soltar() { antes = nil }

    /// Dentro de `segundos`, `hacer` (en el hilo principal). Otro reloj con el mismo nombre cancela al anterior.
    func luego(_ nombre: String, _ segundos: Double, _ hacer: @escaping () -> Void) {
        relojes[nombre]?.cancel()
        let w = DispatchWorkItem(block: hacer)
        relojes[nombre] = w
        DispatchQueue.main.asyncAfter(deadline: .now() + max(0, segundos), execute: w)
    }

    /// Al cerrar la revisión: ningún reloj queda pendiente.
    func parar() {
        relojes.values.forEach { $0.cancel() }
        relojes = [:]
        antes = nil
    }
}

/// «Compartir en un grupo» (Clubs T5; Juan, 16-dic-2026: «en los privados se permite subir Moments»): debajo de «Guardar
/// Moment», solo si la app tiene la Puerta a Clubs (Hub Decisión 065: Moments funciona completo sin ella y solo conoce su
/// protocolo, PuertaAClubs). Guarda el Moment como siempre y, además, Clubs se lleva una copia a tu circulito del grupo. Este
/// botón no toca el video ni el rollo: lo hace RevisarMomentVista.guardar(enGrupo:).
struct CompartirEnUnGrupo: View {
    let activo: Bool
    let compartir: (PuertaAClubs) -> Void

    var body: some View {
        if let puerta = PuertasAClubs.abierta {
            Button { compartir(puerta) } label: {
                HStack(spacing: 10) {
                    Image(systemName: "person.3")
                    Text("Compartir en un grupo")
                }
                .font(EstiloCamara.texto(16, .semibold))
                .foregroundStyle(EstiloCamara.tinta)
                .frame(maxWidth: .infinity, minHeight: 48)
                .background(RoundedRectangle(cornerRadius: 16).fill(EstiloCamara.boton))
                .opacity(activo ? 1 : 0.4)
            }
            .buttonStyle(.plain)
            .disabled(!activo)
            .accessibilityHint("Guarda el Moment y lo comparte en tu grupo de Clubs")
        }
    }
}
