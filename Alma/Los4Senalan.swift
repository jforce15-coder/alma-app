import SwiftUI
import WebKit

/// Los 4 te ayudan mientras navegas: la fila de Los 4 debajo de la isla y el que sale a señalar (A · Salen a señalar).
/// Las decisiones están en Los4SenalanReglas; dónde viven y cómo vuelan, en LosCuatroIslaReglas (casa .debajo, salir,
/// volver); se pintan con LosCuatroIsla.punto (Hub Decisión 061 y 062). Un solo reloj (el TimelineView de la capa), que se
/// apaga cuando nadie está afuera.
final class Los4Senalan: ObservableObject {
    static let shared = Los4Senalan()
    typealias R = Los4SenalanReglas

    /// El que está afuera: qué señala, desde cuándo salió y el sitio de verdad de la página (para la frase).
    struct Turno: Equatable { var marca: R.Marca; var desde: Date; var sitio: String }
    /// El que vuelve a la fila: de qué cosa y desde cuándo.
    struct Vuelta: Equatable { var marca: R.Marca; var desde: Date }

    @Published private(set) var turno: Turno?
    @Published private(set) var vuelta: Vuelta?
    private(set) weak var web: WKWebView?
    private var cola: [R.Marca] = []
    /// Cuenta las veces que se calló: lo que llega de antes no sale (no se guarda la dirección: nada que limpiar).
    private var visita = 0
    /// Lo ya señalado en esta página, y cuántos salieron solos (como mucho R.Num.tope).
    private var vistas = Set<String>()
    private var solos = 0
    /// Los motivos de privacidad que el Revisor ya marcó solo en esta página (uno, una vez).
    private var marcados = Set<String>()
    typealias E = Los4EntradaReglas
    /// En una página de entrar: los pasos ya señalados en esta página y hasta cuándo se mira si toca el siguiente.
    private var pasos = Set<String>()
    private var hastaEntrada = Date.distantPast
    private var enEntrada = false
    /// Quién puede salir ahora (Los4SenalanReglas.presencia).
    private var presencia = R.Presencia.nadie
    /// Dónde termina el aviso «Te toca a ti» en la pantalla (0: no está): el Revisor marca siempre debajo de él.
    @Published var avisoAbajo: CGFloat = 0
    private var reloj: DispatchWorkItem?

    var activo: Bool { turno != nil || vuelta != nil }

    /// La página terminó de cargar: después de un respiro, salen los que tienen algo que señalar (como mucho R.Num.tope).
    func llego(_ nav: Navegador) {
        vistas = []; marcados = []; solos = 0; pasos = []; enEntrada = false
        empieza(nav)
    }

    /// Cambió quién puede salir (ContentView.presenciaLos4): todos callan y empieza lo que toca ahora.
    func cambia(_ p: R.Presencia, _ nav: Navegador) {
        presencia = p
        if p != .nadie && !nav.cargando { empieza(nav) } else { calla() }
    }

    private func empieza(_ nav: Navegador) {
        calla()
        guard presencia != .nadie, !nav.enInicio, !nav.esSpacio, !nav.pantallaPropia else { return }
        web = nav.web
        hastaEntrada = Date().addingTimeInterval(E.Num.tope)
        luego(R.Num.respiro) { [weak self] in self?.mirar(pedido: false) }
    }

    /// Tocaron la fila: vuelven a señalar todo lo de esta página, aunque ya lo hayan señalado.
    func pedir(_ nav: Navegador) {
        calla()
        guard presencia == .fila, !nav.enInicio, !nav.esSpacio, !nav.pantallaPropia else { return }
        web = nav.web
        mirar(pedido: true)
    }

    /// Se cambió de página, de dirección o de pestaña, o se escondió la fila: todos a la fila, sin vuelo, y lo que venía en
    /// camino ya no cuenta.
    func calla() {
        visita += 1
        reloj?.cancel(); reloj = nil; cola = []
        if turno != nil { turno = nil }
        if vuelta != nil { vuelta = nil }
        // Un sitio que entra en dos pasos cambia la dirección sin cargar otra página: se vuelve a mirar qué falta (si carga, `llego`).
        guard enEntrada, presencia != .nadie else { return }
        enEntrada = false; pasos = []
        luego(E.Num.mira) { [weak self] in
            guard let self, let w = self.web, ManosAlma.shared.nav?.web === w else { return }
            self.mirar(pedido: false)
        }
    }

