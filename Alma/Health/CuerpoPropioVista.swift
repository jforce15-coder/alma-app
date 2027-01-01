import SwiftUI
import UniformTypeIdentifiers
import WebKit

/// Tu figura en la portada de Health (Juan, 31-dic-2026: «deberíamos tener una versión muy parecida a mí ya en Health»), con su
/// luz, su piel, su pelo y su ropa. Primero se ve la foto que trae el archivo; el 3D se arma detrás y la reemplaza cuando ya pintó.
/// Se dibuja con el motor que viene en la app (Recursos/Cuerpo), en una página sin red. Si el motor no está o no abre, queda la
/// foto. La tapa de privacidad es la misma cuenta del avatar (EscaneoReglas.tapada).
struct CuerpoPropioCubo: View {
    let leida: CuerpoPropioLeida
    /// Latidos medidos hace poco, o nil: el cuerpo respira tranquilo, sin marcar ningún pulso.
    let latido: Double?
    let detenido: Bool
    /// Lo que la portada ocupa en cada orilla: el 3D se acomoda en lo que queda libre.
    let aire: EdgeInsets
    /// Cuánto gira sola respecto de como la persona la dejó (radianes): en Body se ve de otro lado y en Health vuelve.
    var giro = 0.0
    @ObservedObject private var m = CuerpoPropioModelo.shared
    @Environment(\.accessibilityReduceMotion) private var quieto
    @State private var tapada = UIScreen.main.isCaptured
    @State private var pinto = false
    @State private var fallo = false
    @State private var suelto = false

    var body: some View {
        ZStack {
            LinearGradient(colors: [Color.white, Tinta.papel], startPoint: .top, endPoint: .bottom)
            CuerpoPropioFoto(foto: leida.foto)
                .opacity(CuerpoPropioReglas.capa(pinto: pinto, fallo: fallo) == .foto ? 1 : 0)
            if CuerpoPropioReglas.arma(hayMotor: CuerpoPropioVisor.hayMotor, tapada: false, aLaVista: !suelto, caidas: m.caidas), !fallo {
                CuerpoPropioVisor(leida: leida, latido: latido, quieto: quieto, pausa: tapada || detenido, aire: aire, giro: giro) { a in
                    switch a {
                    case .pinto: withAnimation(quieto ? nil : .easeOut(duration: 0.5)) { pinto = true }
                    case .fallo: fallo = true
                    case .cayo: pinto = false; m.caidas += 1
                    }
                }
                .id(m.caidas)
                .opacity(pinto ? 1 : 0)
            }
            if tapada {
                Text("Tu 3D se oculta si sales de Alma o se graba la pantalla.").font(Tipo.sans(14)).multilineTextAlignment(.center)
                    .padding(32).frame(maxWidth: .infinity, maxHeight: .infinity).background(Tinta.papel)
            }
        }
        .foregroundStyle(Tinta.tinta)
        .environment(\.colorScheme, .light)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(pinto ? "Tu figura en 3D. Arrástrala de lado para girarla; con dos dedos se acerca y se aleja" : "Tu figura")
        .accessibilityAddTraits(.isImage)
        .modifier(CuerpoPropioTapa(tapada: $tapada))
        // Falta memoria: se suelta el 3D y queda la foto hasta volver a entrar.
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didReceiveMemoryWarningNotification)) { _ in suelto = true; pinto = false }
    }
}

/// La foto de la figura llenando la pantalla: en una más ancha, su fondo (la orilla de la foto, sin el cuerpo) sigue a los lados.
private struct CuerpoPropioFoto: View {
    let foto: UIImage
    var body: some View {
        GeometryReader { g in
            let e = CuerpoPropioReglas.encuadre(ancho: Double(g.size.width), alto: Double(g.size.height))
            let alto = g.size.height * CGFloat(e.alto), ancho = alto * CGFloat(CuerpoPropioReglas.fotoForma), sobra = g.size.width > ancho + 1
            ZStack(alignment: .top) {
                if sobra {
                    HStack(spacing: 0) { orilla(0); orilla(1) }
                        .frame(width: g.size.width, height: alto).blur(radius: 24, opaque: true)
                        .offset(y: -g.size.height * CGFloat(e.sube))
                }
                Image(uiImage: foto).resizable().frame(width: ancho, height: alto)
                    .mask(LinearGradient(stops: [.init(color: sobra ? .clear : .black, location: 0), .init(color: .black, location: 0.16),
                                                 .init(color: .black, location: 0.84), .init(color: sobra ? .clear : .black, location: 1)], startPoint: .leading, endPoint: .trailing))
                    .offset(y: -g.size.height * CGFloat(e.sube))
            }
            .frame(width: g.size.width, height: g.size.height, alignment: .top).clipped()
        }
    }
    /// Una tira de la orilla de la foto (0 izquierda, 1 derecha), estirada: ahí solo hay fondo.
    @ViewBuilder private func orilla(_ lado: CGFloat) -> some View {
        if let c = foto.cgImage, case let tira = max(1, c.width / 40),
           let t = c.cropping(to: CGRect(x: lado * CGFloat(c.width - tira), y: 0, width: CGFloat(tira), height: CGFloat(c.height))) {
            Image(uiImage: UIImage(cgImage: t)).resizable()
        } else { Tinta.papel }
    }
}

