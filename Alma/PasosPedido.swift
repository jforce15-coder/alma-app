import SwiftUI
import WebKit

/// Los Pasos del pedido en el navegador (PasosPedidoReglas): la línea de la derecha y lo que se dice encima de la barra de
/// abajo. Escucha a SesionesAgentes (cada paso que corre en la pestaña prestada y cada latido) y nunca le manda un paso: solo
/// detiene a Los 4 («Volver aquí», la misma puerta de navegar a mano) y los suelta («Seguir»).
final class PasosPedido: ObservableObject {
    static let shared = PasosPedido()
    typealias R = PasosPedidoReglas

    @Published private(set) var linea: R.Linea?
    /// C o B, y lo que falta para irse. El reloj corre por dentro: la pantalla solo cambia cuando cambian estos.
    @Published private(set) var estilo = R.Estilo.fotos
    @Published private(set) var quedan = Int(R.Reloj.seVa)
    private var reloj = R.Reloj() { didSet { if estilo != reloj.estilo { estilo = reloj.estilo }; if quedan != reloj.quedan { quedan = reloj.quedan } } }
    /// El paso abierto (el destino es el que sigue al último) o la lista entera (`todos`).
    @Published private(set) var abierto: Int?
    @Published private(set) var volvio: Int?
    /// La página de cada paso, chica. Solo en memoria, en este aparato: se borra al irse la línea.
    @Published private(set) var fotos: [Int: UIImage] = [:]
    static let todos = -1

    private weak var web: WKWebView?
    private var pagina: [String: Any] = [:]
    private var hora: Timer?
    private var antes = Date()
    private var nacio = Date()
    /// Cuándo terminó el pedido (como sea).
    private var acabo: Date?
    /// Volver espera a que termine el paso que está corriendo.
    private var porVolver: String?

    /// La línea va solo en la pestaña de ese pedido.
    func en(_ w: WKWebView) -> Bool { linea != nil && web === w }
    /// Los 4 no reciben pasos: Juan está en una página de antes.
    var enPausa: Bool { volvio != nil && linea?.viva == true }

    // MARK: Lo que pasa

    func empieza(_ x: PrestamoReglas.Prestamo, en w: WKWebView, pagina p: [String: Any], destino: String) {
        quitar()
        web = w; pagina = p; nacio = Date(); acabo = nil; antes = Date(); reloj = R.Reloj()
        linea = R.Linea(pedido: x.pedido, sitio: x.sitio, destino: destino)
        let t = Timer(timeInterval: 1, repeats: true) { [weak self] _ in self?.tic() }
        RunLoop.main.add(t, forMode: .common)
        hora = t
    }
    private func tic() {
        let s = Date().timeIntervalSince(antes); antes = Date()
        guard let l = linea else { return }
        guard web != nil, Date().timeIntervalSince(nacio) < PrestamoReglas.dura || !l.viva else { quitar(); return }
        var r = reloj
        let seVa = r.pasa(s, fase: l.fase, abierto: abierto != nil, volvio: volvio != nil)
        reloj = r
        if seVa { quitar(); return }
        if let a = acabo, !fotos.isEmpty, R.olvidaFotos(terminoHace: Date().timeIntervalSince(a)) { fotos = [:] }
    }
    func quitar() {
        if enPausa { SesionesAgentes.shared.detener(false) }
        hora?.invalidate(); hora = nil
        linea = nil; abierto = nil; volvio = nil; porVolver = nil; fotos = [:]; pagina = [:]; web = nil
    }