    /// Mira la página ahora y entrega lo que se puede señalar en ella, con su sitio de verdad. Si algo cambió mientras
    /// contestaba (la página, la fila, la dirección), no entrega nada.
    private func leer(_ fin: @escaping (_ marcas: [R.Marca], _ sitio: String) -> Void) {
        correr(presencia == .fila ? R.sondeo : R.sondeoClave) { j, u, w in
            let sitio = R.sitio(u.host)
            fin(R.seguras(R.marcas(j), segura: u.scheme?.lowercased() == "https", sitio: sitio,
                          privada: MundoReglas.esPrivada(host: u.host ?? "", ruta: u.path, titulo: w.title ?? ""), tarjeta: R.hayTarjeta(j)), sitio)
        }
    }
    private func correr(_ js: String, _ fin: @escaping (_ json: String?, _ u: URL, _ w: WKWebView) -> Void) {
        guard presencia != .nadie, let w = web, !w.isLoading, let u = w.url else { return }
        let esta = visita
        w.evaluateJavaScript(js, in: nil, in: .defaultClient) { [weak self, weak w] r in
            DispatchQueue.main.async {
                guard let self, let w, self.presencia != .nadie, self.web === w, self.visita == esta, !w.isLoading, w.url == u,
                      case .success(let v) = r else { return }
                fin(v as? String, u, w)
            }
        }
    }

    // MARK: - En una página de entrar (Los4EntradaReglas)

    /// ¿Se mira si es de entrar? Con los 4 en su fila o con la pausa por la contraseña; el código y la tarjeta van aparte.
    private var miraEntrada: Bool { presencia == .fila || presencia == .solo("clave") }
    /// Juan tiene el cursor en la página (también en un marco): ya sabe dónde va, no se le señala nada.
    private var conCursor: Bool { web?.scrollView.subviews.contains { $0.isFirstResponder } ?? false }

    /// El paso que falta ahora (con candado y un sitio claro). Solo sale qué paso es y dónde está; de un campo, si está vacío.
    private func leerEntrada(_ fin: @escaping (_ v: E.Vista, _ sitio: String) -> Void) {
        correr(E.sondeo) { j, u, _ in
            var v = E.vista(j)
            let sitio = R.sitio(u.host)
            if u.scheme?.lowercased() != "https" || sitio.isEmpty { v.marca = nil }
            fin(v, sitio)
        }
    }
    private func mirar(pedido: Bool) {
        guard miraEntrada else { mirarPagina(pedido: pedido); return }
        leerEntrada { [weak self] v, sitio in
            guard let self else { return }
            self.enEntrada = v.es
            guard v.es else { self.mirarPagina(pedido: pedido); return }
            self.entrada(v, sitio, pedido: pedido)
        }
    }
    /// Señala el paso que toca, o espera a que toque. Como mucho dos minutos por página.
    private func entrada(_ v: E.Vista, _ sitio: String, pedido: Bool) {
        if let m = E.toca(v, escribe: v.cursor && conCursor, ya: pasos, pedido: pedido) {
            pasos.insert(m.detalle)
            sale(m, sitio, pedido: pedido)
        } else if pasos.count < E.Paso.allCases.count, Date() < hastaEntrada {
            luego(E.Num.mira) { [weak self] in self?.otraMirada() }
        }
    }
    private func otraMirada() {
        leerEntrada { [weak self] v, sitio in
            guard let self, v.es else { return }
            self.entrada(v, sitio, pedido: false)
        }
    }

    private func mirarPagina(pedido: Bool) {
        leer { [weak self] m, _ in
            guard let self else { return }
            if case .solo(let motivo) = self.presencia { self.cola = R.delMotivo(m, motivo, ya: self.marcados) }
            else { self.cola = R.turno(m, vistas: self.vistas, pedido: pedido, ya: self.solos) }
            self.siguiente(pedido: pedido)
        }
    }

