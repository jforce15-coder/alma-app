import SwiftUI
import UIKit

/// La Foto que habla (Hub specs/2026-12-17-foto-que-habla, look A · Labios que hablan): dibuja la foto de perfil con la pose
/// de `FotoHablaReglas.pose`, usando su mapa, sin IA de pago y sin red.
///   · Un solo reloj: la línea de tiempo de animación, que se pausa cuando no hay nada que mover.
///   · Boca: lo de debajo del centro de los labios baja y se ve la boca abierta (oscura), al ritmo de `nivel` (la envolvente
///     de la nota de su dueño, de 0 a 1).
///   · Párpado: la piel de arriba del ojo baja y lo cubre. Respiración: la foto crece apenas desde abajo. Cabeza: gira un
///     poco sobre el cuello. Hombros (estilo Cuerpo, con esqueleto): suben con la respiración.
///   · «Reducir movimiento»: quieta. Modo calma: solo boca y parpadeo. Por defecto (sin cara que mover): quieta; los ojos de
///     Alma en el círculo son la T4.
///   · Con `reloj`, dibuja el instante que le da quien la muestra (el bucle único de Clubs) y no corre el suyo.
///   · `mostrarMapa`: dibuja encima los puntos de ojos y labios, la silueta y los palitos (para revisar la Lectura).
struct FotoHablaVista: View {
    let imagen: UIImage
    let mapa: FotoHablaReglas.Mapa
    var estilo: FotoHablaReglas.Estilo = FotoHablaReglas.estiloElegido
    var calma = false
    var mostrarMapa = false
    var hablando = false
    /// El nivel de la voz en este instante (0 a 1); lo da quien reproduce la nota.
    var nivel: (Date) -> Double = { _ in 0 }
    /// El reloj de quien la muestra (R-06: un solo bucle por pantalla). Con él, la vista no corre su propio reloj: dibuja el
    /// instante que le dan (en Clubs, el del bucle único de la escena). Sin él, su TimelineView.
    var reloj: Date? = nil
    /// «Mi foto habla» apagada (H8): se ve quieta.
    var encendida = true

    @Environment(\.accessibilityReduceMotion) private var reducir
    @State private var memoria = Memoria()

    final class Memoria {
        var boca = 0.0
        var antes: Date?
        let inicio = Date()
    }

    private var resultado: FotoHablaReglas.Resultado { FotoHablaReglas.clasificar(mapa) }

    var body: some View {
        let quieta = reducir || !FotoHablaReglas.seMueve(mapa, encendida: encendida)
        Group {
            if let reloj {
                Canvas { ctx, tam in dibujar(&ctx, tam: tam, ahora: reloj, quieta: quieta) }
            } else {
                TimelineView(.animation(minimumInterval: 1.0 / 30, paused: quieta)) { linea in
                    Canvas { ctx, tam in
                        dibujar(&ctx, tam: tam, ahora: linea.date, quieta: quieta)
                    }
                }
            }
        }
        .accessibilityElement()
        .accessibilityLabel(Text(hablando ? "Foto de perfil, hablando" : "Foto de perfil"))
    }

    // MARK: - Dibujo

    private func dibujar(_ ctx: inout GraphicsContext, tam: CGSize, ahora: Date, quieta: Bool) {
        let foto = ctx.resolve(Image(uiImage: imagen))
        let marco = relleno(imagen.size, en: tam)
        let pose = calcular(ahora: ahora, quieta: quieta)
        let caraQ = FotoHablaReglas.caraQueHabla(mapa)

        var c = ctx
        // Respiración: escala desde el centro de abajo. Cabeza: giro sobre el cuello (o la barbilla).
        let pie = CGPoint(x: marco.midX, y: marco.maxY)
        c.translateBy(x: pie.x, y: pie.y)
        c.scaleBy(x: pose.respira, y: pose.respira)
        c.translateBy(x: -pie.x, y: -pie.y)
        if pose.cabeza != 0, let eje = ejeCabeza(caraQ) {
            let p = aPuntos(eje, marco)
            c.translateBy(x: p.x, y: p.y)
            c.rotate(by: .radians(pose.cabeza))
            c.translateBy(x: -p.x, y: -p.y)
        }
        c.draw(foto, in: marco)

        // Hombros: lo de debajo del cuello se estira hacia arriba desde abajo (sin dejar hueco).
        if pose.hombros > 0, let cuello = mapa.cuerpo[.cuello] {
            let desde = max(0, cuello.y + 0.02)
            let de = CGRect(x: 0, y: desde, width: 1, height: 1 - desde)
            let a = CGRect(x: 0, y: desde - pose.hombros, width: 1, height: 1 - desde + pose.hombros)
            copiar(&c, foto, marco: marco, de: de, a: a)
        }
        if let k = caraQ {
            boca(&c, foto, marco: marco, cara: k, apertura: pose.boca)
            for ojo in [k.ojoIzquierdo, k.ojoDerecho] { parpado(&c, foto, marco: marco, ojo: ojo, cierre: pose.parpado) }
        }
        if mostrarMapa { dibujarMapa(&c, marco: marco) }
    }