    func corre(pedido: String?, dice: String, accion: String) {
        guard var l = linea, l.pedido == pedido else { return }
        l.corre(dice: dice, accion: accion); linea = l
        if l.enPaso { fotos[l.pasos.count - 1] = nil }
    }
    /// El paso contestó. `tab`: la pestaña donde corrió.
    func corrio(pedido: String?, ok: Bool, tocaPrivada: Bool, tab: PestanaAgente) {
        guard var l = linea, l.pedido == pedido else { return }
        let suya = tab.prestada && tab.web === web
        if let q = tab.toca { l.leToca(q) } else if tocaPrivada { l.leToca("") }
        else { l.corrio(ok: ok, url: suya ? tab.web.url?.absoluteString : nil, envio: ManosAlma.shared.nav?.llegoConEnvio(tab.web) ?? true) }
        pon(l)
        if ok, suya, l.fase == .trabaja, !l.enPaso, !l.pasos.isEmpty { fotografiar(l.pasos.count - 1, tab) }
        guard let u = porVolver else { return }
        porVolver = nil
        if case .toca = l.fase { volvio = nil; SesionesAgentes.shared.detener(false) } else { abrir(u) }   // le toca a Juan: esa página no se pierde
    }
    /// Juan los soltó desde las ventanas de Los 4.
    func soltaron() { porVolver = nil; volvio = nil }
    func listo() { guard var l = linea else { return }; l.dijoListo(); pon(l) }
    func vista(_ v: [String: Any]) { guard var l = linea, l.viva else { return }; let pausa = enPausa; l.pon(v); pon(l); if pausa, !l.viva { SesionesAgentes.shared.detener(false) } }
    private func pon(_ l: R.Linea) {
        guard l != linea else { return }
        let f = linea?.fase
        linea = l
        guard f != l.fase else { return }
        acabo = l.viva ? nil : Date()
        if case .toca = l.fase { abierto = nil }
        switch l.fase {
        case .llego: decir("Listo: " + l.destino)
        case .falla(let p), .termino(let p): decir(p)
        case .toca(let q): decir("Te toca a ti" + (q.isEmpty ? "" : ": " + q))
        case .trabaja: break
        }
    }
    private func decir(_ t: String) { UIAccessibility.post(notification: .announcement, argument: t) }

    private func fotografiar(_ i: Int, _ tab: PestanaAgente) {
        let w = tab.web, u = w.url?.absoluteString ?? "", b = w.bounds, pedido = linea?.pedido
        let puede: () -> Bool = { R.foto(url: u, titulo: w.title ?? "", delicada: tab.delicada || tab.deJuanAhora != nil, guardaSesion: w.configuration.websiteDataStore.isPersistent, cargando: w.isLoading) }
        guard w.window != nil, b.width > 10, b.height > 10, puede() else { return }
        let c = WKSnapshotConfiguration()
        c.rect = CGRect(x: 0, y: 0, width: b.width, height: min(b.height, b.width * R.fotoAlto))
        c.snapshotWidth = NSNumber(value: R.fotoAncho)
        Navegador.foto(w, c) { [weak self] img in
            // Mientras se tomaba pudo cambiar de página o salir una contraseña.
            guard let self, let img, pedido != nil, self.linea?.pedido == pedido, w.url?.absoluteString == u, puede(),
                  self.acabo.map({ !R.olvidaFotos(terminoHace: Date().timeIntervalSince($0)) }) ?? true else { return }
            self.fotos[i] = img
            if self.fotos.count > R.fotosTope, let v = self.fotos.keys.min() { self.fotos[v] = nil }
        }
    }

    // MARK: Lo que toca Juan

    func abre(_ i: Int) { reloj.toco(); abierto = abierto == i ? nil : i }
    func cierra() { reloj.toco(); abierto = nil }
    func cambia() { abierto = nil; reloj.cambia() }

