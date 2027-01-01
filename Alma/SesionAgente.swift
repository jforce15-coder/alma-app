import UIKit
import WebKit

extension Notification.Name {
    /// Ajustes → Los 4 → «Sesiones de los 4» (Puente, caso "sesiones"): la pantalla de las cuatro pestañas de agente.
    static let abrirSesiones = Notification.Name("alma.sesiones.abrir")
}

/// Sesiones de los 4 (Hub apps-script/sesiones.js; specs/2026-12-12-sesiones-de-los-4). Juan, 12-dic-2026: «ni siquiera
/// tengamos que usar Safari, sino que adentro de Alma App tengamos las cuatro pestañas».
/// · Una pestaña por agente (Buscador, Navegador, Revisor; el Coordinador reparte y no navega), las tres con el mismo
///   almacén de sitio (AlmacenAgentes, SesionesReglas.almacen): un login hecho una vez sirve para todas, aunque la tarea
///   siguiente la tome otro agente o se cierre la app (Juan, 13-dic-2026), y nunca se mezcla con el navegador de Juan.
/// · El Hub manda PASOS de una lista cerrada (SesionesReglas.validar), nunca JavaScript: la app los corre con las funciones
///   de las Manos de Alma (ManosAlma.script) en su propio mundo (WKContentWorld.defaultClient), con ritmo humano y tope por sitio.
/// · Pausa de privacidad: con una contraseña, un código, una tarjeta o un captcha a la vista, de esa pestaña no sale nada
///   (SesionesReglas.salida): el Hub solo sabe «te toca a ti» y el sitio; Juan lo hace en la pestaña y toca «Listo».
/// · Bandeja del aparato: lo que una pestaña baja cae en una carpeta de la app que comparten las cuatro; el Hub ve solo la
///   lista (nombre, tamaño, de qué pestaña), nunca los bytes. «adjuntar» arma los archivos en la página (DataTransfer),
///   nunca abre el selector.
/// · Todo paso contesta, una sola vez y dentro de su tope (13-dic-2026: un «tocar» nunca contestó y el aparato dejó de
///   latir): `correr` es la única puerta y lleva el tope del paso (SesionesReglas.topePaso); `js` es el único lugar que le
///   habla al JavaScript de la página y espera con tope (topeJS). Lo que la página pide sola (alert, confirm, prompt, otra
///   ventana, otra app, la cámara) se resuelve en el acto y de la forma segura, y el resultado lo dice (SesionesReglas.Pide).
final class PestanaAgente: NSObject, ObservableObject, WKNavigationDelegate, WKUIDelegate, WKScriptMessageHandler, WKDownloadDelegate {
    let rol: SesionesReglas.Rol
    /// La página con la que trabaja: la suya o, durante un préstamo, la pestaña de Juan (PrestamoReglas).
    private(set) var web: WKWebView
    private let propia: WKWebView
    var prestada: Bool { web !== propia }
    /// El sitio del préstamo: fuera de él no se corre nada ni se cuenta lo leído (PrestamoReglas).
    private var sitioPrestado: String?
    /// Lo último que contestó la página prestada: que ya no es de ese sitio.
    private var fuera = false
    /// El sí de Juan, atado al botón que lo pidió (PermisoReglas).
    private var permisos = PermisoReglas()
    /// El botón que quedó para el dedo de Juan: «Eliminar · Ana». Es todo lo delicado de la pestaña prestada y, en la de un agente,
    /// el que no se distingue de otro igual. Sigue solo cuando Juan dice «Listo»: un toque suyo puede abrir otra pregunta.
    @Published private(set) var toca: String? { didSet { if prestada, toca != oldValue { ManosAlma.shared.nav?.tocaTuya = toca } } }
    /// Lo que un agente le pidió a Juan en esta página, con su nombre tal como sale en ella («App ID»; Hub pideClaro_).
    private var pedido = ""
    /// La página con la que empezó el paso en curso: si cambió a medio paso, ese paso ya no toca ninguna.
    private weak var webDelPaso: WKWebView?
    @Published private(set) var titulo = ""
    @Published private(set) var direccion = ""
    @Published private(set) var cargando = false
    @Published private(set) var corriendo = false
    /// La pausa de privacidad de esta pestaña (lo que ve el detector, Navegador.jsPrivada).
    @Published private(set) var privada: NavegadorReglas.Motivo?
    private var senales = NavegadorReglas.Senales()
    /// Lo que ve el modo enfoque (EnfoqueReglas.script, vigilar): la página de entrar, el pago o dar acceso.
    private var visto = EnfoqueReglas.Visto()
    /// Lo que es de Juan sin ser pantalla privada (el pago, dar acceso): para «Te toca a ti» (TeToca.swift).
    @Published private(set) var deJuan: String?
    /// Para qué quedó preparada la pantalla (motivo, paso, página): no se repite en cada aviso; nil = suelta.
    private var enfocadaPara: String?
    /// «Listo» de Juan en esta página: ya se puede leer aunque el campo siga ahí (salvo con el cursor en él o un captcha).
    private var liberada: String?
    /// Hay una tarjeta puesta en este documento (se marca justo antes de escribirla): los agentes no leen, no tocan y no toman
    /// fotos aquí hasta que cambie el documento. «Listo» no la quita (Hub Decisión 071). Es de su página: la que Juan presta no la tiene.
    var conTarjeta: Bool { tarjetaPuesta && !prestada }
    private var tarjetaPuesta = false { didSet { tapar() } }
    private var marcada: String?   // en qué sitio quedó: «atrás» puede devolver la misma página con lo escrito
    private var atras = false
    private var tapas: [UIView] = []
    private var salio = false
    private var tope = NavegadorReglas.Tope()
    /// La última acción en esta pestaña: la pausa antes de la siguiente cuenta desde aquí (EsperasReglas.falta).
    private var ultimaAccion: Date?
    private var observadores: [NSKeyValueObservation] = []
    /// Lo que se está bajando: a qué paso le contesta y dónde queda.
    private var bajando: [ObjectIdentifier: (destino: URL, nombre: String, fin: ((Bandeja.Archivo?, String?) -> Void)?)] = [:]
    private var finDescarga: ((Bandeja.Archivo?, String?) -> Void)?
    /// El paso en curso: su número (lo que llega tarde de un paso viejo no actúa), lo que la página pidió sola mientras
    /// corría (sale en el resultado) y si su JavaScript dejó de contestar.
    private var turno = 0
    private var pedidos: [SesionesReglas.Pide] = []
    /// La página que pidió una llave de acceso entre dos pasos: lo dice el paso siguiente, si sigue en ella.
    private weak var llaveDe: WKWebView?
    private var mudo = false
    /// El último paso volvió sin lo que hay en la página: el agente todavía no la miró.
    private(set) var sinMirar = false
    /// Lo que se sabe de Juan en esta página (EntrarReglas): mientras sea suya, ninguna orden de un agente la mueve.
    private var juan = EntrarReglas.Turno()
    /// Los marcos de otro dominio con un formulario de entrar a la vista (EntrarReglas.jsMarco).
    private var marcos: [String: Date] = [:]
    /// iOS cerró el proceso de la página con Juan en ella: la dirección, para que él la abra otra vez. Nunca se recarga sola.
    @Published private(set) var cayo: String?
    private var murio: Date?
    /// El último «abrir» de un agente aquí, y si la página no cargó (EntrarReglas.yaEsta).
    private var abierta = EntrarReglas.Abierta()
    private var fallo = false
    /// Esta pestaña mostró una entrada que Juan todavía no termina (EntrarReglas.trasEntrar), y desde cuándo la página es la misma.
    private var pidioEntrar = false
    private var mismaDesde = Date()
    private var miraEntrar: DispatchWorkItem?
    private static let deEntrar: [NavegadorReglas.Motivo] = [.clave, .codigo, .captcha]
    /// Dónde se preparó la pantalla (zoom y cursor) y si la página volvió a cargar ahí mismo: no se prepara dos veces.
    private var preparadaEn: String?
    private var repetida = false
    private lazy var testigo = DedoEnPagina { [weak self] in self?.tocoJuan() }

    init(rol: SesionesReglas.Rol) {
        self.rol = rol
        let c = WKWebViewConfiguration()
        c.websiteDataStore = AlmacenAgentes.shared.datos
        c.allowsInlineMediaPlayback = true
        // Se presenta como Safari, como el Navegador de Alma: si la firma cambia, Airbnb (y otros) pueden pedir entrar otra vez.
        c.applicationNameForUserAgent = Navegador.firmaSafari
        propia = WKWebView(frame: UIScreen.main.bounds, configuration: c)
        web = propia
        super.init()
        let uc = web.configuration.userContentController
        LlaveAcceso.oir(propia); LlaveAcceso.poner(en: uc)
        uc.add(PuenteDebil(self), contentWorld: .defaultClient, name: "almaPrivada")
        uc.addUserScript(WKUserScript(source: Navegador.jsPrivada + "\n;window.__almaPrivadaVigilar && __almaPrivadaVigilar();",
                                      injectionTime: .atDocumentEnd, forMainFrameOnly: true, in: .defaultClient))
        // Modo enfoque (Juan, 13-dic-2026): la misma pieza que el userscript de Safari (EnfoqueReglas.script). Avisa cuando
        // le toca a Juan y, con la pestaña a su vista, deja solo el formulario con el cursor listo. Nunca escribe ni paga.
        uc.add(PuenteDebil(self), contentWorld: .defaultClient, name: "almaEnfoque")
        uc.addUserScript(WKUserScript(source: PestanaAgente.jsEnfoque,
                                      injectionTime: .atDocumentEnd, forMainFrameOnly: true, in: .defaultClient))
        uc.addUserScript(WKUserScript(source: LecturaPagina.jsVigia, injectionTime: .atDocumentStart, forMainFrameOnly: true, in: .defaultClient))
        // La Base de Los 4 (Hub Decisión 083): «Seguir» y «Darla por hecha» desde alma/base-los4.html. El puente vive en el
        // mundo de la página; solo cuenta si quien habla es la Base exacta del Hub (SesionesReglas.esBase), nunca otra página.
        uc.add(PuenteDebil(self), contentWorld: .page, name: "almaBase")
        // Avisos de cookies (Juan, 13-dic-2026): la pestaña los acepta o cierra sola, sin despertar a Juan; nunca pagos,
        // cuentas, términos ni permisos (CookiesReglas.tocar). También en los marcos: muchos avisos viven en un iframe.
        uc.addUserScript(WKUserScript(source: CookiesReglas.js, injectionTime: .atDocumentEnd, forMainFrameOnly: false, in: .defaultClient))
        // El formulario de entrar puede vivir en un marco de otro dominio: la página principal no lo ve, el marco sí.
        uc.add(PuenteDebil(self), contentWorld: .defaultClient, name: "almaMarco")
        uc.addUserScript(WKUserScript(source: EntrarReglas.jsMarco, injectionTime: .atDocumentEnd, forMainFrameOnly: false, in: .defaultClient))
        web.addGestureRecognizer(testigo)
        web.navigationDelegate = self
        web.uiDelegate = self
        web.allowsBackForwardNavigationGestures = true
        observar()
        // Si la app se cerró (una actualización de TestFlight), la pestaña vuelve a la última página: la sesión (cookies)
        // sigue en su almacén, pero sin esto quedaba en blanco y Juan no tenía nada que tocar.
        if let u = UserDefaults.standard.string(forKey: recuerdo).flatMap(URL.init(string:)) { navegar(u, por: .agente) }
    }

    private func observar() {
        let w0 = web
        /// Lo que llegue tarde de la página que ya no es la suya no cuenta.
        let mio: (WKWebView, @escaping (PestanaAgente) -> Void) -> Void = { [weak self] w, hacer in
            DispatchQueue.main.async { if let self, self.web === w { hacer(self) } }
        }
        observadores.forEach { $0.invalidate() }
        observadores = [
            w0.observe(\.url, options: [.new]) { w, _ in mio(w) { $0.direccion = w.url?.absoluteString ?? ""; $0.mismaDesde = Date(); $0.revisarPrivada(); $0.miraSiEntro() } },
            w0.observe(\.title, options: [.new]) { w, _ in mio(w) { $0.titulo = w.title ?? "" } },
            w0.observe(\.isLoading, options: [.new]) { w, _ in
                mio(w) {
                    $0.cargando = w.isLoading
                    if $0.prestada, !w.isLoading { $0.enfocadaPara = nil; $0.revisarPrivada(); $0.cargoPagina() }   // la suya lo sabe por didFinish
                }
            },
        ]
    }

    // MARK: - La pestaña prestada (PrestamoReglas)

    /// Trabaja en la pestaña de Juan hasta `devolver`. La página sigue siendo del Navegador (sus avisos, su historial): aquí
    /// solo se corren los pasos, con la misma pausa de privacidad.
    func prestar(_ w: WKWebView, sitio: String) {
        guard !prestada, !corriendo else { return }
        sitioPrestado = sitio
        let uc = w.configuration.userContentController
        uc.removeScriptMessageHandler(forName: "almaEnfoque", contentWorld: .defaultClient)
        uc.add(PuenteDebil(self), contentWorld: .defaultClient, name: "almaEnfoque")
        cambiar(a: w)
        ManosAlma.shared.nav?.rehacerScripts(w)
        w.evaluateJavaScript(PestanaAgente.jsEnfoque, in: nil, in: .defaultClient, completionHandler: nil)
        if let nav = ManosAlma.shared.nav, nav.web === w { senales = nav.senales; revisarPrivada() }   // lo que el Navegador ya sabe; lo que cambie, lo reenvía
        prestadaDesde = Date()
        if conCursor { juan.yaEscribia(teclado: SesionesAgentes.shared.tecladoAbierto, ahora: Date()) }   // Juan seguía escribiendo al pedirlo
    }
    func devolver() {
        guard prestada else { return }
        let w = web
        w.evaluateJavaScript(EnfoqueReglas.js(.soltar), in: nil, in: .defaultClient, completionHandler: nil)
        w.configuration.userContentController.removeScriptMessageHandler(forName: "almaEnfoque", contentWorld: .defaultClient)
        if !(w.superview?.next is GiroControlador) { w.removeFromSuperview() }   // de la ventana de Los 4, de vuelta al navegador
        cambiar(a: propia)
        sitioPrestado = nil; prestadaDesde = nil
        ManosAlma.shared.nav?.rehacerScripts(w)
        GiroControlador.devolver(w)
    }
    /// Desde cuándo la tiene: los primeros segundos no corre nada, mientras se sabe si un marco pide entrar.
    private var prestadaDesde: Date?
    /// El cursor está en esta página, también en un marco.
    private var conCursor: Bool { web.scrollView.subviews.contains { $0.isFirstResponder } }
    private func cambiar(a w: WKWebView) {
        soltarToca()
        if !prestada, let g = Garaje.vista() { PestanaAgente.ajustar(propia, a: g); g.addSubview(propia) }   // la suya espera viva
        objectWillChange.send()
        web.removeGestureRecognizer(testigo)
        juan.soltar(); juan.aLaVista = lugar != .tarjeta; marcos = [:]; cayo = nil; preparadaEn = nil; repetida = false
        web = w
        web.addGestureRecognizer(testigo)
        senales = NavegadorReglas.Senales(); visto = EnfoqueReglas.Visto(); liberada = nil; enfocadaPara = nil; ultimaAccion = nil
        pidioEntrar = false; mismaDesde = Date(); abierta = EntrarReglas.Abierta()
        titulo = w.title ?? ""; direccion = w.url?.absoluteString ?? ""; cargando = w.isLoading
        permisos.olvidar()
        observar(); acomodar(); revisarPrivada()
    }

    // MARK: - Dónde vive la pestaña (Juan, 13-dic-2026: «la abro y sale en blanco… no me deja ingresar»)

    /// El lugar que se pidió (SesionesReglas.dondeVive): la tarjeta, la pantalla completa o el aviso «Te toca a ti».
    private(set) var lugar: SesionesReglas.Lugar = .tarjeta
    private struct Casa { weak var vista: UIView? }
    private var casas: [SesionesReglas.Lugar: Casa] = [:]