    private func calcular(ahora: Date, quieta: Bool) -> FotoHablaReglas.Pose {
        if quieta { return .quieta }
        let dt = memoria.antes.map { ahora.timeIntervalSince($0) } ?? 0
        memoria.antes = ahora
        memoria.boca = FotoHablaReglas.boca(nivel: hablando ? nivel(ahora) : 0, antes: memoria.boca, dt: min(dt, 0.1))
        return FotoHablaReglas.pose(t: ahora.timeIntervalSince(memoria.inicio), boca: memoria.boca, resultado: resultado,
                                    estilo: estilo, hombrosPosibles: FotoHablaReglas.tieneHombros(mapa),
                                    reducirMovimiento: false, calma: calma)
    }

    /// La foto llena el lugar sin deformarse (como .scaledToFill), centrada.
    private func relleno(_ img: CGSize, en tam: CGSize) -> CGRect {
        guard img.width > 0, img.height > 0 else { return CGRect(origin: .zero, size: tam) }
        let e = max(tam.width / img.width, tam.height / img.height)
        let w = img.width * e, h = img.height * e
        return CGRect(x: (tam.width - w) / 2, y: (tam.height - h) / 2, width: w, height: h)
    }

    private func aPuntos(_ p: FotoHablaReglas.Punto, _ marco: CGRect) -> CGPoint {
        CGPoint(x: marco.minX + p.x * marco.width, y: marco.minY + p.y * marco.height)
    }

    private func aPuntos(_ r: CGRect, _ marco: CGRect) -> CGRect {
        CGRect(x: marco.minX + r.minX * marco.width, y: marco.minY + r.minY * marco.height,
               width: r.width * marco.width, height: r.height * marco.height)
    }

    private func ejeCabeza(_ k: FotoHablaReglas.Cara?) -> FotoHablaReglas.Punto? {
        if let cuello = mapa.cuerpo[.cuello] { return cuello }
        guard let k else { return nil }
        return .init(k.caja.centro.x, k.caja.y + k.caja.alto)
    }

    /// La caja (0 a 1) de unos puntos.
    private func caja(_ p: [FotoHablaReglas.Punto]) -> CGRect? {
        guard let x0 = p.map(\.x).min(), let x1 = p.map(\.x).max(), let y0 = p.map(\.y).min(), let y1 = p.map(\.y).max(),
              x1 > x0 else { return nil }
        return CGRect(x: x0, y: y0, width: x1 - x0, height: max(y1 - y0, 0.002))
    }

    /// Copia el pedazo `de` de la foto en el lugar `a` (los dos de 0 a 1 sobre la foto), estirándolo.
    private func copiar(_ ctx: inout GraphicsContext, _ foto: GraphicsContext.ResolvedImage, marco: CGRect, de: CGRect, a: CGRect) {
        guard de.width > 0, de.height > 0 else { return }
        let sx = a.width / de.width, sy = a.height / de.height
        let entera = CGRect(x: a.minX - de.minX * sx, y: a.minY - de.minY * sy, width: sx, height: sy)
        var c = ctx
        c.clip(to: Path(aPuntos(a, marco)))
        c.draw(foto, in: aPuntos(entera, marco))
    }