    func volver(_ i: Int) {
        guard let l = linea, case .si(let u) = R.volver(l, i) else { return }
        reloj.toco(); abierto = nil; volvio = i
        if l.viva { SesionesAgentes.shared.detener(true) }
        if SesionesAgentes.shared.navegadorCorre { porVolver = u } else { abrir(u) }
    }
    /// Pide la página otra vez (GET). Nunca el historial: ahí una página de formulario se volvería a enviar.
    private func abrir(_ u: String) {
        guard let w = web, let l = linea, PrestamoReglas.enSitio(u, l.sitio), let d = URL(string: u) else { return }
        w.load(URLRequest(url: d))
    }
    /// Los 4 siguen desde la página que Juan tiene delante: primero la leen.
    func seguir() {
        guard enPausa else { volvio = nil; return }
        porVolver = nil; volvio = nil
        SesionesAgentes.shared.detener(false)
    }
    /// Con el pedido terminado: la última página a la que se puede ir.
    var ultima: Int? { linea.flatMap { l in l.pasos.indices.last { if case .si = R.volver(l, $0) { return true }; return false } } }
    func alFinal() { let f = ultima; volvio = nil; if let f, let l = linea, case .si(let u) = R.volver(l, f) { abrir(u) } }
    /// Pedir lo mismo otra vez es un pedido nuevo, con sus mismas reglas.
    /// `fin`: por qué no se pidió, o nil. Fuera del sitio del pedido no se pide nada.
    func reintentar(_ fin: @escaping (String?) -> Void) {
        guard let w = web, let l = linea, !l.viva else { fin(nil); return }
        if let no = R.noReintenta(url: w.url, sitio: l.sitio) { fin(no); return }
        SesionesAgentes.shared.pedirDesdePagina(pagina, en: w, destino: l.destino) { [weak self] ok, _ in
            if ok, self?.linea?.pedido == l.pedido { self?.quitar() }   // lo tomaron en su propia pestaña
            fin(ok ? nil : "No se pudo pedir. Prueba en un momento.")
        }
    }
}

// MARK: - La línea

private enum C {
    static let hecho = Color(red: 0x2F / 255, green: 0x78 / 255, blue: 0x53 / 255)
    static let falla = Color(red: 0x8A / 255, green: 0x5A / 255, blue: 0)
    static let borde = Color(red: 0x8F / 255, green: 0x88 / 255, blue: 0x82 / 255)
    static let suave = Color(red: 0x6F / 255, green: 0x68 / 255, blue: 0x67 / 255)
    static let toca = Color(red: 0xB5 / 255, green: 0x4D / 255, blue: 0x36 / 255)
    static let panel = Color(red: 0x1B / 255, green: 0x1A / 255, blue: 0x1A / 255)
    static let barra = Color(red: 0x24 / 255, green: 0x58 / 255, blue: 0x4F / 255)
    static func de(_ e: PasosPedidoReglas.Estado) -> Color {
        switch e { case .hecho: return hecho; case .ahora: return .almaCoral; case .toca: return toca; case .falla: return falla; case .falta: return borde }
    }
}

/// El punto de un paso: su número si falta, su señal si no. Solo late el de ahora.
private struct PuntoPaso: View {
    let estado: PasosPedidoReglas.Estado
    let numero: Int
    var destino = false
    var aqui = false
    var quieto = false
    let tam: CGFloat
    @Environment(\.accessibilityReduceMotion) private var sinMovimiento
    @State private var late = false

    var body: some View {
        let lleno = estado != .falta || destino
        ZStack {
            Circle().fill(estado == .falta ? (destino ? Color.almaTinta : .white) : C.de(estado))
            if !lleno { Circle().stroke(C.borde, lineWidth: 1.6) }
            senal
        }
        .frame(width: tam, height: tam)
        .overlay {
            if estado == .ahora || estado == .toca {
                Circle().stroke(Color.almaCoral, lineWidth: 2).padding(-4)
                    .opacity(sinMovimiento || quieto ? 0.7 : late ? 0.9 : 0.25)
                    .onAppear { if !sinMovimiento { withAnimation(.easeInOut(duration: 1).repeatForever(autoreverses: true)) { late = true } } }
            }
        }
        .overlay { if aqui { Circle().stroke(Color.almaTinta, lineWidth: 2.5).padding(-4) } }
    }
    @ViewBuilder private var senal: some View {
        if destino { Image(systemName: "flag.fill").font(.system(size: tam * 0.42, weight: .semibold)).foregroundStyle(.white) }
        else {
            switch estado {
            case .hecho: Image(systemName: "checkmark").font(.system(size: tam * 0.42, weight: .bold)).foregroundStyle(.white)
            case .ahora: Circle().fill(.white).frame(width: tam * 0.32, height: tam * 0.32)
            case .toca: Image(systemName: "hand.tap.fill").font(.system(size: tam * 0.46, weight: .semibold)).foregroundStyle(.white)
            case .falla: Image(systemName: "exclamationmark").font(.system(size: tam * 0.5, weight: .bold)).foregroundStyle(.white)
            case .falta: Text("\(numero)").font(.system(size: tam * 0.43, weight: .bold)).foregroundStyle(C.suave)
            }
        }
    }
}