    /// Pide que la pestaña viva se vea en ese lugar (al abrir la tarjeta, al minimizar).
    func ir(_ l: SesionesReglas.Lugar) {
        lugar = l
        if l == .tarjeta { juan.soltar() } else {
            juan.aLaVista = true; juan.suya = l == .aviso; juan.abierta = Date(); juan.tocoEsta = false
            if let p = privada { juan.privadaDesde = juan.privadaDesde ?? Date(); if Self.deEntrar.contains(p) { pidioEntrar = true } }
            preparadaEn = nil; repetida = false
        }
        acomodar(); enfocar(); SesionesAgentes.shared.cuidarJuan()
        if l != .tarjeta { senalarPedido() }
    }
    /// Un contenedor de ese lugar está listo (WebDeAgente). Solo lo recibe si es el lugar pedido: nunca se la quita a otro.
    func casa(_ v: UIView, en l: SesionesReglas.Lugar) { casas[l] = Casa(vista: v); acomodar() }
    /// Un contenedor se fue: si tenía la pestaña, pasa a otro lugar o al garaje.
    func soltar(_ v: UIView) {
        for (k, c) in casas where c.vista == nil || c.vista === v { casas[k] = nil }
        acomodar()
    }
    /// La web llena su contenedor con una pantalla de trabajo de tamaño real (SesionesReglas.marco): en la tarjeta chica
    /// del mosaico se ve en miniatura, y la página sigue teniendo el alto de un teléfono para leer y tocar.
    static func ajustar(_ web: UIView, a destino: UIView) {
        let m = SesionesReglas.marco(ancho: Double(destino.bounds.width), alto: Double(destino.bounds.height), lugar: (destino as? CasaDeWeb)?.lugar)
        let t = CGAffineTransform(scaleX: CGFloat(m.escala), y: CGFloat(m.escala))
        let b = CGRect(x: 0, y: 0, width: CGFloat(m.ancho), height: CGFloat(m.alto))
        let c = CGPoint(x: destino.bounds.midX, y: destino.bounds.midY)
        // Con escala, el tamaño lo lleva este ajuste (CasaDeWeb.layoutSubviews); sin escala, también el contenedor al girar.
        web.autoresizingMask = m.escala == 1 ? [.flexibleWidth, .flexibleHeight] : []
        if web.transform != t { web.transform = t }
        if web.bounds != b { web.bounds = b }
        if web.center != c { web.center = c }
    }
    func acomodar() {
        let hay = Set(casas.compactMap { $0.value.vista?.window != nil ? $0.key : nil })
        let casa = SesionesReglas.dondeVive(pedido: lugar, hay: hay).flatMap { casas[$0]?.vista }
        // La prestada, sin la ventana de Los 4 a la vista, está donde Juan la dejó: en el navegador.
        if casa == nil, prestada, GiroControlador.devolver(web) { enfocar(); return }
        guard let destino = casa ?? Garaje.vista(),
              web.superview !== destino else { return }
        web.removeFromSuperview()
        PestanaAgente.ajustar(web, a: destino)
        destino.addSubview(web)
        enfocar()
    }

    /// Modo enfoque con zoom al área (EnfoqueReglas.modo): con la pestaña a la vista de Juan (pantalla completa o abierta
    /// desde «Te toca a ti») y algo que le toca, zoom al área, lo demás atenuado y el cursor en el primer campo; en la tarjeta
    /// del mosaico, la que necesita a Juan hace zoom en su área sin poner el cursor (las demás siguen como están); si no, o
    /// al terminar Juan, zoom de vuelta a la página completa.
    static let jsEnfoque = EnfoqueReglas.script + "\n;window.__almaEnfoque && window.__almaEnfoque.vigilar();"
    private func enfocar() {
        let enSuLugar = web.superview != nil && web.superview === casas[lugar]?.vista
        var modo = EnfoqueReglas.modo(aLaVista: enSuLugar && lugar != .tarjeta, enTarjeta: enSuLugar && lugar == .tarjeta,
                                      privada: privada != nil, visto: visto)
        // Con el formulario en un marco de otro dominio no hay área que agrandar (esconder lo de alrededor podría taparlo); y si
        // la página volvió a cargar en el mismo lugar, no se vuelve a tocar su botón «Iniciar sesión».
        if hayMarco { modo = .soltar } else if modo == .preparar, repetida { modo = .verDeLejos }
        if modo == .preparar, !EntrarReglas.quieta(juan) { preparadaEn = SesionesReglas.paraRecordar(direccion) }
        let para = modo == .soltar ? nil : [modo.rawValue, visto.motivo, visto.paso, privada?.rawValue ?? "", direccion].joined(separator: "|")
        // Juan ya la tocó: ni zoom ni cursor hasta que cargue otra página o la suelte (EntrarReglas.quieta).
        if EntrarReglas.quieta(juan) {
            guard EntrarReglas.devuelveCompleta(puesto: enfocadaPara, ahora: para) else { return }
            enfocadaPara = nil
            web.evaluateJavaScript(EnfoqueReglas.js(.soltar), in: nil, in: .defaultClient, completionHandler: nil)
            return
        }
        guard para != enfocadaPara else { return }
        enfocadaPara = para
        web.evaluateJavaScript(EnfoqueReglas.js(modo), in: nil, in: .defaultClient, completionHandler: nil)
    }

    /// La página que recuerda esta pestaña (SesionesReglas.paraRecordar: https, sin «?» ni «#»). Solo en el aparato.
    private var recuerdo: String { PestanaAgente.recuerdo(rol) }
    private static func recuerdo(_ r: SesionesReglas.Rol) -> String { "alma.pestana.ultima." + r.rawValue }
    /// Al abrirla a pantalla completa en blanco: vuelve a la última página (la suya o la que sabe el Hub).
    func recuperar(hub: String?) {
        guard enBlanco, cayo == nil, !corriendo, !cargando else { return }
        // La del Hub puede venir limpia: se vuelve a la completa, y si ya no se conoce, no se abre una a medias.
        let deHub = SesionesReglas.paraRecordar(hub.map { Direcciones.completa($0) ?? $0 }).flatMap(Direcciones.completa)
        let r = SesionesReglas.paraRecordar(UserDefaults.standard.string(forKey: recuerdo)) ?? deHub
        if let r, let u = URL(string: r) { navegar(u, por: .juan) }   // la abrió él y está en blanco: nada que perder
    }

    // MARK: - La página mientras es de Juan (EntrarReglas)

