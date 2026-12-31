import SwiftUI
import UIKit

/// ALMA EXPANDIDA en la llamada de la app (Juan, 28-dic-2026; Decisión 227 del Hub): la roca de LlamadaVista crece hasta llenar
/// la pantalla y quedan solo sus ojos. No hay otra piedra: LlamadaVista le pide aquí su tamaño y su lugar (la misma RocaAlma).
///   · Entra con Expandir o abriendo dos dedos sobre Alma; sale con Volver, juntando los dedos o al terminar la llamada.
///   · En la llamada se queda llena (Juan, 28-dic-2026): lo que llega solo sale en el Cuadrito con el botón Ver; si la persona
///     pidió ver más, sale. Quién la puede sacar lo decide solo AlmaExpandidaReglas.sale.
///   · Lanzarla hacia abajo con un dedo (chica o llena) abre el chat escrito y la llamada sigue. Ningún gesto cuelga.
///   · Un toque suelto en la pantalla llena no cuelga: enseña Escribir y Terminar unos segundos.
///   · No toca la llamada ni el audio: solo cambia lo que se ve. Los números, en RocaTokens.Expandida; las reglas, en
///     AlmaExpandidaReglas.swift. En el inicio la misma función la hace la página (js/alma-expandida.js del Hub).
final class AlmaExpandida: NSObject, ObservableObject {
    static let shared = AlmaExpandida()
    typealias R = AlmaExpandidaReglas
    typealias T = RocaTokens.Expandida
    /// Un giro que Alma acaba de decir, para la página (Puente → AlmaExpandida.cuadrito).
    static let paraPagina = Notification.Name("alma.expandida.cuadrito")
    /// Alma lanzada hacia abajo: abrir el chat escrito sin tocar la llamada (ContentView).
    static let escribir = Notification.Name("alma.lanzar.escribir")
    /// Tocaron Ver en la página del inicio (Hub js/alma-expandida.js): abrir lo que quedó esperando (llega).
    private var alVer: (() -> Void)?
    /// El botón Ver, al lado de Volver, mientras hay algo que llegó sin pedirlo.
    @Published private(set) var conVer = false
    private var finVer: DispatchWorkItem?
    /// La pantalla de la llamada se fue estando llena sin que la persona la cerrara (el chat escrito, un corte): al volver, sigue llena.
    private var sigueLlena = false
    private var finLlamada: DispatchWorkItem?

    /// Prendida: desde que empieza a crecer hasta que vuelve del todo a su tamaño.
    @Published private(set) var on = false
    /// Hacia dónde va: true llena, false de vuelta.
    @Published private(set) var quiere = false
    /// Cuánto ha crecido (0…1), cuánto sube por el Cuadrito, cuánto la llevan dos dedos y cuánto la lleva uno al lanzarla.
    @Published private(set) var q = 0.0
    @Published private(set) var con = 0.0
    @Published private(set) var paseo = CGSize.zero
    @Published private(set) var lanzada = 0.0
    @Published private(set) var cuadro: R.Cuadro?
    @Published private(set) var conBotones = false
    /// «Suelta para escribir», mientras el dedo ya pasó la raya.
    @Published private(set) var armada = false
    /// Con «Reducir movimiento» no crece: se funde.
    @Published private(set) var velo = 1.0

    var chica = R.Chica(d: Double(RocaTokens.Tam.llamada), x: 195, y: 330)
    var pantalla = CGSize(width: 390, height: 844)
    private var rq = R.Resorte(), rc = R.Resorte(), rx = R.Resorte(), ry = R.Resorte(), rl = R.Resorte()
    private var gesto: R.Gesto?, centro = CGPoint.zero, lanza: R.Lanza?
    private var reloj: CADisplayLink?, antes = 0.0
    private var finCuadro: DispatchWorkItem?, finBotones: DispatchWorkItem?, venceCuadro = Date.distantPast
    private var quieto: Bool { UIAccessibility.isReduceMotionEnabled }