/// La tapa de privacidad: esta ventana no está al frente, o la pantalla se graba o se duplica (EscaneoReglas.tapada).
struct CuerpoPropioTapa: ViewModifier {
    @Binding var tapada: Bool
    @Environment(\.scenePhase) private var fase
    private func cuenta(_ f: ScenePhase) -> Bool {
        EscaneoReglas.tapada(ventanaAlFrente: f == .active, appAlFrente: UIApplication.shared.applicationState == .active,
                             ventanas: UIApplication.shared.connectedScenes.count, grabando: UIScreen.main.isCaptured)
    }
    func body(content: Content) -> some View {
        content
            .onAppear { tapada = cuenta(fase) }
            .onChange(of: fase) { _, f in tapada = f != .active || cuenta(f) }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.willResignActiveNotification)) { _ in tapada = true }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in tapada = cuenta(fase) }
            .onReceive(NotificationCenter.default.publisher(for: UIScreen.capturedDidChangeNotification)) { _ in tapada = cuenta(fase) }
    }
}

/// La página que dibuja el cuerpo: solo abre lo que viene en la app y las piezas ya revisadas, por su propio esquema. No tiene red,
/// no guarda nada y no puede ir a ningún otro lado.
private struct CuerpoPropioVisor: UIViewRepresentable {
    typealias R = CuerpoPropioReglas
    enum Aviso { case pinto, fallo, cayo }
    let leida: CuerpoPropioLeida, latido: Double?, quieto: Bool, pausa: Bool, aire: EdgeInsets, giro: Double
    let avisa: (Aviso) -> Void

    static func archivo(_ n: String, _ e: String) -> URL? { Bundle.main.url(forResource: n, withExtension: e) }
    static let hayMotor = archivo("cuerpo-motor", "js") != nil

    func makeCoordinator() -> Guardia { Guardia(leida, avisa) }
    func makeUIView(context: Context) -> WKWebView {
        let c = WKWebViewConfiguration()
        c.websiteDataStore = .nonPersistent()
        c.setURLSchemeHandler(context.coordinator, forURLScheme: R.esquema)
        c.userContentController.add(context.coordinator, name: "cuerpo")
        let v = WKWebView(frame: .zero, configuration: c)
        v.navigationDelegate = context.coordinator
        v.isOpaque = false; v.backgroundColor = .clear; v.scrollView.backgroundColor = .clear
        v.scrollView.isScrollEnabled = false; v.scrollView.contentInsetAdjustmentBehavior = .never
        v.allowsLinkPreview = false
        context.coordinator.vista = v
        context.coordinator.pon(self)
        if let u = URL(string: "\(R.esquema)://\(R.casa)/") { v.load(URLRequest(url: u)) }
        return v
    }
    func updateUIView(_ v: WKWebView, context: Context) { context.coordinator.pon(self) }
    static func dismantleUIView(_ v: WKWebView, coordinator: Guardia) { coordinator.suelta() }

    @MainActor final class Guardia: NSObject, WKURLSchemeHandler, WKNavigationDelegate, WKScriptMessageHandler {
        private var leida: CuerpoPropioLeida?, avisa: ((Aviso) -> Void)?
        weak var vista: WKWebView?
        private var estado = "", listo = false
        init(_ l: CuerpoPropioLeida, _ a: @escaping (Aviso) -> Void) { leida = l; avisa = a }