struct LineaPasos: View {
    @ObservedObject private var p = PasosPedido.shared
    @Environment(\.accessibilityReduceMotion) private var sinMovimiento
    let ancho: CGFloat
    private typealias R = PasosPedidoReglas
    private var fotos: Bool { p.estilo == .fotos }

    var body: some View {
        VStack(spacing: 0) {
            Button { p.cambia() } label: {
                Image(systemName: fotos ? "chevron.right.2" : "chevron.left.2").font(.system(size: 13, weight: .semibold))
                    .frame(maxWidth: .infinity).frame(height: CGFloat(R.Medida.tocar)).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(fotos ? "Encoger los pasos" : "Ver los pasos con su foto")
            if let l = p.linea {
                ScrollViewReader { v in
                    ScrollView(showsIndicators: false) {
                        VStack(spacing: 0) { nodos(l) }.padding(.vertical, 6).frame(maxWidth: .infinity)
                    }
                    .scrollBounceBehavior(.basedOnSize)
                    .onChange(of: l.actual, initial: true) { _, i in centra(v, i) }
                    .onChange(of: fotos) { _, _ in centra(v, l.actual) }
                }
            }
        }
        .foregroundStyle(Color.almaTinta)
        .frame(width: ancho)
        .frame(maxHeight: .infinity)
        .clipped()
        .background(Color.almaFondo.ignoresSafeArea(edges: .trailing))
        .overlay(alignment: .leading) { Rectangle().fill(Color.almaBorde).frame(width: 0.5) }
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .environment(\.colorScheme, .light)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Pasos del pedido")
    }
    private func centra(_ v: ScrollViewProxy, _ i: Int) {
        DispatchQueue.main.async { withAnimation(sinMovimiento ? nil : .easeOut(duration: 0.25)) { v.scrollTo(i, anchor: .center) } }
    }

    @ViewBuilder private func nodos(_ l: R.Linea) -> some View {
        let n = l.nodos, junta = fotos ? 0 : R.juntos(l)
        if junta > 0 {
            Button { p.abre(PasosPedido.todos) } label: {
                Text("+\(junta)").font(.system(size: 12, weight: .bold)).foregroundStyle(C.hecho)
                    .frame(width: 32, height: 28)
                    .overlay(Capsule().stroke(C.hecho, style: StrokeStyle(lineWidth: 1.5, dash: [3, 3])))
                    .frame(maxWidth: .infinity, minHeight: CGFloat(R.Medida.tocar)).contentShape(Rectangle())
            }
            .buttonStyle(.plain).accessibilityLabel("\(junta) pasos hechos: ver todos")
        }
        ForEach(junta..<(n.count + 1), id: \.self) { i in
            let destino = i == n.count, e: R.Estado = destino ? (l.fase == .llego ? .hecho : .falta) : n[i].estado
            if i > 0 { Rectangle().fill(i <= l.actual ? C.hecho : Color.almaBorde).frame(width: 2, height: 8).accessibilityHidden(true) }
            Button { p.abre(i) } label: {
                Group { if fotos { conFoto(l, i, e, destino) } else { enCarril(l, i, e, destino) } }
                    .frame(maxWidth: .infinity, minHeight: CGFloat(R.Medida.tocar)).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .id(i)
            .accessibilityLabel(R.voz(l, i, aqui: p.volvio == i))
            .accessibilityHint("Abre el paso")
            .accessibilityShowsLargeContentViewer { Text(destino ? l.destino : n[i].nombre) }
        }
    }
    private func nombre(_ l: R.Linea, _ i: Int) -> String { i < l.nodos.count ? l.nodos[i].nombre : l.destino }
    private func punto(_ i: Int, _ e: R.Estado, _ destino: Bool, _ tam: Double) -> some View {
        PuntoPaso(estado: e, numero: i + 1, destino: destino, aqui: p.volvio == i, quieto: p.volvio != nil, tam: CGFloat(tam))
    }

    private func conFoto(_ l: R.Linea, _ i: Int, _ e: R.Estado, _ destino: Bool) -> some View {
        let pad = ancho > CGFloat(R.Medida.fotos), alto = CGFloat(pad ? R.Medida.fotoPad : R.Medida.foto)
        // La del destino, al llegar, es la última página.
        let foto = destino ? (l.fase == .llego ? p.fotos[l.pasos.count - 1] : nil) : p.fotos[i]
        return VStack(spacing: 0) {
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous).fill(e == .falta ? Color.clear : .white)
                if let foto { Image(uiImage: foto).resizable().scaledToFill() } else if e != .falta { dibujo }
            }
            .frame(maxWidth: .infinity).frame(height: alto)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(e == .falta ? Color.almaBorde : e == .ahora ? C.toca : C.de(e), style: StrokeStyle(lineWidth: 1.6, dash: e == .falta ? [4, 3] : [])))
            punto(i, e, destino, R.Medida.puntoFoto).background(Circle().fill(Color.almaFondo).padding(-2)).padding(.top, -11)
            Text(nombre(l, i)).font(.footnote.weight(e == .hecho || e == .falta ? (destino ? .bold : .medium) : .bold))
                .foregroundStyle(destino || e == .ahora || e == .toca || e == .falla ? Color.almaTinta : C.suave)
                .multilineTextAlignment(.center).lineLimit(3).minimumScaleFactor(0.85)
                .padding(.top, 5).padding(.bottom, 2)
        }
        .padding(.horizontal, pad ? 16 : 7).padding(.top, 2)
    }
    /// Sin foto (o si no se debe tomar): un dibujo, el mismo para todas.
    private var dibujo: some View {
        VStack(alignment: .leading, spacing: 4) {
            Capsule().fill(C.barra).frame(width: 40, height: 7)
            Capsule().fill(Color.almaBorde).frame(height: 4)
            Capsule().fill(Color.almaBorde).frame(height: 4).padding(.trailing, 16)
        }
        .padding(7).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .accessibilityHidden(true)
    }

    /// Un botón por paso; se lee, a lo largo, el de ahora y el destino.
    private func enCarril(_ l: R.Linea, _ i: Int, _ e: R.Estado, _ destino: Bool) -> some View {
        VStack(spacing: 6) {
            punto(i, e, destino, R.Medida.punto)
            if destino || (e != .hecho && e != .falta) { LetraDeLado(texto: nombre(l, i)) }
        }
        .padding(.vertical, 8)
    }
}