    // MARK: - La pantalla despierta

    /// Quién la pidió: la llamada de la app o la página del inicio. Solo suelta lo que ella misma tomó.
    private var despiertan: Set<String> = [], laTome = false
    var despierta: Bool { !despiertan.isEmpty }
    private func despierta(_ quien: String, _ si: Bool) {
        if si { despiertan.insert(quien) } else { despiertan.remove(quien) }
        let app = UIApplication.shared
        if despierta, !app.isIdleTimerDisabled { laTome = true; app.isIdleTimerDisabled = true }
        // En la calle la Guía de camino o la Conferencia pueden haberla pedido mientras tanto: entonces sigue despierta.
        if !despierta, laTome { laTome = false; app.isIdleTimerDisabled = GuiaCamino.shared.activa || Conferencia.shared.activa }
    }
    override private init() {
        super.init()
        // Si la app se va, la página puede no llegar a avisar: aquí se suelta sola (al volver, la página lo pide otra vez).
        NotificationCenter.default.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main) { [weak self] _ in self?.despierta("pagina", false) }
    }

    /// El brillo del borde: Suave de fábrica (Juan: «no muy fuerte»). La página manda el que se eligió en Ajustes.
    var brillo: (luz: Double, voz: Double, ancho: Double) { UserDefaults.standard.string(forKey: R.llaveBrillo) == "viva" ? T.viva : T.suave }

    /// Lo que pide la página: { accion: "expandida", que: "golpe" | "abre" | "cierra" | "brillo", brillo }
    func pagina(_ d: [String: Any]) {
        switch d["que"] as? String {
        case "golpe": Self.golpe()
        case "abre": despierta("pagina", true)
        case "cierra": despierta("pagina", false)
        case "ver": abrirVer()
        case "brillo": UserDefaults.standard.set((d["brillo"] as? String) == "viva" ? "viva" : "suave", forKey: R.llaveBrillo)
        default: break
        }
    }
    private static func golpe() { UIImpactFeedbackGenerator(style: .medium).impactOccurred() }

    // MARK: - Abrir y volver

    var pose: R.Pose {
        R.pose(chica, W: Double(pantalla.width), H: Double(pantalla.height), q: q, con: con, ojoR: Double(RocaTokens.Ojos.r), ojoY: Double(RocaTokens.Ojos.y))
    }
    private var L: Double { log(R.llena(Double(pantalla.width), Double(pantalla.height)) / chica.d) }

    private func empezar() {
        guard !on else { return }
        on = true; rq.pon(0); rc.pon(0); rx.pon(0); ry.pon(0); q = 0; con = 0; paseo = .zero; velo = 1
    }
    func abrir() { empezar(); guard !quiere else { return }; poner(true); va(1, T.abre) }
    /// El único camino para salir sin los dedos: el motivo lo aprueba AlmaExpandidaReglas.sale.
    func cerrar(_ m: R.Motivo = .persona) { guard on, quiere, R.sale(m, llamada: true) else { return }; gesto = nil; poner(false); va(0, T.cierraResorte) }
    /// Al irse la pantalla de la llamada: todo a su lugar, sin animar.
    func fuera() {
        gesto = nil; lanza = nil; if quiere { sigueLlena = true; poner(false) }   // con Volver o los dedos ya no la quiere: esta vez no fue la persona
        parar(); rq.pon(0); rl.pon(0); q = 0; con = 0; paseo = .zero; lanzada = 0; armada = false; velo = 1; on = false
    }
    /// La pantalla de la llamada volvió: si se había ido llena, sigue llena.
    func aparece() { guard sigueLlena else { return }; sigueLlena = false; abrir() }
    /// La llamada empezó, siguió o terminó (ContentView). Al terminar se espera el margen por si se cortó y vuelve; pasado, la
    /// próxima llamada empieza en su tamaño de siempre.
    func llamada(viva: Bool) {
        finLlamada?.cancel(); finLlamada = nil; guard !viva else { return }
        let f = DispatchWorkItem { [weak self] in if R.sale(.fin, llamada: false) { self?.sigueLlena = false } }
        finLlamada = f; DispatchQueue.main.asyncAfter(deadline: .now() + R.margen, execute: f)
    }
    private func poner(_ si: Bool) {
        quiere = si; despierta("llamada", si)
        if si { sigueLlena = false } else { quitarCuadro(); quitarBotones(); quitarVer() }
    }

    // MARK: - Lo que llega en la llamada

    /// Llegó algo que taparía a Alma llena. true: se quedó llena, con su título en el Cuadrito y el botón Ver. false: no está
    /// llena, o la persona lo pidió (sale para enseñarlo). enInicio: ahí la llena la página (Hub js/alma-expandida.js).
    func llega(_ titulo: String, pidio: Bool, enInicio: Bool = false, ver: @escaping () -> Void) -> Bool {
        let enPagina = enInicio && despiertan.contains("pagina")
        guard quiere || enPagina else { return false }
        if R.sale(pidio ? .ver : .llega, llamada: true) { cerrar(.ver); return false }
        alVer = ver
        guard quiere else { NotificationCenter.default.post(name: Self.paraPagina, object: ["clase": "dato", "grande": titulo, "chico": "", "ver": true] as [String: Any]); return true }
        cuadrito(.dato, grande: titulo); quitarBotones()
        withAnimation(.easeOut(duration: 0.2)) { conVer = true }
        finVer?.cancel(); let f = DispatchWorkItem { [weak self] in self?.quitarVer() }
        finVer = f; DispatchQueue.main.asyncAfter(deadline: .now() + (UIAccessibility.isVoiceOverRunning ? 2 : 1) * R.verDura, execute: f)
        return true
    }
    /// Tocaron Ver: sale y enseña lo que llegó.
    func abrirVer() { let f = alVer; alVer = nil; cerrar(.ver); f?() }
    private func quitarVer() { finVer?.cancel(); if conVer { withAnimation(.easeOut(duration: 0.2)) { conVer = false } } }
    private func va(_ a: Double, _ r: [Double]) {
        guard quieto else { rq.ve(a: a, r); andar(); return }
        withAnimation(.linear(duration: T.quieto / 2)) { velo = 0 }
        DispatchQueue.main.asyncAfter(deadline: .now() + T.quieto / 2) { [weak self] in
            guard let self, self.on else { return }
            let fin = self.quiere ? 1.0 : 0
            self.rq.pon(fin); self.q = fin; self.rc.pon(self.quiere && self.cuadro != nil ? 1 : 0); self.con = self.rc.x
            withAnimation(.linear(duration: T.quieto / 2)) { self.velo = 1 }
            if !self.quiere { self.on = false }
        }
    }

    // MARK: - Dos dedos (DedosAlma)

    func dedos(empieza a: CGPoint, _ b: CGPoint) {
        lanzaSuelta(cancela: true); empezar(); centro = CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2)
        gesto = R.empieza(s0: Double(hypot(a.x - b.x, a.y - b.y)), ve: exp(rq.x * L), L: L)
    }
    func dedos(van a: CGPoint, _ b: CGPoint) {
        guard var g = gesto else { return }
        R.mueve(&g, s: Double(hypot(a.x - b.x, a.y - b.y)), t: CACurrentMediaTime()); gesto = g
        if g.golpe { Self.golpe() }
        guard !quieto else { return }
        let dx = Double((a.x + b.x) / 2 - centro.x), dy = Double((a.y + b.y) / 2 - centro.y), n = max(1, (dx * dx + dy * dy).squareRoot()), gr = R.goma(n, T.paseo) / n
        rx.ve(a: dx * gr, [0.12, 1]); ry.ve(a: dy * gr, [0.12, 1])
        rq.ve(a: g.q, g.golpe || (g.arm && !g.llena) ? [0.42, 0.9] : [abs(rq.x - g.q) > 0.12 ? 0.3 : T.sigue[0], T.sigue[1]])
        andar()
    }
    func dedosSueltan(cancela: Bool) {
        guard let g = gesto else { return }
        gesto = nil; rx.ve(a: 0, [T.rebota[0], 0.8]); ry.ve(a: 0, [T.rebota[0], 0.8])
        let si = cancela ? quiere : R.suelta(g, t: CACurrentMediaTime()), igual = si == quiere
        if !igual { poner(si) }
        if quieto { if !igual { va(si ? 1 : 0, T.abre) } else if !si { on = false }; return }
        rq.ve(a: si ? 1 : 0, si ? T.abre : g.llena ? T.cierraResorte : T.rebota); andar()
    }

    // MARK: - Lanzarla con un dedo: hacia abajo, a escribir. Hacia arriba ya estás hablando: cede poquito y vuelve.

    func lanzaEmpieza(y: CGFloat) { guard gesto == nil else { return }; lanza = R.lanza(H: Double(pantalla.height), y: Double(y)) }
    func lanzaVa(_ d: CGPoint) {
        guard var g = lanza, gesto == nil else { return }
        R.lanzaMueve(&g, dx: Double(d.x), dy: Double(d.y), t: CACurrentMediaTime(), siArriba: false, siAbajo: true); lanza = g
        if g.golpe { Self.golpe() }
        if armada != (g.arm != 0) { armada = g.arm != 0 }
        rl.pon(g.y); lanzada = g.y
    }
    func lanzaSuelta(cancela: Bool) {
        guard let g = lanza else { return }
        lanza = nil; armada = false
        if quieto { rl.pon(0); lanzada = 0 } else { rl.ve(a: 0, [T.rebota[0], 0.8]); andar() }
        if !cancela, R.lanzaSuelta(g, t: CACurrentMediaTime()) > 0 { aEscribir() }
    }
    func aEscribir() { NotificationCenter.default.post(name: Self.escribir, object: nil) }

    // MARK: - El Cuadrito y los botones

    func cuadrito(_ clase: R.Clase, giro: String = "", grande: String, chico: String = "", calle: Bool = false) {
        guard on, quiere, let o = R.cuadro(clase: clase, giro: giro, grande: grande, chico: chico, calle: calle) else { return }
        if let c = cuadro, R.peso(o) < R.peso(c), Date() < venceCuadro { return }   // un giro no lo tapa un mensaje
        let dura = R.dura(o); venceCuadro = Date().addingTimeInterval(dura); finCuadro?.cancel()
        withAnimation(quieto ? .linear(duration: 0.2) : .spring(response: 0.5, dampingFraction: 0.8)) { cuadro = o }
        if quieto { rc.pon(1); con = 1 } else { rc.ve(a: 1, [0.6, 0.86]); andar() }
        let f = DispatchWorkItem { [weak self] in self?.quitarCuadro() }
        finCuadro = f; DispatchQueue.main.asyncAfter(deadline: .now() + dura, execute: f)
    }
    private func quitarCuadro() {
        finCuadro?.cancel(); guard cuadro != nil else { return }
        withAnimation(.easeOut(duration: 0.25)) { cuadro = nil }
        if quieto { rc.pon(0); con = 0 } else { rc.ve(a: 0, [0.7, 0.86]); andar() }
    }
    /// El giro que Alma acaba de decir en voz alta (GuiaCamino): a la llamada de la app y a la página del inicio.
    static func giro(_ giro: String, faltan: String, que: String) {
        let d = R.giroPagina(giro: giro, faltan: faltan, que: que)
        DispatchQueue.main.async {
            shared.cuadrito(.giro, giro: giro, grande: d["grande"] as? String ?? que, chico: d["chico"] as? String ?? "")
            NotificationCenter.default.post(name: paraPagina, object: d)
        }
    }
    func tocada() {
        guard quiere else { return }
        quitarVer(); withAnimation(.easeOut(duration: 0.2)) { conBotones = true }
        finBotones?.cancel(); let f = DispatchWorkItem { [weak self] in self?.quitarBotones() }
        finBotones = f; DispatchQueue.main.asyncAfter(deadline: .now() + (UIAccessibility.isVoiceOverRunning ? 12 : 4), execute: f)
    }
    private func quitarBotones() { finBotones?.cancel(); if conBotones { withAnimation(.easeOut(duration: 0.2)) { conBotones = false } } }

    // MARK: - El reloj: solo corre mientras algo se mueve

    private func andar() {
        guard reloj == nil else { return }
        antes = 0; let l = CADisplayLink(target: self, selector: #selector(paso(_:)))
        l.preferredFrameRateRange = CAFrameRateRange(minimum: 60, maximum: 120, preferred: 120)
        l.add(to: .main, forMode: .common); reloj = l
    }
    private func parar() { reloj?.invalidate(); reloj = nil }
    @objc private func paso(_ l: CADisplayLink) {
        let dt = antes > 0 ? l.timestamp - antes : 1.0 / 60
        antes = l.timestamp
        rq.paso(dt); rc.paso(dt); rx.paso(dt); ry.paso(dt)
        if lanza == nil { rl.paso(dt); lanzada = rl.x }
        q = rq.x; con = rc.x; paseo = CGSize(width: rx.x, height: ry.x)
        guard gesto == nil, rq.quieto, rc.quieto, abs(rx.x) < 0.3, abs(ry.x) < 0.3, lanza != nil || (abs(rl.x) < 0.3 && abs(rl.v) < 4) else { return }
        parar(); rq.pon(rq.a); rc.pon(rc.a); rx.pon(0); ry.pon(0); q = rq.x; con = rc.x; paseo = .zero
        if lanza == nil { rl.pon(0); lanzada = 0 }
        if !quiere, on { on = false }
    }
}