        /// El pulso, la quietud, la pausa y las orillas ocupadas. Solo números y sí o no: nada de texto llega a la página.
        func pon(_ v: CuerpoPropioVisor) {
            let p = v.latido.map { String(Int(min(max($0, 30), 220))) } ?? "null"
            let o = [v.aire.top, v.aire.trailing, v.aire.bottom, v.aire.leading].map { String(Int($0)) }.joined(separator: ",")
            let giro = String(format: "%.3f", locale: nil, v.giro.isFinite ? min(max(v.giro, -3.2), 3.2) : 0)
            let e = "{quieto:\(v.quieto),pausa:\(v.pausa),pulso:\(p),respira:null,aire:[\(o)],giro:\(giro)}"
            guard e != estado else { return }
            estado = e
            if listo { vista?.evaluateJavaScript("visor.pon(\(e))") }
        }
        func suelta() {
            guard let v = vista else { return }
            v.evaluateJavaScript("window.visor && visor.suelta()")
            v.configuration.userContentController.removeScriptMessageHandler(forName: "cuerpo")
            v.navigationDelegate = nil; v.stopLoading()
            v.loadHTMLString("", baseURL: nil)
            vista = nil; leida = nil; avisa = nil
        }

        func webView(_ w: WKWebView, start t: WKURLSchemeTask) {
            guard let u = t.request.url, let p = R.pedido(u), let (tipo, d) = da(p),
                  let r = HTTPURLResponse(url: u, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: [
                    "Content-Type": tipo, "Content-Length": String(d.count), "Content-Security-Policy": R.candado, "Cache-Control": "no-store", "X-Content-Type-Options": "nosniff"]) else {
                return t.didFailWithError(URLError(.fileDoesNotExist))
            }
            t.didReceive(r); t.didReceive(d); t.didFinish()
        }
        func webView(_ w: WKWebView, stop t: WKURLSchemeTask) {}
        private func da(_ p: R.Pedido) -> (String, Data)? {
            func app(_ n: String, _ e: String, _ t: String) -> (String, Data)? { archivo(n, e).flatMap { FileManager.default.contents(atPath: $0.path) }.map { (t, $0) } }
            switch p {
            case .pagina: return app("cuerpo-visor", "html", "text/html; charset=utf-8")
            case .visor: return app("cuerpo-visor", "js", "text/javascript; charset=utf-8")
            case .motor: return app("cuerpo-motor", "js", "text/javascript; charset=utf-8")
            case .cabecera: return leida.map { ("application/json", $0.figura.cabecera) }
            case .pieza(let n):
                guard let l = leida, let x = l.figura.piezas[n], x.tipo != .jpg else { return nil }
                return ("application/octet-stream", l.datos.subdata(in: x.desde..<(x.desde + x.largo)))
            }
        }

        func webView(_ w: WKWebView, decidePolicyFor a: WKNavigationAction, decisionHandler: @escaping @MainActor (WKNavigationActionPolicy) -> Void) {
            decisionHandler(R.pedido(a.request.url) == .pagina && a.targetFrame?.isMainFrame == true ? .allow : .cancel)
        }
        func webView(_ w: WKWebView, didFinish n: WKNavigation!) { listo = true; w.evaluateJavaScript("window.visor && visor.pon(\(estado))") }
        func webView(_ w: WKWebView, didFail n: WKNavigation!, withError e: Error) { avisa?(.fallo) }
        func webView(_ w: WKWebView, didFailProvisionalNavigation n: WKNavigation!, withError e: Error) { avisa?(.fallo) }
        func webViewWebContentProcessDidTerminate(_ w: WKWebView) { avisa?(.cayo) }
        func userContentController(_ c: WKUserContentController, didReceive x: WKScriptMessage) {
            switch x.body as? String {
            case "pinto": avisa?(.pinto)
            case "fallo": avisa?(.fallo)
            default: break
            }
        }
    }
}