    /// Sale el que sigue. Justo antes se vuelve a mirar la página: si la cosa ya no está, se omite.
    private func siguiente(pedido: Bool) {
        guard presencia != .nadie, !cola.isEmpty else { return }
        let espera = cola.removeFirst()
        leer { [weak self] ahora, sitio in
            guard let self else { return }
            guard let m = R.sigueAhi(espera, en: ahora) else { self.siguiente(pedido: pedido); return }
            self.vistas.insert(m.llave)
            if case .solo(let motivo) = self.presencia { self.marcados.insert(motivo) }
            if !pedido { self.solos += 1 }
            self.sale(m, sitio, pedido: pedido)
        }
    }

    /// Sale a señalar. Mientras está afuera se vuelve a medir: si la página se acomodó, el recuadro va con la cosa; si ya no
    /// está, o Juan puso el cursor en el campo, vuelve enseguida (antes se quedaba quieto y caía sobre lo de al lado).
    private func sale(_ m: R.Marca, _ sitio: String, pedido: Bool) {
        turno = Turno(marca: m, desde: Date(), sitio: sitio)
        // Con VoiceOver, la frase se dice (el dibujo no se lee), menos encima del aviso «Te toca a ti».
        if R.seDice(m, self.presencia, pedido: pedido), UIAccessibility.isVoiceOverRunning { UIAccessibility.post(notification: .announcement, argument: R.frase(m, sitio: sitio)) }
        sigue(hasta: Date().addingTimeInterval(LosCuatroIslaReglas.total(LosCuatroIslaReglas.Num.sale) + R.Num.queda), pedido: pedido)
    }
    private func sigue(hasta: Date, pedido: Bool) {
        let falta = hasta.timeIntervalSinceNow
        guard falta > 0 else { volver(pedido: pedido); return }
        luego(min(falta, E.Num.sigue)) { [weak self] in
            guard let self, let t = self.turno else { return }
            // Si la página no contesta, igual se quita a su hora.
            self.luego(max(0.05, hasta.timeIntervalSinceNow)) { [weak self] in self?.volver(pedido: pedido) }
            let ahora: (R.Marca?) -> Void = { [weak self] m in
                guard let self, self.turno?.desde == t.desde else { return }
                guard let m else { self.volver(pedido: pedido); return }
                if self.turno?.marca != m { self.turno?.marca = m }
                self.sigue(hasta: hasta, pedido: pedido)
            }
            if t.marca.entrada { self.leerEntrada { [weak self] v, _ in ahora(E.sigue(t.marca, v, escribe: v.cursor && self?.conCursor == true)) } }
            else { self.leer { m, _ in ahora(R.sigueAhi(t.marca, en: m)) } }
        }
    }

    private func volver(pedido: Bool) {
        guard let t = turno else { return }
        reloj?.cancel()
        turno = nil
        vuelta = Vuelta(marca: t.marca, desde: Date())
        luego(LosCuatroIslaReglas.total(LosCuatroIslaReglas.Num.vuelve) + R.Num.entre) { [weak self] in
            guard let self else { return }
            self.vuelta = nil
            if t.marca.entrada { self.otraMirada() } else { self.siguiente(pedido: pedido) }
        }
    }

    private func luego(_ s: TimeInterval, _ hacer: @escaping () -> Void) {
        reloj?.cancel()   // uno solo: el que se pone deja sin efecto al de antes
        let w = DispatchWorkItem(block: hacer)
        reloj = w
        DispatchQueue.main.asyncAfter(deadline: .now() + s, execute: w)
    }
}

/// Dónde termina el aviso «Te toca a ti»: lo mide el aviso mismo, para que el Revisor nunca marque encima de él.
struct MideAvisoTeToca: ViewModifier {
    func body(content: Content) -> some View {
        content.background(GeometryReader { g in
            let y = g.frame(in: .global).maxY
            Color.clear
                .onAppear { Los4Senalan.shared.avisoAbajo = y }
                .onChange(of: y) { _, n in Los4Senalan.shared.avisoAbajo = n }
                .onDisappear { Los4Senalan.shared.avisoAbajo = 0 }
        })
    }
}