    /// La ÚNICA puerta para cambiar la página de esta pestaña. Un agente (o el Hub) solo pasa si no es de Juan.
    @discardableResult
    func navegar(_ u: URL, por q: EntrarReglas.Quien, en w: WKWebView? = nil) -> Bool {
        let donde = w ?? web
        if donde === web {
            guard EntrarReglas.navega(q, deJuanAhora) else { return false }
            if cayo != nil { cayo = nil }
            abierta = EntrarReglas.Abierta(pedida: q == .juan ? abierta.pedida : ""); fallo = false; pidioEntrar = false   // él la abre otra vez: el encargo sigue siendo el mismo
        }
        donde.load(URLRequest(url: u))
        return true
    }
    private func anotarDonde() { abierta.quedo = direccion }
    /// «atras» de un agente, por la misma regla.
    private func volver() -> Bool {
        guard EntrarReglas.navega(.agente, deJuanAhora) else { return false }
        web.goBack()
        return true
    }
    /// ¿Por qué es de Juan ahora? nil: no lo es.
    /// En blanco tampoco: no hay nada suyo que perder y el agente le trae la página donde le toca entrar.
    var deJuanAhora: EntrarReglas.Porque? {
        guard !enBlanco || privada != nil else { return nil }
        var t = juan
        // La prestada está delante de él mientras sea la que se ve en su navegador.
        if prestada, let nav = ManosAlma.shared.nav, nav.web === web, !nav.enInicio { t.aLaVista = true }
        t.corto = prestada && !delicada
        return EntrarReglas.porque(t, ahora: Date(), alFrente: UIApplication.shared.applicationState != .background)
    }
    /// Juan la está usando: tocó algo o tiene el teclado abierto en ella.
    var enSusManos: Bool { EntrarReglas.quieta(juan) }
    var avisaHub: Bool { EntrarReglas.avisa(deJuanAhora, aLaVista: juan.aLaVista, prestada: prestada) }
    /// Lo que un paso espera en la app antes de correr en la recién prestada; nil, ya puede.
    func faltaPrestada(_ accion: String) -> TimeInterval? { EntrarReglas.faltaPrestada(accion, prestadaDesde, ahora: Date()) }
    /// Lo que se le contesta a un paso que llega mientras es de Juan; nil, el paso corre.
    func noCorre(_ accion: String, url: String = "") -> [String: Any]? {
        let toca = SesionesReglas.salida(["te_toca": true, "motivo": NavegadorReglas.Motivo.clave.rawValue], pausa: privada?.rawValue, sitio: SesionesReglas.sitio(direccion))
        // Piden abrir la página de entrar que ya está abierta: no espera, le toca a Juan ya.
        if accion == "abrir", privada != nil, deJuanAhora == .entra, let d = Direcciones.completa(url),
           EntrarReglas.yaEsta(d, actual: direccion, abierta, fallo: fallo || cayo != nil, privada: true) { return toca }
        switch EntrarReglas.respuesta(accion, deJuanAhora, aLaVista: juan.aLaVista, prestada: prestada, privada: privada != nil) {
        case .corre: return nil
        case .espera: return EntrarReglas.usaJuan
        case .leToca: return toca
        }
    }
    /// Un paso ya empezado se encontró con Juan en la página.
    private var ocupadaPorJuan: [String: Any] {
        deJuanAhora == .toca || prestada || privada == nil ? ["ok": false, "error": EntrarReglas.fraseUsa] : ["te_toca": true, "motivo": NavegadorReglas.Motivo.clave.rawValue]
    }
    /// Un toque de su dedo en la página (DedoEnPagina) o en su aviso (LlaveAcceso.ir): solo cuándo, nunca dónde ni qué.
    func tocoJuan() {
        guard lugar != .tarjeta || prestada else { return }
        juan.toque = Date(); juan.tocoEsta = true
        SesionesAgentes.shared.cuidarJuan()
    }
    /// El teclado salió o se fue (SesionesAgentes.arrancar). Cuenta si el cursor está en esta página, también en un marco.
    func teclado(_ abierto: Bool) {
        let si = abierto && conCursor
        guard si != juan.teclado else { return }
        juan.teclado(si, ahora: Date())
        SesionesAgentes.shared.cuidarJuan()
    }
    /// «Listo, sigue», «Que siga» o su Sí o No: la página vuelve a ser del agente.
    func soltarDeJuan() {
        let vista = juan.aLaVista
        juan.soltar()
        juan.aLaVista = vista
        SesionesAgentes.shared.cuidarJuan()
    }
    private var hayMarco: Bool { EntrarReglas.hayMarco(marcos, ahora: Date()) }
    /// Al soltarla va dónde quedó. Vacía si sigue en una página privada: así el Hub sabe que todavía no terminó de entrar. La limpia quien la manda (cuidarJuan).
    var paraSoltar: String { enBlanco || privada != nil ? "" : direccion }
    /// Juan volvió a la app: lo que dijeron los marcos sigue contando hasta que repitan (EntrarReglas.renovar).
    func volvioLaApp() {
        guard !marcos.isEmpty else { return }
        marcos = EntrarReglas.renovar(marcos, ahora: Date())
        revisarPrivada()
    }
    /// Un marco que se fue deja de repetir: se vuelve a mirar en cada latido.
    func cuidarMarcos() {
        guard !marcos.isEmpty else { return }
        marcos = marcos.filter { EntrarReglas.hayMarco([$0.key: $0.value], ahora: Date()) }
        if marcos.isEmpty { revisarPrivada() }
    }
    /// iOS cerró el proceso de la página. Sin esto, WebKit la vuelve a cargar solo y lo escrito se pierde sin decir nada.
    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        guard webView === web else { if let u = webView.url { navegar(u, por: .agente, en: webView) }; return }
        let ahora = Date(), donde = direccion, antes = murio
        guard let u = URL(string: donde), NavegadorReglas.seGuarda(donde) else { return }
        murio = ahora
        switch EntrarReglas.alMorir(deJuan: deJuanAhora != nil || privada != nil, aLaVista: juan.aLaVista, antes: antes, ahora: ahora) {
        case .recargar: navegar(u, por: .agente)
        case .avisar: cayo = donde
        }
    }
    /// «Abrirla otra vez», con su dedo.
    func reabrir() {
        guard let c = cayo, let u = URL(string: c) else { return }
        juan.tocoEsta = false
        navegar(u, por: .juan)
    }

    var enBlanco: Bool { web.url == nil || direccion == "about:blank" }

    // MARK: - Pausa de privacidad

    func userContentController(_ uc: WKUserContentController, didReceive m: WKScriptMessage) {
        guard m.webView === web else { return }   // durante un préstamo, la otra página no habla por esta
        if m.name == "almaBase" {
            guard m.frameInfo.isMainFrame, SesionesReglas.esBase(m.frameInfo.request.url ?? web.url), let a = SesionesReglas.accionBase(m.body) else { return }
            SesionesAgentes.shared.base(rol, a)
            return
        }
        if m.name == "almaEnfoque", m.frameInfo.isMainFrame, let d = m.body as? [String: Any] {
            visto = EnfoqueReglas.Visto(motivo: d["motivo"] as? String ?? "", paso: d["paso"] as? String ?? "")
            revisarPrivada()
            return
        }
        if m.name == "almaMarco" {
            guard !m.frameInfo.isMainFrame, let f = EntrarReglas.deMarco(m.body) else { return }
            let antes = hayMarco
            if marcos.count < 20 || marcos[f.id] != nil { marcos[f.id] = f.entrar ? Date() : nil }
            if antes != hayMarco { revisarPrivada() }
            return
        }
        guard m.name == "almaPrivada", m.frameInfo.isMainFrame, let d = m.body as? [String: Any] else { return }
        vio(d)
    }
    private func vio(_ d: [String: Any]) {
        if let s = NavegadorReglas.senales(d) { vio(s) }
    }
    private func vio(_ s: NavegadorReglas.Senales) {
        if !NavegadorReglas.sigueListo(antes: senales, ahora: s) { liberada = nil }
        senales = s; revisarPrivada()
    }
    /// Juan tocó «Listo» en esta página.
    private var dijoListo: Bool { liberada != nil && liberada == direccion }
    private func revisarPrivada() {
        if let l = liberada, l != direccion { liberada = nil }
        // La página de entrar (todavía sin contraseña a la vista) también es de Juan: cuenta como una contraseña.
        var s = senales
        if visto.entrar || hayMarco { s.clave = true }
        let m = enBlanco ? nil : NavegadorReglas.pausar(s, liberada: liberada != nil)
        if m == nil { juan.privadaDesde = nil } else if privada == nil { juan.privadaDesde = Date() }
        if let m, Self.deEntrar.contains(m), juan.aLaVista || prestada { pidioEntrar = true }
        if m != privada {
            privada = m; mismaDesde = Date()
            if m != nil { SesionesAgentes.shared.llegaron(rol) }
            SesionesAgentes.shared.cuidarJuan(); miraSiEntro()
        }
        let j = enBlanco ? nil : visto.deJuan
        if j != deJuan { deJuan = j }
        enfocar()
    }
    // MARK: - Ya entró (EntrarReglas.trasEntrar)

    /// Un momento después de cada cambio (la página nueva puede pedir el código), y otra vez mientras siga pendiente.
    private func miraSiEntro() {
        miraEntrar?.cancel(); miraEntrar = nil
        guard pidioEntrar, privada == nil else { return }
        let w = DispatchWorkItem { [weak self] in
            guard let self, self.pidioEntrar, self.privada == nil else { return }
            if !self.siEntro() { self.miraSiEntro() }
        }
        miraEntrar = w
        DispatchQueue.main.asyncAfter(deadline: .now() + EntrarReglas.trasCargar + 0.2, execute: w)
    }
    /// Si ya entró, la página vuelve a ser del agente y va a la del encargo. `dijo`: tocó «Listo, sigue».
    @discardableResult
    func siEntro(dijo: Bool = false) -> Bool {
        guard !enBlanco, cayo == nil, UIApplication.shared.applicationState != .background else { return false }
        let ahora = Date()
        let x = EntrarReglas.Ahora(url: direccion, delicada: dijo ? privada != nil || conTarjeta || deJuan != nil : delicada, cargando: cargando, quieta: ahora.timeIntervalSince(mismaDesde),
                                   teclado: juan.teclado, toco: juan.tocoEsta ? juan.toque.map { ahora.timeIntervalSince($0) } : nil,
                                   ocupada: corriendo || conTarjeta || toca != nil)
        // La página del encargo: la que el agente ya abrió por la puerta de siempre. Una que hace algo con solo abrirla nunca se
        // abre otra vez sola, y en la pestaña prestada no se sale de su sitio.
        let meta = abierta.pedida
        let sirve = !meta.isEmpty && SesionesReglas.urlSegura(meta) && DelicadoReglas.enRuta(meta) == nil && (sitioPrestado.map { PrestamoReglas.enSitio(meta, $0) } ?? true)
        let r = EntrarReglas.trasEntrar(pidio: pidioEntrar, x, meta: sirve ? meta : nil, dijo: dijo)
        guard r != .espera else { return false }
        pidioEntrar = false
        SesionesAgentes.shared.llevo(rol)
        if !dijo {
            soltarDeJuan()   // al soltarla fuera de la entrada, el Hub despierta al agente (Hub Decisión 217)
            if prestada { SesionesAgentes.shared.entro(rol) }   // la prestada no avisa al soltarla
        }
        if case .lleva(let u) = r, let d = URL(string: u), navegar(d, por: .agente) { abierta.pedida = u }
        return true
    }

    // MARK: - Lo que un agente le pide a Juan en la página, con su nombre (Hub pideClaro_)

    /// El pedido llegó del Hub (o ya no está): el aviso de la pestaña lo dice y, a la vista de Juan, se señala un momento.
    func pide(_ que: String?, nombre: String) {
        guard let que else {
            if !pedido.isEmpty { pedido = ""; soltarToca() }
            return
        }
        pedido = nombre
        if !corriendo, privada == nil { toca = String(que.prefix(120)); senalarPedido() }
    }
    private func senalarPedido() {
        guard !pedido.isEmpty, toca != nil, privada == nil, !juan.teclado, lugar != .tarjeta || prestada else { return }
        let w = web, n = pedido
        w.evaluateJavaScript(EnfoqueReglas.senalar(n), in: nil, in: .defaultClient, completionHandler: nil)
        DispatchQueue.main.asyncAfter(deadline: .now() + EnfoqueReglas.senalaDura) { [weak self, weak w] in
            guard let self, let w, self.enfocadaPara == nil else { return }   // si mientras tanto le tocó entrar, ese foco se queda
            w.evaluateJavaScript(EnfoqueReglas.js(.soltar), in: nil, in: .defaultClient, completionHandler: nil)
        }
    }

    /// Juan terminó la pantalla privada (escribió la contraseña, el código o resolvió el captcha) y tocó «Listo».
    func listo() {
        soltarDeJuan()
        if toca != nil { soltarToca(); return }   // hizo su toque: no era una pantalla privada y no se libera ninguna
        liberada = direccion; senales.enfocado = false; revisarPrivada()
        if prestada, let nav = ManosAlma.shared.nav, nav.web === web { nav.listoPrivada(avisar: false) }
    }
    /// Queda para el dedo de Juan: a la vista y resaltado en la página; lo que sale al Hub es cuál es.
    private func leToca(_ que: String) -> [String: Any] {
        toca = String(que.prefix(120))
        return ["te_toca": true, "motivo": "boton", "que": que]
    }
    private func soltarToca() {
        guard toca != nil else { return }
        toca = nil; pedido = ""; js("limpiar", [:]) { _ in }
    }
    /// Una dirección delicada en la pestaña prestada: no se abre; se marca su enlace, si la página lo tiene.
    func dejar(_ url: String, _ que: String, _ fin: @escaping ([String: Any]) -> Void) {
        js("dejar", ["url": url]) { [weak self] r in
            guard let self, self.prestada else { fin(["ok": false, "error": PrestamoReglas.fraseTermino]); return }
            let tapado = (r?["tapado"] as? Bool) == true
            let sinDetector = r?["sin_detector"] != nil   // no se pudo comprobar la página: se cuenta el porqué, no un botón
            fin(SesionesReglas.salida(tapado || sinDetector ? Direcciones.salida(r ?? [:]) : self.privada == nil ? self.leToca(Direcciones.texto(r?["que"] as? String ?? que)) : [:], pausa: self.privada?.rawValue, sitio: SesionesReglas.sitio(self.direccion)))
        }
    }
    /// Algo que nunca se fotografía: contraseña, código, tarjeta, captcha, pago o dar acceso, también después del «Listo» de Juan.
    var delicada: Bool { conTarjeta || privada != nil || deJuan != nil || visto.entrar || hayMarco || NavegadorReglas.pausar(senales, liberada: false) != nil }
    /// ¿Hay un campo con el cursor? (para el paso seguro del turno de trabajo)
    var enfocado: Bool { senales.enfocado || juan.teclado }

    // MARK: - Los pasos

    /// Corre un paso del Hub y contesta SIEMPRE, una sola vez y dentro de su tope (lo que va al Hub ya pasó por
    /// SesionesReglas.salida). Es la única puerta de los pasos. Si algo de adentro no vuelve (la página trabada, una
    /// descarga muda), el tope contesta «no» con el motivo y la pestaña queda libre para el paso siguiente.
    func correr(accion: String, datos: [String: Any], riesgoSalida: Bool = false, _ fin0: @escaping ([String: Any]) -> Void) {
        if let no = SesionesReglas.validar(rol: rol, accion: accion, datos: datos) { fin0(["ok": false, "error": no]); return }
        guard !corriendo else { fin0(["ok": false, "error": "La pestaña todavía corre el paso anterior."]); return }
        soltarToca()   // el Hub solo entrega otro paso cuando eso ya terminó
        corriendo = true
        webDelPaso = web
        if prestada { acomodar() }   // Juan pudo cambiar de pestaña: fuera de la ventana la página se duerme
        turno += 1
        pedidos = []; mudo = false; fuera = false; sinMirar = false
        let mio = turno, prestado = sitioPrestado, actua = SesionesReglas.actuan.contains(accion)
        var contestado = false
        let fin: ([String: Any]) -> Void = { [weak self] r0 in
            guard let self, !contestado else { return }
            contestado = true
            self.corriendo = false
            // En la pestaña de Juan, lo que no es de ese sitio no sale: ni lo leído ni qué página es.
            if let s = prestado, let no = PrestamoReglas.noSale(sitio: s, misma: self.webDelPaso === self.web, fuera: self.fuera, actual: self.web.url) {
                fin0(["ok": false, "error": no]); return
            }
            var r = r0
            if self.privada == nil, (r0["motivo"] as? String) == "boton" { r = self.leToca(r0["que"] as? String ?? "") }
            if self.mudo, (r["error"] as? String) == (PestanaAgente.sinRespuesta["error"] as? String) { r["error"] = SesionesReglas.fraseJSMudo }
            // La tarjeta vuelve solo con sí o no (TarjetaReglas.salida): con la tarjeta a la vista no es un «Te toca a ti».
            if accion == "tarjeta" {
                if r["te_toca"] == nil { fin0(TarjetaReglas.salida(r)); return }
                // Le toca a Juan: escribir lo suyo (no se tocó nada) o, con la del aparato ya puesta, tocar Pagar («pago»).
                var o = SesionesReglas.salida(r, pausa: r["motivo"] == nil ? self.privada?.rawValue : nil, sitio: SesionesReglas.sitio(self.direccion))
                if (r["no_escrito"] as? Bool) == true { o["no_escrito"] = true }
                fin0(o); return
            }
            if (r["con_tarjeta"] as? Bool) == true { fin0(PestanaAgente.puesta); return }
            if self.llaveDe === self.web { self.pidio(.llaveAcceso) }
            self.llaveDe = nil
            r = Direcciones.salida(SesionesReglas.conPedidos(r, self.pedidos, actua: actua))
            if let p = self.deJuanAhora, p != .entra { r = EntrarReglas.sinLoSuyo(r); self.sinMirar = r[EntrarReglas.quitado] != nil }   // Juan la tomó con el paso a medias
            fin0(SesionesReglas.salida(r, pausa: self.privada?.rawValue, sitio: SesionesReglas.sitio(self.direccion)))
        }
        let limite = SesionesReglas.topePaso(accion, riesgoSalida: riesgoSalida)
        DispatchQueue.main.asyncAfter(deadline: .now() + limite) {
            fin(["ok": false, "error": SesionesReglas.fraseTope(SesionesReglas.pasoCorto(accion, datos: datos), segundos: limite)])
        }
        // ¿Sigue siendo este el paso en curso? Un paso que ya se contestó (pasó su tope) no toca la página después.
        let vivo: () -> Bool = { [weak self] in !contestado && self?.turno == mio }
        // Un «no encuentro» o un «esperé» vuelve con la página leída en el mismo paso (nunca reintenta el toque).
        let terminar: ([String: Any]) -> Void = { [weak self] r in
            guard let self, vivo(), SesionesReglas.releer(accion, r) else { fin(r); return }
            self.js("leer", ["para": ""]) { l in fin(SesionesReglas.conLectura(r, l)) }
        }
        let t = { (k: String) -> String in ManosAlma.texto(datos[k]) }
        // La Tarjeta de Alma (Hub Decisión 071): la escribe la pestaña con la tarjeta del Hub; con una contraseña, un
        // código o un captcha a la vista, no (es de Juan).
        if accion == "tarjeta" {
            guard !prestada else { fin(TarjetaReglas.sinEscribir(PrestamoReglas.fraseNoAqui, datos)); return }
            guard !conTarjeta else { fin(TarjetaReglas.sinEscribir(TarjetaReglas.puesta, datos)); return }
            guard TarjetaReglas.puede(privada: privada?.rawValue) else { fin(TarjetaReglas.tocaAJuan(datos)); return }
            llenarTarjeta(datos, vivo, fin)
            return
        }
        guard TarjetaReglas.permite(accion, conTarjeta: conTarjeta) else { fin(PestanaAgente.puesta); return }
        // Antes de mirar o actuar: si la página muestra algo privado, no se lee ni se toca nada. Para salir de ella se le
        // pregunta en el momento: con una llave a la vista ningún agente la cambia por otra (NavegadorReglas.corre).
        let pasa = { NavegadorReglas.corre(accion, self.senales, pausa: self.privada, listo: self.dijoListo) }
        guard accion == "abrir" || accion == "atras" else {
            if pasa() { hacer() } else { fin(["te_toca": true]) }
            return
        }
        guard !enBlanco else { hacer(); return }
        let donde = web
        Navegador.preguntar(donde) { [weak self] s in
            guard let self, vivo(), self.web === donde else { fin(["ok": false, "error": SesionesReglas.fraseCambioPestana]); return }
            if let s { self.vio(s) }
            guard pasa() else { fin(["te_toca": true, "motivo": NavegadorReglas.Motivo.llave.rawValue]); return }
            if self.deJuanAhora == nil { hacer() } else { fin(self.ocupadaPorJuan) }
        }
        func hacer() {
        switch accion {
        case "abrir":
            // Puede venir limpia: aquí se abre la completa (DireccionReglas), con la misma regla de siempre.
            guard let d = Direcciones.completa(t("url")) else { fin(["ok": false, "error": Direcciones.noLaTengo]); return }
            guard SesionesReglas.urlSegura(d), let u = URL(string: d) else { fin(["ok": false, "error": "Dirección inválida."]); return }
            // La página ya abierta no se recarga: se lee (EntrarReglas.yaEsta).
            if EntrarReglas.yaEsta(d, actual: direccion, abierta, fallo: fallo || cayo != nil, privada: privada != nil) {
                abierta.dicho = true
                esperarLista(tope: NavegadorReglas.topeAbrir) { [weak self] _ in
                    self?.leer("") { r0 in var r = r0; if r["que"] == nil { r["que"] = EntrarReglas.fraseYaEsta }; fin(r) }
                }
                return
            }
            guard navegar(u, por: .agente) else { fin(ocupadaPorJuan); return }
            abierta.pedida = d
            liberada = nil
            ultimaAccion = Date()
            avisarQueActuo()
            esperarLista(tope: NavegadorReglas.topeAbrir, minimo: 0.6) { [weak self] _ in
                self?.leer("") { r in
                    if vivo() { self?.anotarDonde() }
                    fin(r)
                }
            }
        case "leer":
            esperarLista(tope: 3) { [weak self] _ in self?.leer(t("para"), fin) }
        case "atras":
            guard web.canGoBack, prestado.map({ PrestamoReglas.enSitio(web.backForwardList.backItem?.url, $0) }) ?? true else { fin(["ok": false, "error": "No hay página anterior en esta pestaña."]); return }
            guard volver() else { fin(ocupadaPorJuan); return }
            ultimaAccion = Date()
            avisarQueActuo()
            esperarLista(tope: NavegadorReglas.topeAbrir, minimo: 0.6) { [weak self] _ in self?.leer("", fin) }
        case "esperar":
            esperarTexto(t("texto"), desde: Date(), terminar)
        case "enlaces":
            js("enlaces", ["filtro": t("filtro")]) { r in
                guard var r else { fin(PestanaAgente.sinRespuesta); return }
                if let l = r["enlaces"] as? [String] { r["enlaces"] = l.prefix(60).map { ["texto": "", "url": $0] } }
                fin(r)
            }
        case "bandeja":
            let l = Bandeja.shared.lista(filtro: t("filtro"))
            fin(["ok": true, "archivos": l.map { $0.paraHub }, "texto": l.isEmpty ? "La bandeja del aparato está vacía." : "\(l.count) archivos en la bandeja."])
        case "descargar":
            // Puede venir limpia: aquí se abre la completa (DireccionReglas), con la misma regla de siempre.
            guard let d = Direcciones.completa(t("url")) else { fin(["ok": false, "error": Direcciones.noLaTengo]); return }
            guard SesionesReglas.urlSegura(d), let u = URL(string: d) else { fin(["ok": false, "error": "Dirección inválida."]); return }
            descargar(u, fin)
        case "tocar", "escribir", "bajar", "adjuntar":
            conRitmo(accion, fin, vivo) { [weak self] in
                guard let self else { return }
                switch accion {
                case "tocar":
                    // Un sí es para su botón y un toque: se gasta aquí, justo al tocar. Solo viene del Hub; el agente no lo puede poner.
                    let si = (datos["confirmado"] as? Bool) == true
                        ? self.permisos.gastar(datos["permiso"] as? String, de: datos["permiso_de"] as? String, numero: t("numero"), pagina: self.web.url) : nil
                    self.tocar(t("numero"), sello: si, paso: t("paso")) { [weak self] r in
                        if si != nil, (r["tapado"] as? Bool) == true { self?.permisos.noToco(datos["permiso"] as? String) }
                        terminar(r)
                    }
                case "escribir":
                    self.js("escribir", ["id": t("numero"), "texto": t("texto"), "enter": (datos["enter"] as? Bool) == true]) { [weak self] r in
                        guard let r else { fin(PestanaAgente.sinRespuesta); return }
                        if (r["ok"] as? Bool) == true, (datos["enter"] as? Bool) == true { self?.despues(r, fin) } else { terminar(r) }
                    }
                case "bajar": self.js("bajar", ["cuanto": t("cuanto")]) { r in fin(r ?? PestanaAgente.sinRespuesta) }
                default: self.adjuntar(numero: t("numero"), ids: (datos["archivos"] as? [String]) ?? [], terminar)
                }
            }
        default:
            fin(["ok": false, "error": "La pestaña no conoce «\(accion)»."])
        }
        }
    }

    /// Lo que contesta cualquier lectura o toque con la tarjeta puesta (sin nada de la página).
    static let puesta: [String: Any] = ["ok": false, "error": TarjetaReglas.puesta, "con_tarjeta": true]

    static let sinRespuesta: [String: Any] = ["ok": false, "error": "La página no contestó (quizá está cargando). No pude confirmar el resultado."]

    /// La Tarjeta de Alma: solo con la compra que autorizó el Hub, en su sitio y a tiempo (TarjetaReglas.noPuede, antes de
    /// empezar y otra vez justo antes de escribir). Si es la de este aparato: que la compra no se haya usado, que haya una que
    /// sirva y que estén los campos (TarjetaReglas.lista), la hoja con el sitio y el monto (HojaLlenar) y, solo con el toque en «Llenar», Face ID. La tarjeta solo vive en esta llamada: no se guarda ni se anota. Con la del aparato solo llena: nunca toca Pagar
    /// (TarjetaReglas.tocaPagar) y termina en «te toca a ti»: Juan ve el total y lo toca él.
    private func llenarTarjeta(_ datos: [String: Any], _ vivo: @escaping () -> Bool, _ fin: @escaping ([String: Any]) -> Void) {
        // Todavía no se escribió nada; con `marca`, por qué (Juan dijo que no, o nadie contestó).
        let no = { (motivo: String, marca: [String: Any]) in fin(TarjetaReglas.sinEscribir(motivo, datos).merging(marca) { a, _ in a }) }
        let noPuede = { [weak self] (p: TarjetaReglas.Permiso) in TarjetaReglas.noPuede(p, url: self?.web.url, grabando: UIScreen.main.isCaptured) }
        let origen = TarjetaReglas.origen(datos)
        if case .ninguna(let motivo) = origen { no(motivo, [:]); return }
        guard let permiso = TarjetaReglas.permiso(datos, url: web.url) else { no(TarjetaReglas.sinPermiso, [:]); return }
        if let motivo = noPuede(permiso) { no(motivo, [:]); return }
        guard !TarjetaReglas.Usadas().usada(permiso.aut) else { no(TarjetaReglas.yaUsada, [:]); return }
        switch origen {
        case .ninguna: return
        case .hub(let t): escribirTarjeta(t, permiso, datos, vivo, fin)
        case .telefono:
            js("tarjeta_campos", [:]) { [weak self] r in
                guard let self, vivo() else { return }
                guard !self.laUsaJuan else { no(EntrarReglas.fraseUsa, [:]); return }
                let (lista, falta) = TarjetaReglas.lista(permiso, PestanaAgente.pistas(r), sirve: TarjetaTelefono.shared.sirve)
                guard let lista else { no(falta ?? TarjetaReglas.sinCampos, [:]); return }
                HojaLlenar.shared.pedir(lista) { [weak self] respuesta in
                    guard let self, vivo() else { return }
                    let si: TarjetaTelefonoReglas.SiLlenar
                    switch respuesta {
                    case .si(let s): si = s
                    case .no(let t): no(TarjetaTelefonoReglas.noLee(t) ?? TarjetaTelefonoReglas.noConfirmo, TarjetaTelefonoReglas.marca(t)); return
                    }
                    guard !self.laUsaJuan else { no(EntrarReglas.fraseUsa, [:]); return }
                    if let motivo = noPuede(permiso) { no(motivo, [:]); return }   // la página siguió viva detrás de la hoja
                    TarjetaTelefono.shared.leer(si) { [weak self] t, motivo, como in
                        guard let self, vivo() else { return }
                        if como == .no { HojaLlenar.shared.dijoNo(permiso.sitio) }
                        guard let t else { no(motivo ?? TarjetaTelefonoReglas.noConfirmo, como.map(TarjetaTelefonoReglas.marca) ?? [:]); return }
                        self.escribirTarjeta(t, permiso, datos, vivo, fin)
                    }
                }
            }
        }
    }

    /// Juan la tiene en la mano (la toca o escribe): la tarjeta no se escribe encima. Que la página pida la tarjeta no cuenta.
    private var laUsaJuan: Bool { deJuanAhora.map { $0 != .entra } ?? false }

    private static func pistas(_ r: [String: Any]?) -> [TarjetaReglas.Pista] {
        ((r?["campos"] as? [[String: Any]]) ?? []).map(TarjetaReglas.pista)
    }

    /// Cuenta los campos (sin leer valores), arma el plan (TarjetaReglas.plan) y los llena; o entera o nada.
    private func escribirTarjeta(_ t: TarjetaReglas.Tarjeta, _ permiso: TarjetaReglas.Permiso, _ datos: [String: Any], _ vivo: @escaping () -> Bool, _ fin: @escaping ([String: Any]) -> Void) {
        js("tarjeta_campos", [:]) { [weak self] r in
            guard let self, vivo() else { return }
            guard TarjetaReglas.puede(privada: self.privada?.rawValue) else { fin(TarjetaReglas.tocaAJuan(datos)); return }
            guard !self.laUsaJuan else { fin(TarjetaReglas.sinEscribir(EntrarReglas.fraseUsa, datos)); return }
            if let motivo = TarjetaReglas.noPuede(permiso, url: self.web.url, grabando: UIScreen.main.isCaptured) { fin(TarjetaReglas.sinEscribir(motivo, datos)); return }
            let pistas = PestanaAgente.pistas(r)
            guard let plan = TarjetaReglas.plan(pistas, t) else { fin(TarjetaReglas.sinEscribir(TarjetaReglas.noLlena(pistas) ?? TarjetaReglas.sinCampos, datos)); return }
            // Una autorización se escribe una vez, aunque la app se cierre; y desde aquí la pestaña queda cerrada a los agentes.
            guard TarjetaReglas.Usadas().apartar(permiso.aut) else { fin(["ok": false, "error": TarjetaReglas.yaUsada]); return }
            self.liberada = nil
            self.tarjetaPuesta = true; self.marcada = self.web.url?.host
            self.js("tarjeta_llenar", TarjetaReglas.escribir(plan, permiso, datos, ficha: (r?["ficha"] as? String) ?? "")) { [weak self] r2 in
                if (r2?["no_escrito"] as? Bool) == true {   // la página misma dice que no se escribió nada
                    TarjetaReglas.Usadas().devolver(permiso.aut)
                    self?.tarjetaPuesta = false; self?.marcada = nil
                } else {   // pudo quedar escrita: la marca vuelve aunque el documento cambiara mientras contestaba
                    self?.tarjetaPuesta = true; self?.marcada = self?.web.url?.host
                }
                fin(TarjetaReglas.trasLlenar(r2, local: TarjetaReglas.origen(datos) == .telefono))
            }
        }
    }

    /// Ritmo humano y tope por sitio (como el modo control de las Manos de Alma): ninguna página ve una ráfaga de máquina.
    /// Si no actúa (tope o pausa de privacidad), contesta con `fin` y no llama a `hacer`. Tampoco actúa si el paso ya se
    /// contestó mientras esperaba (`vivo`).
    private func conRitmo(_ accion: String, _ fin: @escaping ([String: Any]) -> Void, _ vivo: @escaping () -> Bool, _ hacer: @escaping () -> Void) {
        let host = web.url?.host?.lowercased() ?? ""
        if let falta = tope.pedir(host, ahora: Date()) {
            fin(["ok": false, "que": "pausa_sitio", "error": "Voy despacio en esta página para que no bloqueen la cuenta: vuelve a intentar en \(Int(falta.rounded(.up))) s."])
            return
        }
        let pausa = NavegadorReglas.pausa(accion, azar: Double.random(in: 0...1))
        DispatchQueue.main.asyncAfter(deadline: .now() + EsperasReglas.falta(pausa, desde: ultimaAccion, ahora: Date())) { [weak self] in
            self?.esperarLista(tope: NavegadorReglas.topeActuar) { [weak self] _ in
                guard let self, vivo() else { return }
                if self.privada != nil { fin(["te_toca": true]); return }   // durante la espera apareció algo privado
                if self.deJuanAhora != nil { fin(self.ocupadaPorJuan); return }   // o Juan la tomó
                self.ultimaAccion = Date()
                hacer()
            }
        }
    }

    private func leer(_ para: String, _ fin: @escaping ([String: Any]) -> Void) {
        js("leer", ["para": para]) { r in fin(r ?? PestanaAgente.sinRespuesta) }
    }

    /// `sello`: con el sí de Juan, el de la pregunta que contestó (la página comprueba que siga siendo eso); nil, sin sí.
    private func tocar(_ numero: String, sello: String?, paso: String, cerrados: [String] = [], vueltas: Int = 0, _ fin: @escaping ([String: Any]) -> Void) {
        var args: [String: Any] = ["id": numero, "confirmado": sello != nil]
        if let sello { args["sello"] = sello }
        js("tocar", args) { [weak self] r in
            guard let self, var r else { fin(PestanaAgente.sinRespuesta); return }
            // Un aviso tapaba y se saltó solo (AvisosReglas): se espera a que se vaya y se vuelve a tocar, sin despertar a Juan.
            if let c = r["aviso_cerrado"] as? String, cerrados.count < AvisosReglas.reintentosMax {
                DispatchQueue.main.asyncAfter(deadline: .now() + AvisosReglas.esperaS) {
                    self.tocar(numero, sello: sello, paso: paso, cerrados: cerrados + [c], vueltas: vueltas, fin)
                }
                return
            }
            // Tapado sin aviso que cerrar: la página puede estar acomodándose (un menú que se abre). Una vez más, en el mismo paso.
            if SesionesReglas.otraVezTapado(r, vueltas: vueltas, conSi: sello != nil) {
                DispatchQueue.main.asyncAfter(deadline: .now() + SesionesReglas.tapadoEsperaS) {
                    self.tocar(numero, sello: sello, paso: paso, cerrados: cerrados, vueltas: vueltas + 1, fin)
                }
                return
            }
            if (r["necesita_permiso"] as? Bool) == true { self.permisos.pidio(paso: paso, numero: numero, pagina: self.web.url, sello: r["sello"] as? String ?? "") }
            let ya = AvisosReglas.frase(cerrados)
            if !ya.isEmpty { r["que"] = ya + " " + ((r["que"] as? String) ?? "") }
            if (r["necesita_permiso"] as? Bool) == true || (r["ok"] as? Bool) != true { fin(r); return }
            self.despues(r, fin)
        }
    }

    /// Después de tocar (o de Enter): espera a que la página reaccione y dice qué cambió; trae la lectura nueva.
    private func despues(_ r: [String: Any], _ fin: @escaping ([String: Any]) -> Void) {
        let antes = r["antes"] as? [String: Any] ?? [:]
        esperarLista(tope: NavegadorReglas.topeDespues, minimo: 1, antesSiReacciono: true) { [weak self] _ in
            guard let self else { return }
            self.js("leer", ["para": ""]) { l in
                let si = NavegadorReglas.comprobada(l)
                var o = si ? l ?? [:] : [:]
                if l?["aviso_nativo"] != nil { self.pidio(.archivos) }   // la página quiso abrir el selector después del toque
                let (titulo, url) = NavegadorReglas.donde(l, titulo: self.prestada ? l?["titulo"] as? String : self.web.title, url: self.web.url?.absoluteString)
                var cambio = (r["que"] as? String).map { [$0 + "."] } ?? []
                if si, let u0 = antes["url"] as? String, u0 != url { cambio.append("La página cambió a «" + titulo + "».") }
                if let x = r["luego"] as? String { cambio.append("El elemento " + x + ".") }
                if let x = r["nota"] as? String { cambio.append(x) }   // por qué no se dio Enter: el agente sabe qué hacer ahora
                // El toque sí se hizo; si después la página ya no contesta, se dice (no es un «todo bien» a secas).
                if !si { o["ok"] = true; cambio.append(self.mudo ? SesionesReglas.fraseJSMudo : NavegadorReglas.fraseSinComprobar) }
                o["cambio"] = cambio.joined(separator: " ")
                fin(o)
            }
        }
    }

    /// «esperar»: hasta que la página esté lista y, si el agente lo pide, hasta que aparezca un texto (10 s como mucho).
    private func esperarTexto(_ texto: String, desde: Date, _ fin: @escaping ([String: Any]) -> Void) {
        esperarLista(tope: 10) { [weak self] _ in
            guard let self else { return }
            let buscado = texto.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil).trimmingCharacters(in: .whitespaces)
            if buscado.isEmpty { self.leer("", fin); return }
            self.js("texto", [:]) { [weak self] r in
                guard let self else { return }
                let hay = (r?["texto"] as? String ?? "").folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil).contains(buscado)
                if hay { self.leer(texto, fin); return }
                if Date().timeIntervalSince(desde) > 10 { fin(["ok": false, "error": "Esperé 10 s y no apareció «\(texto)»."]); return }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak self] in self?.esperarTexto(texto, desde: desde, fin) }
            }
        }
    }

    // MARK: - Bajar y adjuntar (bandeja del aparato)

    private func descargar(_ u: URL, _ fin: @escaping ([String: Any]) -> Void) {
        var listo = false
        let responder: (Bandeja.Archivo?, String?) -> Void = { a, error in
            guard !listo else { return }; listo = true
            if let a { fin(["ok": true, "archivo": a.paraHub, "que": "Bajé «\(a.nombre)» a la bandeja del aparato."]) }
            else { fin(["ok": false, "error": error ?? "No se pudo bajar."]) }
        }
        finDescarga = responder
        web.startDownload(using: URLRequest(url: u)) { [weak self] d in d.delegate = self }
        // Si en 3 min no terminó, se contesta igual (el agente no se queda dormido).
        DispatchQueue.main.asyncAfter(deadline: .now() + 180) { responder(nil, "La descarga tardó más de 3 minutos.") }
    }

    func webView(_ webView: WKWebView, decidePolicyFor navigationResponse: WKNavigationResponse, decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void) {
        // Un archivo (adjunto o un tipo que la pestaña no muestra) se baja a la bandeja en vez de abrirse.
        let r = navigationResponse.response as? HTTPURLResponse
        let adjunto = (r?.value(forHTTPHeaderField: "Content-Disposition") ?? "").lowercased().hasPrefix("attachment")
        decisionHandler(navigationResponse.isForMainFrame && (adjunto || !navigationResponse.canShowMIMEType) ? .download : .allow)
    }
    func webView(_ webView: WKWebView, navigationResponse: WKNavigationResponse, didBecome download: WKDownload) { download.delegate = self }
    func webView(_ webView: WKWebView, navigationAction: WKNavigationAction, didBecome download: WKDownload) { download.delegate = self }

    func download(_ download: WKDownload, decideDestinationUsing response: URLResponse, suggestedFilename: String, completionHandler: @escaping (URL?) -> Void) {
        if response.expectedContentLength > SesionesReglas.archivoMax {
            let f = finDescarga; finDescarga = nil
            f?(nil, "El archivo pesa más de \(SesionesReglas.archivoMax / 1_048_576) MB.")
            completionHandler(nil); return
        }
        let nombre = SesionesReglas.nombreSeguro(suggestedFilename)
        let destino = Bandeja.shared.destino(nombre)
        bajando[ObjectIdentifier(download)] = (destino, nombre, finDescarga)
        finDescarga = nil
        completionHandler(destino)
    }
    func downloadDidFinish(_ download: WKDownload) {
        guard let b = bajando.removeValue(forKey: ObjectIdentifier(download)) else { return }
        let a = Bandeja.shared.anotar(b.destino, nombre: b.nombre, de: rol)
        b.fin?(a, a == nil ? "El archivo no quedó en la bandeja." : nil)
    }
    func download(_ download: WKDownload, didFailWithError error: Error, resumeData: Data?) {
        let b = bajando.removeValue(forKey: ObjectIdentifier(download))
        let f = b?.fin ?? finDescarga; if b == nil { finDescarga = nil }
        f?(nil, "No se pudo bajar: " + String(error.localizedDescription.prefix(120)))
    }

    /// Arma los archivos de la bandeja en la página (en el mundo de la app) y los pone en el campo de archivos o los suelta
    /// en la zona de soltar. Nunca abre el selector de archivos.
    private func adjuntar(numero: String, ids: [String], _ fin: @escaping ([String: Any]) -> Void) {
        let archivos = ids.compactMap { Bandeja.shared.archivo($0) }
        guard archivos.count == ids.count else {
            let faltan = ids.filter { Bandeja.shared.archivo($0) == nil }
            fin(["ok": false, "error": "No están en la bandeja: " + faltan.joined(separator: ", ") + ". Usa bandeja para ver lo que hay."]); return
        }
        func parte(_ i: Int) {
            guard i < archivos.count else {
                js("adjuntar", ["id": numero]) { [weak self] r in
                    guard let r else { fin(PestanaAgente.sinRespuesta); return }
                    if (r["ok"] as? Bool) == true { self?.despues(r, fin) } else { fin(r) }
                }
                return
            }
            let a = archivos[i]
            guard let d = try? Data(contentsOf: Bandeja.shared.ruta(a)) else { fin(["ok": false, "error": "No pude leer «\(a.nombre)» de la bandeja."]); return }
            let args: [String: Any] = ["datos": d.base64EncodedString(), "nombre": a.nombre, "tipo": SesionesReglas.tipo(a.nombre), "inicio": i == 0]
            web.callAsyncJavaScript(PestanaAgente.jsParte, arguments: args, in: nil, in: .defaultClient) { r in
                if case .failure = r { fin(["ok": false, "error": "La página no aceptó «\(a.nombre)»."]); return }
                parte(i + 1)
            }
        }
        parte(0)
    }
    /// Un archivo de la bandeja como File en el mundo de la app (window.__almaAdjuntos); el paso «adjuntar» de las manos los usa.
    static let jsParte = """
    var b = atob(datos), u = new Uint8Array(b.length);
    for (var i = 0; i < b.length; i++) u[i] = b.charCodeAt(i);
    if (inicio || !Array.isArray(window.__almaAdjuntos)) window.__almaAdjuntos = [];
    window.__almaAdjuntos.push(new File([u], nombre, { type: tipo, lastModified: Date.now() }));
    return window.__almaAdjuntos.length;
    """

    // MARK: - El JS de las manos en esta pestaña

    /// En la pestaña de la persona, cada cosa que hace un agente queda marcada: lo que se abra por eso no es de ella (MundoReglas.Rastro).
    private func avisarQueActuo() { if prestada { ManosAlma.shared.nav?.actuoAgente(en: web) } }

    /// Las mismas funciones de las Manos de Alma (ManosAlma.script), en el mundo de la app de esta pestaña. Es el ÚNICO
    /// lugar que espera una respuesta del JavaScript de la página, y la espera con tope (SesionesReglas.topeJS): si el
    /// proceso de la página está trabado (un bucle, algo que espera), WKWebView no contesta nunca y, sin el tope, el paso
    /// se quedaba esperando para siempre. Contesta una sola vez: la respuesta o nil.
    func js(_ cmd: String, _ args: [String: Any], intento: Int = 0, _ fin: @escaping ([String: Any]?) -> Void) {
        // Con la tarjeta puesta, de esta página solo se sabe si ya cargó (medir no lee nada de ella).
        if conTarjeta, cmd != "medir", cmd != "tarjeta_llenar" { fin(PestanaAgente.puesta); return }
        var a = args; a["libre"] = dijoListo
        a["prestada"] = sitioPrestado != nil   // en la pestaña de Juan, lo delicado lo toca él
        a["agente"] = true   // la pestaña de un agente: nada nativo del aparato (el selector de archivos no se abre)
        guard !corriendo || webDelPaso === web else { fin(nil); return }   // la página cambió a medio paso: no se toca otra
        if let s = sitioPrestado, !PrestamoReglas.enSitio(web.url, s) { fuera = true; fin(nil); return }
        if !MundoReglas.soloMiran.contains(cmd) {
            // Lo que toca, escribe o desplaza no corre con Juan en la página, tampoco un segundo toque del mismo paso.
            if let p = deJuanAhora, p != .entra { fin(ocupadaPorJuan); return }
            avisarQueActuo()
        }
        guard let d = try? JSONSerialization.data(withJSONObject: a), let s = String(data: d, encoding: .utf8) else { fin(nil); return }
        let codigo: String
        if cmd.hasPrefix("tarjeta_") { codigo = TarjetaCampos.js + "\n" + TarjetaReglas.script + "\n;window.__almaTarjeta('" + cmd + "', " + s + ");" }   // la Tarjeta de Alma, aparte de las manos
        else {
            let llamada = "window.__almaManos('" + cmd + "', " + s + ")"
            codigo = ManosAlma.prologo + ManosAlma.script + "\n;" + (sitioPrestado.map { PrestamoReglas.conGuardia(llamada, $0) } ?? llamada + ";")
        }
        var listo = false
        let mio = turno
        let una: ([String: Any]?) -> Void = { [weak self] o in
            guard !listo else { return }
            listo = true
            let salio = PrestamoReglas.fuera(o)
            if let self, o != nil, self.turno == mio { self.fuera = salio }
            fin(salio ? nil : o)
        }
        let limite = DispatchWorkItem { [weak self] in
            guard !listo else { return }
            self?.mudo = true
            una(nil)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + SesionesReglas.topeJS, execute: limite)
        web.evaluateJavaScript(codigo, in: nil, in: .defaultClient) { r in
            limite.cancel()
            var o: [String: Any]?
            if case .success(let v) = r, let x = v as? String, let dd = x.data(using: .utf8) { o = (try? JSONSerialization.jsonObject(with: dd)) as? [String: Any] }
            if !listo, NavegadorReglas.reintentaDetector(o, intento: intento) {
                listo = true
                DispatchQueue.main.asyncAfter(deadline: .now() + NavegadorReglas.esperaDetector) { [weak self] in
                    if let self, self.turno == mio { self.js(cmd, args, intento: intento + 1, fin) } else { fin(nil) }
                }
                return
            }
            una(o)
        }
    }

    /// Página lista (idea de Obscura, LecturaPagina.swift): red quieta, DOM quieto y sin ruedas de «cargando», con tope.
    /// `antesSiReacciono`: no espera el mínimo entero si ya se vio la reacción completa al toque (EsperasReglas.yaReacciono).
    func esperarLista(tope: TimeInterval, minimo: TimeInterval = 0, antesSiReacciono: Bool = false, _ fin: @escaping (NavegadorReglas.EstadoLista) -> Void) {
        let desde = Date()
        func mirar() {
            js("medir", [:]) { [weak self] r in
                guard let self else { return }
                let n = { (k: String, d: Double) in (r?[k] as? NSNumber)?.doubleValue ?? d }
                let m = NavegadorReglas.Medida(cargando: self.web.isLoading, estado: r?["estado"] as? String ?? "complete",
                                               red: n("red", 10_000), dom: n("dom", 10_000), ruedas: Int(n("ruedas", 0)))
                let pasado = Date().timeIntervalSince(desde)
                if antesSiReacciono, pasado < minimo {
                    if r != nil, EsperasReglas.yaReacciono(m, pasado: pasado) { fin(.lista); return }
                    DispatchQueue.main.asyncAfter(deadline: .now() + EsperasReglas.otraMirada(pasado: pasado, minimo: minimo)) { mirar() }
                    return
                }
                let e = r == nil && pasado < tope ? NavegadorReglas.EstadoLista.esperar : NavegadorReglas.lista(m, pasado: pasado, tope: tope)
                if e == .esperar { DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { mirar() } } else { fin(e) }
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + (antesSiReacciono ? min(minimo, EsperasReglas.primeraMirada) : minimo)) { mirar() }
    }

    // MARK: - Navegación

    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        if webView === propia, navigationAction.targetFrame?.isMainFrame ?? true { atras = navigationAction.navigationType == .backForward }
        // Solo páginas web: una app de otro sitio (intent://, itms://…) no se abre desde la pestaña de un agente.
        if let s = navigationAction.request.url?.scheme?.lowercased(), !NavegadorReglas.esWeb(s) { pidio(.app(s)); decisionHandler(.cancel); return }
        // Y una página web nunca salta a la app de su sitio (enlace universal): se sigue aquí, sin probar la app, con la
        // misma política del navegador de Juan (Navegador.sinApp). Los pasos corren el JavaScript como si fuera un toque
        // de una persona; con «permitir» a secas, un toque que lleva a otro sitio con app instalada abría esa app: Alma
        // salía de la pantalla, la pestaña se detenía a medio paso y el aparato dejaba de latir.
        decisionHandler(navigationAction.shouldPerformDownload ? .download : Navegador.sinApp)
    }
    /// target="_blank" y window.open: en la misma pestaña (cada agente tiene una sola).
    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration, for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        if navigationAction.targetFrame == nil, let u = navigationAction.request.url, ["http", "https"].contains(u.scheme?.lowercased() ?? "") {
            pidio(.ventana(SesionesReglas.sitio(u.absoluteString)))
            navegar(u, por: corriendo ? .agente : .juan, en: webView)
        }
        return nil
    }

    // MARK: - Lo que la página pide sola (SesionesReglas.Pide)

    /// En la pestaña de un agente nadie mira: nada de esto presenta una ventana ni espera a una persona. Cada respuesta
    /// se da en el acto (si un aviso se quedara esperando, el JavaScript de la página queda detenido y el paso no
    /// contesta) y de la forma segura: un confirm() o un prompt() se cancela siempre, nunca se acepta solo.
    private func pidio(_ p: SesionesReglas.Pide) { pedidos = SesionesReglas.sumar(p, a: pedidos) }
    /// La página insistió en una llave de acceso (LlaveAcceso): el agente se entera de que por ahí no se entra.
    func pidioLlaveAcceso() { if corriendo { pidio(.llaveAcceso) } else { llaveDe = web } }

    func webView(_ webView: WKWebView, runJavaScriptAlertPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping () -> Void) {
        pidio(.alerta(message))
        completionHandler()
    }
    func webView(_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping (Bool) -> Void) {
        pidio(.confirmacion(message))
        completionHandler(SesionesReglas.aceptaConfirmacion)
    }
    func webView(_ webView: WKWebView, runJavaScriptTextInputPanelWithPrompt prompt: String, defaultText: String?, initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping (String?) -> Void) {
        pidio(.pregunta(prompt))
        completionHandler(nil)
    }
    /// La cámara y el micrófono: solo se preguntan (como antes) con la pestaña a pantalla completa delante de Juan y sin
    /// un paso corriendo; un agente trabajando nunca los enciende ni deja una pregunta abierta que nadie ve.
    func webView(_ webView: WKWebView, requestMediaCapturePermissionFor origin: WKSecurityOrigin, initiatedByFrame frame: WKFrameInfo, type: WKMediaCaptureType, decisionHandler: @escaping (WKPermissionDecision) -> Void) {
        if type != .microphone, !Avisos.pideCamara(webView) { decisionHandler(.deny); return }   // la Cámara de Alma tiene el turno
        let deJuan = SesionesReglas.preguntaCamara(aLaVista: web.superview != nil && web.superview === casas[lugar]?.vista && lugar != .tarjeta, corriendo: corriendo)
        if !deJuan { pidio(.camara) }
        decisionHandler(deJuan ? .prompt : .deny)
    }
    func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
        // Documento nuevo: la tarjeta se fue con el anterior (salvo «atrás» a la misma página, que vuelve con lo escrito).
        if webView === propia { tarjetaPuesta = TarjetaReglas.sigueMarcada(en: marcada, nueva: webView.url?.host, atras: atras) }
        if webView === web { empezoPagina() }
    }
    /// El selector de apps le toma una foto a la pantalla: con una tarjeta a la vista, la página se tapa al dejar de estar activa.
    func cubrir(_ si: Bool) { salio = si; tapar() }
    /// Se mira otra vez al salir y volver, al poner o quitar la tarjeta y cuando la pantalla empieza o deja de grabarse (TarjetaReglas.tapa).
    func tapar() {
        let grabando = UIScreen.main.isCaptured
        tapas.forEach { $0.removeFromSuperview() }; tapas = []
        if TarjetaReglas.tapa(fuera: salio, grabando: grabando, puesta: tarjetaPuesta, aLaVista: !prestada && privada == .tarjeta) { poner(tapaEn: propia, grabando) }
        if prestada, TarjetaReglas.tapa(fuera: salio, grabando: grabando, puesta: false, aLaVista: privada == .tarjeta) { poner(tapaEn: web, grabando) }
    }
    private func poner(tapaEn pagina: WKWebView, _ grabando: Bool) {
        let v = UIView(frame: pagina.bounds)
        v.backgroundColor = .systemBackground
        v.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        if grabando {
            let l = UILabel(frame: v.bounds.insetBy(dx: 24, dy: 24))
            l.text = TarjetaReglas.tapada
            l.font = .preferredFont(forTextStyle: .body); l.adjustsFontForContentSizeCategory = true
            l.numberOfLines = 0; l.textAlignment = .center
            l.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            v.addSubview(l)
        }
        pagina.addSubview(v)
        tapas.append(v)
    }
    /// Entró otra página: lo que dijeron los marcos y los toques era de la anterior. La prestada lo sabe por el Navegador.
    func empezoPagina() { juan.otraPagina(); marcos = [:]; carga += 1; llaveDe = nil }
    private var carga = 0
    /// Terminó de cargar: cuando sus marcos ya hablaron, lo que Juan escribió en la anterior deja de contar si esta no es privada.
    private func cargoPagina() {
        let esta = carga
        DispatchQueue.main.asyncAfter(deadline: .now() + EntrarReglas.trasCargar) { [weak self] in
            guard let self, self.carga == esta else { return }
            self.juan.yaSeVio(privada: self.delicada)
            SesionesAgentes.shared.cuidarJuan()
        }
    }
    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        AlmacenAgentes.shared.guardar()   // el login que se acaba de hacer queda guardado (SesionGuardadaReglas)
        guard webView === web else { return }   // su página cargó mientras trabajaba en la de Juan: esa no se recuerda
        enfocadaPara = nil   // documento nuevo: lo preparado se fue con el anterior
        cargoPagina()
        repetida = preparadaEn != nil && preparadaEn == SesionesReglas.paraRecordar(direccion)
        mismaDesde = Date()
        revisarPrivada(); miraSiEntro()
        if privada == nil, let r = SesionesReglas.paraRecordar(direccion) { UserDefaults.standard.set(r, forKey: recuerdo) }
        // La miniatura de la página (la pantalla de Los 4), cuando ya se dibujó.
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { [weak self] in self?.fotografiar() }
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) { noCargo(webView, error) }
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) { noCargo(webView, error) }
    /// Una página que no cargó se puede abrir otra vez. Una carga cancelada por otra que sigue no cuenta.
    private func noCargo(_ w: WKWebView, _ e: Error) {
        if w === web, (e as NSError).code != NSURLErrorCancelled { fallo = true }
    }

    // MARK: - Las miniaturas (Juan, 17-dic-2026: «deberían haber miniaturas como screenshots del website»)

    /// La foto de una página que abrió esta pestaña. Solo en memoria, en este aparato: nunca va al Hub.
    struct FotoPagina: Identifiable { let sitio: String; let imagen: UIImage; var id: String { sitio } }
    /// Sus últimas páginas, de la más nueva a la más vieja, una por sitio (Los4PantallaReglas.sumarFoto).
    @Published private(set) var fotos: [FotoPagina] = []
    /// ¿Se le puede tomar foto ahora? Nunca a una pantalla privada ni a la del pago o dar acceso (Los4PantallaReglas).
    var fotografiable: Bool {
        web.window != nil && Los4PantallaReglas.puedeFotografiar(direccion: direccion, privada: privada != nil, deJuan: deJuan != nil, cargando: cargando, enUso: delicada || deJuanAhora != nil)
    }
    /// Para «Te toca a ti»: la foto de ahora, o nil si es una pantalla de Juan.
    func fotoDeAhora(_ c: WKSnapshotConfiguration, _ fin: @escaping (UIImage?) -> Void) {
        guard fotografiable else { fin(nil); return }
        Navegador.foto(web, c, liberada: dijoListo) { [weak self] img in fin(self?.fotografiable == true ? img : nil) }
    }
    /// Toma la foto de la página de ahora si se puede (fotografiable). Chica (160 puntos de ancho) y solo el principio de la página.
    func fotografiar() {
        guard !prestada, fotografiable else { return }
        let sitio = Los4PantallaReglas.sitio(direccion), b = web.bounds
        guard b.width > 10, b.height > 10 else { return }
        let c = WKSnapshotConfiguration()
        c.rect = CGRect(x: 0, y: 0, width: b.width, height: min(b.height, b.width * 1.1))
        c.snapshotWidth = 160
        Navegador.foto(web, c, liberada: dijoListo) { [weak self] img in
            guard let self, let img, Los4PantallaReglas.sitio(self.direccion) == sitio, self.fotografiable else { return }
            let orden = Los4PantallaReglas.sumarFoto(self.fotos.map(\.sitio), nueva: sitio)
            let todas = [FotoPagina(sitio: sitio, imagen: img)] + self.fotos.filter { $0.sitio != sitio }
            self.fotos = orden.compactMap { s in todas.first { $0.sitio == s } }
        }
    }

    /// «Borrar la sesión»: el almacén es uno para las tres pestañas, así que se olvidan los logins, cookies y caché de
    /// todas. Cada pestaña queda en blanco y sin página que recordar.
    func borrarSesion(_ fin: @escaping () -> Void) {
        SesionesAgentes.shared.terminarPrestamo()   // la pestaña de Juan no es de este almacén
        for t in SesionesAgentes.shared.pestanas.values where t !== self { t.navegar(URL(string: "about:blank")!, por: .juan) }
        navegar(URL(string: "about:blank")!, por: .juan)
        for r in SesionesReglas.Rol.allCases { UserDefaults.standard.removeObject(forKey: PestanaAgente.recuerdo(r)) }
        for t in SesionesAgentes.shared.pestanas.values { t.fotos = [] }   // las miniaturas se van con la sesión
        AlmacenAgentes.shared.borrar(fin)
    }
}