/// Un renglón girado que ocupa su alto de verdad, sin pasar de 170 puntos.
private struct LetraDeLado: View {
    let texto: String
    var body: some View {
        Gira { Text(texto).font(.footnote.weight(.semibold)).foregroundStyle(Color.almaTinta).lineLimit(1).truncationMode(.tail).fixedSize(horizontal: false, vertical: true).rotationEffect(.degrees(90)) }
    }
    private struct Gira: Layout {
        private func largo(_ s: Subviews) -> CGSize { s[0].sizeThatFits(ProposedViewSize(width: min(170, s[0].sizeThatFits(.unspecified).width), height: nil)) }
        func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize { let t = largo(subviews); return CGSize(width: t.height, height: t.width) }
        func placeSubviews(in b: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
            subviews[0].place(at: CGPoint(x: b.midX, y: b.midY), anchor: .center, proposal: ProposedViewSize(largo(subviews)))
        }
    }
}

// MARK: - El paso abierto

/// Lo que sale al tocar un paso, al lado de la línea: qué es y, si se puede, «Volver aquí». Desde «+3», la lista entera.
struct PasoAbierto: View {
    @ObservedObject private var p = PasosPedido.shared
    private typealias R = PasosPedidoReglas
    @State private var elegido: Int?

    var body: some View {
        if let l = p.linea, let i = p.abierto {
            ZStack(alignment: .trailing) {
                Color.black.opacity(0.001).onTapGesture { p.cierra() }.accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 8) {
                    HStack(alignment: .top, spacing: 0) {
                        Text(i == PasosPedido.todos ? "Pasos del pedido" : i < l.nodos.count ? l.nodos[i].nombre : l.destino)
                            .font(.headline).padding(.top, 11).accessibilityAddTraits(.isHeader)
                        Spacer(minLength: 4)
                        Button { p.cierra() } label: { Image(systemName: "xmark").font(.system(size: 14, weight: .semibold)).frame(width: 44, height: 44).contentShape(Rectangle()) }
                            .buttonStyle(.plain).accessibilityLabel("Cerrar")
                    }
                    ViewThatFits(in: .vertical) {
                        contenido(l, i)
                        ScrollView { contenido(l, i) }.scrollBounceBehavior(.basedOnSize)
                    }
                }
                .foregroundStyle(Color.almaFondo)
                .padding(.leading, 14).padding([.trailing, .bottom], 10).padding(.top, 2)
                .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(C.panel))
                .frame(maxWidth: 290)
                .padding(.horizontal, 8).padding(.vertical, 12)
                .dynamicTypeSize(...DynamicTypeSize.accessibility2)
                .accessibilityElement(children: .contain)
                .accessibilityAddTraits(.isModal)
                .accessibilityAction(.escape) { p.cierra() }
            }
            .environment(\.colorScheme, .dark)
        }
    }
    @ViewBuilder private func contenido(_ l: R.Linea, _ i: Int) -> some View {
        if i == PasosPedido.todos {
            VStack(alignment: .leading, spacing: 2) {
                ForEach(Array(0...l.nodos.count), id: \.self) { k in
                    let destino = k == l.nodos.count, e: R.Estado = destino ? (l.fase == .llego ? .hecho : .falta) : l.nodos[k].estado
                    Button { elegido = elegido == k ? nil : k } label: {
                        HStack(spacing: 10) {
                            PuntoPaso(estado: e, numero: k + 1, destino: destino, aqui: false, quieto: true, tam: 22)
                            Text(destino ? l.destino : l.nodos[k].nombre).font(.subheadline.weight(destino ? .bold : .medium)).multilineTextAlignment(.leading)
                            Spacer(minLength: 0)
                        }
                        .frame(minHeight: 44).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).accessibilityLabel(R.voz(l, k, aqui: p.volvio == k))
                    if elegido == k { uno(l, k).padding(.bottom, 8) }
                }
            }
        } else { uno(l, i) }
    }
    private func uno(_ l: R.Linea, _ i: Int) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(R.detalle(l, i, aqui: p.volvio == i)).font(.subheadline).foregroundStyle(Color.almaBorde).fixedSize(horizontal: false, vertical: true)
            if p.volvio != i, case .si = R.volver(l, i) {
                Button { p.volver(i) } label: {
                    Label("Volver aquí", systemImage: "arrow.uturn.backward").font(.body.weight(.semibold)).foregroundStyle(Color.almaTinta)
                        .frame(maxWidth: .infinity, minHeight: 46)
                        .background(RoundedRectangle(cornerRadius: 15, style: .continuous).fill(Color.almaFondo))
                }
                .buttonStyle(.plain)
                .accessibilityHint(l.viva ? "Los 4 esperan hasta que toques Seguir" : "")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Encima de la barra de abajo

/// Un renglón solo cuando hace falta: volviste, te toca, falló o ya llegó. Con el botón que sigue.
struct AvisoPasos: View {
    @ObservedObject private var p = PasosPedido.shared
    @State private var pidiendo = false
    @State private var noPudo: String?
    @State private var abierta = false
    private typealias R = PasosPedidoReglas

    var body: some View {
        if let l = p.linea, let x = que(l) {
            HStack(spacing: 10) {
                PuntoPaso(estado: x.estado, numero: 0, quieto: true, tam: 26).accessibilityHidden(true)
                // Nunca cortado: lo que no cabe se abre de un toque, ahí mismo (InstruccionReglas).
                InstruccionLos4(texto: texto(x), nota: InstruccionReglas.de(x.nota).corta, tinta: .primary, suave: C.suave, abierta: $abierta)
                Spacer(minLength: 0)
                if let b = x.boton {
                    Button(action: x.hace) {
                        Text(b).font(.subheadline.weight(.semibold)).foregroundStyle(.white).padding(.horizontal, 15)
                            .frame(minWidth: 44, minHeight: 44)
                            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.almaTinta))
                    }
                    .buttonStyle(.plain).disabled(pidiendo).fixedSize()
                }
                if x.cierra {
                    Button { p.quitar() } label: { Image(systemName: "xmark").font(.system(size: 14, weight: .semibold)).frame(width: 44, height: 44).contentShape(Rectangle()) }
                        .buttonStyle(.plain).accessibilityLabel("Quitar los pasos")
                }
            }
            .padding(.horizontal, 14).padding(.top, 8).padding(.bottom, 2)
            .frame(maxWidth: 700)
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        }
    }
    private func texto(_ x: Dice) -> InstruccionReglas.Texto {
        let nota = InstruccionReglas.de(x.nota)
        return InstruccionReglas.de(x.titulo, detalle: x.mas.isEmpty ? nota.completa : x.mas)
    }
    private struct Dice { var estado: R.Estado; var titulo: String; var nota = ""; var mas = ""; var boton: String?; var cierra = false; var hace: () -> Void = {} }
    private func que(_ l: R.Linea) -> Dice? {
        if let v = p.volvio, l.pasos.indices.contains(v) {
            if l.viva { return Dice(estado: .hecho, titulo: "Volviste a «" + l.pasos[v].nombre + "»", nota: "Los 4 esperan. Al seguir, parten de la página que tengas aquí.", boton: "Seguir") { p.seguir() } }
            return Dice(estado: .hecho, titulo: "Volviste a «" + l.pasos[v].nombre + "»", boton: "Ir al final") { p.alFinal() }
        }
        switch l.fase {
        case .trabaja: return nil
        case .toca(let q):
            if q.isEmpty { return nil }   // la pantalla privada ya tiene su aviso
            // Un pedido específico del Hub (pideClaro_) dice la acción completa; lo demás, el botón de la página.
            if let e = SesionesAgentes.shared.pedido(.navegador), e.que == q { return Dice(estado: .toca, titulo: q, mas: e.detalle, boton: "Listo") { SesionesAgentes.shared.listo(.navegador) } }
            return Dice(estado: .toca, titulo: "Te toca a ti", nota: "Toca «" + q + "» en la página", boton: "Listo") { SesionesAgentes.shared.listo(.navegador) }
        case .llego: return Dice(estado: .hecho, titulo: "Listo", nota: "Los pasos se quitan en \(p.quedan) s", boton: "Quitar") { p.quitar() }
        case .termino(let t): return Dice(estado: .hecho, titulo: t, nota: "Los pasos se quitan en \(p.quedan) s", boton: "Quitar") { p.quitar() }
        case .falla(let t):
            return Dice(estado: .falla, titulo: t, nota: noPudo ?? "Reintentar lo pide otra vez en esta página.", boton: pidiendo ? "Pidiendo…" : "Reintentar", cierra: true) {
                pidiendo = true; noPudo = nil
                p.reintentar { no in pidiendo = false; noPudo = no }
            }
        }
    }
}