/// La roca de la llamada, que sabe crecer: la misma RocaAlma, con el tamaño y el lugar que dice AlmaExpandida. En reposo es
/// exactamente la de siempre. Solo esta vista se vuelve a pintar en cada cuadro, no toda la llamada.
struct RocaQueCrece: View {
    var nivel: CGFloat, claudio: Bool
    /// Cuánto la achica la tarjeta (96 / 180) o 1.
    var escala: CGFloat
    @ObservedObject private var x = AlmaExpandida.shared
    var body: some View {
        let p = x.on ? x.pose : nil, k = CGFloat(min(1, max(0, p?.k ?? 0))), l = CGFloat(x.lanzada)
        RocaAlma(diametro: p.map { CGFloat($0.d) / escala } ?? RocaTokens.Tam.llamada, nivel: nivel, enLlamada: true, claudio: claudio,
                 crece: k, ojosEscala: CGFloat(p?.ojos ?? 1), ojosSube: p.map { CGFloat($0.sube) + l * k / CGFloat($0.d) } ?? 0)
            .offset(x: p.map { (CGFloat($0.x - x.chica.x) + x.paseo.width * (1 - k)) / escala } ?? 0,
                    y: (p.map { CGFloat($0.y - x.chica.y) + x.paseo.height * (1 - k) } ?? 0) / escala + l * (1 - k) / escala)
            .opacity(x.velo)
            .frame(width: RocaTokens.Tam.llamada, height: RocaTokens.Tam.llamada)   // en la pantalla ocupa siempre lo mismo
    }
}