/// «Mi figura»: traer un archivo, volver a la anterior o borrarla.
struct CuerpoPropioHoja: View {
    @ObservedObject private var m = CuerpoPropioModelo.shared
    @Environment(\.dismiss) private var cerrar
    @State private var elige = false
    @State private var borrar = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("Mi figura").font(Tipo.serif(40)).accessibilityAddTraits(.isHeader)
                Text("Si te mandaron tu figura en un archivo, tráela aquí. También puedes abrirla con Compartir y tocar Alma.").font(Tipo.sans(16)).fixedSize(horizontal: false, vertical: true)
                Pildora("Traer un archivo") { elige = true }
                if let t = FiguraReglas.recuperar(hayFigura: m.hayFigura, hayAnterior: m.hayAnterior) { BotonClaro(t) { m.recupera(); cerrar() } }
                if m.hayFigura || m.hayAnterior { BotonClaro("Borrar mi figura", rojo: true) { borrar = true } }
                Text("Se queda en este aparato, cifrada. No va a la copia de iCloud ni al Hub.").font(Tipo.sans(14)).foregroundStyle(Tinta.suave).fixedSize(horizontal: false, vertical: true)
                Text("Cuerpo: BodyParts3D, © The Database Center for Life Science, CC Attribution 4.0 International.").font(Tipo.sans(12)).foregroundStyle(Tinta.suave).fixedSize(horizontal: false, vertical: true)
            }
            .padding(24).frame(maxWidth: 560, alignment: .leading).frame(maxWidth: .infinity)
        }
        .background(Tinta.papel.ignoresSafeArea())
        .foregroundStyle(Tinta.tinta).preferredColorScheme(.light)
        .presentationDetents([.medium, .large])
        .fileImporter(isPresented: $elige, allowedContentTypes: Self.tipos) { r in if case .success(let u) = r { cerrar(); m.trae(u) } }
        .confirmationDialog("¿Borrar tu figura de este aparato?", isPresented: $borrar, titleVisibility: .visible) {
            Button("Borrar", role: .destructive) { m.borraTodo(); cerrar() }
            Button("Cancelar", role: .cancel) {}
        } message: { Text("Se borran tu figura y la anterior. Para tenerla otra vez necesitas el archivo.") }
    }
    private static let tipos: [UTType] = [UTType(exportedAs: CuerpoPropioReglas.tipoArchivo)]
}

/// La figura que llegó, antes de usarla: nada reemplaza a la de ahora sin que la persona la vea.
struct CuerpoPropioRevisa: View {
    let leida: CuerpoPropioLeida
    @ObservedObject private var m = CuerpoPropioModelo.shared
    @State private var tapada = UIScreen.main.isCaptured

    var body: some View {
        VStack(spacing: 0) {
            Image(uiImage: leida.foto).resizable().scaledToFit().clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous)).padding(.top, 16)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .opacity(tapada ? 0 : 1).accessibilityLabel("La figura que llegó")
            VStack(alignment: .leading, spacing: 12) {
                Text("¿Usamos esta?").font(Tipo.serif(40)).accessibilityAddTraits(.isHeader)
                Text(m.hayFigura ? "Así te verás en Health. La de ahora se guarda y puedes volver a ella." : "Así te verás en Health.").font(Tipo.sans(16)).fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 10) {
                    Pildora("Usar esta") { m.usa() }
                    BotonClaro("Descartar") { m.descarta() }
                }
            }
            .padding(24).frame(maxWidth: 560, alignment: .leading).dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        }
        .background(Tinta.papel.ignoresSafeArea())
        .foregroundStyle(Tinta.tinta).preferredColorScheme(.light)
        .interactiveDismissDisabled()
        .modifier(CuerpoPropioTapa(tapada: $tapada))
    }
}

/// Lo que la figura propia le suma a la portada de Health: su botón, su hoja y la figura que llega.
struct CuerpoPropioEnHealth: ViewModifier {
    @ObservedObject private var m = CuerpoPropioModelo.shared
    @Binding var abierta: Bool
    func body(content: Content) -> some View {
        content
            .onAppear { m.busca() }
            .onDisappear { m.suelta() }
            .sheet(isPresented: $abierta) { CuerpoPropioHoja() }
            // En una hoja, no en otra pantalla completa: Health y Body van hacia una sola escena.
            .background(Color.clear.sheet(item: $m.nueva) { CuerpoPropioRevisa(leida: $0).presentationDetents([.large]) })
            .background(Color.clear.alert("Tu figura", isPresented: Binding(get: { m.aviso != nil }, set: { if !$0 { m.aviso = nil } })) {
                Button("Entendido", role: .cancel) {}
            } message: { Text(m.aviso ?? "") })
            .overlay {
                if m.trayendo {
                    VStack(spacing: 18) { RocaAlma(diametro: RocaTokens.Tam.salud); Text("Abriendo tu figura").font(Tipo.serif(32)) }
                        .frame(maxWidth: .infinity, maxHeight: .infinity).background(Tinta.papel.ignoresSafeArea())
                }
            }
    }
}

/// El botón de la portada, igual al de «Mejorar mi 3D».
struct BotonMiFigura: View {
    let accion: () -> Void
    var body: some View {
        Text("MI FIGURA").tracking(1.5).font(Tipo.sans(11, .semibold)).lineLimit(1).minimumScaleFactor(0.7)
            .padding(.horizontal, 16).frame(height: 44)
            .background(Capsule().fill(Color.white)).foregroundStyle(Tinta.tinta)
            .boton(accion)
            .accessibilityHint("Trae tu figura de un archivo, vuelve a la anterior o bórrala")
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }
}