    /// La boca: el labio de abajo y la barbilla bajan `apertura`; en el hueco, la boca por dentro (oscura, redondeada).
    private func boca(_ ctx: inout GraphicsContext, _ foto: GraphicsContext.ResolvedImage, marco: CGRect,
                      cara: FotoHablaReglas.Cara, apertura: Double) {
        guard apertura > 0.01, let labios = caja(cara.labiosFuera) else { return }
        let dentro = caja(cara.labiosDentro) ?? labios
        let baja = labios.height * FotoHablaReglas.Ritmo.bocaMax * apertura
        let medio = dentro.midY
        let hueco = CGRect(x: dentro.minX + dentro.width * 0.08, y: medio - baja * 0.15, width: dentro.width * 0.84,
                           height: baja * 1.15)
        ctx.fill(Path(ellipseIn: aPuntos(hueco, marco)), with: .color(Color(red: 0.16, green: 0.05, blue: 0.06)))
        // Lo de abajo: del medio de los labios a la barbilla (un alto de labios y medio), un poco más ancho que la boca.
        let ancho = labios.width * 1.5
        let de = CGRect(x: labios.midX - ancho / 2, y: medio, width: ancho, height: labios.height * 1.8)
        let a = CGRect(x: de.minX, y: medio + baja, width: ancho, height: de.height - baja)
        var cl = ctx
        cl.clip(to: Path(ellipseIn: aPuntos(de.insetBy(dx: 0, dy: -labios.height * 0.2), marco)))
        copiar(&cl, foto, marco: marco, de: de, a: a)
    }

    /// El párpado: la piel justo arriba del ojo baja y lo tapa según `cierre` (0 a 1).
    private func parpado(_ ctx: inout GraphicsContext, _ foto: GraphicsContext.ResolvedImage, marco: CGRect,
                         ojo: [FotoHablaReglas.Punto], cierre: Double) {
        guard cierre > 0.02, let o = caja(ojo) else { return }
        let ojoAlto = max(o.height, o.width * 0.3)
        let piel = CGRect(x: o.minX - o.width * 0.15, y: o.minY - ojoAlto * 1.1, width: o.width * 1.3, height: ojoAlto)
        let a = CGRect(x: piel.minX, y: piel.minY, width: piel.width, height: piel.height + ojoAlto * 1.25 * cierre)
        var c = ctx
        c.clip(to: Path(ellipseIn: aPuntos(a.insetBy(dx: 0, dy: -ojoAlto * 0.05), marco)))
        copiar(&c, foto, marco: marco, de: piel, a: a)
    }

    /// El mapa encima de la foto: ojos y labios (puntos), la silueta (línea) y los palitos con sus uniones.
    private func dibujarMapa(_ ctx: inout GraphicsContext, marco: CGRect) {
        let tinta = Color(red: 0.98, green: 0.45, blue: 0.36)
        let linea = Color.white.opacity(0.85)
        if mapa.silueta.count > 2 {
            var p = Path()
            p.addLines(mapa.silueta.map { aPuntos($0, marco) })
            p.closeSubpath()
            ctx.stroke(p, with: .color(linea.opacity(0.6)), style: StrokeStyle(lineWidth: 1.5, dash: [4, 4]))
        }
        for (u1, u2) in FotoHablaReglas.palitos {
            guard let a = mapa.cuerpo[u1], let b = mapa.cuerpo[u2] else { continue }
            var p = Path(); p.move(to: aPuntos(a, marco)); p.addLine(to: aPuntos(b, marco))
            ctx.stroke(p, with: .color(linea), lineWidth: 2)
        }
        for p in mapa.cuerpo.values {
            ctx.fill(Path(ellipseIn: CGRect(origin: aPuntos(p, marco), size: .zero).insetBy(dx: -4, dy: -4)), with: .color(tinta))
        }
        for k in mapa.caras {
            for p in k.ojoIzquierdo + k.ojoDerecho + k.labiosFuera + k.labiosDentro {
                ctx.fill(Path(ellipseIn: CGRect(origin: aPuntos(p, marco), size: .zero).insetBy(dx: -1.5, dy: -1.5)),
                         with: .color(tinta))
            }
        }
    }
}