/// Lo de encima cuando Alma está expandida: el brillo del borde, el Cuadrito debajo de los ojos, Volver, Escribir y Terminar.
struct CapaExpandida: View {
    var nivel: CGFloat, claudio: Bool
    let terminar: () -> Void
    @ObservedObject private var x = AlmaExpandida.shared
    var body: some View {
        let p = x.pose, B = x.brillo, bajo = x.pantalla.height < CGFloat(RocaTokens.Expandida.bajo), amplia = min(x.pantalla.width, x.pantalla.height) > 700
        ZStack {
            if x.on {
                BordeAlma(claudio: claudio, ancho: CGFloat(B.ancho) * (amplia ? 1.35 : 1), luz: B.luz, voz: B.voz, nivel: nivel)
                    .opacity(AlmaExpandidaReglas.borde(p.k) * x.velo).allowsHitTesting(false)
                DedosAlma(toque: { x.tocada() }).allowsHitTesting(x.quiere)
                if let c = x.cuadro {
                    CuadritoVista(c: c, bajo: bajo, grande: amplia)
                        .frame(maxWidth: min(amplia ? 700 : 520, x.pantalla.width - 36))
                        .padding(.top, CGFloat(p.oy + p.od / 2) + (bajo ? 14 : 34))
                        .frame(maxHeight: .infinity, alignment: .top)
                        .transition(.opacity.combined(with: .scale(scale: 0.92, anchor: .top)))
                        .allowsHitTesting(false)
                }
                botones(bajo).opacity(x.quiere ? max(0, (p.k - 0.75) / 0.25) * x.velo : 0).allowsHitTesting(x.quiere)
            }
            if x.armada {
                Text("Suelta para escribir · la llamada sigue").font(.custom(TemaReglas.letraTexto, size: 15).weight(.semibold))
                    .foregroundStyle(.white).padding(.horizontal, 20).frame(height: 46)
                    .background(Capsule().fill(Color(red: 0.18, green: 0.19, blue: 0.19)))
                    .position(x: x.pantalla.width / 2, y: x.pantalla.height * 0.12).allowsHitTesting(false).transition(.opacity)
            }
        }
        .frame(width: x.pantalla.width, height: x.pantalla.height)
        .accessibilityElement(children: .contain).accessibilityAddTraits(x.on ? .isModal : [])
        .accessibilityAction(.escape) { x.cerrar() }
    }
    private func botones(_ bajo: Bool) -> some View {
        VStack {
            Spacer()
            HStack(spacing: 12) {
                if bajo { Spacer() }
                Button { x.cerrar() } label: { Label("Volver", systemImage: "arrow.down.right.and.arrow.up.left").boton(claro: true) }
                if x.conVer { Button { x.abrirVer() } label: { Text("Ver").boton(claro: true) }.transition(.opacity).accessibilityLabel("Ver completo lo que llegó") }
                if x.conBotones {
                    Button { x.aEscribir() } label: { Image(systemName: "square.and.pencil").boton(claro: true, ancho: 60) }.transition(.opacity).accessibilityLabel("Escribirle a Alma o mandarle una foto")
                    Button(action: terminar) { Text("Terminar").boton(claro: false) }.transition(.opacity).accessibilityLabel("Terminar la llamada")
                }
            }
            .buttonStyle(.plain).padding(.horizontal, 18).padding(.bottom, bajo ? 16 : 34)
        }
    }
}