// MARK: - El almacén de las pestañas (login una vez)

/// El único almacén de sitio de las pestañas de agente (Juan, 13-dic-2026: «Que solo se tenga que hacer login una vez»).
/// · Uno para las tres (SesionesReglas.almacen): el login que hizo Juan en una sirve en las otras.
/// · Las cookies de sesión (sin fecha, como el login de Airbnb) WKWebView las tiene solo en memoria y se perdían al cerrar
///   la app: cuando cambian las cookies y al terminar cada carga, se vuelven a guardar con fecha (SesionGuardadaReglas).
///   Solo se recuerda dominio, ruta y nombre de las que se alargaron, nunca su valor.
final class AlmacenAgentes: NSObject, WKHTTPCookieStoreObserver {
    static let shared = AlmacenAgentes()
    let datos: WKWebsiteDataStore
    private var espera: DispatchWorkItem?
    private let llave = "alma.agentes.cookies.alargadas"

    private override init() {
        datos = WKWebsiteDataStore(forIdentifier: SesionesReglas.almacen)
        super.init()
        datos.httpCookieStore.add(self)
        unirViejos()
    }

    /// Una vez: los logins que quedaron en los almacenes viejos de cada rol (SesionesReglas.almacenesViejos) pasan al
    /// único, sin pisar lo que ya tiene; después esos almacenes se borran.
    private func unirViejos() {
        let hecho = "alma.agentes.almacen.unido"
        guard !UserDefaults.standard.bool(forKey: hecho) else { return }
        UserDefaults.standard.set(true, forKey: hecho)
        let cs = datos.httpCookieStore
        cs.getAllCookies { ya in
            var tiene = Set(ya.compactMap { $0.properties.map(SesionGuardadaReglas.clave) })
            for id in SesionesReglas.almacenesViejos {
                var viejo: WKWebsiteDataStore? = WKWebsiteDataStore(forIdentifier: id)
                viejo?.httpCookieStore.getAllCookies { cookies in
                    for c in cookies {
                        guard let p = c.properties, !tiene.contains(SesionGuardadaReglas.clave(p)) else { continue }
                        tiene.insert(SesionGuardadaReglas.clave(p))
                        cs.setCookie(c)
                    }
                    viejo = nil
                    DispatchQueue.main.async { WKWebsiteDataStore.remove(forIdentifier: id) { _ in } }
                }
            }
        }
    }