/// La capa encima de la página: la fila de Los 4 debajo de la isla, el que sale, su recuadro y su frase. Con `solo` (la pausa
/// de privacidad) no hay fila ni zona de toque: únicamente el Revisor, su recuadro y su frase, y ningún toque se queda aquí.
struct Los4SenalanCapa: View {
    @ObservedObject private var los4 = Los4Senalan.shared
    @Environment(\.accessibilityReduceMotion) private var sinMovimiento
    /// Dónde viven (la isla del navegador: AlmaEnIslaReglas.siempre).
    let ap: AlmaEnIslaReglas.Aparato
    /// Lo que ocupa abajo la barra del navegador (la cosa debajo de ella no se señala).
    let abajo: CGFloat
    let solo: Bool
    let alTocar: () -> Void

    private typealias R = Los4SenalanReglas
    private typealias I = LosCuatroIslaReglas

    var body: some View {
        GeometryReader { g in
            let origen = g.frame(in: .global).origin
            ZStack(alignment: .topLeading) {
                TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !los4.activo)) { ctx in
                    let ahora = ctx.date
                    let marcado = marco(origen, g.size)
                    Canvas { gc, _ in dibujar(&gc, ahora, marcado) }
                        .overlay(alignment: .topLeading) { etiqueta(ahora, marcado) }
                }
                .allowsHitTesting(false)
                // Tocar la fila: vuelven a señalar lo de esta página.
                if !solo {
                    let c = filaCentro
                    Color.clear.contentShape(Rectangle())
                        .frame(width: 72, height: 44)
                        .position(x: c.x, y: c.y)
                        .onTapGesture { alTocar() }
                        .accessibilityElement()
                        .accessibilityLabel("Los 4 te ayudan")
                        .accessibilityHint("Te señalan lo importante de esta página")
                        .accessibilityAddTraits(.isButton)
                }
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(!solo)
        .accessibilityHidden(solo)
    }

    private var lugar: I.Lugar { .isla(ap) }
    private var filaCentro: CGPoint {
        let a = I.casa(0, lugar, lado: .debajo), b = I.casa(3, lugar, lado: .debajo)
        return CGPoint(x: (a.x + b.x) / 2, y: a.y)
    }

    /// Lo que se señala ahora, en puntos de esta capa: su recuadro y lo visible (nil: no hay o ya no se ve).
    private func marco(_ origen: CGPoint, _ tam: CGSize) -> (m: R.Marca, r: CGRect, visible: CGRect)? {
        guard let m = los4.turno?.marca ?? los4.vuelta?.marca, let w = los4.web, w.window != nil else { return nil }
        let sv = w.scrollView
        let enVista = R.enVista(m, zoom: Double(sv.zoomScale), corrido: sv.contentOffset)
        let enVentana = w.convert(enVista, to: nil).offsetBy(dx: -origen.x, dy: -origen.y)
        let pagina = w.convert(w.bounds, to: nil).offsetBy(dx: -origen.x, dy: -origen.y)
        var visible = pagina.intersection(CGRect(x: 0, y: ap.arriba, width: tam.width, height: max(0, tam.height - ap.arriba - abajo)))
        if solo, !visible.isNull {
            guard let v = R.bajoAviso(visible, abajo: Double(los4.avisoAbajo - origen.y)) else { return nil }
            visible = v
        }
        guard !visible.isNull, R.seVe(enVentana, en: visible) else { return nil }
        return (m, R.recuadro(enVentana, en: visible), visible)
    }

    /// Cuánto lleva afuera el que salió (con «Reducir movimiento», ya llegó: no viaja).
    private func tAfuera(_ ahora: Date) -> Double? {
        guard let t = los4.turno else { return nil }
        return sinMovimiento ? 99 : ahora.timeIntervalSince(t.desde)
    }