private extension View {
    func boton(claro: Bool, ancho: CGFloat = 132) -> some View {
        font(.custom(TemaReglas.letraTexto, size: 17).weight(.semibold)).padding(.horizontal, ancho < 100 ? 0 : 20).frame(minWidth: ancho, minHeight: 60)
            .foregroundStyle(claro ? Color(red: 0.18, green: 0.18, blue: 0.18) : .white)
            .background(Capsule().fill(claro ? Color.white.opacity(0.78) : Color(red: 0.18, green: 0.19, blue: 0.19)))
            .contentShape(Capsule())
    }
}

/// Un dato a la vez, en letra muy grande. Lo que dice también se oye.
private struct CuadritoVista: View {
    let c: AlmaExpandidaReglas.Cuadro, bajo: Bool, grande: Bool
    private static let flechas = ["derecha": "arrow.turn.up.right", "izquierda": "arrow.turn.up.left", "recto": "arrow.up", "vuelta": "arrow.uturn.down",
                                  "rotonda": "arrow.triangle.turn.up.right.circle", "bus": "bus.fill", "bajar": "arrow.down.to.line", "llegar": "mappin.and.ellipse"]
    private var k: CGFloat { bajo ? 0.8 : grande ? 1.5 : 1 }
    var body: some View {
        Group {
            if c.clase == .giro {
                HStack(spacing: 20) {
                    Image(systemName: Self.flechas[c.giro] ?? "arrow.up").font(.system(size: 64 * k, weight: .bold))
                    VStack(alignment: .leading, spacing: 4) {
                        Text(c.grande).font(.custom(TemaReglas.letraTexto, fixedSize: 54 * k).weight(.semibold)).lineLimit(2)
                        if !c.chico.isEmpty { Text(c.chico).font(.custom(TemaReglas.letraTexto, fixedSize: 24 * k).weight(.semibold)).lineLimit(2) }
                    }
                }
            } else {
                VStack(spacing: 6) {
                    if !c.chico.isEmpty { Text(c.chico).font(.custom(TemaReglas.letraTexto, fixedSize: 17 * k).weight(.semibold)).opacity(0.75) }
                    Text(c.grande).font(.custom(TemaReglas.letraTexto, fixedSize: 34 * k).weight(.semibold)).multilineTextAlignment(.center).lineLimit(5)
                }
            }
        }
        .minimumScaleFactor(0.6)
        .foregroundStyle(Color(red: 0.18, green: 0.18, blue: 0.18))
        .padding(.horizontal, 26).padding(.vertical, bajo ? 12 : 22).frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: 32, style: .continuous).fill(.white.opacity(0.88)))
        .accessibilityElement(children: .combine)
    }
}