    func cookiesDidChange(in cookieStore: WKHTTPCookieStore) { pronto() }

    /// Junta los cambios de un segundo (un login pone varias cookies seguidas) y guarda una vez.
    private func pronto(_ s: TimeInterval = 1) {
        espera?.cancel()
        let w = DispatchWorkItem { [weak self] in self?.guardar() }
        espera = w
        DispatchQueue.main.asyncAfter(deadline: .now() + s, execute: w)
    }

    /// Vuelve a guardar con fecha las cookies de sesión y renueva las que ya alargó (SesionGuardadaReglas.durable).
    func guardar() {
        // Con Juan entrando no se vuelve a guardar ninguna: el sitio las cambia a cada paso y ponerle de vuelta una de hace un
        // instante podría tirarle la entrada. Se guardan al soltar la página.
        if SesionesAgentes.shared.juanEntra { pronto(5); return }
        let cs = datos.httpCookieStore
        cs.getAllCookies { [weak self] cookies in
            guard let self else { return }
            let ahora = Date()
            var alargadas = Set(UserDefaults.standard.stringArray(forKey: self.llave) ?? [])
            var presentes = Set<String>()
            for c in cookies {
                guard let p = c.properties else { continue }
                presentes.insert(SesionGuardadaReglas.clave(p))
                guard let n = SesionGuardadaReglas.durable(p, alargadas: alargadas, ahora: ahora), let nueva = HTTPCookie(properties: n) else { continue }
                alargadas.insert(SesionGuardadaReglas.clave(n))
                cs.setCookie(nueva)
            }
            UserDefaults.standard.set(Array(SesionGuardadaReglas.quedan(alargadas, presentes: presentes)), forKey: self.llave)
        }
    }

    /// «Borrar la sesión»: todo el almacén de las pestañas (logins, cookies, caché) y la lista de alargadas.
    func borrar(_ fin: @escaping () -> Void) {
        espera?.cancel()
        UserDefaults.standard.removeObject(forKey: llave)
        datos.removeData(ofTypes: WKWebsiteDataStore.allWebsiteDataTypes(), modifiedSince: .distantPast) { fin() }
    }
}

// MARK: - El garaje