    private func dibujar(_ gc: inout GraphicsContext, _ ahora: Date, _ marcado: (m: R.Marca, r: CGRect, visible: CGRect)?) {
        let t = ahora.timeIntervalSinceReferenceDate
        let afuera = los4.turno?.marca.ayuda.quien ?? los4.vuelta?.marca.ayuda.quien
        // la fila: los que no salieron, juntos y en reposo
        if !solo { for i in 0 ..< I.cuantos where i != afuera {
            let p = I.casa(i, lugar, lado: .debajo)
            LosCuatroIsla.punto(&gc, i, en: CGPoint(x: p.x, y: p.y), escala: I.Num.reposo, t: t, quieto: sinMovimiento)
        } }
        // el Revisor solo: si el campo no se ve, o ya volvió, no se pinta nada
        guard let i = afuera, !solo || marcado != nil else { return }
        if let ta = tAfuera(ahora) {
            guard let mk = marcado else {   // la cosa salió de la pantalla: espera en la fila
                let p = I.casa(i, lugar, lado: .debajo)
                LosCuatroIsla.punto(&gc, i, en: CGPoint(x: p.x, y: p.y), escala: I.Num.reposo, t: t, quieto: sinMovimiento)
                return
            }
            let pose = I.salir(i, lugar, a: R.puesto(mk.r), t: ta, suave: sinMovimiento, lado: .debajo)
            let llega = max(0, min(1, (pose.u - 0.75) / 0.25))
            if llega > 0 { recuadro(&gc, mk.r, i, llega) }
            LosCuatroIsla.punto(&gc, i, pose, t: t, quieto: sinMovimiento)
        } else if let v = los4.vuelta {
            let tv = sinMovimiento ? 99 : ahora.timeIntervalSince(v.desde)
            if solo && tv >= I.total(I.Num.vuelve) { return }
            let desde = marcado.map { R.puesto($0.r) } ?? I.casa(i, lugar, lado: .debajo)
            if let mk = marcado { recuadro(&gc, mk.r, i, max(0, 1 - tv / 0.25)) }
            LosCuatroIsla.punto(&gc, i, I.volver(i, lugar, desde: desde, t: tv, suave: sinMovimiento, lado: .debajo), t: t, quieto: sinMovimiento)
        }
    }

    /// El recuadro con su color: un borde y un resplandor suave, sin tapar la cosa.
    private func recuadro(_ gc: inout GraphicsContext, _ r: CGRect, _ i: Int, _ a: Double) {
        let color = Color(hex: LosCuatroIsla.colores[max(0, min(3, i))])
        let forma = Path(roundedRect: r, cornerRadius: R.Num.radio, style: .continuous)
        var g = gc
        g.opacity = a
        g.addFilter(.shadow(color: color.opacity(0.8), radius: 8))
        g.stroke(forma, with: .color(color), lineWidth: 2.5)
        g.fill(forma, with: .color(color.opacity(0.08)))
    }

    /// La frase del que señala, en una cápsula oscura, encima o debajo del recuadro.
    @ViewBuilder private func etiqueta(_ ahora: Date, _ marcado: (m: R.Marca, r: CGRect, visible: CGRect)?) -> some View {
        if let mk = marcado, let ta = tAfuera(ahora), let sitio = los4.turno?.sitio {
            let llego = sinMovimiento || I.salir(mk.m.ayuda.quien, lugar, a: R.puesto(mk.r), t: ta, lado: .debajo).u >= 1
            let texto = R.frase(mk.m, sitio: sitio)
            let mide = R.fraseMedida(texto, en: mk.visible)
            let p = R.frasePunto(mk.r, ancho: Double(mide.width), alto: Double(mide.height), en: mk.visible)
            Text(texto)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Color.almaFondo)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)   // el sitio se lee completo: más renglones, nunca «…»
                .padding(.horizontal, 12).padding(.vertical, 5)
                .frame(width: mide.width)
                .frame(minHeight: R.Num.frase)
                .background(RoundedRectangle(cornerRadius: R.Num.frase / 2, style: .continuous).fill(Color.almaTinta.opacity(0.92)))
                .overlay(RoundedRectangle(cornerRadius: R.Num.frase / 2, style: .continuous).stroke(Color(hex: LosCuatroIsla.colores[mk.m.ayuda.quien]).opacity(0.9), lineWidth: 1))
                .position(x: p.x, y: p.y)
                .opacity(llego ? 1 : 0)
                .animation(.easeOut(duration: 0.2), value: llego)
                .accessibilityHidden(true)
        }
    }
}