/// Los dedos sobre Alma: dos la agrandan, uno la lanza y (si lo piden) un toque. Va por UIKit: el gesto de SwiftUI no dice dónde
/// está cada dedo, y la regla necesita la distancia de verdad.
struct DedosAlma: UIViewRepresentable {
    var toque: (() -> Void)?
    func makeUIView(context: Context) -> UIView {
        let v = UIView(), c = context.coordinator
        v.backgroundColor = .clear; v.isMultipleTouchEnabled = true; v.isAccessibilityElement = false
        v.addGestureRecognizer(UIPinchGestureRecognizer(target: c, action: #selector(Coordinator.pinza(_:))))
        let uno = UIPanGestureRecognizer(target: c, action: #selector(Coordinator.lanza(_:)))
        uno.maximumNumberOfTouches = 1; v.addGestureRecognizer(uno)
        if toque != nil { v.addGestureRecognizer(UITapGestureRecognizer(target: c, action: #selector(Coordinator.toca))) }
        return v
    }
    func updateUIView(_ v: UIView, context: Context) { context.coordinator.toque = toque }
    func makeCoordinator() -> Coordinator { Coordinator(toque) }
    final class Coordinator: NSObject {
        var toque: (() -> Void)?
        init(_ t: (() -> Void)?) { toque = t }
        @objc func toca() { toque?() }
        @objc func lanza(_ g: UIPanGestureRecognizer) {
            let x = AlmaExpandida.shared
            switch g.state {
            case .began: x.lanzaEmpieza(y: g.location(in: nil).y - g.translation(in: nil).y); x.lanzaVa(g.translation(in: nil))
            case .changed: x.lanzaVa(g.translation(in: nil))
            case .ended: x.lanzaSuelta(cancela: false)
            case .cancelled, .failed: x.lanzaSuelta(cancela: true)
            default: break
            }
        }
        @objc func pinza(_ p: UIPinchGestureRecognizer) {
            let x = AlmaExpandida.shared
            switch p.state {
            case .began, .changed:
                guard p.numberOfTouches >= 2 else { return }   // con un dedo de menos espera: el otro ya se va
                let a = p.location(ofTouch: 0, in: nil), b = p.location(ofTouch: 1, in: nil)
                if p.state == .began { x.dedos(empieza: a, b) } else { x.dedos(van: a, b) }
            case .ended: x.dedosSueltan(cancela: false)
            case .cancelled, .failed: x.dedosSueltan(cancela: true)
            default: break
            }
        }
    }
}