/// Donde espera una pestaña viva que no se está mirando: en la ventana de la app, detrás de todo y sin toques. Así sigue
/// dibujándose (un WKWebView fuera de la ventana se queda quieto y su captura sale en blanco).
enum Garaje {
    private static weak var caja: UIView?
    static func vista() -> UIView? {
        if let c = caja, c.window != nil { return c }
        let ventanas = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap { $0.windows }
        guard let w = ventanas.first(where: { $0.isKeyWindow && $0.windowLevel == .normal }) ?? ventanas.first(where: { $0.windowLevel == .normal }) else { return nil }
        let c = UIView(frame: w.bounds)
        c.isUserInteractionEnabled = false
        c.accessibilityElementsHidden = true
        c.clipsToBounds = true
        c.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        w.insertSubview(c, at: 0)
        caja = c
        return c
    }
}

// MARK: - Bandeja del aparato

/// La carpeta de la app que comparten las cuatro pestañas (Application Support/BandejaAlma). Se vacía sola a las 24 h y con
/// «Vaciar bandeja». Al Hub solo va la lista (id, nombre, tamaño, de qué pestaña).
final class Bandeja {
    static let shared = Bandeja()
    struct Archivo: Codable, Equatable {
        var id: String
        var nombre: String
        var archivo: String
        var bytes: Int64
        var de: String
        var ts: Date
        var paraHub: [String: Any] { ["id": id, "nombre": nombre, "bytes": bytes, "de": de] }
    }
    private(set) var archivos: [Archivo] = []
    private var n = 0
    private let carpeta: URL
    private var indice: URL { carpeta.appendingPathComponent("bandeja.json") }
    static let vida: TimeInterval = 24 * 3600

    private init() {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first ?? FileManager.default.temporaryDirectory
        carpeta = base.appendingPathComponent("BandejaAlma", isDirectory: true)
        try? FileManager.default.createDirectory(at: carpeta, withIntermediateDirectories: true)
        if let d = try? Data(contentsOf: indice), let l = try? JSONDecoder().decode([Archivo].self, from: d) { archivos = l }
        n = archivos.count
        limpiarViejos()
    }

    /// Dónde cae una descarga nueva (sin pisar otra con el mismo nombre).
    func destino(_ nombre: String) -> URL {
        n += 1
        return carpeta.appendingPathComponent("\(Int(Date().timeIntervalSince1970))-\(n)-" + nombre)
    }
    func anotar(_ u: URL, nombre: String, de: SesionesReglas.Rol) -> Archivo? {
        guard let at = try? FileManager.default.attributesOfItem(atPath: u.path), let b = (at[.size] as? NSNumber)?.int64Value else { return nil }
        var id = SesionesReglas.idArchivo(n: n, nombre: nombre)
        while archivos.contains(where: { $0.id == id }) { n += 1; id = SesionesReglas.idArchivo(n: n, nombre: nombre) }
        let a = Archivo(id: id, nombre: nombre, archivo: u.lastPathComponent, bytes: b, de: de.rawValue, ts: Date())
        archivos.append(a); guardar()
        NotificationCenter.default.post(name: Bandeja.cambio, object: nil)
        return a
    }
    func archivo(_ id: String) -> Archivo? { archivos.first { $0.id == id } }
    func ruta(_ a: Archivo) -> URL { carpeta.appendingPathComponent(a.archivo) }
    func lista(filtro: String = "") -> [Archivo] {
        let f = filtro.lowercased().trimmingCharacters(in: .whitespaces)
        return f.isEmpty ? archivos : archivos.filter { $0.nombre.lowercased().contains(f) || $0.de == f }
    }
    func vaciar() {
        for a in archivos { try? FileManager.default.removeItem(at: ruta(a)) }
        archivos = []; guardar()
        NotificationCenter.default.post(name: Bandeja.cambio, object: nil)
    }
    private func limpiarViejos() {
        let viejos = archivos.filter { Date().timeIntervalSince($0.ts) > Bandeja.vida }
        guard !viejos.isEmpty else { return }
        for a in viejos { try? FileManager.default.removeItem(at: ruta(a)) }
        archivos.removeAll { Date().timeIntervalSince($0.ts) > Bandeja.vida }
        guardar()
    }
    private func guardar() { if let d = try? JSONEncoder().encode(archivos) { try? d.write(to: indice, options: .atomic) } }
    static let cambio = Notification.Name("alma.bandeja.cambio")
}

// MARK: - El latido y los pasos

/// Las cuatro pestañas y su conexión con el Hub: late (cada 3 s con Los 4 trabajando, cada 20 s sin ellos, solo con la app
/// abierta), recoge los pasos de su turno, los corre y devuelve el resultado. El Hub decide qué aparato trabaja (el iPad si
/// está abierto; si no, el iPhone) y solo cambia en un paso seguro.
/// El latido no depende de los pasos (13-dic-2026): late aunque un paso siga corriendo, aunque Juan esté deslizando algo y
/// con un aviso del sistema encima (SesionesReglas.late). Y todo paso entregado recibe respuesta: si la pestaña sigue
/// ocupada se dice en el acto; si la pantalla se traba, la app sale de la pantalla o se cierra a medio paso, contesta el
/// vigía (VigiaPasos) con el motivo.
final class SesionesAgentes: ObservableObject {
    static let shared = SesionesAgentes()
    /// Lo que el Hub cuenta de los cuatro (sesVista_): estado, historial de 5, pausa, permiso pedido, turno.
    @Published private(set) var vista: [String: Any] = [:] { didSet { ponerPedidos(); PasosPedido.shared.vista(vista) } }
    @Published private(set) var tuyo = false
    @Published private(set) var conectado = false
    /// Cómo va la conexión con el Hub (SesionesReglas.conexion): un latido lento no es «Sin conexión».
    @Published private(set) var conexion: SesionesReglas.Conexion = .bien
    /// Lo que contestó el Hub cuando dijo que no (p. ej. no es el administrador principal).
    @Published private(set) var errorHub: String?
    private var fallos = 0
    private(set) var pestanas: [SesionesReglas.Rol: PestanaAgente] = [:]
    private var reloj: Timer?
    private var cada: TimeInterval = SesionesReglas.latidoQuieto
    private var latiendo = false
    private let aparato = SesionesReglas.aparato(esPad: UIDevice.current.userInterfaceIdiom == .pad)
    /// El paso que corre cada pestaña (su id del Hub) y el vigía que los cuida desde otro hilo.
    private var enCurso: [SesionesReglas.Rol: String] = [:]
    /// Pasos que esperan en la app a que se sepa qué es la recién prestada (su id del Hub).
    private var esperando: Set<String> = []
    private let vigia = VigiaPasos()

    /// La pestaña de un rol (se crea al primer uso; el Coordinador no tiene).
    func pestana(_ rol: SesionesReglas.Rol) -> PestanaAgente? {
        guard !rol.pasos.isEmpty else { return nil }
        if let p = pestanas[rol] { return p }
        let p = PestanaAgente(rol: rol); pestanas[rol] = p
        return p
    }

    /// Desde el arranque de la app (AlmaApp): late mientras la app está abierta; al fondo, para.
    func arrancar() {
        DispatchQueue.main.async {
            let nc = NotificationCenter.default
            nc.addObserver(forName: UIApplication.willResignActiveNotification, object: nil, queue: .main) { [weak self] _ in self?.pestanas.values.forEach { $0.cubrir(true) } }
            nc.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in self?.pestanas.values.forEach { $0.cubrir(false) } }
            nc.addObserver(forName: UIScreen.capturedDidChangeNotification, object: nil, queue: .main) { [weak self] _ in self?.pestanas.values.forEach { $0.tapar() } }
            nc.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
                self?.pestanas.values.forEach { $0.volvioLaApp() }
                self?.vigia.enPantalla(true); self?.programar(0.5)
            }
            nc.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main) { [weak self] _ in
                self?.reloj?.invalidate(); self?.reloj = nil
                self?.avisarFondo()
                self?.alFondo()
            }
            // El teclado de Juan en la página de una pestaña (EntrarReglas): solo si está abierto, nunca qué teclas.
            nc.addObserver(forName: UIResponder.keyboardDidShowNotification, object: nil, queue: .main) { [weak self] _ in self?.tecladoAbierto = true; self?.pestanas.values.forEach { $0.teclado(true) } }
            nc.addObserver(forName: UIResponder.keyboardWillHideNotification, object: nil, queue: .main) { [weak self] _ in self?.tecladoAbierto = false; self?.pestanas.values.forEach { $0.teclado(false) } }
            self.vigia.arrancar(aparato: self.aparato.rawValue, enPantalla: UIApplication.shared.applicationState != .background)
            self.programar(2)
            // Un momento después (el registro de la voz ya está listo): lo que quedó a medias si la app se cerró.
            DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in self?.cerradaAntes() }
            TeToca.shared.arrancar()   // «Te toca a ti»: la ventanita sobre cualquier pantalla (TeToca.swift)
            IslaActividades.shared.arrancar()   // Actividades en vivo: Los 4 y la llamada en la isla con la app cerrada
        }
    }
    private func programar(_ s: TimeInterval) {
        reloj?.invalidate()
        let t = Timer(timeInterval: s, repeats: false) { [weak self] _ in self?.latir() }
        RunLoop.main.add(t, forMode: .common)   // también mientras Juan arrastra o desliza algo en la pantalla
        reloj = t
    }

    /// La app en la pantalla, con algo del sistema encima o en segundo plano (para SesionesReglas.late).
    private var vida: SesionesReglas.Vida {
        switch UIApplication.shared.applicationState {
        case .active: return .activa
        case .inactive: return .inactiva
        default: return .fondo
        }
    }

    private var seguro: Bool {
        let l = pestanas.values
        return SesionesReglas.pasoSeguro(enfocado: l.contains { $0.enfocado }, pausa: l.contains { $0.privada != nil },
                                         corriendo: l.contains { $0.corriendo }, lista: !l.contains { $0.cargando })
    }

    private func latir() {
        // Solo con la app activa: si no, los marcos no pueden repetir y su silencio no dice que se fueron (volvioLaApp los renueva).
        if vida == .activa { pestanas.values.forEach { $0.cuidarMarcos() } }
        cuidarJuan()
        guard SesionesReglas.late(vida), !latiendo else { programar(cada); return }
        latiendo = true
        hub(SesionesReglas.latido(aparato: aparato.rawValue, version: SesionesAgentes.version, seguro: seguro, bandeja: Bandeja.shared.archivos.count,
                                  vida: vida, tarjeta: TarjetaTelefono.shared.sirve)) { [weak self] j in
            guard let self else { return }
            self.latiendo = false
            let negado = (j?["ok"] as? Bool) == false
            self.fallos = j == nil ? self.fallos + 1 : 0
            self.conexion = SesionesReglas.conexion(fallos: self.fallos)
            self.errorHub = negado ? (j?["error"] as? String ?? "El Hub dijo que no.") : nil
            self.conectado = (j?["ok"] as? Bool) == true
            self.cada = SesionesReglas.cada((j?["cada"] as? NSNumber)?.doubleValue)
            if let v = j?["vista"] as? [String: Any] { self.vista = v; self.cuidarPrestamo(); self.cuidarDetenidos(); self.arrancarSiToca() }
            self.tuyo = (j?["tuyo"] as? Bool) == true
            for p in (j?["pasos"] as? [[String: Any]]) ?? [] { self.correr(p) }
            self.pantalla(SesionesReglas.despierta(tuyo: self.tuyo, activos: (j?["activos"] as? Bool) == true,
                                                   corriendo: self.pestanas.values.contains { $0.corriendo }, cada: self.cada))
            // Tras un fallo, pronto (3 s, 8 s) y después 20 s; si el Hub dice que no (no es el principal), cada 5 min.
            self.programar(SesionesReglas.reintento(fallos: self.fallos, negado: negado, cada: self.cada))
        }
    }

    /// La pantalla despierta mientras los 4 trabajan aquí (SesionesReglas.despierta). Solo suelta lo que ella misma tomó:
    /// la Conferencia, la Macro y la Guía de camino llevan la suya.
    private(set) var desperte = false
    private func pantalla(_ on: Bool) {
        DispatchQueue.main.async {
            guard on != self.desperte else { return }
            self.desperte = on
            UIApplication.shared.isIdleTimerDisabled = on
        }
    }

    /// La última respuesta de cada pestaña, solo en memoria, por si el Hub vuelve a entregar ese paso.
    private var hecho: [SesionesReglas.Rol: (clave: String, r: [String: Any])] = [:]
    /// Un paso que entrega el Hub: siempre recibe respuesta (SesionesReglas.entrega). El mismo paso entregado otra vez
    /// mientras corre se deja seguir; otro paso con la pestaña ocupada se contesta en el acto.
    private func correr(_ p: [String: Any]) {
        guard let id = p["id"] as? String, let rol = SesionesReglas.Rol(rawValue: p["rol"] as? String ?? ""), let tab = pestana(rol) else { return }
        var accion = p["accion"] as? String ?? "", datos = p["datos"] as? [String: Any] ?? [:]
        // La app al fondo no lo intenta: vuelve al Hub con no_disponible (SesionesReglas.alFrente).
        // Una tarjeta que no se intentó lo dice (no_escrito): el Hub devuelve la autorización que gastó al entregarla.
        let sinTocar: [String: Any] = accion == "tarjeta" ? TarjetaReglas.seguro(datos) : [:]
        if !tab.corriendo, !SesionesReglas.alFrente(vida) { resultado(SesionesReglas.noDisponible.merging(sinTocar) { a, _ in a }, id: id); return }
        switch SesionesReglas.entrega(id: id, enCurso: tab.corriendo ? (enCurso[rol] ?? "") : nil) {
        case .repetida: return
        case .ocupada:
            resultado((["ok": false, "error": "La pestaña todavía corre el paso anterior. Espera unos segundos y vuelve a intentar."] as [String: Any]).merging(sinTocar) { a, _ in a }, id: id)
            return
        case .correr: break
        }
        // Juan volvió a una página de antes (Pasos del pedido): el paso vuelve al Hub sin correr y espera a «Seguir».
        if rol == .navegador, PasosPedido.shared.enPausa { resultado(EntrarReglas.usaJuan.merging(sinTocar) { a, _ in a }, id: id); return }
        // El Hub lo entregó otra vez porque la respuesta se perdió: ya está hecho, va la misma (EntrarReglas.contestaIgual).
        let clave = id + "|" + (p["permiso"] as? String ?? "")
        if let h = hecho[rol], h.clave == clave { resultado(h.r, id: id); return }
        // Recién prestada: el paso espera aquí y después pasa otra vez por todo lo de arriba y por noCorre.
        if let falta = tab.faltaPrestada(accion) {
            guard esperando.insert(id).inserted else { return }   // el Hub lo repitió: ya está esperando
            DispatchQueue.main.asyncAfter(deadline: .now() + falta) { [weak self] in
                guard let self, self.esperando.remove(id) != nil else { return }   // la app salió: ya se contestó (alFondo)
                guard EntrarReglas.siguePrestada(tab.prestada, prestamo: self.prestamo?.pedido, pedido: p["pedido"] as? String) else { self.resultado(SesionesReglas.noDisponible, id: id); return }
                self.correr(p)
            }
            return
        }
        // La página es de Juan ahora (escribe, entra o la acaba de tocar): el paso no la mueve (EntrarReglas.respuesta).
        if accion == "tarjeta", let no = tab.noCorre(accion) { resultado(no.merging(sinTocar) { a, _ in a }, id: id); return }   // y no se escribió
        if let no = tab.noCorre(accion, url: ManosAlma.texto(datos["url"])) { resultado(no, id: id); return }
        datos["permiso"] = p["permiso"]; datos["permiso_de"] = p["permiso_de"]; datos["paso"] = id   // cuál sí de Juan es y a qué pregunta (PermisoReglas)
        if rol == .navegador, let x = prestamo {
            if PrestamoReglas.autoriza(vista, pedido: p["pedido"] as? String, x, ahora: Date()) {
                let destino = accion == "abrir" ? Direcciones.completa(ManosAlma.texto(datos["url"])) : nil
                switch PrestamoReglas.paso(accion, destino: destino, actual: tab.web.url?.absoluteString ?? "", atras: tab.web.backForwardList.backItem?.url, x) {
                case .hacer: break
                case .yaEstas: accion = "leer"; datos = [:]
                case .toca(let u, let que):   // una dirección que hace algo con solo abrirla: la abre Juan
                    miraAntes[rol] = PrestamoReglas.fraseMira
                    PasosPedido.shared.corre(pedido: x.pedido, dice: Los4MapaReglas.agente(vista, rol.rawValue)?["paso"] as? String ?? "", accion: accion)
                    tab.dejar(u, que) { [weak self] r in
                        PasosPedido.shared.corrio(pedido: x.pedido, ok: false, tocaPrivada: r["te_toca"] != nil, tab: tab)
                        self?.resultado(r, id: id)
                    }; return
                case .no(let porque): resultado((["ok": false, "error": porque] as [String: Any]).merging(sinTocar) { a, _ in a }, id: id); return
                }
            } else { terminarPrestamo() }   // el paso no dice que es de este pedido: va en la pestaña del agente
        }
        var mira = false
        if let frase = miraAntes[rol] {
            let t = PrestamoReglas.trasPrestamo(accion)
            guard t.corre else { resultado((["ok": false, "error": frase] as [String: Any]).merging(sinTocar) { a, _ in a }, id: id); return }
            mira = t.mira
        }
        enCurso[rol] = id
        let miraEn = tab.web, pedido = p["pedido"] as? String
        PasosPedido.shared.corre(pedido: pedido, dice: Los4MapaReglas.agente(vista, rol.rawValue)?["paso"] as? String ?? "", accion: accion)
        vigia.abrir(id: id, paso: SesionesReglas.pasoCorto(accion, datos: datos))
        let riesgo = SesionesReglas.riesgoSalida(p["nota"] as? String)
        if riesgo { proteger(id) }
        tab.correr(accion: accion, datos: datos, riesgoSalida: riesgo) { [weak self] r in
            guard let self else { return }
            if self.enCurso[rol] == id { self.enCurso[rol] = nil }
            if mira, tab.web === miraEn, PrestamoReglas.yaMiro(r), !tab.sinMirar { self.miraAntes[rol] = nil }
            if tab.toca != nil { self.miraAntes[rol] = PrestamoReglas.fraseMira }
            if rol == .navegador { PasosPedido.shared.corrio(pedido: pedido, ok: (r["ok"] as? Bool) == true, tocaPrivada: r["te_toca"] != nil, tab: tab) }
            self.hecho[rol] = EntrarReglas.contestaIgual(accion) && !tab.prestada ? (clave, r) : nil
            var enviado = false
            defer { if !enviado { self.soltar(id) } }   // el tiempo pedido a iOS (sitio con riesgo de salida) nunca queda tomado
            guard self.vigia.cerrar(id) else { return }   // ya lo contestó el vigía (la pantalla se trabó o la app salió)
            enviado = true
            self.resultado(r, id: id) { [weak self] in self?.soltar(id) }   // se suelta con el resultado ya en el Hub
        }
    }

    /// El resultado de un paso, al Hub. Si el Hub no contesta (la red se fue un momento) se intenta dos veces más: sin
    /// esto el Hub esperaba 90 s y volvía a entregar un paso que ya estaba hecho.
    private func resultado(_ r: [String: Any], id: String, intento: Int = 0, listo: (() -> Void)? = nil) {
        var b = r; b["op"] = "resultado"; b["id"] = id; b["aparato"] = aparato.rawValue
        hub(b) { [weak self] j in
            guard let self else { listo?(); return }
            if j == nil, intento < 2 {
                DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in
                    guard let self else { listo?(); return }
                    self.resultado(r, id: id, intento: intento + 1, listo: listo)
                }
                return
            }
            listo?()
            self.programar(0.3)
            self.turnoYa(j)
        }
    }

    /// Los pasos a un sitio con riesgo de salida que corren con tiempo pedido a iOS (id → tarea). Solo en el hilo de la
    /// pantalla. Si iOS ya no da más tiempo, el vigía contesta ese paso como «la app salió» y se suelta.
    private var protegidos: [String: UIBackgroundTaskIdentifier] = [:]
    private func proteger(_ id: String) {
        let t = UIApplication.shared.beginBackgroundTask(withName: "alma.sesiones.riesgo") { [weak self] in
            self?.vigia.contestar({ SesionesReglas.fraseSalio($0) }, solo: [id], fin: nil)
            self?.soltar(id)
        }
        if t != .invalid { protegidos[id] = t }
    }
    private func soltar(_ id: String) {
        if let t = protegidos.removeValue(forKey: id) { UIApplication.shared.endBackgroundTask(t) }
    }

    /// Al irse al fondo, un último latido con «al_fondo» (Hub sesLatidoApp_): el Hub deja de darle partes nuevas y pasa su
    /// «abrir» al otro aparato sin esperar 2 min. Con el tiempo que iOS da antes de congelar la app.
    private func avisarFondo() {
        let app = UIApplication.shared
        var tarea = UIBackgroundTaskIdentifier.invalid
        tarea = app.beginBackgroundTask(withName: "alma.sesiones.fondo") { app.endBackgroundTask(tarea); tarea = .invalid }
        let b: [String: Any] = ["op": "latido", "aparato": aparato.rawValue, "version": SesionesAgentes.version, "estado": SesionesReglas.estado(.fondo)]
        hub(b) { _ in if tarea != .invalid { app.endBackgroundTask(tarea); tarea = .invalid } }
    }

    /// La app salió de la pantalla con un paso a medias (la página abrió otra app, o alguien cambió de app): iOS detiene
    /// las pestañas, así que el vigía contesta ya, en el momento que iOS da antes de congelar la app. Menos los pasos
    /// protegidos (sitio con riesgo de salida): esos siguen con su tiempo pedido a iOS y contestan solos.
    private func alFondo() {
        vigia.enPantalla(false)
        turno.cortar()
        // Lo que esperaba en la app vuelve al Hub ya: al volver sería un paso viejo.
        for id in esperando { resultado(SesionesReglas.noDisponible, id: id) }
        esperando = []
        let app = UIApplication.shared
        var tarea = UIBackgroundTaskIdentifier.invalid
        tarea = app.beginBackgroundTask(withName: "alma.sesiones.paso") { app.endBackgroundTask(tarea); tarea = .invalid }
        vigia.contestar({ SesionesReglas.fraseSalio($0) }, excepto: Set(protegidos.keys)) {
            DispatchQueue.main.async { if tarea != .invalid { app.endBackgroundTask(tarea); tarea = .invalid } }
        }
    }

    /// Al abrir: si la vez anterior la app se cerró con un paso a medias, se le dice al Hub y queda en el registro de la
    /// voz con el paso (FalloApp trae al mismo registro el informe de iOS con el porqué del cierre).
    private func cerradaAntes() {
        let viejos = vigia.deAntes()
        guard !viejos.isEmpty else { return }
        for v in viejos {
            VozNativa.shared.anotar("Los 4: la app se cerró a medio paso («" + v.paso + "»)")
            resultado(["ok": false, "error": SesionesReglas.fraseCerrada(v.paso)], id: v.id)
        }
        VozNativa.shared.mandarPasosYa()
    }

    /// «Listo» en «Te toca a ti»: la pestaña vuelve a leer y el agente despierta.
    func listo(_ rol: SesionesReglas.Rol) {
        aMano.remove(rol)   // su «Listo» también suelta la que navegaba a mano
        pestanas[rol]?.listo()
        pestanas[rol]?.siEntro(dijo: true)   // ya está fuera de la entrada: a la página del encargo, sin esperar
        cuidarJuan()
        if rol == .navegador { PasosPedido.shared.listo() }
        hub(["op": "listo", "rol": rol.rawValue]) { [weak self] j in
            if let v = j?["vista"] as? [String: Any] { self?.vista = v }
            self?.turnoYa(j)
        }
    }
    // MARK: - Ya entró, y lo que le piden con su nombre

    /// «Listo, ya entraste. Te llevo»: a la vista en la página de «Te toca a ti» hasta que le pidan algo, o un rato.
    @Published private(set) var llevando: [SesionesReglas.Rol: String] = [:]
    private var llevandoDesde: [SesionesReglas.Rol: Date] = [:]
    func llevo(_ rol: SesionesReglas.Rol) {
        let desde = Date()
        llevando[rol] = EntrarReglas.fraseLlevo; llevandoDesde[rol] = desde
        if UIAccessibility.isVoiceOverRunning { UIAccessibility.post(notification: .announcement, argument: EntrarReglas.fraseLlevo) }
        DispatchQueue.main.asyncAfter(deadline: .now() + EntrarReglas.llevoDura) { [weak self] in if self?.llevandoDesde[rol] == desde { self?.llegaron(rol) } }
    }
    func llegaron(_ rol: SesionesReglas.Rol) { if llevando[rol] != nil { llevando[rol] = nil; llevandoDesde[rol] = nil } }
    private func pausa(_ rol: SesionesReglas.Rol) -> [String: Any]? {
        (((vista["agentes"] as? [[String: Any]]) ?? []).first { ($0["rol"] as? String) == rol.rawValue })?["pausa"] as? [String: Any]
    }
    /// Entró en su pestaña prestada: es su «Listo», solo si lo que se esperaba era justo eso.
    func entro(_ rol: SesionesReglas.Rol) {
        guard ["clave", "codigo", "captcha"].contains(pausa(rol)?["motivo"] as? String ?? "") else { return }
        hub(["op": "listo", "rol": rol.rawValue]) { [weak self] j in
            if let v = j?["vista"] as? [String: Any] { self?.vista = v }
            self?.refrescar()
        }
    }
    /// Lo que un agente le pide a Juan, específico (Hub pideClaro_): qué hacer, su nombre en la página y dónde está, cómo es y qué no tocar.
    func pedido(_ rol: SesionesReglas.Rol) -> (que: String, nombre: String, detalle: String)? {
        guard let p = pausa(rol), (p["motivo"] as? String) == "boton", let n = p["nombre"] as? String, !n.isEmpty, let q = p["que"] as? String, !q.isEmpty else { return nil }
        return (q, n, p["detalle"] as? String ?? "")
    }
    private var puestos: [SesionesReglas.Rol: String] = [:]
    /// Cada pedido se pone en su pestaña una vez, y se quita cuando el Hub ya no lo tiene.
    private func ponerPedidos() {
        for (rol, tab) in pestanas {
            let p = pausa(rol), x = pedido(rol)
            let desde: Int64 = (p?["desde"] as? NSNumber)?.int64Value ?? 0
            let clave: String? = x.map { "\($0.que)|\($0.nombre)|\(desde)" }
            if let m = p?["motivo"] as? String, !["clave", "codigo", "captcha"].contains(m) { llegaron(rol) }
            guard puestos[rol] != clave else { continue }
            puestos[rol] = clave
            tab.pide(x?.que, nombre: x?.nombre ?? "")
        }
    }

    /// «Reiniciar» en la tarjeta del agente (Hub Decisión 083): guarda lo que tenía, su pestaña va a la Base y su carril
    /// queda libre para lo siguiente. fin: el motivo si el Hub dijo que no, o nil.
    func reiniciar(_ rol: SesionesReglas.Rol, _ fin: @escaping (String?) -> Void = { _ in }) {
        hub(["op": "reiniciar", "rol": rol.rawValue]) { [weak self] j in
            if let v = j?["vista"] as? [String: Any] { self?.vista = v }
            self?.refrescar()
            fin((j?["ok"] as? Bool) == true ? nil : ((j?["error"] as? String) ?? "Sin conexión con el Hub: prueba otra vez."))
        }
    }
    /// «Seguir» o «Darla por hecha» desde la Base (la pestaña del agente).
    func base(_ rol: SesionesReglas.Rol, _ a: SesionesReglas.AccionBase) {
        hub(["op": "base", "rol": rol.rawValue, "que": a.que.rawValue, "pedido": a.pedido, "parte": a.parte]) { [weak self] j in
            if let v = j?["vista"] as? [String: Any] { self?.vista = v }
            self?.refrescar()
        }
    }
    /// El sí o el no de Juan a lo que pidió un agente (un borrado de fotos): el Hub pone el permiso, nunca el agente.
    func permiso(_ rol: SesionesReglas.Rol, si: Bool) {
        pestanas[rol]?.soltarDeJuan()
        let a = ((vista["agentes"] as? [[String: Any]]) ?? []).first { ($0["rol"] as? String) == rol.rawValue }
        let de = (a?["pide"] as? [String: Any])?["id"] as? String ?? ""   // la pregunta que Juan tiene delante: si cambió, el Hub no lo toma
        hub(["op": "permiso", "rol": rol.rawValue, "si": si, "de": de]) { [weak self] j in
            if let v = j?["vista"] as? [String: Any] { self?.vista = v }
            self?.turnoYa(j)
        }
    }
    /// El sí o el no de Juan a «Aprobar compra» (Hub op compra, Decisión 071): el Hub autoriza esa compra, nunca la app.
    /// fin: el motivo si el Hub dijo que no (pasa el máximo mensual, sin configurar), o nil.
    func compra(_ rol: SesionesReglas.Rol, si: Bool, _ fin: @escaping (String?) -> Void) {
        hub(["op": "compra", "rol": rol.rawValue, "si": si]) { [weak self] j in
            self?.turnoYa(j)
            if (j?["ok"] as? Bool) == true { self?.pestanas[rol]?.soltarDeJuan(); self?.refrescar(); fin(nil) } else { fin((j?["error"] as? String) ?? "Sin conexión con el Hub: prueba otra vez.") }
        }
    }
    func refrescar() { programar(0.1) }

    /// Navegar a mano (Hub glosario): Juan toma la pestaña (escribe en su barra) y el Hub no le da pasos a ese agente hasta
    /// que la suelta («Que siga») o pasan 8 min. Al soltarla va el sitio donde la dejó (nunca la dirección completa al
    /// estado del Hub: el Hub se queda solo con el sitio).
    @Published private(set) var aMano: Set<SesionesReglas.Rol> = []
    func mano(_ rol: SesionesReglas.Rol, _ si: Bool) {
        guard !rol.pasos.isEmpty else { return }
        if si { aMano.insert(rol) } else {
            aMano.remove(rol)
            avisos[rol, default: EntrarReglas.Mano()].suelta()
            pestanas[rol]?.soltarDeJuan()
        }
        cuidarJuan()
    }
    /// Juan entra en la página de una pestaña (EntrarReglas.avisa): se le dice al Hub por la misma vía de navegar a mano, para que
    /// no le entregue pasos ni venza la tarea; se le recuerda antes de cada minuto y se le avisa al soltarla.
    /// Es el único que manda «mano», también al navegar a mano: en orden, y al soltar se repite hasta que el Hub conteste.
    private var avisos: [SesionesReglas.Rol: EntrarReglas.Mano] = [:]
    private(set) var tecladoAbierto = false
    var juanEntra: Bool { pestanas.values.contains { $0.avisaHub } }
    func cuidarJuan() {
        for (rol, tab) in pestanas where !rol.pasos.isEmpty {
            let entra = tab.avisaHub
            let renueva = entra || (rol == .navegador && detenidos != nil)
            guard let si = avisos[rol, default: EntrarReglas.Mano()].sigue(quiere: entra || aMano.contains(rol), renueva: renueva, ahora: Date()) else { continue }
            let url = tab.paraSoltar
            hub(["op": "mano", "rol": rol.rawValue, "si": si, "url": si ? "" : Direcciones.limpia(url)]) { [weak self] j in
                guard let self else { return }
                self.avisos[rol]?.contesto(j != nil)
                guard let j else { return }   // sin red: se manda otra vez en el próximo latido
                if let v = j["vista"] as? [String: Any] { self.vista = v }
                if !si { self.refrescar() }
                self.cuidarJuan()   // lo que cambió mientras el Hub contestaba
            }
        }
    }
    /// Detener a Los 4 para volver a una página de antes, y soltarlos (Pasos del pedido): la misma puerta de navegar a mano. Al
    /// seguir, el agente primero lee la página que Juan dejó.
    private var detenidos: Date?
    var navegadorCorre: Bool { pestanas[.navegador]?.corriendo ?? false }
    func detener(_ si: Bool) {
        miraAntes[.navegador] = PrestamoReglas.fraseMira
        detenidos = si ? Date() : nil
        mano(.navegador, si)
    }
    /// Mientras Juan siga en esa página, cuidarJuan se lo recuerda al Hub.
    private func cuidarDetenidos() {
        if detenidos != nil, !aMano.contains(.navegador) { detenidos = nil; PasosPedido.shared.soltaron() }
    }
    /// La Corrección de Juan (Hub glosario): lo que le dice a un agente llega como instrucción suya al contexto del pedido.
    /// fin: si llegó y la frase para Juan (o el motivo del no).
    func corregir(_ rol: SesionesReglas.Rol, _ texto: String, _ fin: @escaping (_ ok: Bool, _ frase: String) -> Void) {
        hub(["op": "corregir", "rol": rol.rawValue, "texto": texto]) { [weak self] j in
            guard let j else { fin(false, "Sin conexión con el Hub: prueba otra vez."); return }
            let ok = (j["ok"] as? Bool) == true
            if let v = j["vista"] as? [String: Any] { self?.vista = v }
            fin(ok, ok ? ((j["que"] as? String) ?? "Se lo dije.") : ((j["error"] as? String) ?? "No se pudo."))
            if ok { self?.refrescar() }
        }
    }

    /// El arranque rápido (Hub Decisión 079; Juan, 17-dic-2026: «que si le hacemos un pedido se ponga a trabajar muy
    /// rápido»): si el Hub dice que hay un pedido sin primer turno (vista.mapa.arrancar), lo pide ya, una vez por minuto,
    /// en lugar de esperar al disparador (que llega cerca de un minuto tarde).
    private var arranco: Date?
    private func arrancarSiToca() {
        // Con un turno ya en camino no sale otro: la señal sigue en el latido siguiente.
        guard !turno.ocupado, Los4MapaReglas.arrancar(vista, ultimo: arranco, ahora: Date()) else { return }
        arranco = Date()
        seguirTurno(turno.llego(true, puede: puedeTurno))
    }

    /// El turno al momento (Hub Decisión 079): si la respuesta trae `turno: true`, se pide ya, aparte y sin esperarlo; el
    /// latido sigue y trae el paso siguiente. Cuándo pedir, repetir o cortar lo decide TurnoYa, igual para el arranque rápido.
    private var turno = TurnoYa()
    private var puedeTurno: Bool { SesionesReglas.late(vida) && Llave.leer("voz_sesion") != nil && Llave.leer("voz_token") != nil }
    private func turnoYa(_ j: [String: Any]?) { seguirTurno(turno.llego(TurnoYa.turno(j), puede: puedeTurno)) }
    private func seguirTurno(_ p: TurnoYa.Paso) {
        switch p {
        case .nada: return
        case .pedir(let v): pedirTurno(v)
        case .repetir(let s, let v):
            DispatchQueue.main.asyncAfter(deadline: .now() + s) { [weak self] in
                guard let self, self.turno.toca(vuelta: v, puede: self.puedeTurno) else { return }
                self.pedirTurno(v)
            }
        }
    }
    private func pedirTurno(_ v: Int) {
        hub(["action": "cuatro", "arrancar": 1]) { [weak self] j in
            guard let self else { return }
            // El turno terminó: lo que decidió ya está en el Hub y se recoge ahora, no en el latido que toque. En segundo
            // plano no se programa nada (el latido vuelve al abrir la app).
            if j != nil, SesionesReglas.late(self.vida) { self.programar(0.3) }
            self.seguirTurno(self.turno.contesto(vuelta: v, reintenta: TurnoYa.reintenta(j), puede: self.puedeTurno))
        }
    }

    /// La Tarjeta de ayuda de Los 4 en el navegador (Los4AyudaReglas.pedido): el toque de Juan en su app es su canal.
    /// Devuelve la frase para Juan o el error.
    /// `en`: la pestaña de Juan desde donde lo pidió; si se puede, el Navegador trabaja ahí mismo (PrestamoReglas).
    func pedirDesdePagina(_ pagina: [String: Any], en web: WKWebView? = nil, destino: String = "", _ fin: @escaping (_ ok: Bool, _ frase: String) -> Void) {
        let quietos = puedePrestar, sitio = SesionesReglas.sitio(web?.url?.absoluteString ?? "")
        hub(["action": "cuatro", "pagina": pagina]) { [weak self] j in
            let h = j?["hecho"] as? [String: Any]
            guard let h else { fin(false, "Sin conexión con el Hub: prueba otra vez."); return }
            let ok = (h["ok"] as? Bool) == true
            if let web, let x = PrestamoReglas.presta(hecho: h, quietos: quietos, sitio: sitio, ahora: Date()) {
                self?.prestar(web, x)
                if self?.prestamo == x { PasosPedido.shared.empieza(x, en: web, pagina: pagina, destino: destino.isEmpty ? pagina["que"] as? String ?? "Tu pedido" : destino) }
            }
            fin(ok, ok ? ((h["que"] as? String) ?? "Los 4 ya lo tienen.") : ((h["error"] as? String) ?? "No se pudo."))
            if ok { self?.refrescar() }
        }
    }

    // MARK: La pestaña prestada (PrestamoReglas)

    private(set) var prestamo: PrestamoReglas.Prestamo?
    /// Con Los 4 quietos, el pedido que sigue puede hacerse en la pestaña desde donde se pide.
    var puedePrestar: Bool {
        prestamo == nil && Los4ToqueReglas.destino(vista, teToca: TeToca.shared.aviso != nil) == .pregunta
    }
    func esPrestada(_ w: WKWebView) -> Bool { pestanas[.navegador].map { $0.prestada && $0.web === w } ?? false }
    /// La pestaña prestada está delante de Juan y tiene un botón que le toca a él.
    var tocaDelante: Bool { ManosAlma.shared.nav.map { !$0.enInicio && $0.tocaTuya != nil && esPrestada($0.web) } ?? false }
    private func prestar(_ w: WKWebView, _ x: PrestamoReglas.Prestamo) {
        // Mientras el Hub contestaba pudo cerrarse, cambiar de sitio o pedir una contraseña.
        guard prestamo == nil, let nav = ManosAlma.shared.nav, nav.sePresta(w), PrestamoReglas.enSitio(w.url?.absoluteString ?? "", x.sitio),
              let tab = pestana(.navegador), !tab.corriendo else { return }
        tab.prestar(w, sitio: x.sitio)
        prestamo = tab.prestada ? x : nil
        if prestamo != nil { miraAntes[.navegador] = PrestamoReglas.fraseMira }
    }
    /// Los números que tiene el agente ya no valen: empezó o terminó un préstamo, o Juan tocó algo en la página. Antes de actuar, mira
    /// (PrestamoReglas.trasPrestamo). El valor es lo que se le contesta mientras tanto.
    private var miraAntes: [SesionesReglas.Rol: String] = [:]
    func terminarPrestamo() { if prestamo != nil { miraAntes[.navegador] = PrestamoReglas.fraseTermino }; prestamo = nil; pestanas[.navegador]?.devolver() }
    private func cuidarPrestamo() {
        guard let x = prestamo else { return }
        if let y = PrestamoReglas.sigue(vista, x, ahora: Date()) { prestamo = y } else { terminarPrestamo() }
    }

    /// Las Tareas anteriores de Los 4 (la Pregunta de Los 4): lo que el Hub guarda de sus pedidos (cuatrotareas.js), solo lectura.
    func tareasAnteriores(_ fin: @escaping (_ tareas: [Los4ToqueReglas.Tarea]?) -> Void) {
        hub(["action": "cuatro", "tareas": 1]) { j in
            guard let j else { fin(nil); return }
            fin(Los4ToqueReglas.tareas(j["tareas"] as? [[String: Any]]))
        }
    }

    // MARK: Find by ALMA: el plan del trámite, cancelar una tarea y parar (Hub cuatro.js, tramiteplan.js)

    /// El Plan del trámite (TramitePlanReglas): el Hub busca la página oficial y enumera los pasos. Tarda más que lo demás
    /// (una llamada con hasta 2 búsquedas web): espera hasta 60 s. fin: el plan, o la frase de lo que pasó.
    func planTramite(_ que: String, _ fin: @escaping (_ plan: TramitePlanReglas.Plan?, _ frase: String) -> Void) {
        hub(["action": "cuatro", "plan_tramite": que], espera: 60) { j in
            guard let h = j?["hecho"] as? [String: Any] else { fin(nil, "Sin conexión con el Hub: prueba otra vez."); return }
            if (h["ok"] as? Bool) == true, let p = TramitePlanReglas.leer(h["plan"] as? [String: Any]) { fin(p, ""); return }
            fin(nil, (h["error"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? "No pude calcular los pasos ahora.")
        }
    }

    /// Cancelar una sola tarea (Tareas anteriores): el Hub la cierra como «cancelada»; las demás siguen.
    func cancelarTarea(_ id: String, _ fin: @escaping (_ ok: Bool, _ frase: String) -> Void) {
        hub(["action": "cuatro", "cancelar_pedido": id]) { [weak self] j in
            guard let h = j?["hecho"] as? [String: Any] else { fin(false, "Sin conexión con el Hub: prueba otra vez."); return }
            let ok = (h["ok"] as? Bool) == true
            fin(ok, ok ? ((h["que"] as? String) ?? "Cancelé la tarea.") : ((h["error"] as? String) ?? "No se pudo."))
            if ok { self?.refrescar() }
        }
    }

    /// «Parar» a Los 4 (arriba en sus pestañas): apagar a todos; guardan dónde quedaron y se sigue desde la Base.
    func parar(_ fin: @escaping (_ ok: Bool, _ frase: String) -> Void) {
        hub(["action": "cuatro", "apagar": true]) { [weak self] j in
            guard let h = j?["hecho"] as? [String: Any] else { fin(false, "Sin conexión con el Hub: prueba otra vez."); return }
            let ok = (h["ok"] as? Bool) == true
            fin(ok, ok ? "Los 4 pararon. Puedes seguir desde la Base." : ((h["error"] as? String) ?? "No se pudo."))
            if ok { self?.terminarPrestamo() }
            self?.refrescar()
        }
    }

    /// Los montos de la Tarjeta de Alma (TarjetaMontos.swift): los lee o, con `guardar`, los cambia; el Hub los valida (tjaAjustes_).
    func tarjetaMontos(guardar: TarjetaTelefonoReglas.Montos? = nil, _ fin: @escaping (_ m: TarjetaTelefonoReglas.Montos?, _ error: String?) -> Void) {
        var t: [String: Any] = ["ver": 1]
        if let g = guardar { t["guardar"] = ["dia": g.dia, "mes": g.mes] }
        hub(["action": "cuatro", "tarjeta": t]) { j in
            let r = j?["tarjeta"] as? [String: Any]
            let e = ((r?["error"] ?? j?["error"]) as? String) ?? ""
            fin(TarjetaTelefonoReglas.montos(r), e.isEmpty ? nil : e)
        }
    }

    /// La versión con su número de compilación («1.4 (812)»): así se ve si el iPad y el iPhone llevan la misma.
    static var version: String {
        let v = Bundle.main.infoDictionary
        return SesionesReglas.version(v?["CFBundleShortVersionString"] as? String, compilacion: v?["CFBundleVersion"] as? String)
    }

    /// espera: lo más que se espera al Hub (15 s; el Plan del trámite, más).
    private func hub(_ cuerpo: [String: Any], espera: TimeInterval = 15, _ fin: @escaping ([String: Any]?) -> Void) {
        guard let url = Llave.leer("voz_url"), let token = Llave.leer("voz_token"), let sesion = Llave.leer("voz_sesion"), let u = URL(string: url) else {
            DispatchQueue.main.async { fin(nil) }; return
        }
        vigia.llaves(url: u, token: token, sesion: sesion)
        // Una lectura (las Tareas anteriores) se pide otra vez si Google no la corrió; lo demás sale una vez (HubReintentoReglas).
        HubReintento.pedir(SesionesAgentes.peticion(u, token: token, sesion: sesion, cuerpo: cuerpo, espera: espera)) { data, _, _ in
            let j = data.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
            DispatchQueue.main.async { fin(j) }
        }
    }

    /// La petición al Hub: la misma para el latido, los resultados y lo que contesta el vigía.
    /// espera: lo más que se espera al Hub (15 s; el Plan del trámite, más).
    static func peticion(_ u: URL, token: String, sesion: String, cuerpo: [String: Any], espera: TimeInterval = 15) -> URLRequest {
        // «cuatro» solo para el arranque rápido, la Tarjeta de ayuda, la Pregunta de Los 4, sus Tareas anteriores y Find by ALMA
        // (el plan del trámite, cancelar una tarea, parar); todo lo demás es «sesiones».
        var b = cuerpo; b["hub"] = 1; b["action"] = (cuerpo["action"] as? String) == "cuatro" ? "cuatro" : "sesiones"; b["token"] = token; b["session"] = sesion
        var r = URLRequest(url: u); r.httpMethod = "POST"; r.setValue("text/plain;charset=utf-8", forHTTPHeaderField: "Content-Type"); r.timeoutInterval = espera
        r.httpBody = try? JSONSerialization.data(withJSONObject: b)
        return r
    }
}

// MARK: - El vigía de los pasos

/// El vigía de los pasos (13-dic-2026: un «tocar» nunca contestó y el aparato dejó de latir hasta que Juan abrió la app
/// otra vez). El latido y los pasos viven en el hilo de la pantalla: si ese hilo se traba, la app sale de la pantalla o
/// se cierra, nadie le decía nada al Hub. El vigía guarda los pasos en curso y, desde OTRO hilo:
/// · mira cada 2 s que el hilo de la pantalla siga dando señal; si se traba con un paso a medias, contesta él al Hub con
///   el motivo (SesionesReglas.trabada, fraseTrabada);
/// · contesta los pasos a medias cuando la app sale de la pantalla (SesionesAgentes.alFondo);
/// · deja los pasos en curso guardados en el aparato: si la app se cierra, al abrir se sabe en cuál fue (deAntes).
/// Un paso que el vigía ya contestó queda cerrado: el resultado que llegue después se tira (cerrar devuelve false).
/// Nunca guarda nada de la página: solo el id del paso y su nombre corto («tocar 5»).
final class VigiaPasos {
    struct Paso { let id: String; let paso: String }
    private static let llave = "alma.sesiones.pasos_en_curso"
    private let cola = DispatchQueue(label: "alma.sesiones.vigia", qos: .utility)
    private let candado = NSLock()
    private var abiertos: [String: String] = [:]   // id → nombre corto
    private var senal = Date()                     // la última señal del hilo de la pantalla
    private var vuelta = Date()                    // la última vuelta del vigía
    private var visible = false
    private var avisada = false                    // esta trabada ya se contestó
    private var hub: (url: URL, token: String, sesion: String)?
    private var aparato = ""
    private var reloj: DispatchSourceTimer?
    private var viejos: [Paso] = []                // los que quedaron a medias la vez anterior

    /// Desde el hilo de la pantalla, una vez (SesionesAgentes.arrancar), antes de que llegue ningún paso: lee lo que quedó
    /// a medias la vez anterior y echa a andar el reloj del vigía.
    func arrancar(aparato: String, enPantalla: Bool) {
        guard reloj == nil else { return }
        candado.lock()
        self.aparato = aparato; visible = enPantalla; senal = Date(); vuelta = Date()
        let l = (UserDefaults.standard.array(forKey: VigiaPasos.llave) as? [[String: String]]) ?? []
        viejos = l.compactMap { x in x["id"].map { Paso(id: $0, paso: x["paso"] ?? "") } }
        guardar()
        candado.unlock()
        let t = DispatchSource.makeTimerSource(queue: cola)
        t.schedule(deadline: .now() + SesionesReglas.vigiaCada, repeating: SesionesReglas.vigiaCada)
        t.setEventHandler { [weak self] in self?.mirar() }
        t.resume()
        reloj = t
    }
    func enPantalla(_ si: Bool) { candado.lock(); visible = si; senal = Date(); avisada = false; candado.unlock() }
    /// Con qué se le habla al Hub (lo deja el latido): el vigía no lee el llavero.
    func llaves(url: URL, token: String, sesion: String) { candado.lock(); hub = (url, token, sesion); candado.unlock() }

    func abrir(id: String, paso: String) { candado.lock(); abiertos[id] = paso; guardar(); candado.unlock() }
    /// true si el paso seguía abierto (contesta quien llama); false si ya lo contestó el vigía.
    func cerrar(_ id: String) -> Bool {
        candado.lock(); defer { candado.unlock() }
        guard abiertos.removeValue(forKey: id) != nil else { return false }
        guardar()
        return true
    }
    /// Los pasos que quedaron a medias la vez anterior que la app estuvo abierta (se entregan una sola vez).
    func deAntes() -> [Paso] {
        candado.lock(); defer { candado.unlock() }
        let v = viejos
        viejos = []
        return v
    }
    /// Con el candado tomado.
    private func guardar() {
        UserDefaults.standard.set(abiertos.map { ["id": $0.key, "paso": $0.value] }, forKey: VigiaPasos.llave)
    }

    /// Cada 2 s, en el hilo del vigía.
    private func mirar() {
        let ahora = Date()
        candado.lock()
        let tarde = max(0, ahora.timeIntervalSince(vuelta) - SesionesReglas.vigiaCada)   // cuánto se atrasó el propio vigía
        vuelta = ahora
        if tarde >= SesionesReglas.vigiaCada * 2.5 { senal = ahora }   // iOS congeló la app entera: no es una trabada
        let sin = ahora.timeIntervalSince(senal)
        let trabada = SesionesReglas.trabada(sinSenal: sin, vigiaTarde: tarde, enPantalla: visible)
        let toca = trabada && !avisada && !abiertos.isEmpty
        if toca { avisada = true }
        if sin < SesionesReglas.vigiaCada * 2 { avisada = false }
        candado.unlock()
        if toca { contestar({ SesionesReglas.fraseTrabada($0, segundos: sin) }, fin: nil) }
        // La señal: con el hilo de la pantalla vivo, esto corre en seguida; trabado, no corre.
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.candado.lock(); self.senal = Date(); self.candado.unlock()
        }
    }

    /// Contesta al Hub, desde el hilo del vigía, cada paso abierto con su motivo y lo cierra. solo: únicamente esos ids;
    /// excepto: menos esos (los pasos protegidos de un sitio con riesgo de salida, que siguen corriendo).
    func contestar(_ frase: @escaping (String) -> String, solo: Set<String>? = nil, excepto: Set<String> = [], fin: (() -> Void)?) {
        cola.async { [weak self] in
            guard let self else { fin?(); return }
            self.candado.lock()
            let h = self.hub, ap = self.aparato
            let pasos = h == nil ? [:] : self.abiertos.filter { (solo?.contains($0.key) ?? true) && !excepto.contains($0.key) }
            if !pasos.isEmpty { for k in pasos.keys { self.abiertos.removeValue(forKey: k) }; self.guardar() }
            self.candado.unlock()
            guard let h, !pasos.isEmpty else { fin?(); return }
            let grupo = DispatchGroup()
            for (id, paso) in pasos {
                let cuerpo: [String: Any] = ["op": "resultado", "id": id, "aparato": ap, "ok": false, "error": frase(paso)]
                grupo.enter()
                URLSession.shared.dataTask(with: SesionesAgentes.peticion(h.url, token: h.token, sesion: h.sesion, cuerpo: cuerpo)) { _, _, _ in grupo.leave() }.resume()
            }
            grupo.notify(queue: self.cola) { fin?() }
        }
    }
}
