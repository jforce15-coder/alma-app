import os
import SwiftUI
import UIKit.UIGestureRecognizerSubclass
import WebKit

/// El visor principal: un WKWebView con la misma sesión que Safari guardaría (data store por defecto),
/// así el login de Spacio AM y de GitHub se queda entre una apertura y otra.
final class Navegador: NSObject, ObservableObject {
    /// Inicio de la app: Alma grande al centro sobre el atardecer (hub.spacioam.com/alma/inicio.html).
    static let inicio = URL(string: "https://hub.spacioam.com/alma/inicio.html")!

    /// Acceso directo que sale al tocar la barra de dirección.
    static let homeSpacio = URL(string: "https://hub.spacioam.com/")!

    /// La página a la vista: la de la pestaña abierta (cambia al cambiar de pestaña).
    private(set) var web: WKWebView

    /// Pestañas (Juan, 7-dic-2026; se cambian como en Safari desde el 17-dic-2026, PestanasReglas). La primera es la de Alma (el inicio y las apps de Spacio AM) y no se
    /// cierra; las demás son para navegar. Cada una tiene su página viva; las guardadas de la vez pasada se cargan al abrirlas.
    final class Pestana: Identifiable {
        let id = UUID()
        fileprivate(set) var web: WKWebView?
        fileprivate(set) var pendiente: URL?
        /// Dormida (DormirReglas): soltó su página y guarda, solo en memoria, con qué volver al mismo lugar. Se conserva hasta
        /// que la página entra de verdad (didCommit): si no hay internet, no se pierde.
        fileprivate struct Dormida { var url: URL; var titulo: String; var estado: Any?; var agente: String?; var sesion: String? }
        fileprivate var dormida: Dormida?
        /// Cuándo se dejó de ver, si su página salió de un formulario enviado y si se escribió en un marco de adentro.
        fileprivate var vista = Date()
        fileprivate var envio = DormirReglas.Envio()
        /// Si salió de un formulario, también por GET (para «Volver aquí»; no decide si se duerme).
        fileprivate var formulario = PasosPedidoReglas.Formulario()
        /// Despertar no se pudo: espera a que Juan la abra otra vez.
        fileprivate var fallo = false
        /// Para medir cuánto tarda en abrir o en despertar (solo en el registro del aparato).
        fileprivate var arranque: (t: Date, desperto: Bool, entro: TimeInterval?)?
        fileprivate var escribioEnMarco = false
        /// Quién movió esta pestaña, y el sello de la página que está entrando si la abrió la persona (MundoReglas, Un solo orden).
        fileprivate var rastro = MundoReglas.Rastro()
        fileprivate var sello: MundoReglas.DeLaPersona?
        /// La sesión de pestaña que se le devuelve a la página que despierta (una sola vez).
        fileprivate var sesionPorDevolver: String?
        /// Por qué no abrió (SalidaReglas): lo dicen su aviso y la lista de pestañas. nil: va bien.
        fileprivate(set) var motivo: SalidaReglas.Motivo?
        /// Lo que se le pidió a la de Alma mientras su vista no tiene ninguna página: si falla, su dirección no queda vacía.
        fileprivate var pedida: URL?
        /// La carga que se vigila, y la dirección que ya contó como intento.
        fileprivate var turno = 0
        fileprivate var intento: String?
        fileprivate var dialogos = SalidaReglas.Dialogos()
        fileprivate var vacia: Bool { dormida != nil || pedida != nil }
        fileprivate init(web: WKWebView? = nil, pendiente: URL? = nil, pedida: URL? = nil) { self.web = web; self.pendiente = pendiente; self.pedida = pedida }
        var url: String { (dormida?.url ?? web?.url ?? pendiente ?? pedida)?.absoluteString ?? "" }
        var nombre: String { NavegadorReglas.nombrePestana(titulo: dormida?.titulo ?? web?.title ?? "", url: url) }
    }
    @Published private(set) var pestanas: [Pestana] = []
    @Published private(set) var actual = 0
    /// Los sitios no seguros a los que Juan ya dijo «Entrar de todos modos» (Find by ALMA, SitioSeguroReglas; Hub Decisión
    /// 097). Solo en memoria: al cerrar la app se vuelve a preguntar.
    private var sitiosPermitidos = Set<String>()
    /// La lista de pestañas está abierta (el botón de la barra).
    /// En la pestaña prestada a Los 4, el botón que toca Juan con su dedo (PestanaAgente.toca).
    @Published var tocaTuya: String?
    @Published var verPestanas = false
    /// La última pestaña de navegar que se usó: ahí vuelve el botón Navegador del inicio.
    private var ultimaDeNavegar: UUID?
    static let google = URL(string: "https://www.google.com/")!
    private static let clavePestanas = "nav_pestanas"
    /// Cuál pestaña de navegar se usó la última vez (contando desde 1), para retomarla al volver a abrir la app.
    private static let claveUltima = "nav_pestana_ultima"
    /// La miniatura de cada pestaña para la cuadrícula (como Safari). Solo en memoria, nunca en disco, y nunca de una página
    /// con la pausa de privacidad a la vista (contraseña, código, tarjeta o captcha): esa queda sin foto.
    @Published private(set) var fotos: [UUID: UIImage] = [:]

    @Published var direccion = "" {
        // Desliza para actualizar en todas las páginas, menos en las pantallas completas (el inicio con Alma y Health).
        didSet {
            let r: UIRefreshControl? = enInicio ? nil : tirar; if web.scrollView.refreshControl !== r { web.scrollView.refreshControl = r }
            if direccion != oldValue { DispatchQueue.main.async { [weak self] in self?.revisarRoca() } }
            // La barra que Juan pidió deslizando desde arriba se va al cambiar de página (no con un #ancla o un ?parámetro).
            if barraPedida, PantallaPropiaReglas.otraPagina(oldValue, direccion) { barraPedida = false }
            if PantallaPropiaReglas.otraPagina(oldValue, direccion) { VideoCompleto.shared.olvidar(); Los4Senalan.shared.calla() }
            if PantallaPropiaReglas.otraPagina(oldValue, direccion) { vigilarCasita(nueva: true) }
        }
    }
    /// Para enseñar dónde está Juan: solo el sitio, y si va cifrado.
    var sitio: String { SesionesReglas.sitio(direccion) }
    var recien: Bool { NavegadorIslaReglas.recien(direccion) }
    var segura: Bool { direccion.hasPrefix("https:") }
    /// Juan pidió la barra en una pantalla propia (deslizando desde arriba, o al llevar a Alma hacia un lado en el inicio).
    @Published var barraPedida = false
    /// ¿La página es una pantalla propia de la app (toda página de Spacio AM)? Va sin barra, sin pestañita y sin ✕
    /// (PantallaPropiaReglas; Juan, 12-dic-2026). No es lo mismo que `enInicio`, que sigue siendo solo el inicio.
    var pantallaPropia: Bool { PantallaPropiaReglas.propia(direccion) }
    /// Una sola roca (Hub #1067): una página de Spacio AM que, ya cargada, no trae su roca (ni sa-nav ni SANav.roca). Entonces
    /// la app no esconde la suya: nunca una pantalla sin roca, y nunca dos.
    @Published var webSinRoca = false
    /// Ninguna pantalla sin salida (SalidaReglas): la página de Spacio AM que se ve contestó que trae su casita (true mientras
    /// se le da su momento), y el teclado de la pantalla está arriba.
    @Published private(set) var casita = true
    @Published private(set) var teclado = false
    private var turnoCasita = 0, casitaDesde = Date.distantPast
    /// La página de la pestaña de Alma ni contesta.
    private var trabada = false
    /// Las veces seguidas que no abrió cada dirección de las pestañas (SalidaReglas.cargaSola).
    private var fallas = (UserDefaults.standard.dictionary(forKey: Navegador.claveFallas) as? [String: Int]) ?? [:] {
        didSet { if fallas != oldValue { UserDefaults.standard.set(fallas, forKey: Navegador.claveFallas) } }
    }
    private static let claveFallas = "nav_fallas"
    /// La pestaña de la que habla el aviso de la lista: la que el botón Navegador no pudo abrir.
    private(set) var avisada: UUID?
    /// La página a la vista llega hasta los bordes de los costados en horizontal (NavegadorReglas.bordeCompleto).
    @Published private(set) var bordeCompleto = false
    /// Desliza para actualizar (Juan, 16-nov-2026): reemplaza el botón de recargar de la barra.
    private let tirar = UIRefreshControl()
    @Published var titulo = ""
    @Published var puedeAtras = false
    @Published var puedeAdelante = false
    @Published var progreso: Double = 0
    @Published var cargando = false {
        // Al empezar a cargar la barra se ve (con su línea de progreso); al terminar, se esconde sola en unos segundos.
        didSet { guard cargando != oldValue else { return }; if cargando { mostrarBarra(esconder: false); desencoger() } else { esconderBarraLuego() } }
    }
    /// La barra de dirección se esconde sola al leer (al bajar la página, o unos segundos quieta después de cargar) y abajo
    /// queda la pestañita (ContentView), que la trae con un toque o deslizando hacia arriba. Nunca en las pantallas propias
    /// (el inicio y toda página de Spacio AM, PantallaPropiaReglas): ahí la barra pedida se queda hasta cambiar de página.
    @Published var barraOculta = false
    /// En el navegador, los controles de abajo encogidos a una línea (NavegadorIslaReglas.Encoge).
    @Published private(set) var encogida = false
    private var encoge = NavegadorIslaReglas.Encoge() { didSet { if encoge.encogida != encogida { encogida = encoge.encogida } } }
    /// La página está hasta arriba, y desde cuándo (AlmaEnIslaReglas.abreArriba).
    @Published private(set) var enTope = true { didSet { if enTope != oldValue { topeDesde = Date() } } }
    private(set) var topeDesde = Date.distantPast
    private func mirarTope(_ sv: UIScrollView) { let t = sv.contentOffset.y + sv.adjustedContentInset.top <= 1; if t != enTope { enTope = t } }
    func desencoger() { encoge.reinicia(y: Double(web.scrollView.contentOffset.y)) }
    private var relojBarra: DispatchWorkItem?
    private var ultimoY: CGFloat = 0
    /// Dónde vive Alma en el navegador: una de las 8 posiciones del Hub (tl tc tr ml mr bl bc br).
    /// Es la misma que usan las web apps (cookie sa_nav_pos de .spacioam.com), así Alma está en el mismo lugar en todas.
    @Published var posAlma = "br"
    /// La barra pide el teclado (modo búsqueda): se pone en true al llevar a Alma hacia un lado.
    @Published var pedirBusqueda = false
    /// El cuadro de texto activo de la página (dónde está y qué dice): Alma se aparta de él y, con dos toques, lo mejora.
    struct Campo: Equatable { var rect: CGRect; var texto: String; var etiqueta: String; var clave: Bool }
    @Published var campo: Campo?
    /// Pausa de privacidad (NavegadorReglas): hay una contraseña, un código, una tarjeta o un captcha a la vista. Mientras
    /// dure, Alma no ve esta página (ni texto ni captura) y arriba sale «Te toca a ti» con «Listo».
    @Published private(set) var privada: NavegadorReglas.Motivo?
    /// Lo último que vio el detector (sin valores) y la página donde Juan tocó «Listo».
    private(set) var senales = NavegadorReglas.Senales()
    private var liberada: String?
    /// La barra de dirección tiene el teclado (se escribe una dirección o una búsqueda).
    @Published var escribiendo = false {
        didSet { guard escribiendo != oldValue else { return }; if escribiendo { mostrarBarra(esconder: false) } else { esconderBarraLuego() } }
    }
    /// La roca tapa la carga del inicio (Portal.swift); se destapa al terminar de cargar.
    var cargaTapada = false
    /// Lo que se ve en una vista nueva hasta que su página pinta (TransicionReglas.previa), y si esa página ya entró.
    private var previa: UIView?
    private var previaEntro = false
    /// JavaScript para el inicio en cuanto termine de cargar (Hub #583 T1.3: abrir el chat desde una notificación).
    private var jsInicio: String?
    private var toqueInicio = 0   // cada encargo al inicio corre una sola vez por página (alInicio)
    private var jsTemprano = false
    /// Dónde está la roca de Alma en la pantalla (lo da ContentView): de ahí sale y ahí vuelve la transición.
    var puntoRoca: (() -> CGPoint?)?
    /// La roca para el portal (lo da ContentView): en el inicio, la que dijo la página (centro y diámetro; ArranqueReglas,
    /// Hub Decisión 103); en otro lado, solo el punto de puntoRoca.
    var rocaPortal: (() -> ArranqueReglas.Roca?)?

    private var observaciones: [NSKeyValueObservation] = []
    private let pantallas = NSMapTable<WKWebView, NSKeyValueObservation>.weakToStrongObjects()
    /// El inicio estacionado (InicioVivoReglas; Hub Decisión 138): al salir del inicio a otra página en la pestaña de Alma, el
    /// inicio se queda vivo aquí y la página nueva va en otra vista encima; volver lo destapa tal como estaba, sin cargar.
    private var inicioVivo: WKWebView?
    /// revelarInicio ya preguntó por la roca de encima y espera (como mucho InicioVivoReglas.esperaRoca): no se pregunta dos veces.
    private var revelando = false
    /// La vista del inicio para quien le habla aunque esté estacionado (IslaTapada, Hub Decisión 142): el inicio vivo o, si no
    /// hay, la de la pestaña. Cambia junto con «pestanas» (@Published), así que SwiftUI la vuelve a leer.
    var webDelInicio: WKWebView { inicioVivo ?? web }
    /// Cuándo se estacionó (más de InicioVivoReglas.vence y volver lo carga como antes).
    private var estacionadoEn = Date.distantPast
    private var estacionadoHace: TimeInterval { Date().timeIntervalSince(estacionadoEn) }
    /// Entrar con Face ID o Google desde la página de inicio (Puente.swift).
    private let puente = Puente()

    override init() {
        let primera = WKWebView(frame: .zero, configuration: Navegador.configuracion())
        web = primera
        super.init()
        pestanas = [Pestana(web: primera, pedida: Navegador.inicio)]
        ManosAlma.shared.nav = self   // Manos de Alma (navegador): la voz lee y actúa en esta página (ManosAlma.swift)
        tirar.tintColor = UIColor(red: 0xE9 / 255, green: 0x82 / 255, blue: 0x6A / 255, alpha: 1)
        tirar.addTarget(self, action: #selector(alTirar), for: .valueChanged)
        preparar(primera)
        atar()
        // Modo de bajo consumo → vidrio básico en las páginas de Spacio AM (AhorroReglas.swift; Hub, Decisión 033).
        NotificationCenter.default.addObserver(self, selector: #selector(cambioAhorro), name: .NSProcessInfoPowerStateDidChange, object: nil)
        // Con poca memoria, el inicio estacionado es lo primero que se suelta (volver lo carga como antes).
        NotificationCenter.default.addObserver(self, selector: #selector(pocaMemoria), name: UIApplication.didReceiveMemoryWarningNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(cambioTeclado(_:)), name: UIResponder.keyboardWillChangeFrameNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(sinTeclado), name: UIResponder.keyboardWillHideNotification, object: nil)
        web.load(URLRequest(url: Navegador.inicio))
        vigilarCarga(pestanas[0])
        leerPosicion()
        // Pestañas dormidas (DormirReglas): cada minuto se mira si alguna lleva rato sin verse. iOS lo para con la app cerrada.
        let reloj = Timer(timeInterval: 60, repeats: true) { [weak self] _ in self?.dormirLasQuietas() }
        reloj.tolerance = 20
        RunLoop.main.add(reloj, forMode: .common)
        // Las pestañas de la vez pasada: quedan en la lista y cada una se carga al abrirla.
        let antes = PestanasReglas.restaurar(UserDefaults.standard.stringArray(forKey: Navegador.clavePestanas) ?? [],
                                             ultima: UserDefaults.standard.object(forKey: Navegador.claveUltima) as? Int)
        pestanas += antes.urls.prefix(NavegadorReglas.pestanasTope).compactMap { URL(string: $0) }.map { Pestana(pendiente: $0) }
        if let i = PestanasReglas.retomar(guardada: antes.ultima, deNavegar: deNavegar) { ultimaDeNavegar = pestanas[i].id }
        // La que ya falló dos veces seguidas no se carga sola: el Navegador abre la lista y lo dice.
        for p in pestanas.dropFirst() where !SalidaReglas.cargaSola(fallas[p.url]) { p.motivo = .variasVeces }
    }

    /// Lo que lleva cada página nueva (la de Alma y cada pestaña): los puentes, los detectores y el bloqueo.
    /// `navegar`: es de una pestaña de navegar (lleva además lo de ocultar y lo de dormir; la de Alma, nunca).
    private func preparar(_ web: WKWebView, navegar: Bool = false, sesion: String? = nil) {
        web.navigationDelegate = self
        web.uiDelegate = self
        web.allowsBackForwardNavigationGestures = true
        if #available(iOS 16.4, *) { web.isInspectable = true }
        web.configuration.userContentController.add(PuenteDebil(puente), name: Puente.nombre)
        web.configuration.userContentController.add(PuenteDebil(self), name: "almaCampo")
        LlaveAcceso.oir(web)
        // El detector de privacidad corre en el mundo de la app (la página no puede leerlo, llamarlo ni apagarlo) y solo dice qué hay
        // a la vista, nunca un valor.
        web.configuration.userContentController.add(PuenteDebil(self), contentWorld: .defaultClient, name: "almaPrivada")
        // La Macro (Macro.swift): cada toque de Juan mientras le enseña a Alma el recorrido (solo qué tocó; la app lo ignora si no enseña).
        web.configuration.userContentController.add(PuenteDebil(self), contentWorld: .defaultClient, name: "almaToque")
        if navegar {
            web.configuration.userContentController.add(PuenteDebil(self), contentWorld: .defaultClient, name: "almaOcultar")
            web.configuration.userContentController.add(PuenteDebil(self), contentWorld: .defaultClient, name: "almaEscribio")
            web.configuration.userContentController.add(PuenteDebil(self), contentWorld: .defaultClient, name: "almaMarco")   // solo cuenta prestada a Los 4
            web.configuration.userContentController.add(PuenteDebil(self), contentWorld: .defaultClient, name: "almaVideo")   // VideoCompletoReglas
            web.addGestureRecognizer(DedoEnPagina { [weak self, weak web] in
                guard let web else { return }
                self?.pestanas.first { $0.web === web }?.rastro.toco(Date())
                VideoCompleto.shared.toco(web)
            })
            // En cada pestaña, no solo en la que se ve: una de atrás o la de Los 4 no se queda con la pantalla.
            pantallas.setObject(web.observe(\.fullscreenState, options: [.new]) { w, _ in DispatchQueue.main.async { VideoCompleto.shared.revisar(w) } }, forKey: web)
        }
        ponerScripts(web, navegar: navegar, sesion: sesion)
        web.scrollView.alwaysBounceVertical = true   // páginas más cortas que la pantalla también se pueden tirar
    }

    /// Los scripts de cada página. Se vuelven a poner enteros cuando cambia lo oculto (WebKit no deja cambiar uno solo).
    private func ponerScripts(_ web: WKWebView, navegar: Bool, sesion: String? = nil) {
        web.configuration.userContentController.removeAllUserScripts()
        LlaveAcceso.poner(en: web.configuration.userContentController)
        web.configuration.userContentController.addUserScript(WKUserScript(source: Navegador.scriptCampo, injectionTime: .atDocumentEnd, forMainFrameOnly: true))
        if navegar {
            if let js = DormirReglas.jsDevolver(sesion) {
                web.configuration.userContentController.addUserScript(WKUserScript(source: js, injectionTime: .atDocumentStart, forMainFrameOnly: true, in: .defaultClient))
            }
            // El detector de la pausa, desde el principio: dice qué cosa tiene algo privado y no se oculta.
            web.configuration.userContentController.addUserScript(WKUserScript(source: Navegador.jsPrivada, injectionTime: .atDocumentStart, forMainFrameOnly: true, in: .defaultClient))
            web.configuration.userContentController.addUserScript(WKUserScript(source: OcultarReglas.script(Ocultos.shared.sitios, sal: Ocultos.shared.sal), injectionTime: .atDocumentStart, forMainFrameOnly: true, in: .defaultClient))
            web.configuration.userContentController.addUserScript(WKUserScript(source: DormirReglas.js, injectionTime: .atDocumentStart, forMainFrameOnly: false, in: .defaultClient))
            web.configuration.userContentController.addUserScript(WKUserScript(source: VideoCompletoReglas.js, injectionTime: .atDocumentEnd, forMainFrameOnly: false, in: .defaultClient))
        }
        web.configuration.userContentController.addUserScript(WKUserScript(source: Macro.jsEnsenar, injectionTime: .atDocumentEnd, forMainFrameOnly: true, in: .defaultClient))
        web.configuration.userContentController.addUserScript(WKUserScript(source: Navegador.jsPrivada + "\n;window.__almaPrivadaVigilar && __almaPrivadaVigilar();",
                                                                           injectionTime: .atDocumentEnd, forMainFrameOnly: true, in: .defaultClient))
        // Ideas de Obscura (LecturaPagina.swift, Bloqueo.swift): el vigía de «página lista» desde que empieza cada página (en
        // el mundo de la app) y el bloqueo de rastreadores y anuncios (Ajustes; fuera de los sitios de trabajo).
        web.configuration.userContentController.addUserScript(WKUserScript(source: LecturaPagina.jsVigia, injectionTime: .atDocumentStart, forMainFrameOnly: true, in: .defaultClient))
        // Prestada a Los 4 (PrestamoReglas): también dice cuándo una página es de Juan (entrar, pagar, dar acceso).
        if SesionesAgentes.shared.esPrestada(web) {
            web.configuration.userContentController.addUserScript(WKUserScript(source: PestanaAgente.jsEnfoque, injectionTime: .atDocumentEnd, forMainFrameOnly: true, in: .defaultClient))
        }
        // El formulario de entrar en un marco (EntrarReglas.jsMarco): va desde antes, por si se presta con la página ya abierta.
        if navegar { web.configuration.userContentController.addUserScript(WKUserScript(source: EntrarReglas.jsMarco, injectionTime: .atDocumentEnd, forMainFrameOnly: false, in: .defaultClient)) }
    }
    /// Al prestar una pestaña y al recibirla de vuelta.
    func rehacerScripts(_ w: WKWebView) {
        guard let p = pestanas.dropFirst().first(where: { $0.web === w }) else { return }
        p.rastro.actuoAgente(Date())   // prestada, o recién devuelta: lo que se abra ahora puede ser de Los 4
        ponerScripts(w, navegar: true, sesion: p.sesionPorDevolver)
        VideoCompleto.shared.revisar(w)
        if w === web { revisarVideo() }
    }
    /// ¿A la página de esta pestaña se llegó enviando un formulario? Sin saberlo, sí (DormirReglas.Envio).
    func llegoConEnvio(_ w: WKWebView) -> Bool {
        guard let p = pestanas.first(where: { $0.web === w }) else { return true }
        return p.envio.pagina || p.envio.pendiente == true || p.formulario.enviado
    }
    /// ¿Esta pestaña se puede prestar a Los 4? La que se ve, de navegar, en una página segura de fuera que no es un buscador y sin pausa de privacidad.
    func sePresta(_ w: WKWebView) -> Bool {
        w === web && privada == nil && Los4AyudaReglas.disponible(url: w.url?.absoluteString ?? "")
            && PrestamoReglas.prestable(w.url?.host ?? "") && pestanas.dropFirst().contains { $0.web === w && $0.dormida == nil }
    }

    /// La página a la vista cambió (al abrir la app o al cambiar de pestaña): el puente, el bloqueo y lo que se ve en la
    /// barra siguen a la nueva. Lo que se sabía de la anterior (cuadro de texto, pausa de privacidad) se suelta y se
    /// vuelve a preguntar a esta.
    private func atar() {
        observaciones.forEach { $0.invalidate() }
        VideoCompleto.shared.pagina(web)
        puente.web = web
        Bloqueo.shared.preparar(web)
        campo = nil; webSinRoca = false; bordeCompleto = false; liberada = nil; senales = NavegadorReglas.Senales(); ultimoY = web.scrollView.contentOffset.y
        direccion = direccionDe(web)
        titulo = web.title ?? ""; puedeAtras = atrasPosible(web); puedeAdelante = web.canGoForward
        progreso = web.estimatedProgress; cargando = web.isLoading; desencoger(); mirarTope(web.scrollView)
        revisarPrivada(); revisarBorde(); vigilarCasita(nueva: true)
        let w = web
        Navegador.preguntar(w) { [weak self] s in
            guard let self, self.web === w, let s else { return }
            self.vio(s)
        }
        observaciones = [
            web.observe(\.url, options: [.new]) { [weak self] w, _ in DispatchQueue.main.async { self?.direccion = self?.direccionDe(w) ?? ""; self?.campo = nil; self?.revisarPrivada(); self?.revisarVideo() } },
            web.observe(\.title, options: [.new]) { [weak self] w, _ in DispatchQueue.main.async { self?.titulo = w.title ?? ""; self?.revisarVideo() } },
            web.observe(\.canGoBack, options: [.new]) { [weak self] w, _ in DispatchQueue.main.async { guard let self else { return }; self.puedeAtras = self.atrasPosible(w) } },
            web.observe(\.canGoForward, options: [.new]) { [weak self] w, _ in DispatchQueue.main.async { self?.puedeAdelante = w.canGoForward } },
            web.observe(\.estimatedProgress, options: [.new]) { [weak self] w, _ in DispatchQueue.main.async { self?.progreso = w.estimatedProgress } },
            web.observe(\.isLoading, options: [.new]) { [weak self] w, _ in DispatchQueue.main.async {
                guard let self else { return }
                self.cargando = w.isLoading
                if !w.isLoading, w === self.web { self.previaDice(.paro(entro: self.previaEntro)) }
            } },
            // Bajar la página con el dedo esconde la barra (como en Chrome).
            web.scrollView.observe(\.contentOffset, options: [.new]) { [weak self] sv, _ in
                let y = sv.contentOffset.y, dedo = sv.isDragging || sv.isDecelerating
                let alcance = sv.contentSize.height + sv.adjustedContentInset.bottom - sv.bounds.height
                DispatchQueue.main.async { guard let self else { return }; self.desplazo(y: y, alcance: alcance, dedo: dedo); if self.web.scrollView === sv { self.mirarTope(sv) } }
            }
        ]
    }

    /// La dirección que se enseña: mientras una pestaña despierta, la suya (sin internet, la página está en blanco).
    private func direccionDe(_ w: WKWebView) -> String {
        let p = pestanas.first { $0.web === w }
        return (p?.dormida?.url ?? w.url ?? p?.pedida)?.absoluteString ?? ""
    }

    // MARK: - Pestañas

    /// Cuántas pestañas de navegar hay (sin la de Alma).
    var deNavegar: Int { pestanas.count - 1 }

    /// Pasa a la pestaña i. La página de la anterior sigue viva detrás.
    func irA(_ i: Int, laAbrioLaPagina: Bool = false) {
        guard pestanas.indices.contains(i), i != actual else { return }
        if web.fullscreenState != .notInFullscreen { web.closeAllMediaPresentations(completionHandler: nil) }
        let deja = pestanas.indices.contains(actual) ? pestanas[actual] : nil
        if let deja { if deja.dormida == nil { fotografiar(deja, web) }; deja.vista = Date() }   // la miniatura de la que se deja
        if actual > 0 { web.evaluateJavaScript(OcultarReglas.jsTerminar, in: nil, in: .defaultClient) { _ in } }
        web.scrollView.refreshControl = nil
        if cargaTapada { cargaTapada = false; Portal.shared.descubrir(hacia: puntoRoca?()) }
        let p = pestanas[i]
        let w: WKWebView
        if let ya = p.web { w = ya } else {
            let c = Navegador.configuracion()
            if i > 0 { c.preferences.isElementFullscreenEnabled = true }   // el botón de pantalla completa del reproductor
            w = WKWebView(frame: .zero, configuration: c)
            w.customUserAgent = p.dormida?.agente
            preparar(w, navegar: i > 0, sesion: p.dormida?.sesion); p.web = w; p.sesionPorDevolver = p.dormida?.sesion
        }
        ponerPrevia(en: w, TransicionReglas.previa(yaPinto: p.pendiente == nil && p.dormida == nil, deslizando: ArrastrePestanas.shared.activo,
                                                   conMiniatura: fotos[p.id] != nil, laAbrioLaPagina: laAbrioLaPagina, desdeInicio: actual == 0), miniatura: fotos[p.id])
        web = w; actual = i
        if i > 0 { ultimaDeNavegar = p.id; UserDefaults.standard.set(i, forKey: Navegador.claveUltima) }
        if let deja, deja.dormida != nil, let v = deja.web, !v.isLoading { deja.web = nil; soltar(v) }   // no llegó a abrir: vuelve a quedar dormida
        // Una que nunca se ha cargado despierta igual: su dirección se conserva hasta que la página entre.
        if let u = p.pendiente { p.pendiente = nil; p.dormida = Pestana.Dormida(url: u, titulo: "", estado: nil, agente: nil, sesion: nil) }
        if p.dormida != nil, !w.isLoading {
            if SalidaReglas.cargaSola(fallas[p.url]) { despertar(p, w) } else { marcar(p, p.motivo ?? .variasVeces); previaDice(.seFue) }
        }
        atar()
        guardarPestanas()
    }

    /// Juan eligió una pestaña en la lista: una Macro en marcha se pausa (corre en la pestaña donde empezó).
    func elegir(_ i: Int) {
        if i != actual { Macro.shared.pausar() }
        irA(i)
    }

    /// Una pestaña nueva con esa página (Google, si no se dice otra). Con el tope lleno, la página se abre en la última.
    func nuevaPestana(_ u: URL = Navegador.google, laAbrioLaPagina: Bool = false) {
        if Navegador.esInicio(u) { inicioEnAlma(u); return }
        if deNavegar >= NavegadorReglas.pestanasTope {
            irA(pestanas.count - 1, laAbrioLaPagina: laAbrioLaPagina); cargarAqui(u); return
        }
        let nueva = Pestana(pendiente: u)
        fallas[nueva.url] = nil   // la pidió alguien ahora: se intenta
        pestanas.append(nueva)
        irA(pestanas.count - 1, laAbrioLaPagina: laAbrioLaPagina)
        if direccion.isEmpty { direccion = u.absoluteString }
    }

    /// Cierra una pestaña de navegar (la de Alma no se cierra). Si era la que se veía, se pasa a la de al lado.
    func cerrarPestana(_ i: Int) {
        guard i > 0, pestanas.indices.contains(i) else { return }
        if i == actual { Macro.shared.pausar(); irA(NavegadorReglas.alCerrar(i, cuantas: pestanas.count)) }
        let p = pestanas.remove(at: i)
        if actual > i { actual -= 1 }
        if ultimaDeNavegar == p.id { ultimaDeNavegar = nil }
        fotos[p.id] = nil
        if let w = p.web, SesionesAgentes.shared.esPrestada(w) { SesionesAgentes.shared.terminarPrestamo() }
        if let w = p.web, PasosPedido.shared.en(w) { PasosPedido.shared.quitar() }
        if let w = p.web { soltar(w) }   // no se le pregunta nada a la página: una trabada también se cierra
        p.web = nil; p.turno += 1
        guardarPestanas()
    }

    // MARK: - Pestañas dormidas (DormirReglas)

    /// Vuelve al mismo lugar: el historial con el punto donde iba; si iOS no lo toma, la dirección.
    private func despertar(_ p: Pestana, _ w: WKWebView) {
        guard let d = p.dormida else { return }
        p.fallo = false
        marcar(p, nil); contar(p); vigilarCarga(p)
        guard let e = d.estado else { w.load(URLRequest(url: d.url)); return }
        w.interactionState = e
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak p, weak w] in
            guard let p, let w, p.web === w, let d = p.dormida, !p.fallo, !w.isLoading else { return }
            w.load(URLRequest(url: d.url))
        }
    }

    /// Recargar lo que se ve. Una pestaña que no pudo despertar se intenta de nuevo.
    func recargar() {
        guard let p = pestanas.first(where: { $0.web === web }) else { web.reload(); return }
        if p.dormida != nil { despertar(p, web) }
        else if let u = p.pedida, web.url == nil { marcar(p, nil); vigilarCarga(p); web.load(URLRequest(url: u)) }
        else { web.reload() }
    }

    // MARK: - Ninguna pantalla sin salida (SalidaReglas)

    /// Por qué no abrió la que se ve.
    var noAbrio: SalidaReglas.Motivo? { pestanas.indices.contains(actual) ? pestanas[actual].motivo : nil }
    /// La que no abrió, para el aviso de la lista: la que se acaba de pedir o, si no, la primera.
    var queNoAbrio: Pestana? { pestanas.first { $0.id == avisada && $0.motivo != nil } ?? pestanas.dropFirst().first { $0.motivo != nil } }

    private func marcar(_ p: Pestana, _ m: SalidaReglas.Motivo?) {
        guard p.motivo != m else { return }
        objectWillChange.send()
        p.motivo = m
    }
    /// Una página que no muestra nada en unos segundos lo dice; si después llega, el aviso se va solo (entro).
    private func vigilarCarga(_ p: Pestana) {
        p.turno += 1
        let t = p.turno
        DispatchQueue.main.asyncAfter(deadline: .now() + SalidaReglas.tarda) { [weak self, weak p] in
            guard let self, let p, p.turno == t, p.vacia, p.motivo == nil else { return }
            guard UIApplication.shared.applicationState == .active else { self.vigilarCarga(p); return }   // sin nadie mirando, no se cuenta
            self.marcar(p, .tarda)
        }
    }
    private func contar(_ p: Pestana) {
        let d = p.url
        guard p.intento != d, NavegadorReglas.seGuarda(d) else { return }
        p.intento = d; fallas = SalidaReglas.suma(fallas, d)
    }
    /// «Probar otra vez», desde el aviso o desde la lista.
    func otraVez(_ i: Int) {
        guard pestanas.indices.contains(i) else { return }
        let p = pestanas[i]
        fallas[p.url] = nil; p.intento = nil
        marcar(p, nil)
        if i != actual { elegir(i); vigilarCarga(p) } else { web.stopLoading(); recargar() }
    }
    /// iOS cerró dos veces seguidas la página de una pestaña de navegar: se queda en su pestaña y lo dice. Antes iba a la vista
    /// liviana del Hub, que es el inicio: el Navegador «no entraba a ningún lado» y la pestaña quedaba muerta y en blanco.
    private func caida(_ p: Pestana, _ w: WKWebView) {
        guard let u = p.dormida?.url ?? w.url else { return }
        p.dormida = Pestana.Dormida(url: u, titulo: "", estado: nil, agente: w.customUserAgent, sesion: nil)
        p.fallo = true; p.intento = nil
        fallas[p.url] = SalidaReglas.maximo
        marcar(p, .seCayo)
        if w === web { direccion = direccionDe(w); VideoCompleto.shared.olvidar() }
    }

    /// La página de Spacio AM a la vista, ¿trae su casita? Se le pregunta seguido al entrar y después cada tanto: si no contesta
    /// (trabada, cerrada, sin cargar), la pone la app.
    private func vigilarCasita(nueva: Bool = false) {
        turnoCasita += 1; trabada = false
        if nueva { casitaDesde = Date() }
        if actual == 0, esElInicio, !casita { casita = true }
        preguntarCasita(turnoCasita)
    }
    private func preguntarCasita(_ t: Int) {
        guard t == turnoCasita, actual == 0, pantallaPropia, !esElInicio else { return }
        var ya = false
        let dijo: (Bool?) -> Void = { [weak self] r in
            guard !ya, let self, t == self.turnoCasita else { return }
            ya = true
            self.trabada = r == nil
            let si = r ?? false
            let hace = Date().timeIntervalSince(self.casitaDesde), hay = SalidaReglas.casita(contesto: si, hace: hace)
            // Dentro de su momento no se cambia nada: ni parpadea la de la app ni se quita la que ya estaba.
            if si || hace >= SalidaReglas.gracia, hay != self.casita { self.casita = hay }
            DispatchQueue.main.asyncAfter(deadline: .now() + SalidaReglas.otraVez(hace: hace)) { [weak self] in self?.preguntarCasita(t) }
        }
        web.evaluateJavaScript(SalidaReglas.jsCasita) { r, _ in dijo((r as? Bool) ?? false) }
        DispatchQueue.main.asyncAfter(deadline: .now() + SalidaReglas.gracia) { dijo(nil) }
    }

    /// El teclado de la pantalla, de verdad: con uno conectado, iOS solo pone su tira de atajos.
    @objc private func cambioTeclado(_ n: Notification) {
        guard let f = (n.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? NSValue)?.cgRectValue else { return }
        let si = UIScreen.main.bounds.intersection(f).height > 120
        if si != teclado { teclado = si }
    }
    @objc private func sinTeclado() { if teclado { teclado = false } }

    /// Un aviso de la página (alert, confirm, prompt): se muestra, con cómo callarla cuando ya repite, o ya está callada.
    private func dialogo(_ w: WKWebView, _ frame: WKFrameInfo, callada: () -> Void, mostrar: ((() -> Void)?) -> Void) {
        guard let p = pestanas.first(where: { $0.web === w }) else { mostrar(nil); return }
        switch p.dialogos.llega(frame.securityOrigin.host, ahora: Date().timeIntervalSince1970) {
        case .callada: callada()
        case .mostrar: mostrar(nil)
        case .conCallar: mostrar { [weak p] in p?.dialogos.callar() }
        }
    }

    /// La página entró: ya no hace falta lo guardado y se sabe si salió de un envío.
    private func entro(_ p: Pestana, _ w: WKWebView) {
        guard let u = w.url, u.absoluteString != "about:blank" else { return }
        p.envio.entra(); p.formulario.entra(); p.escribioEnMarco = false; p.fallo = false
        marcar(p, nil)
        if let d = p.intento { p.intento = nil; fallas[d] = nil }
        if p.dormida != nil { objectWillChange.send(); p.dormida = nil; if w === web { direccion = direccionDe(w) } }
        if p.sesionPorDevolver != nil { p.sesionPorDevolver = nil; ponerScripts(w, navegar: true) }
        if let a = p.arranque { p.arranque?.entro = Date().timeIntervalSince(a.t) }
    }

    /// No entró (falló, se canceló o era una descarga): sigue la página de antes, con su bloqueo y su marca. Se mira en el
    /// siguiente ciclo: si ya va otra en camino, esa manda.
    private func noEntro(_ w: WKWebView, _ error: Error) {
        let e = error as NSError
        DispatchQueue.main.async { [weak self, weak w] in
            guard let self, let w, !w.isLoading, let p = self.pestanas.first(where: { $0.web === w }) else { return }
            p.envio.descarta(); p.formulario.descarta(); p.arranque = nil
            guard p.vacia else { Bloqueo.shared.aplicar(en: w, hacia: w.url?.host); return }
            p.fallo = true
            let m = SalidaReglas.motivo(dominio: e.domain, codigo: e.code)
            if m == .sinInternet, let d = p.intento { p.intento = nil; self.fallas = SalidaReglas.resta(self.fallas, d) }
            if p.motivo == nil || p.motivo == .tarda { self.marcar(p, m) }   // si ya se sabe por qué, ese motivo manda
            guard w === self.web else { if p.dormida != nil { p.web = nil; self.soltar(w) }; return }
            self.direccion = self.direccionDe(w)
        }
    }

    private static let registro = Logger(subsystem: "com.spacioam.alma", category: "pestanas")

    private func afuera(_ i: Int, _ w: WKWebView) -> DormirReglas.Afuera {
        let p = pestanas[i]
        return DormirReglas.Afuera(deAlma: i == 0, aLaVista: i == actual || w === web, cargando: w.isLoading,
                                   enLlamada: w.cameraCaptureState != .none || w.microphoneCaptureState != .none,
                                   macro: Macro.shared.aLaVista || SesionesAgentes.shared.esPrestada(w), envio: p.envio.pagina || p.envio.pendiente == true, escribioEnMarco: p.escribioEnMarco,
                                   hace: Date().timeIntervalSince(p.vista))
    }

    /// Duerme las que llevan rato sin verse, la más vieja primero. `aprieto`: iOS avisó que falta memoria.
    private func dormirLasQuietas(aprieto: Bool = false) {
        let espera = DormirReglas.espera(ahorro: ProcessInfo.processInfo.isLowPowerModeEnabled, memoriaGB: Navegador.memoriaGB)
        let listas = pestanas.indices.compactMap { i -> Pestana? in
            guard let w = pestanas[i].web, DormirReglas.porqueNo(afuera(i, w), espera: espera, aprieto: aprieto) == nil else { return nil }
            return pestanas[i]
        }
        for p in listas.sorted(by: { $0.vista < $1.vista }) { preguntarYDormir(p, espera: espera, aprieto: aprieto) }
    }

    /// La página dice si tiene algo que se perdería. Si no contesta, se queda despierta.
    private func preguntarYDormir(_ p: Pestana, espera: TimeInterval, aprieto: Bool) {
        guard let w = p.web else { return }
        let pagina = w.url, vista = p.vista
        w.requestMediaPlaybackState { [weak self, weak w] sonido in
            guard let w else { return }
            w.evaluateJavaScript(DormirReglas.jsEstado, in: nil, in: .defaultClient) { [weak self, weak w] r in
                guard let self, let w, case .success(let v) = r, let d = v as? [String: Any] else { return }
                let si = { (k: String) in (d[k] as? Bool) ?? ((d[k] as? NSNumber)?.boolValue ?? true) }
                let dentro = DormirReglas.Adentro(escrito: si("escrito"), privada: si("privada"), sesionGrande: si("grande"),
                                                  sonido: sonido == .playing ? .sonando : sonido == .none ? .nada : .enPausa)
                // Mientras contestaba pudo volver a verse, cambiar de página o cerrarse: se mira todo otra vez.
                guard let i = self.pestanas.firstIndex(where: { $0 === p }), p.web === w, w.url == pagina, p.vista == vista else { return }
                let a = self.afuera(i, w)
                guard DormirReglas.porqueNo(a, espera: espera, aprieto: aprieto) == nil,
                      DormirReglas.porqueNo(dentro, hace: a.hace, aprieto: aprieto) == nil else { return }
                self.dormir(p, w, sesion: d["sesion"] as? String)
            }
        }
    }

    /// false: no se pudo (se ve, o no tiene a dónde volver) y sigue como estaba.
    @discardableResult
    private func dormir(_ p: Pestana, _ w: WKWebView, sesion: String?) -> Bool {
        guard w !== web else { return false }
        if p.dormida != nil { p.web = nil; soltar(w); return true }   // no había terminado de despertar: sigue con lo que guardaba
        guard let u = w.url, NavegadorReglas.seGuarda(u.absoluteString) else { return false }
        objectWillChange.send()
        // Si iOS cerró una página que salió de un envío, vuelve por su dirección: con el historial podría enviarse otra vez.
        p.dormida = Pestana.Dormida(url: u, titulo: w.title ?? "", estado: p.envio.pagina ? nil : w.interactionState, agente: w.customUserAgent,
                                    sesion: (sesion ?? "").isEmpty ? nil : sesion)
        p.web = nil; p.sesionPorDevolver = nil
        soltar(w)
        return true
    }

    // MARK: - Lo de este sitio: ocultar y el bloqueo (menú del botón de pestañas)

    /// El sitio de la página a la vista, para el menú: en una pestaña de navegar, nunca en Spacio AM.
    var sitioDelMenu: String? { actual > 0 ? OcultarReglas.sitio(direccion) : nil }
    /// El mismo, si además se puede ajustar algo: con la pausa de privacidad, no (el menú dice por qué).
    var sitioAjustable: String? { actual > 0 && privada == nil ? OcultarReglas.sitio(direccion) : nil }
    var ocultasAqui: [OcultarReglas.Cosa] { OcultarReglas.cosas(Ocultos.shared.sitios, sitioAjustable) }
    /// nil: aquí no hay nada que apagar (el bloqueo está apagado en Ajustes o es un sitio de trabajo).
    var bloqueoAqui: Bool? {
        guard let s = sitioAjustable, Bloqueo.shared.encendido, !BloqueoReglas.esDeTrabajo(s) else { return nil }
        return BloqueoReglas.activo(host: s, encendido: true, apagados: Bloqueo.shared.apagados)
    }
    func alternarBloqueo() {
        guard let s = sitioAjustable, let va = bloqueoAqui else { return }
        objectWillChange.send()
        Bloqueo.shared.apagar(va, en: s)
        web.reload()
    }

    /// Empieza a señalar: la página queda debajo de un velo y el próximo toque elige qué ocultar.
    func ocultarAlgo() {
        guard sitioAjustable != nil else {
            if privada != nil, let t = OcultarReglas.porqueNo("privado") { Avisos.alerta(t) {} }
            return
        }
        Macro.shared.pausar()
        web.evaluateJavaScript(OcultarReglas.jsElegir, in: nil, in: .defaultClient) { r in
            var dijo: String?
            if case .success(let v) = r { dijo = v as? String }
            if let t = OcultarReglas.porqueNo(dijo) { Avisos.alerta(t) {} }
        }
    }
    func mostrarOculto(_ selector: String) {
        guard let s = sitioAjustable else { return }
        cambiarOcultos(OcultarReglas.mostrar(selector, en: s, Ocultos.shared.sitios), s, aviso: "Ya se ve otra vez")
    }
    func mostrarTodoLoOculto() {
        guard let s = sitioAjustable else { return }
        cambiarOcultos(OcultarReglas.mostrarTodo(en: s, Ocultos.shared.sitios), s, aviso: "Ya se ve todo")
    }
    private func cambiarOcultos(_ l: [OcultarReglas.Sitio], _ sitio: String, aviso: String) {
        objectWillChange.send()
        let quedo = Ocultos.shared.guardar(l), cosas = OcultarReglas.cosas(Ocultos.shared.sitios, sitio)
        for w in pestanas.dropFirst().compactMap({ $0.web }) {
            ponerScripts(w, navegar: true, sesion: pestanas.first { $0.web === w }?.sesionPorDevolver)
            // Todas las pestañas abiertas en ese sitio cambian a la vez.
            guard OcultarReglas.sitio(w.url?.absoluteString ?? "") == sitio else { continue }
            w.evaluateJavaScript(OcultarReglas.jsPoner(cosas, aviso: quedo ? aviso : "No pude guardarlo. Prueba otra vez."), in: nil, in: .defaultClient) { _ in }
        }
    }
    /// Lo que se tocó en la página. Solo cuenta si es del sitio que se ve y ahí se puede.
    fileprivate func alOcultar(_ d: [String: Any]) {
        guard let s = sitioAjustable, d["sitio"] as? String == s else { return }
        let l = Ocultos.shared.sitios
        if d["que"] as? String == "deshacer", let u = OcultarReglas.ultima(l, s) {
            cambiarOcultos(OcultarReglas.mostrar(u, en: s, l), s, aviso: "Ya se ve otra vez")
        } else if d["que"] as? String == "ocultar" {
            guard let c = OcultarReglas.leer(d) else {
                cambiarOcultos(l, s, aviso: "No pude ocultar eso. Prueba con otra parte."); return
            }
            let n = OcultarReglas.ocultar(c, en: s, l)
            cambiarOcultos(n, s, aviso: "Oculto: " + (OcultarReglas.cosas(n, s).last?.nombre ?? ""))
        }
    }

    // MARK: - Pestañas como Safari (PestanasReglas, Juan 17-dic-2026)

    /// Soltar la barra después de deslizarla: a la vecina, a una nueva o a quedarse.
    func ir(_ s: PestanasReglas.Soltar) {
        switch s {
        case .quedarse: return
        case .ir(let i): elegir(i)
        case .nueva: Macro.shared.pausar(); nuevaPestana(); pedirBusqueda = true   // como Safari: lista para escribir
        }
    }

    /// El botón de pestañas: primero la foto de la que se ve, después la cuadrícula.
    func mostrarPestanas() {
        if pestanas.indices.contains(actual) { fotografiar(pestanas[actual], web) }
        verPestanas = true
    }

    /// La miniatura de una pestaña (chica, solo en memoria). Con la pausa de privacidad a la vista no hay foto.
    private func fotografiar(_ p: Pestana, _ w: WKWebView) {
        guard privada == nil, w.bounds.width > 0, w.url != nil else { if privada != nil { fotos[p.id] = nil }; return }
        let libre = privadaLiberada
        let c = WKSnapshotConfiguration()
        c.snapshotWidth = NSNumber(value: Double(min(w.bounds.width, 360)))
        let id = p.id
        Navegador.foto(w, c, liberada: libre) { [weak self] img in
            guard let self, self.pestanas.contains(where: { $0.id == id }) else { return }
            self.fotos[id] = img
        }
    }

    /// Un enlace web que llega de otra app (Alma como navegador por defecto, o «Abrir en Alma»): una página de Spacio AM va a
    /// la pestaña de Alma; cualquier otra, directo a esa dirección en una pestaña nueva (como Safari).
    func abrirEntrante(_ e: PestanasReglas.Entrante) {
        verPestanas = false
        switch e {
        case .enAlma(let u): cargarEnAlma(u)
        case .nueva(let u):
            Macro.shared.pausar()
            var r = pestanas[actual].rastro   // si un agente acababa de actuar, el enlace pudo abrirlo él
            r.llego(Date())
            nuevaPestana(u)
            pestanas[actual].rastro = r
        }
    }

    /// Un agente (las manos, la Macro, la voz) va a cambiar la página que se ve: lo que se abra no es de la persona.
    func actuoAgente() { pestanas[actual].rastro.actuoAgente(Date()) }
    /// En la pestaña prestada, aunque no sea la que se ve.
    func actuoAgente(en w: WKWebView) { pestanas.first { $0.web === w }?.rastro.actuoAgente(Date()) }

    /// El botón Navegador del inicio: vuelve a la pestaña donde quedaste; sin ninguna, abre una con Google.
    func abrirNavegador() {
        let ultima = ultimaDeNavegar.flatMap { id in pestanas.firstIndex { $0.id == id } }
        switch SalidaReglas.alNavegador(pestanas.dropFirst().map { $0.url }, motivos: pestanas.dropFirst().map { $0.motivo }, ultima: ultima) {
        case .ir(let i): if i == actual { desencoger() } else { irA(i) }
        case .lista(let i): avisada = pestanas[i].id; mostrarPestanas()
        case .nueva: nuevaPestana()
        }
    }

    /// Una página guardada que la persona tocó en Tus mundos: en su pestaña si sigue abierta, o en una nueva.
    func abrirDeMundos(_ direccion: String) {
        guard let u = URL(string: direccion) else { return }
        verPestanas = false
        if let i = pestanas.indices.first(where: { $0 > 0 && pestanas[$0].url == direccion }) { elegir(i); return }
        Macro.shared.pausar()
        nuevaPestana(u)
        pestanas[actual].rastro.escribio(Date())
    }

    /// Una página de Spacio AM que abre la app (una conversación del Hub): va en la pestaña de Alma.
    func cargarEnAlma(_ u: URL) {
        irA(0)
        web.load(URLRequest(url: u))
    }

    /// El inicio pedido desde una pestaña de navegar: a la de Alma, tal como estaba; con encargo (?conv=…, #ajustes), se carga.
    private func inicioEnAlma(_ u: URL) {
        if (u.query ?? "").isEmpty, !InicioVivoReglas.fragmentoConEncargo(u) { irAlInicio() } else { cargarEnAlma(u) }
    }

    /// Dónde se carga una dirección: desde la pestaña de Alma, lo que no es de Spacio AM se abre en una pestaña nueva.
    private func cargar(_ u: URL) {
        if actual > 0, Navegador.esInicio(u) { inicioEnAlma(u); return }
        if actual == 0, !NavegadorReglas.esDeSpacio(u.host) { nuevaPestana(u) } else { cargarAqui(u) }
    }
    /// Otra dirección en la pestaña que se ve. Si todavía no había podido despertar, ahora espera por esta: lo guardado de la
    /// anterior (su historial y su sesión) ya no vale, y «otra vez» abre la nueva.
    private func cargarAqui(_ u: URL) {
        if let p = pestanas.first(where: { $0.web === web }), p.dormida != nil {
            p.dormida = Pestana.Dormida(url: u, titulo: "", estado: nil, agente: nil, sesion: nil)
            p.fallo = false; p.intento = nil
            fallas[p.url] = nil
            marcar(p, nil); vigilarCarga(p)
            if p.sesionPorDevolver != nil { p.sesionPorDevolver = nil; ponerScripts(web, navegar: true) }
            direccion = u.absoluteString
        }
        web.load(URLRequest(url: u))
    }

    /// Las pestañas de navegar se guardan (solo su dirección) para la próxima vez que se abra la app.
    func guardarPestanas() {
        let urls = pestanas.dropFirst().map { $0.url }.filter { NavegadorReglas.seGuarda($0) }
        UserDefaults.standard.set(Array(urls.prefix(NavegadorReglas.pestanasTope)), forKey: Navegador.clavePestanas)
        fallas = SalidaReglas.soloAbiertas(fallas, Array(urls))
    }

    static let posiciones = ["tl", "tc", "tr", "ml", "mr", "bl", "bc", "br"]

    /// En cada página: avisa cuando se activa o se suelta un cuadro de texto (posición y texto; nunca el de una contraseña)
    /// y deja window.__almaPoner(texto) para que Alma escriba en él.
    static let scriptCampo = """
    (function(){
      if (window.__almaCampoOk) return; window.__almaCampoOk = true;
      function editable(e){ if(!e) return false; if(e.isContentEditable) return true; var t=e.tagName;
        if(t==='TEXTAREA') return !e.readOnly && !e.disabled; if(t!=='INPUT') return false;
        var ty=(e.type||'text').toLowerCase(); return ['text','search','email','url','tel','password','number'].indexOf(ty)>=0 && !e.readOnly && !e.disabled; }
      function val(e){ return e.isContentEditable ? e.innerText : e.value; }
      var PRIV=/(one.?time|otp|2fa|mfa|verification.?code|c[oó]digo de (verificaci|segur|acceso)|security.?code|cvv|cvc|csc|card.?num|cc.?num|cc.?exp|tarjeta|password|contrase|passcode|\\bpin\\b)/i;
      function privado(e){ if((e.type||'')==='password') return true; var ac=(e.getAttribute('autocomplete')||'').toLowerCase();
        if(/current-password|new-password|one-time-code|cc-/.test(ac)) return true;
        return PRIV.test([e.name,e.id,e.placeholder,e.getAttribute('aria-label')].join(' ')); }
      function enviar(e,on){ try { var r=e.getBoundingClientRect(), clave=privado(e);
        webkit.messageHandlers.almaCampo.postMessage({ on:on, x:r.left, y:r.top, w:r.width, h:r.height, clave:clave,
          texto: on && !clave ? String(val(e)||'').slice(0,6000) : '',
          etiqueta: String(e.getAttribute('aria-label')||e.placeholder||e.name||'').slice(0,120) }); } catch(x){} }
      document.addEventListener('focusin', function(ev){ var e=ev.target; if(editable(e)){ window.__almaCampo=e; enviar(e,true); } }, true);
      document.addEventListener('focusout', function(ev){ var e=ev.target; setTimeout(function(){ if(!editable(document.activeElement)) enviar(e,false); }, 150); }, true);
      var t=0; document.addEventListener('input', function(ev){ if(ev.target===window.__almaCampo){ clearTimeout(t); t=setTimeout(function(){ enviar(ev.target,true); }, 350); } }, true);
      window.__almaPoner = function(txt){ var e=window.__almaCampo; if(!e) return false; e.focus();
        if(e.isContentEditable){ var s=getSelection(), r=document.createRange(); r.selectNodeContents(e); s.removeAllRanges(); s.addRange(r); document.execCommand('insertText', false, txt); }
        else { var p=e.tagName==='TEXTAREA'?HTMLTextAreaElement.prototype:HTMLInputElement.prototype; Object.getOwnPropertyDescriptor(p,'value').set.call(e,txt);
          e.dispatchEvent(new Event('input',{bubbles:true})); e.dispatchEvent(new Event('change',{bubbles:true})); }
        return true; };
    })();
    """

    /// Escribe en el cuadro de texto activo (lo que respondió Alma).
    func ponerEnCampo(_ texto: String) {
        guard let d = try? JSONSerialization.data(withJSONObject: [texto]), let j = String(data: d, encoding: .utf8) else { return }
        web.evaluateJavaScript("window.__almaPoner && __almaPoner(\(j)[0])")
        web.evaluateJavaScript(DormirReglas.jsEscribi, in: nil, in: .defaultClient) { _ in }   // hay algo escrito: no se duerme
    }

    /// La posición que dejaron las web apps (cookie compartida de .spacioam.com).
    func leerPosicion() {
        web.configuration.websiteDataStore.httpCookieStore.getAllCookies { [weak self] cs in
            guard let v = cs.first(where: { $0.name == "sa_nav_pos" && $0.domain.hasSuffix("spacioam.com") })?.value,
                  Navegador.posiciones.contains(v) else { return }
            DispatchQueue.main.async { self?.posAlma = v }
        }
    }

    /// Alma cambió de lugar en la app: se guarda también para las web apps.
    func guardarPosicion(_ p: String) {
        guard Navegador.posiciones.contains(p) else { return }
        posAlma = p
        if let c = HTTPCookie(properties: [.domain: ".spacioam.com", .path: "/", .name: "sa_nav_pos", .value: p, .secure: "TRUE",
                                           .expires: Date().addingTimeInterval(365 * 86400)]) {
            web.configuration.websiteDataStore.httpCookieStore.setCookie(c)
        }
    }

    /// Alma vuelve al centro del inicio (se llevó hacia un lado pero no se buscó nada).
    func almaAlCentro() {
        guard enInicio else { return }
        web.evaluateJavaScript("window.SANav && SANav.escena(null)")
    }

    /// Captura de lo que se ve en el navegador, lista para Alma (JPEG chico en data URL). Nunca durante la pausa de
    /// privacidad: con una contraseña, un código, una tarjeta o un captcha a la vista no sale ninguna captura.
    func captura(_ fin: @escaping (String?) -> Void) {
        guard privada == nil else { fin(nil); return }
        let c = WKSnapshotConfiguration()
        c.snapshotWidth = NSNumber(value: Double(min(web.bounds.width, 430)))
        Navegador.foto(web, c, liberada: privadaLiberada) { img in
            guard let img, let d = img.jpegData(compressionQuality: 0.7) else { fin(nil); return }
            fin("data:image/jpeg;base64," + d.base64EncodedString())
        }
    }

    /// Configuración compartida por el visor y el panel de Alma (misma sesión, micrófono y video en línea).
    static func configuracion() -> WKWebViewConfiguration {
        let c = WKWebViewConfiguration()
        c.websiteDataStore = .default()
        c.allowsInlineMediaPlayback = true
        c.mediaTypesRequiringUserActionForPlayback = []
        // Se presenta exactamente como Safari: Google (y otros) no dejan entrar si ven un visor dentro de una app
        // («This browser or app may not be secure»). Las páginas de Spacio AM reconocen la app por el puente, no por esto.
        c.applicationNameForUserAgent = Navegador.firmaSafari
        return c
    }

    /// El final del agente de Safari de esta versión de iOS: «Version/26.0 Mobile/15E148 Safari/604.1» en el iPhone,
    /// «Version/26.0 Safari/605.1.15» en el iPad (que se presenta como Mac, igual que Safari).
    static var firmaSafari: String {
        let v = ProcessInfo.processInfo.operatingSystemVersion
        let ver = "Version/\(v.majorVersion).\(v.minorVersion)"
        return UIDevice.current.userInterfaceIdiom == .pad ? ver + " Safari/605.1.15" : ver + " Mobile/15E148 Safari/604.1"
    }

    /// ¿La página es de Spacio AM y trae a Alma (la roca)? Entonces la burbuja de la app se esconde. Si la página de Spacio AM
    /// no puso su roca (webSinRoca), la app muestra la suya.
    var esSpacio: Bool { esDominioSpacio && !webSinRoca }
    var esDominioSpacio: Bool {
        // Mientras la app abre (todavía sin dirección) se asume Spacio AM: así la burbuja no aparece un instante sola.
        guard let h = URL(string: direccion)?.host?.lowercased() else { return true }
        return h == "spacioam.com" || h.hasSuffix(".spacioam.com")
    }
    /// ¿La página puso su roca? La de sa-nav (#sa-nav-root) o una roca suelta (SANav.roca, .san-rock).
    static let jsHayRoca = "!!document.querySelector('#sa-nav-root, .san-rock')"
    /// Revisa la página ya cargada; si todavía no la ve, vuelve a mirar (sa-nav se monta un poco después de cargar).
    func revisarRoca(_ intento: Int = 0) {
        guard esDominioSpacio, !enInicio else { if webSinRoca { webSinRoca = false }; return }
        web.evaluateJavaScript(Navegador.jsHayRoca) { [weak self] r, _ in
            guard let self else { return }
            if (r as? Bool) ?? true { if self.webSinRoca { self.webSinRoca = false }; return }
            if intento < 3 { DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak self] in self?.revisarRoca(intento + 1) } }
            else if !self.webSinRoca { self.webSinRoca = true }
        }
    }

    /// Lee la marca de la página ya cargada (<meta name="alma-borde">). Las páginas de fuera ni se miran: quedan como estaban.
    func revisarBorde() {
        let w = web
        guard NavegadorReglas.esDeSpacio(w.url?.host) else { if bordeCompleto { bordeCompleto = false }; return }
        w.evaluateJavaScript(NavegadorReglas.jsBorde) { [weak self] r, _ in
            guard let self, self.web === w else { return }
            let si = NavegadorReglas.bordeCompleto(host: w.url?.host, meta: r as? String)
            if self.bordeCompleto != si { self.bordeCompleto = si }
        }
    }

    /// El inicio de la app (el inicio con Alma y Health): pantalla completa hasta arriba, roca al centro, chat y voz del inicio.
    /// Ya no decide la barra: toda página de Spacio AM va sin barra (PantallaPropiaReglas), esté o no en esta lista.
    static let pantallasCompletas = ["/alma/inicio.html", "/health/", "/health/index.html"]
    var enInicio: Bool {
        guard actual == 0 else { return false }   // en una pestaña de navegar nunca: una vacía o Health se quedaban sin salida
        guard let u = URL(string: direccion) else { return true }
        return u.host?.lowercased() == Navegador.inicio.host && Navegador.pantallasCompletas.contains { NavegadorReglas.mismaRuta($0, u.path) }
    }

    /// El inicio de verdad (Health cuenta en enInicio, pero también necesita cómo volver).
    var esElInicio: Bool { SalidaReglas.esElInicio(direccion: direccion, deAlma: actual == 0) }

    /// Lo que se escribe en la barra: una dirección o una búsqueda en Google. `persona`: lo escribió ella y le dio a ir. Todo lo
    /// demás (las manos, la Macro, la voz, un enlace alma://) no lo dice, y entonces la página no entra en sus mundos (MundoReglas).
    func abrir(texto: String, persona: Bool = false) {
        abrirTexto(texto)
        // La página se pide en seguida, pero iOS pregunta por ella después: aquí ya se sabe en qué pestaña quedó.
        if persona { pestanas[actual].rastro.escribio(Date()) } else { actuoAgente() }
    }
    private func abrirTexto(_ texto: String) {
        let t = texto.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return }
        if let u = URL(string: t), let s = u.scheme, ["http", "https"].contains(s.lowercased()) {
            cargar(u); return
        }
        if !t.contains(" "), t.contains("."), let u = URL(string: "https://" + t) {
            cargar(u); return
        }
        buscar(t)
    }
    func buscar(_ t: String) {
        var c = URLComponents(string: "https://www.google.com/search")!
        c.queryItems = [URLQueryItem(name: "q", value: t)]
        if let u = c.url { cargar(u) }
    }

    /// alma://abrir?u=https%3A%2F%2F… · alma://https://… · alma://github.com/…
    func abrir(desdeEnlace enlace: URL) {
        guard enlace.scheme?.lowercased() == "alma" else { return }
        if let c = URLComponents(url: enlace, resolvingAgainstBaseURL: false),
           let u = c.queryItems?.first(where: { $0.name == "u" || $0.name == "url" })?.value, !u.isEmpty {
            abrir(texto: u); return
        }
        var resto = enlace.absoluteString
        if let r = resto.range(of: "alma://") { resto = String(resto[r.upperBound...]) }
        if resto.hasPrefix("abrir") { resto = "" }
        if let d = resto.removingPercentEncoding, !d.isEmpty { abrir(texto: d) }
    }

    /// Al inicio de Alma: su pestaña (las de navegar quedan abiertas detrás) y, si andaba en otra página, el inicio: el
    /// estacionado si lo hay (sin cargar), si no, se carga.
    func irAlInicio() {
        irA(0)
        if inicioVivo != nil { volverAlInicio(); return }
        if !(web.url.map(Navegador.esInicio) ?? false) { cargarInicio() }   // también desde Health, o si no llegó a cargar
    }
    private func cargarInicio() {
        let p = pestanas[0]
        // Una página trabada tampoco deja entrar a la siguiente en su misma vista: se cambia la vista.
        if trabada, web === p.web {
            let vieja = web, nueva = WKWebView(frame: .zero, configuration: Navegador.configuracion())
            preparar(nueva); nueva.customUserAgent = vieja.customUserAgent
            objectWillChange.send()
            p.web = nueva; web = nueva; p.pedida = Navegador.inicio
            atar(); soltar(vieja)
        }
        if p.pedida != nil { p.pedida = Navegador.inicio; vigilarCarga(p) }
        marcar(p, nil)
        web.load(URLRequest(url: Navegador.inicio))
    }

    // MARK: - El inicio vivo (InicioVivoReglas; Hub Decisión 138)

    /// «‹» de la barra y «atrás» de la voz: el historial de la página; sin historial, el inicio estacionado.
    func atras() {
        if web.canGoBack { web.goBack(); return }
        if actual == 0, InicioVivoReglas.atrasEsInicio(puedeAtras: false, hayVivo: inicioVivo != nil) { volverAlInicio() }
    }

    private func atrasPosible(_ w: WKWebView) -> Bool {
        w.canGoBack || (w === web && actual == 0 && inicioVivo != nil)
    }

    /// Volver sin una navegación: destapar el estacionado o, si venció, soltarlo y cargar el inicio (lo tapa el Portal).
    private func volverAlInicio() {
        guard inicioVivo != nil else { return }
        if InicioVivoReglas.volverDestapa(estacionadoHace: estacionadoHace) { revelarInicio(); return }
        soltarInicio()
        cargarInicio()
    }

    private static var memoriaGB: Double { Double(ProcessInfo.processInfo.physicalMemory) / 1_073_741_824 }

    /// Lo que hace la pestaña de Alma con esta navegación de `webView` (la que se ve).
    private func queInicioVivo(_ a: WKNavigationAction, _ u: URL, _ webView: WKWebView) -> InicioVivoReglas.Que {
        InicioVivoReglas.decidir(desde: webView.url, hacia: u, inicio: Navegador.inicio, hayVivo: inicioVivo != nil,
                                 pestanaAlma: actual == 0, marcoPrincipal: a.targetFrame?.isMainFrame ?? true,
                                 metodo: a.request.httpMethod, atrasAdelante: a.navigationType == .backForward,
                                 cargando: webView.isLoading, memoriaGB: Navegador.memoriaGB, estacionadoHace: estacionadoHace)
    }

    /// Sale del inicio: el inicio queda vivo detrás y la página nueva se carga en otra vista, con la sesión de pestaña del
    /// inicio (sa-nav no la toma por otra app). El inicio sigue a la vista (la previa) hasta que la nueva pinta: nunca en blanco.
    private func estacionarInicio(_ q: URLRequest, hacia u: URL, sesion: [String: String]) {
        let vivo = web
        let capa = WKWebView(frame: .zero, configuration: Navegador.configuracion()); preparar(capa)
        if let js = InicioVivoReglas.jsSesion(sesion) {   // la sesión de pestaña y la marca de llegada desde el inicio
            capa.configuration.userContentController.addUserScript(WKUserScript(source: js, injectionTime: .atDocumentStart, forMainFrameOnly: true))
        }
        capa.customUserAgent = vivo.customUserAgent
        // Sin historial propio, deslizar desde el borde no tiene a dónde ir: este borde vuelve al inicio estacionado.
        let borde = UIScreenEdgePanGestureRecognizer(target: self, action: #selector(bordeAtras(_:))); borde.edges = .left
        borde.cancelsTouchesInView = false
        capa.addGestureRecognizer(borde)
        ponerPrevia(en: capa, TransicionReglas.previa(yaPinto: false, deslizando: false, conMiniatura: false))
        vivo.evaluateJavaScript(InicioVivoReglas.jsEstacionado)
        objectWillChange.send()
        inicioVivo = vivo; estacionadoEn = Date(); pestanas[0].web = capa; web = capa
        pestanas[0].pedida = u; pestanas[0].motivo = nil; vigilarCarga(pestanas[0])
        atar()
        capa.load(q)
    }

    /// Vuelve al inicio estacionado: en el mismo cuadro, tal como lo dejaste (sin carga, sin Portal, sin la apertura). La
    /// página de encima se desvanece encima en InicioVivoReglas.fundido con las barras quietas, y el inicio recibe
    /// «alma:volver-inicio» (InicioVivoReglas.jsVolvio), que también es el gancho del morph.
    /// B «Quietas, cae» (Juan, banco A/B/C del 18-dic-2026), la caída de vuelta: las barras nativas quietas y la roca del inicio
    /// cae a su lugar. Antes de cambiar de vista, mientras la de encima sigue en la ventana (responde rápido), se le pregunta
    /// dónde está su roca (jsRocaRect); con la respuesta, o a los esperaRoca, todo pasa en el mismo cuadro: la foto con un hueco
    /// donde estaba esa roca, el inicio a la vista y «alma:volver-inicio» con cae. Así nunca se ven dos rocas. Sin respuesta, o
    /// con el Portal tapando una carga (su círculo ya aterriza en la roca, Decisión 105), la foto va entera y cae: false.
    /// Hub Decisión 156 (docs/decisiones/156-volver-quietas-cae.md).
    private func revelarInicio() {
        guard inicioVivo != nil, !revelando else { return }
        revelando = true
        let capa = web
        var listo = false
        let seguir: (InicioVivoReglas.Roca) -> Void = { [weak self, weak capa] roca in
            guard !listo else { return }; listo = true
            guard let self else { return }
            self.revelando = false
            guard let capa, capa === self.web else { return }
            self.destapar(capa, roca: roca)
        }
        capa.evaluateJavaScript(InicioVivoReglas.jsRocaRect) { r, e in seguir(InicioVivoReglas.roca(r, error: e != nil)) }
        DispatchQueue.main.asyncAfter(deadline: .now() + InicioVivoReglas.esperaRoca) { seguir(.sinRespuesta) }
    }

    /// El cambio de vista de revelarInicio, en un solo cuadro.
    private func destapar(_ capa: WKWebView, roca rocaArriba: InicioVivoReglas.Roca) {
        guard let vivo = inicioVivo else { return }
        let desde = capa.url
        let foto = capa.snapshotView(afterScreenUpdates: false)
        // La foto va justo donde estaba la página de encima (en la ventana), sin estirarse al tamaño del inicio: Progreso no
        // llega hasta arriba (área segura, isla, pestañas del iPad) y el inicio sí. Así el hueco cae sobre su roca.
        let marco = capa.window != nil ? capa.convert(capa.bounds, to: nil) : nil
        let habiaPortal = cargaTapada
        objectWillChange.send()
        inicioVivo = nil; pestanas[0].web = vivo; web = vivo
        pestanas[0].pedida = nil; pestanas[0].motivo = nil
        previaDice(.seFue)
        if cargaTapada { cargaTapada = false; Portal.shared.descubrir(hacia: puntoRoca?()) }
        atar(); revisarRoca()
        let roca = puntoRoca?().map { (x: Double($0.x), y: Double($0.y)) }
        let cae = !habiaPortal && InicioVivoReglas.cae(rocaArriba, conFoto: foto != nil)
        if let foto {
            if let marco { foto.frame = marco; aLaVentana(foto, en: vivo, marco: marco) }
            else { foto.frame = vivo.bounds; foto.autoresizingMask = [.flexibleWidth, .flexibleHeight] }
            if cae, case .en(let h) = rocaArriba {
                let m = CAShapeLayer(), b = foto.bounds
                let camino = UIBezierPath(rect: b); camino.append(UIBezierPath(ovalIn: CGRect(x: h.x, y: h.y, width: h.w, height: h.h)))
                m.frame = b; m.path = camino.cgPath; m.fillRule = .evenOdd
                foto.layer.mask = m
            }
            vivo.addSubview(foto)
            UIView.animate(withDuration: InicioVivoReglas.fundido, delay: 0, options: [.curveEaseOut, .allowUserInteraction],
                           animations: { foto.alpha = 0 }, completion: { _ in foto.removeFromSuperview() })
        }
        avisarVolvio(vivo, InicioVivoReglas.jsVolvio(desde: Direcciones.limpia(desde), roca: roca, cae: cae))
        soltar(capa)
    }

    // MARK: - La previa (TransicionReglas): entre páginas, lo de antes sigue a la vista hasta que la nueva pinta

    /// Pone encima de `w` (una vista que todavía no tiene página) una imagen quieta. Se llama antes de cambiar `web`. Se queda
    /// con los toques (los descarta: la página de abajo todavía no se ve), no la lee VoiceOver y se quita de golpe, sin fundido.
    private func ponerPrevia(en w: WKWebView, _ que: TransicionReglas.Previa?, miniatura: UIImage? = nil) {
        var hecha: UIView?, marco: CGRect?
        switch que {
        case .suya?:
            guard let img = miniatura, img.size.width > 0 else { break }
            let caja = UIView(), v = UIImageView(image: img)
            caja.backgroundColor = UIColor(Color.almaFondo); caja.clipsToBounds = true
            v.translatesAutoresizingMaskIntoConstraints = false
            caja.addSubview(v)
            NSLayoutConstraint.activate([v.topAnchor.constraint(equalTo: caja.topAnchor), v.leadingAnchor.constraint(equalTo: caja.leadingAnchor),
                                         v.trailingAnchor.constraint(equalTo: caja.trailingAnchor),
                                         v.heightAnchor.constraint(equalTo: v.widthAnchor, multiplier: img.size.height / img.size.width)])
            hecha = caja
        case .anterior?, .tarjeta?:
            guard let ventana = web.window else { break }
            var m = web.convert(web.bounds, to: nil)
            if que == .tarjeta {
                // La página salió con el dedo: en su lugar está ahora la tarjeta, corrida lo que las separa.
                let dx = ArrastrePestanas.shared.dx, sep = ArrastrePestanas.separacion
                m.origin.x -= dx
                if let t = ventana.resizableSnapshotView(from: m.offsetBy(dx: dx < 0 ? sep : -sep, dy: 0), afterScreenUpdates: false, withCapInsets: .zero) {
                    let caja = UIView(); caja.backgroundColor = UIColor(Color.almaFondo); caja.addSubview(t)
                    hecha = caja
                }
            } else { hecha = web.snapshotView(afterScreenUpdates: false) }
            marco = m
        case nil: break
        }
        previaDice(.seFue)   // la de antes, después de tomar la imagen (puede ser justo lo que se veía)
        guard let foto = hecha else { return }
        foto.isUserInteractionEnabled = true; foto.accessibilityElementsHidden = true
        foto.frame = marco ?? w.bounds
        if marco == nil { foto.autoresizingMask = [.flexibleWidth, .flexibleHeight] }
        w.addSubview(foto)
        previa = foto; previaEntro = false
        soltarPrevia(foto, en: TransicionReglas.previaMaximo)
        if let marco { aLaVentana(foto, en: w, marco: marco) }
    }

    private func previaDice(_ s: TransicionReglas.Senal) {
        guard previa != nil else { return }
        if s == .entro { previaEntro = true }
        guard TransicionReglas.previaSeVa(s) else { return }
        previa?.removeFromSuperview(); previa = nil; previaEntro = false
    }

    /// El reloj del aparato: pase lo que pase en la página, esa imagen se quita.
    private func soltarPrevia(_ foto: UIView, en s: Double) {
        DispatchQueue.main.asyncAfter(deadline: .now() + s) { [weak self, weak foto] in
            guard let self, let foto, foto === self.previa else { return }
            self.previaDice(.seFue)
        }
    }

    /// La página nueva entró: se le pregunta cuándo dibujó.
    private func esperarPinta(_ w: WKWebView) {
        guard let foto = previa, foto.superview === w else { return }
        previaDice(.entro)
        soltarPrevia(foto, en: TransicionReglas.entroMaximo)
        w.callAsyncJavaScript(TransicionReglas.jsPinto, arguments: ["tope": TransicionReglas.pintaMaximo * 1000], in: nil, in: .defaultClient) { [weak self, weak w, weak foto] r in
            guard let self, let w, let foto, foto === self.previa else { return }
            if case .success = r { self.previaDice(.pinto); return }
            self.previaEntro = false   // esa página ya no está: vale la que viene en camino, si la hay
            self.previaDice(.sinRespuesta(cargando: w.isLoading))
        }
    }

    /// El inicio vuelve a la ventana en el siguiente ciclo de SwiftUI: entonces la foto pasa de la ventana al inicio, en el
    /// mismo lugar donde estaba la página de encima.
    private func aLaVentana(_ foto: UIView, en vivo: WKWebView, marco: CGRect, intento: Int = 0) {
        if vivo.window != nil { foto.frame = vivo.convert(marco, from: nil); return }
        guard intento < 15 else { return }
        DispatchQueue.main.async { [weak self, weak foto, weak vivo] in
            guard let self, let foto, let vivo, foto.superview === vivo else { return }
            self.aLaVentana(foto, en: vivo, marco: marco, intento: intento + 1)
        }
    }

    /// Un inicio con encargo (?conv=…, #reportes…), o uno viejo, se carga en la vista de encima: el estacionado se suelta.
    private func soltarInicio() {
        guard let v = inicioVivo else { return }
        inicioVivo = nil; soltar(v)
        puedeAtras = web.canGoBack
    }

    private func soltar(_ w: WKWebView) {
        w.stopLoading()
        w.navigationDelegate = nil; w.uiDelegate = nil
        w.configuration.userContentController.removeAllScriptMessageHandlers()
    }

    @objc private func pocaMemoria() { soltarInicio(); dormirLasQuietas(aprieto: true) }

    /// «alma:volver-inicio» se manda cuando la vista ya volvió a la ventana (SwiftUI la pone en el siguiente ciclo): antes,
    /// la página sigue escondida (document.hidden) y lo que pide al volver no correría. Si tarda, se manda igual (sa-nav
    /// guarda la marca y pide todo con el próximo «visible»).
    private func avisarVolvio(_ vivo: WKWebView, _ js: String, intento: Int = 0) {
        DispatchQueue.main.asyncAfter(deadline: .now() + (intento == 0 ? 0 : 0.016)) { [weak self, weak vivo] in
            guard let self, let vivo, vivo === self.web else { return }
            if vivo.window == nil, intento < 30 { self.avisarVolvio(vivo, js, intento: intento + 1); return }
            vivo.evaluateJavaScript(js)
        }
    }

    @objc private func bordeAtras(_ g: UIScreenEdgePanGestureRecognizer) {
        guard g.state == .ended, g.view === web, !web.canGoBack, actual == 0, inicioVivo != nil,
              InicioVivoReglas.bordeVuelve(dx: Double(g.translation(in: g.view).x), velocidad: Double(g.velocity(in: g.view).x)) else { return }
        volverAlInicio()
    }

    // MARK: - La barra que se esconde sola

    /// La pestañita (o lo que necesita la barra) la trae; si `esconder`, se vuelve a esconder sola si no la usas.
    func mostrarBarra(esconder: Bool = true) {
        relojBarra?.cancel(); relojBarra = nil
        if barraOculta { barraOculta = false }
        if esconder { esconderBarraLuego(6) }
    }

    /// En unos segundos, si nadie la está usando (no carga, no escribes, no se pidió buscar), la barra se esconde.
    func esconderBarraLuego(_ segundos: Double = 4) {
        relojBarra?.cancel()
        let w = DispatchWorkItem { [weak self] in
            guard let self, !self.cargando, !self.escribiendo, !self.pedirBusqueda, !self.pantallaPropia else { return }
            self.barraOculta = true
        }
        relojBarra = w
        DispatchQueue.main.asyncAfter(deadline: .now() + segundos, execute: w)
    }

    /// Bajar la página con el dedo (más de unos puntos, ya lejos de arriba) esconde la barra. Subir no la trae: eso es la pestañita.
    /// En el navegador, además, encoge los controles de abajo; ahí subir sí los trae.
    private func desplazo(y: CGFloat, alcance: CGFloat, dedo: Bool) {
        defer { ultimoY = y }
        if !pantallaPropia { encoge.mueve(y: Double(y), alcance: Double(alcance), dedo: dedo) }
        guard dedo, !barraOculta, !escribiendo, !pedirBusqueda, !pantallaPropia else { return }
        if y - ultimoY > 8 && y > 40 { relojBarra?.cancel(); relojBarra = nil; barraOculta = true }
    }
}

// MARK: - El cuadro de texto activo y la pausa de privacidad

extension Navegador: WKScriptMessageHandler {
    func userContentController(_ uc: WKUserContentController, didReceive m: WKScriptMessage) {
        if m.name == "almaEscribio" { pestanas.first { $0.web != nil && $0.web === m.webView }?.escribioEnMarco = true; return }
        if m.name == "almaMarco" {
            if let w = m.webView, SesionesAgentes.shared.esPrestada(w) { SesionesAgentes.shared.pestanas[.navegador]?.userContentController(uc, didReceive: m) }
            return
        }
        if m.name == "almaPrivada", let w = m.webView, SesionesAgentes.shared.esPrestada(w) {
            SesionesAgentes.shared.pestanas[.navegador]?.userContentController(uc, didReceive: m)   // la pausa vale igual para Los 4
        }
        guard m.webView === web else { return }   // solo la pestaña a la vista
        if m.name == "almaVideo" {
            if VideoCompleto.shared.mirada { revisarVideo() } else { comprobar { _ in } }   // volvió del historial: el detector no avisa solo
            VideoCompleto.shared.dijo(m.body, web)
            return
        }
        if m.name == "almaOcultar", m.frameInfo.isMainFrame, let d = m.body as? [String: Any] { alOcultar(d); return }
        if m.name == "almaPrivada", let d = m.body as? [String: Any] {
            if let s = NavegadorReglas.senales(d) { vio(s) }
            return
        }
        if m.name == "almaToque", let d = m.body as? [String: Any] { Macro.shared.vioToque(d); return }
        guard m.name == "almaCampo", let d = m.body as? [String: Any] else { return }
        guard (d["on"] as? Bool) == true else { campo = nil; return }
        let n = { (k: String) in CGFloat((d[k] as? NSNumber)?.doubleValue ?? 0) }
        campo = Campo(rect: CGRect(x: n("x"), y: n("y"), width: n("w"), height: n("h")), texto: d["texto"] as? String ?? "",
                      etiqueta: d["etiqueta"] as? String ?? "", clave: (d["clave"] as? Bool) ?? false)
    }
}

extension Navegador {
    /// «Listo» en el aviso «Te toca a ti»: Alma vuelve a ver esta página (un captcha a la vista no se salta).
    /// Se suelta el campo (sin cursor ahí, el «Listo» vale aunque el campo siga a la vista).
    /// `avisar`: en la pestaña prestada, Los 4 también lo saben (no, si vienen de decirlo ellos).
    func listoPrivada(avisar: Bool = true) {
        liberada = direccion; senales.enfocado = false; revisarPrivada()
        if avisar, SesionesAgentes.shared.esPrestada(web) { SesionesAgentes.shared.listo(.navegador) }
        web.evaluateJavaScript("(function(){var e=document.activeElement;if(e&&e.blur)e.blur()})()", in: nil, in: .defaultClient) { _ in }
    }
    /// Juan tocó «Listo» en esta página (las manos pueden leerla aunque el campo, ya lleno, siga a la vista).
    var privadaLiberada: Bool { liberada != nil && liberada == direccion }

    /// Lo que dice el detector de esta página. Si Juan volvió al campo o apareció una llave nueva, su «Listo» ya no vale.
    private func vio(_ s: NavegadorReglas.Senales) {
        if !NavegadorReglas.sigueListo(antes: senales, ahora: s) { liberada = nil }
        senales = s; revisarPrivada()
        VideoCompleto.shared.miro(); revisarVideo()
        // Lo privado apareció después de cargar: sale de sus mundos (MundoReglas.aparecioPrivado).
        if MundoReglas.hayPrivado(s), actual > 0, let u = web.url?.absoluteString { MundosGuardados.shared.aparecioPrivado(s, en: u, titulo: titulo) }
    }
    /// ¿Un video puede quedarse con toda la pantalla en esta página? (VideoCompletoReglas.admite)
    private func revisarVideo() {
        let u = web.url, host = u?.host ?? ""
        VideoCompleto.shared.admitir(VideoCompletoReglas.admite(
            navegar: actual > 0, mirada: VideoCompleto.shared.mirada, privada: !NavegadorReglas.seVe(senales, liberada: false),
            delicada: MundoReglas.esPrivada(host: host, ruta: u?.path ?? "", titulo: web.title ?? ""), prestada: SesionesAgentes.shared.esPrestada(web)))
    }
    /// Dónde está Juan, para contárselo a Alma: con la pausa, solo el sitio.
    var dondeVe: (titulo: String, direccion: String) { privada == nil ? (titulo, direccion) : ("", sitio) }

    /// Una llave que Juan todavía no dijo que copió.
    var llaveALaVista: Bool { senales.llave && !privadaLiberada }
    /// ¿Puede un agente cambiar esta página por otra? Con una llave a la vista, no (NavegadorReglas.corre).
    func siDejaSalir(_ fin: @escaping (Bool) -> Void) {
        guard !enInicio else { fin(true); return }
        let w = web
        Navegador.preguntar(w) { [weak self] s in
            guard let self, self.web === w else { fin(false); return }
            if let s { self.vio(s) }
            fin(NavegadorReglas.corre("abrir", self.senales, pausa: self.privada, listo: self.privadaLiberada))
        }
    }

    /// Lo que dice el detector de la página de ahora. nil: no contestó, falló o la página cambió mientras tanto.
    func comprobar(_ fin: @escaping (NavegadorReglas.Senales?) -> Void) {
        let w = web
        Navegador.preguntar(w) { [weak self] s in
            guard let self, self.web === w, let s else { fin(nil); return }
            self.vio(s); fin(s)
        }
    }

    /// Le pregunta al detector en este momento (lo pone si la página todavía no lo tiene). nil: no contestó o falló.
    static func preguntar(_ w: WKWebView, _ fin: @escaping (NavegadorReglas.Senales?) -> Void) {
        var listo = false
        let una: (NavegadorReglas.Senales?) -> Void = { s in if !listo { listo = true; fin(s) } }
        w.evaluateJavaScript(jsPrivada + "\n;(function(){try{return window.__almaPrivada()}catch(x){return null}})()", in: nil, in: .defaultClient) { r in
            if case .success(let v) = r { una(NavegadorReglas.senales(v)) } else { una(nil) }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { una(nil) }   // una página trabada no contesta nunca
    }
    /// La única foto de una página en la app: la que va a Alma y las miniaturas. La página dice justo antes y justo después si
    /// tiene algo privado; si lo tiene, si no contesta o si tarda, no hay foto (NavegadorReglas.seVe).
    static func foto(_ w: WKWebView, _ c: WKSnapshotConfiguration, liberada: Bool = false, _ fin: @escaping (UIImage?) -> Void) {
        var antes: NavegadorReglas.Senales?, img: UIImage?, listo = false
        let una: (UIImage?) -> Void = { i in if !listo { listo = true; fin(i) } }
        preguntar(w) { antes = $0 }
        w.takeSnapshot(with: c) { i, _ in
            img = i
            preguntar(w) { s in una(NavegadorReglas.seVe(antes, liberada: liberada) && NavegadorReglas.seVe(s, liberada: liberada) ? img : nil) }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 4) { una(nil) }
    }

    /// Se recalcula con cada aviso del detector y al cambiar de página (el «Listo» vale solo para la página donde se tocó).
    func revisarPrivada() {
        if let l = liberada, l != direccion { liberada = nil }
        let m = enInicio ? nil : NavegadorReglas.pausar(senales, liberada: liberada != nil)
        if m != privada { privada = m }
    }

    /// El detector de privacidad (mundo de la app, WKContentWorld.defaultClient). Mira solo lo que está en pantalla o tiene
    /// el cursor: un campo de contraseña, de código (one-time-code, OTP, 2FA), de tarjeta o un captcha («no soy un robot»,
    /// reCAPTCHA, hCaptcha, Turnstile, Arkose, PerimeterX, DataDome), y una llave en cualquier parte de la página (LlavesReglas:
    /// texto, campos, botones de copiar, marcos del mismo sitio). Solo dice sí o no, nunca un valor. __almaPrivada() lo dice al momento
    /// (lo usan las manos antes de leer o actuar) y __almaPrivadaVigilar() avisa a la app cada vez que cambia.
    /// Probado en un navegador de verdad: Pruebas/Navegador/pagina.mjs.
    /// Qué campo es de tarjeta lo dice además TarjetaCampos, la lista con la que la Tarjeta de Alma se llena (`campo`): todo lo que
    /// se puede llenar se detecta.
    static let jsPrivada = LlavesReglas.js + jsDetector + "\n" + TarjetaCampos.js
    static let jsDetector = #"""
(function(){
  if (window.__almaPrivada) return;
  var CODIGO = /(one.?time|\botp\b|2fa|mfa|verification.?code|verify.?code|c[oó]digo de verificaci[oó]n|c[oó]digo de acceso|c[oó]digo enviado|c[oó]digo sms|sms.?code|security.?code|totp|passcode|authenticator)/i;
  var TARJETA = /(card.?number|cardnumber|cc-?num|cc-?csc|cc-?exp|\bcvv\b|\bcvc\b|\bcsc\b|n[uú]mero de (la )?tarjeta|c[oó]digo de seguridad|fecha de vencimiento)/i;
  var CAPTCHA_SRC = /(recaptcha|hcaptcha|challenges\.cloudflare\.com|turnstile|arkoselabs|funcaptcha|captcha-delivery|px-cloud|px-captcha|geo\.captcha)/i;
  var PAGO_SRC = /(js\.stripe\.com|stripe\.network|braintreegateway|adyen|checkoutshopper|secure\.checkout|paypal\.com\/.*(card|checkout)|mercadopago|recurly|chargify)/i;
  var HUMANO = /(verify (that )?you are (a )?human|are you a robot|i'?m not a robot|not a robot|no soy un robot|verifica(r)? que (eres|sos) (un )?humano|confirma que (eres|sos) (un )?humano|demuestra que eres humano|press (and|&) hold|mant[eé]n presionado)/i;
  function vis(e) {
    var r = e.getBoundingClientRect(); if (r.width < 2 || r.height < 2) return false;
    var s = getComputedStyle(e); if (s.visibility === 'hidden' || s.display === 'none' || +s.opacity < 0.05) return false;
    return r.bottom > 0 && r.top < innerHeight && r.right > 0 && r.left < innerWidth;
  }
  function pista(e) {
    var l = ''; try { if (e.labels && e.labels[0]) l = e.labels[0].textContent; } catch (x) {}
    return [e.name, e.id, e.placeholder, e.getAttribute('aria-label'), l].join(' ');
  }
  function tipo(e) {
    var ty = (e.type || '').toLowerCase(), ac = (e.getAttribute('autocomplete') || '').toLowerCase();
    if (ty === 'password' || /current-password|new-password/.test(ac)) return 'clave';
    if (/one-time-code/.test(ac)) return 'codigo';
    if (/cc-(number|csc|exp)/.test(ac)) return 'tarjeta';
    if (ty === 'hidden' || ty === 'checkbox' || ty === 'radio' || ty === 'submit' || ty === 'button') return '';
    var p = pista(e);
    if (TARJETA.test(p)) return 'tarjeta';
    if (CODIGO.test(p)) return 'codigo';
    return '';
  }
  /* tipo, más los nombres con los que la Tarjeta de Alma llena (TarjetaCampos): «security code» junto a un número de tarjeta es de ella. */
  function campo(e) {
    var t = tipo(e);
    if (t === 'clave' || t === 'tarjeta' || /one-time-code/.test((e.getAttribute('autocomplete') || '').toLowerCase()) || /^(hidden|checkbox|radio|submit|button)$/i.test(e.type || '')) return t;
    return typeof window.__almaCampoTarjeta === 'function' && window.__almaCampoTarjeta(e) ? 'tarjeta' : t;
  }
  /* El sello de reCAPTCHA invisible no es una prueba. */
  function marco(f) {
    var src = (f.getAttribute('src') || '') + ' ' + (f.getAttribute('title') || '');
    if (/size=invisible/.test(src) || f.closest('.grecaptcha-badge')) return '';
    if (CAPTCHA_SRC.test(src) || /captcha|challenge/i.test(f.getAttribute('title') || '')) return 'captcha';
    return PAGO_SRC.test(src) ? 'tarjeta' : '';
  }
  var CAJAS = '.g-recaptcha,.h-captcha,.cf-turnstile,#px-captcha,#challenge-form,#challenge-stage,[data-sitekey]';
  function caja(c) { return c.getAttribute('data-size') !== 'invisible' && !c.closest('.grecaptcha-badge'); }
  function cajita(e) { return e.tagName === 'INPUT' && e.maxLength === 1 && e.type !== 'hidden'; }
  /* Una llave no siempre es texto suelto: va en un campo, detrás de un botón de copiar, en un marco o en un componente. */
  var COPIAR = '[data-clipboard-text],[data-clipboard],[data-copy],[data-copy-text],[data-copy-value],[data-value],[data-secret],[data-token],[data-key],[data-api-key],clipboard-copy,button,[role=button],a[title],a[aria-label]';
  var DE_COPIAR = ['data-clipboard-text', 'data-clipboard', 'data-copy', 'data-copy-text', 'data-copy-value', 'data-value', 'data-secret', 'data-token', 'data-key', 'data-api-key', 'value', 'title', 'aria-label'];
  /* Se dibuja, aunque haya que bajar para verlo. */
  function pintado(e) { var r = e.getBoundingClientRect(); return r.width >= 2 && r.height >= 2 && getComputedStyle(e).visibility !== 'hidden'; }
  function cerca(e) {
    var s = '';
    for (var p = e.parentElement, i = 0; p && i < 4; p = p.parentElement, i++) { var x = p.innerText || p.textContent || ''; if (x.length > 200) break; s = x; }
    return s;
  }
  function llaveEn(e, v) {
    if (!__almaLlaves.quiza(v)) return false;
    return __almaLlaves.hay(v) || __almaLlaves.hay((cerca(e) + ' ' + pista(e)).slice(-100) + ' ' + v);
  }
  /* «data-key» y «data-value» también son números de la propia página: ahí solo cuenta una llave con su forma. */
  function llaveEnBoton(e) { return DE_COPIAR.some(function (a) { var v = e.getAttribute(a); return !!v && (a === 'data-key' || a === 'data-value' ? __almaLlaves.hay(v) : llaveEn(e, v)); }); }
  function llaveEnRaiz(d) {
    var es = function (e) { return pintado(e) && llaveEn(e, e.value); };
    if (d !== document) {
      var t = d.body ? d.body.innerText : Array.prototype.map.call(d.children || [], function (x) { return x.innerText || ''; }).join('\n');
      if (__almaLlaves.hay(String(t || '').slice(0, 200000))) return true;
    }
    return Array.prototype.some.call(d.querySelectorAll('input,textarea'), es)
      || Array.prototype.some.call(d.querySelectorAll(COPIAR), function (e) { return llaveEnBoton(e) && pintado(e); });
  }
  /* La página, sus marcos del mismo sitio a la vista y sus componentes abiertos (shadow DOM). */
  function raices() {
    var l = [document];
    for (var i = 0; i < l.length && l.length < 40; i++) {
      Array.prototype.forEach.call(l[i].querySelectorAll('*'), function (e) {
        if (e.shadowRoot) l.push(e.shadowRoot);
        else if (e.tagName === 'IFRAME' || e.tagName === 'FRAME') { var d = null; try { d = e.contentDocument; } catch (x) {} if (d && d.body && pintado(e)) l.push(d); }
      });
    }
    return l;
  }
  /* ¿Hay algo privado dentro de `raiz`, se vea o no? La misma lista del detector, para lo que se quiere ocultar (OcultarReglas). */
  window.__almaPrivadaEn = function (raiz) {
    function todos(s) { var l = Array.prototype.slice.call(raiz.querySelectorAll(s)); if (raiz.matches(s)) l.push(raiz); return l; }
    var campos = todos('input,textarea');
    if (campos.some(function (e) { return campo(e) || llaveEn(e, e.value); }) || todos(COPIAR).some(llaveEnBoton)) return true;
    if (campos.some(cajita) && Array.prototype.filter.call(document.querySelectorAll('input'), cajita).length >= 4) return true;
    if (todos('iframe').some(marco) || todos(CAJAS).some(caja)) return true;
    var t = '', junto = '', n, w = document.createTreeWalker(raiz, 5, { acceptNode: function (x) { return x.nodeType === 1 && /^(SCRIPT|STYLE|NOSCRIPT|TEMPLATE)$/.test(x.tagName) ? 2 : 1; } });
    while (t.length < 20000 && (n = w.nextNode())) if (n.nodeType === 3 && n.data.trim()) { t += n.data + ' '; junto += n.data; }
    return __almaLlaves.hay(t) || __almaLlaves.hay(junto) || HUMANO.test(t.slice(0, 3000));
  };
  function estado() {
    var o = { clave: false, codigo: false, tarjeta: false, captcha: false, llave: false, enfocado: false };
    var act = document.activeElement, cajitas = 0;
    var campos = document.querySelectorAll('input,textarea');
    for (var i = 0; i < campos.length; i++) {
      var e = campos[i], t = campo(e), foco = e === act;
      if (!t && e.tagName === 'INPUT' && e.maxLength === 1 && vis(e)) cajitas++;   // el código en cajitas de una cifra
      if (!t || !(foco || vis(e))) continue;
      o[t] = true; if (foco) o.enfocado = true;
    }
    if (cajitas >= 4) o.codigo = true;
    var marcos = document.querySelectorAll('iframe');
    for (var j = 0; j < marcos.length; j++) { var m = marco(marcos[j]); if (m && vis(marcos[j])) o[m] = true; }
    var cajas = document.querySelectorAll(CAJAS);
    for (var k = 0; k < cajas.length; k++) if (caja(cajas[k]) && vis(cajas[k])) o.captcha = true;
    var b = document.body ? String(document.body.innerText || '') : '';
    o.llave = __almaLlaves.hay(b.slice(0, 400000)) || __almaLlaves.hay(document.title) || raices().some(llaveEnRaiz);
    if (!o.captcha && HUMANO.test(document.title + ' ' + b.slice(0, 3000))) o.captcha = true;
    return o;
  }
  window.__almaPrivada = function () {
    var o = estado();
    o.motivo = o.captcha ? 'captcha' : o.llave ? 'llave' : o.clave ? 'clave' : o.codigo ? 'codigo' : o.tarjeta ? 'tarjeta' : '';
    return o;
  };
  window.__almaPrivadaVigilar = function () {
    if (window.__almaPrivadaVigila) return; window.__almaPrivadaVigila = true;
    var antes = '', reloj = 0;
    function avisar() {
      reloj = 0;
      var o = estado(), firma = JSON.stringify(o);
      if (firma === antes) return; antes = firma;
      try { webkit.messageHandlers.almaPrivada.postMessage(o); } catch (x) {}
      if (window.__almaOcultos) __almaOcultos.pausa(o.captcha || o.llave || o.clave || o.codigo || o.tarjeta);   // con algo privado, nada queda oculto
    }
    function luego() { if (!reloj) reloj = setTimeout(avisar, 250); }
    document.addEventListener('focusin', luego, true);
    document.addEventListener('focusout', luego, true);
    document.addEventListener('input', luego, true);
    addEventListener('scroll', luego, true);
    addEventListener('resize', luego);
    try { new MutationObserver(luego).observe(document.documentElement, { childList: true, subtree: true, characterData: true, attributes: true, attributeFilter: ['type', 'style', 'class', 'hidden', 'src'] }); } catch (x) {}
    setInterval(avisar, 2000);
    avisar();
  };
})();
"""#
}

// MARK: - El dedo de la persona

/// Avisa que un dedo de verdad tocó la página y se aparta en seguida: no toma el toque ni le quita nada a la página. Es la prueba
/// de que lo que se abre es de la persona (MundoReglas.Rastro): un clic hecho con JavaScript nunca pasa por aquí. También dice que Juan tiene la pestaña de un agente (EntrarReglas).
final class DedoEnPagina: UIGestureRecognizer {
    private let alTocar: () -> Void
    init(_ alTocar: @escaping () -> Void) {
        self.alTocar = alTocar
        super.init(target: nil, action: nil)
        cancelsTouchesInView = false; delaysTouchesBegan = false; delaysTouchesEnded = false
    }
    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        alTocar()
        state = .failed
    }
}

// MARK: - Navegación

extension Navegador: WKNavigationDelegate {
    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction, preferences: WKWebpagePreferences,
                 decisionHandler: @escaping (WKNavigationActionPolicy, WKWebpagePreferences) -> Void) {
        // PedidosYa en el iPhone va como en una computadora (NavegadorReglas.escritorio): el agente se cambia antes de
        // pedir la página (se cancela y se vuelve a pedir, ya con el agente nuevo) y la página se muestra en modo escritorio.
        if navigationAction.targetFrame?.isMainFrame ?? true, let u = navigationAction.request.url, NavegadorReglas.esWeb(u.scheme?.lowercased() ?? "") {
            let v = ProcessInfo.processInfo.operatingSystemVersion
            let telefono = UIDevice.current.userInterfaceIdiom == .phone
            if let nuevo = NavegadorReglas.cambioDeAgente(host: u.host ?? "", actual: webView.customUserAgent, telefono: telefono, metodo: navigationAction.request.httpMethod,
                                                          atrasAdelante: navigationAction.navigationType == .backForward,
                                                          escritorio: NavegadorReglas.agenteEscritorio(mayor: v.majorVersion, menor: v.minorVersion)) {
                webView.customUserAgent = nuevo.isEmpty ? nil : nuevo
                decisionHandler(.cancel, preferences)
                webView.load(navigationAction.request)
                return
            }
            if telefono, NavegadorReglas.escritorio(u.host ?? "") { preferences.preferredContentMode = .desktop }
        }
        // El inicio nunca se carga en una pestaña de navegar (PestanasReglas.esInicio): un enlace o un salto hacia él va a la de Alma.
        if navigationAction.targetFrame?.isMainFrame ?? true, let u = navigationAction.request.url, Navegador.esInicio(u),
           pestanas.dropFirst().contains(where: { $0.web === webView }) {
            decisionHandler(.cancel, preferences)
            if let p = pestanas.dropFirst().first(where: { $0.web === webView }), SalidaReglas.rebota(vacia: p.vacia, tocado: navigationAction.navigationType == .linkActivated) {
                p.fallo = true; marcar(p, .alInicio); return
            }
            if webView === web { inicioEnAlma(u) }
            return
        }
        // Sitio seguro (Find by ALMA; Hub Decisión 097): en una pestaña de navegar, un sitio no seguro no se abre sin el sí de
        // Juan. Se detiene, se le dicen los riesgos y él decide (Volver · Entrar de todos modos). Una sola regla: SitioSeguroReglas.
        if navigationAction.targetFrame?.isMainFrame ?? true, let u = navigationAction.request.url,
           pestanas.dropFirst().contains(where: { $0.web === webView }),
           let j = SitioSeguroReglas.preguntar(u.absoluteString, permitidos: sitiosPermitidos) {
            if let p = pestanas.first(where: { $0.web === webView }) {
                p.fallo = true   // si estaba despertando, no insiste: espera la respuesta
                if p.vacia { marcar(p, .noSegura) }
            }
            decisionHandler(.cancel, preferences)
            preguntarSitio(j, u, webView)
            return
        }
        Navegador.decidir(navigationAction) { [weak self] pol in
            // Una pestaña que todavía no abrió y termina en un archivo o en otra app: no queda en blanco sin decirlo.
            if pol == .cancel, navigationAction.targetFrame?.isMainFrame ?? true, let p = self?.pestanas.first(where: { $0.web === webView }), p.vacia {
                p.fallo = true; self?.marcar(p, .noEsPagina)
            }
            let seguir: () -> Void = { [weak self] in
                if pol != .cancel, navigationAction.targetFrame?.isMainFrame == true { self?.alSalirHacia(navigationAction, webView) }
                if pol != .cancel, webView === self?.web, navigationAction.targetFrame?.isMainFrame ?? true, let u = navigationAction.request.url, self?.taparCarga(hacia: u) == true {
                    // solo hacia el inicio: el círculo aterriza en su roca con el color del fundido (El arranque, ArranqueReglas)
                    let t = self?.tonoHacia(u) ?? .claro
                    self?.cargaTapada = true; Portal.shared.cubrir(desde: self?.rocaPortal?(), tono: t, inicio: true)
                }
                decisionHandler(pol, preferences)
            }
            // El inicio vivo (Hub Decisión 138): salir del inicio lo estaciona; volver lo destapa sin cargarlo de cero.
            guard pol != .cancel, let self, webView === self.web, let u = navigationAction.request.url else { seguir(); return }
            switch self.queInicioVivo(navigationAction, u, webView) {
            case .nada: seguir()
            case .revelar: self.revelarInicio(); decisionHandler(.cancel, preferences)
            case .soltar: self.soltarInicio(); seguir()   // esta vista carga ese inicio (con su encargo)
            case .estacionar:
                // Antes, al inicio: con una llamada en la página no se estaciona; si no, su sesión de pestaña pasa a la vista nueva.
                webView.evaluateJavaScript(InicioVivoReglas.jsLeer) { [weak self] r, _ in
                    let l = InicioVivoReglas.leer(r)
                    guard let self, !l.voz, webView === self.web, self.inicioVivo == nil else { seguir(); return }
                    self.estacionarInicio(navigationAction.request, hacia: u, sesion: l.ses)
                    decisionHandler(.cancel, preferences)
                }
            }
        }
    }

    /// La última parada antes de cargar: el bloqueo va o no según el sitio, y se anota si la página sale de un envío (cuenta
    /// solo cuando entra). Un enlace que abre otra pestaña no pasa por aquí: no cambia esta página.
    private func alSalirHacia(_ a: WKNavigationAction, _ w: WKWebView) {
        guard let u = a.request.url, let s = u.scheme?.lowercased(), s == "http" || s == "https" else { return }
        Bloqueo.shared.aplicar(en: w, hacia: u.host)
        pestanas.first { $0.web === w }?.formulario.sale(enviado: [.formSubmitted, .formResubmitted, .backForward].contains(a.navigationType), recarga: a.navigationType == .reload, desde: w.url, hacia: u)
        pestanas.first { $0.web === w }?.envio.sale(metodo: a.request.httpMethod, reenvio: a.navigationType == .formResubmitted, desde: w.url, hacia: u)
        if let p = pestanas.dropFirst().first(where: { $0.web === w }) {
            let paso: MundoReglas.Rastro.Paso
            switch a.navigationType {
            case .linkActivated: paso = .enlace
            case .formSubmitted: paso = .formulario
            case .backForward, .reload, .formResubmitted: paso = .vuelta
            default: paso = .otra
            }
            p.sello = p.rastro.sello(paso, prestada: SesionesAgentes.shared.esPrestada(w), ahora: Date())
        }
    }
    /// La página que abrió la persona ya cargó: entra en su mundo (MundosGuardados), si el detector dice que no hay nada privado a
    /// la vista. Sin respuesta del detector, o en una sesión que no se guarda, no entra.
    private func ordenar(_ p: Pestana, _ w: WKWebView) {
        guard let sello = p.sello else { return }
        p.sello = nil
        guard w.configuration.websiteDataStore.isPersistent, let u = w.url else { return }
        Navegador.preguntar(w) { [weak w] s in
            guard let w, w.url == u, let s else { return }
            let d = u.absoluteString
            guard NavegadorReglas.seVe(s, liberada: false) else {
                if MundoReglas.hayPrivado(s) { MundosGuardados.shared.aparecioPrivado(s, en: d, titulo: w.title ?? "") }
                return
            }
            MundosGuardados.shared.visito(d, titulo: w.title ?? "", buscador: NavegadorVozReglas.esBuscador(u.host ?? ""), sello: sello)
        }
    }
    func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
        if let p = pestanas.dropFirst().first(where: { $0.web === webView }) { p.arranque = (Date(), p.dormida?.estado != nil, nil) }
    }

    /// El aviso de un sitio no seguro a pantalla completa (Juan eligió la B, PaginaNoSeguraVista): el sitio, sus riesgos y qué
    /// no escribir; «Volver a lo seguro» o «Entiendo los riesgos, entrar».
    private func preguntarSitio(_ j: SitioSeguroReglas.Juicio, _ u: URL, _ webView: WKWebView) {
        weak var vc: UIViewController?
        let vista = PaginaNoSeguraVista(juicio: j, volver: { vc?.dismiss(animated: true) }, entrar: { [weak self, weak webView] in
            self?.sitiosPermitidos.insert(j.sitio)
            if let self, let p = self.pestanas.first(where: { $0.web === webView }) { self.marcar(p, nil); self.vigilarCarga(p) }
            vc?.dismiss(animated: true) { webView?.load(URLRequest(url: u)) }
        })
        let h = UIHostingController(rootView: vista)
        h.modalPresentationStyle = .fullScreen
        vc = h
        Avisos.mostrar(h)
    }

    /// La carga del inicio en la pestaña de Alma la tapa el círculo que sale de la roca (abrir la app, volver al inicio). Entre
    /// páginas, nunca (Juan, 24-dic-2026): la anterior sigue a la vista hasta que la nueva pinta. Las reglas: TransicionReglas.
    func taparCarga(hacia u: URL) -> Bool {
        TransicionReglas.tapar(desde: URL(string: direccion), hacia: u, esInicio: Navegador.esInicio(u), pestanaAlma: actual == 0)
    }

    /// Dónde se guarda el tono aprendido de cada página («host/ruta=claro|oscuro»).
    static let claveTonos = "transicion_tonos"
    private var tonos: [String] { UserDefaults.standard.stringArray(forKey: Navegador.claveTonos) ?? [] }
    /// El tono de la página que se ve ahora (para que Salud, al cerrar, vuelva sobre el mismo color).
    static var tonoActual: TransicionReglas.Tono = .claro

    /// ¿Es la página del inicio de Alma (hub.spacioam.com/alma/inicio)?
    static func esInicio(_ u: URL) -> Bool {
        u.host?.lowercased() == Navegador.inicio.host && NavegadorReglas.mismaRuta(Navegador.inicio.path, u.path)
    }

    /// El tono de la pantalla siguiente: el inicio, su cielo; otra página, el que se aprendió; nunca vista, blanco.
    func tonoHacia(_ u: URL) -> TransicionReglas.Tono {
        TransicionReglas.destino(clave: TransicionReglas.clave(u), aprendidos: tonos,
                                 esInicio: Navegador.esInicio(u),
                                 cielo: UserDefaults.standard.string(forKey: GiroReglas.claveCielo))
    }

    /// Ya cargada, la página dice su color (theme-color o el fondo): se guarda para la próxima vez que se vaya a ella.
    private func aprenderTono(_ w: WKWebView) {
        let js = "(function(){try{var m=document.querySelector('meta[name=\"theme-color\"]');var c=m&&m.content;if(!c){c=getComputedStyle(document.body).backgroundColor;if(/rgba\\(0, 0, 0, 0\\)|transparent/.test(c))c=getComputedStyle(document.documentElement).backgroundColor;}return c||''}catch(e){return ''}})()"
        w.evaluateJavaScript(js) { [weak self] r, _ in
            guard let self, let s = r as? String, let t = TransicionReglas.tono(color: s), let k = w.url.flatMap(TransicionReglas.clave) else { return }
            UserDefaults.standard.set(TransicionReglas.aprender(self.tonos, clave: k, tono: t), forKey: Navegador.claveTonos)
            Navegador.tonoActual = t
        }
    }

    /// Al soltar: en Spacio AM decide la página (js/sa-tirar.js del Hub: su forma de actualizar o el botón de esa pantalla,
    /// que en el teléfono ya no se ve); en cualquier otra página, se recarga como en Safari.
    @objc private func alTirar() {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        web.evaluateJavaScript("(function(){try{if(window.SATirar){window.SATirar.refrescar();return 'pagina'}}catch(e){}return ''})()") { [weak self] r, _ in
            guard let self else { return }
            if (r as? String) == "pagina" {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) { [weak self] in if self?.cargando == false { self?.tirar.endRefreshing() } }
            } else {
                self.recargar()
            }
        }
    }
    private func terminarTirar() { if tirar.isRefreshing { tirar.endRefreshing() } }

    /// La marca del bajo consumo (html data-ahorro="1") en la página, según el modo del aparato ahora mismo.
    private func ponerAhorro(_ w: WKWebView) {
        guard let js = AhorroReglas.jsPara(host: w.url?.host, activo: ProcessInfo.processInfo.isLowPowerModeEnabled) else { return }
        w.evaluateJavaScript(js, completionHandler: nil)
    }
    /// El aparato entró o salió del Modo de bajo consumo: se avisa a todas las páginas abiertas (llega en cualquier hilo).
    @objc private func cambioAhorro() {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.pestanas.compactMap { $0.web }.forEach { self.ponerAhorro($0) }
        }
    }
    /// Cada página nueva sale ya con la marca, antes de que el menú se pinte.
    /// La página nueva empieza sin borde completo hasta que, ya cargada, diga que lo maneja (didFinish).
    func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
        ponerAhorro(webView)
        if SesionesAgentes.shared.esPrestada(webView) { SesionesAgentes.shared.pestanas[.navegador]?.empezoPagina() }
        if webView === web, bordeCompleto { bordeCompleto = false }
        if webView === web { esperarPinta(webView) }
        if webView === web { VideoCompleto.shared.pagina(webView) }
        if let p = pestanas.dropFirst().first(where: { $0.web === webView }) { entro(p, webView) }
        if webView === pestanas[0].web { pestanas[0].pedida = nil; marcar(pestanas[0], nil) }
        if webView === web { vigilarCasita() }
        // El encargo (una notificación tocada) entra en cuanto la página existe, sin esperar a que termine de cargar; la
        // página lo corre una vez, y en didFinish solo vuelve a correr si entretanto cambió de documento.
        if webView === web, jsTemprano, let js = jsInicio, let u = webView.url, Navegador.esInicio(u) { correrEnInicio(js) }
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        ponerAhorro(webView)
        guardarPestanas()
        if let p = pestanas.dropFirst().first(where: { $0.web === webView }), let a = p.arranque, let e = a.entro {
            p.arranque = nil
            let m = DormirReglas.medida(desperto: a.desperto, entro: e, fin: Date().timeIntervalSince(a.t),
                                        vivas: pestanas.filter { $0.web != nil }.count, dormidas: pestanas.filter { $0.web == nil }.count)
            Navegador.registro.info("\(m, privacy: .public)")
        }
        if let p = pestanas.dropFirst().first(where: { $0.web === webView }) { ordenar(p, webView); siguioBien(p) }
        guard webView === web else { return }   // una pestaña de atrás terminó de cargar: nada que mover en pantalla
        terminarTirar(); destapar(); revisarRoca(); revisarBorde(); aprenderTono(webView); vigilarCasita()
        if actual > 0, !VideoCompleto.shared.mirada { comprobar { _ in } }
        Bloqueo.shared.visitada(webView.url)   // para «Medir» en Ajustes (solo el inicio del sitio, fuera de los de trabajo)
        if let js = jsInicio, enInicio { jsInicio = nil; correrEnInicio(js) }
    }

    /// Cargó y sigue viva un rato después: sus fallas de antes ya no cuentan.
    private func siguioBien(_ p: Pestana) {
        let u = p.url
        guard fallas[u] != nil else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 10) { [weak self, weak p] in
            guard let self, let p, p.web != nil, p.motivo == nil, p.dormida == nil, p.url == u else { return }
            self.fallas[u] = nil
        }
    }

    /// Corre `js` en el inicio: ya, si está abierto y cargado; si no, va al inicio y corre al terminar de cargar.
    func alInicio(_ js: String, temprano: Bool = false) {
        guard !js.isEmpty else { return }
        irA(0)
        if !enInicio, inicioVivo != nil { volverAlInicio() }
        toqueInicio += 1
        let una = "if(window.__almaToque!==\(toqueInicio)){window.__almaToque=\(toqueInicio);\(js)}"
        let aqui = web.url.map(Navegador.esInicio) ?? true   // sin dirección todavía: es la primera carga del inicio
        if aqui && !web.isLoading { correrEnInicio(una); return }
        jsInicio = una; jsTemprano = temprano
        if !aqui { if enInicio { web.load(URLRequest(url: Navegador.inicio)) } else { irAlInicio() } }   // /health/ cuenta como inicio
    }
    /// Si iOS cerró el proceso de la página mientras dormía, el encargo se guarda y se vuelve a abrir: nada se pierde callado.
    private func correrEnInicio(_ js: String) {
        web.evaluateJavaScript(js) { [weak self] _, e in
            guard let self, (e as? WKError)?.code == .webContentProcessTerminated else { return }
            self.jsInicio = js
            if !self.web.isLoading { self.web.reload() }
        }
    }
    /// iOS cerró el proceso de la página (memoria, o el audio de la voz en la página): se vuelve a abrir sola en vez de
    /// quedar en blanco o parecer que la app se cerró. Queda anotado en Ajustes («voz_ultimo_error»).
    /// Nunca se recarga a ciegas (Juan, 6-dic-2026: «A problem repeatedly occurred on …/?conv=…»): ProcesoMuertoReglas
    /// manda la raíz pesada del Hub, o la página que ya murió hace menos de 90 s, a la vista liviana, y le pasa la marca
    /// para que la caja negra del Hub anote «proceso_muerto».
    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        // El inicio estacionado se cerró (memoria): se suelta y volver lo carga como antes, nunca en blanco.
        if webView === inicioVivo { soltarInicio(); return }
        // Una pestaña de atrás no se vuelve a cargar a escondidas (gastaría la memoria que iOS acaba de pedir): queda dormida.
        if webView !== web, let p = pestanas.dropFirst().first(where: { $0.web === webView }), dormir(p, webView, sesion: nil) { return }
        let d = UserDefaults.standard
        let antes = d.string(forKey: "proceso_muerto_url").map { ProcesoMuertoReglas.Muerte(url: $0, t: d.double(forKey: "proceso_muerto_t")) }
        let r = ProcesoMuertoReglas.decidir(murio: webView.url, antes: antes, ahora: Date().timeIntervalSince1970)
        if let g = r.guardar { d.set(g.url, forKey: "proceso_muerto_url"); d.set(g.t, forKey: "proceso_muerto_t") }
        // En una pestaña de navegar nunca se va a la vista liviana (es el inicio): la primera vez se vuelve a abrir aquí; la
        // segunda seguida, se queda y lo dice (SalidaReglas).
        if let p = pestanas.dropFirst().first(where: { $0.web === webView }) {
            if case .cargar = r.que { caida(p, webView); return }
            if p.dormida == nil, let u = webView.url {
                p.dormida = Pestana.Dormida(url: u, titulo: webView.title ?? "", estado: nil, agente: webView.customUserAgent, sesion: nil)
            }
            fallas = SalidaReglas.suma(fallas, p.url)
            vigilarCarga(p)
        }
        switch r.que {
        case .recargar:
            d.set("La página se cerró sola (iOS) y se volvió a abrir", forKey: "voz_ultimo_error")
            webView.reload()
        case .cargar(let liviana):
            d.set("La página se cerró sola (iOS) y se abrió la vista liviana", forKey: "voz_ultimo_error")
            webView.load(URLRequest(url: liviana))
        }
    }
    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) { noEntro(webView, error); if webView === web { terminarTirar(); destapar(fallo: true) } }
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) { noEntro(webView, error); if webView === web { terminarTirar(); destapar(fallo: true) } }
    private func destapar(fallo: Bool = false) {
        guard cargaTapada else { return }
        cargaTapada = false
        // El arranque (ArranqueReglas, Hub Decisión 103): el inicio cargado dice dónde quedó su roca cuando se abre (Puente,
        // «arranque»); el portal aterriza ahí. Si no lo dice, a los ArranqueReglas.espera s se destapa hacia la guardada.
        if enInicio && !fallo { Portal.shared.esperarInicio(respaldo: rocaPortal?()); return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { [weak self] in Portal.shared.descubrir(hacia: self?.puntoRoca?()) }   // un instante para que pinte
    }

    /// tel:, mailto:, whatsapp:, maps… se abren con la app del teléfono; lo web se queda aquí.
    /// Juan, 7-dic-2026: un sitio (PedidosYa) lo sacaba de Alma para abrir su propia app. Dos candados (NavegadorReglas.abreApp):
    ///  · una página web nunca salta a la app de ese sitio (enlace universal): se sigue aquí, sin probar la app;
    ///  · un esquema de otra app (sitio://…) solo se abre si Juan tocó ese enlace, no cuando la página lo dispara sola.
    /// La última app que una página quiso abrir sola y se frenó (para que Alma se entere y no diga «se ve igual»).
    static var frenada: (esquema: String, t: Date)?
    static func decidir(_ accion: WKNavigationAction, _ decision: @escaping (WKNavigationActionPolicy) -> Void) {
        // La Sala de Alma no se abre en una pestaña: va a su pantalla sin barras (SalaVista.swift, SalaReglas.swift).
        if accion.targetFrame?.isMainFrame ?? true, let u = accion.request.url, SalaReglas.esSala(u), let s = SalaReglas.desdeEnlace(u) {
            NotificationCenter.default.post(name: .abrirSala, object: nil, userInfo: ["url": s])
            decision(.cancel); return
        }
        if let u = accion.request.url, let s = u.scheme?.lowercased(), !NavegadorReglas.esWeb(s) {
            if NavegadorReglas.abreApp(esquema: s, tocado: accion.navigationType == .linkActivated) { UIApplication.shared.open(u) }
            else { frenada = (esquema: s, t: Date()) }   // Alma lo dice después del toque (ManosAlma.resultado)
            decision(.cancel); return
        }
        decision(sinApp)
    }
    /// «Sigue, sin probar la app del sitio»: la misma política que usan los navegadores de iOS (permitir + 2). Si un iOS
    /// futuro no la conoce, queda en permitir.
    static let sinApp = WKNavigationActionPolicy(rawValue: WKNavigationActionPolicy.allow.rawValue + 2) ?? .allow
}

// MARK: - Ventanas, permisos y avisos de la página

extension Navegador: WKUIDelegate {
    /// target="_blank" y window.open: en una pestaña de navegar, se abre en otra pestaña (como Chrome). En la de
    /// Alma, lo de fuera también (NavegadorReglas.abreAparte) y lo de Spacio AM, ahí mismo.
    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration, for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        guard navigationAction.targetFrame == nil, let u = navigationAction.request.url else { return nil }
        if webView === web, actual > 0, ["http", "https"].contains(u.scheme?.lowercased() ?? "") {
            // La abre quien tocó el enlace en esta; si la tienen Los 4, nace marcada.
            let r = pestanas[actual].rastro.heredado(prestada: SesionesAgentes.shared.esPrestada(webView), ahora: Date())
            nuevaPestana(u, laAbrioLaPagina: true)
            pestanas[actual].rastro = r
        }
        else if webView === web, actual == 0, NavegadorReglas.abreAparte(u) { nuevaPestana(u, laAbrioLaPagina: true) }
        else { webView.load(URLRequest(url: u)) }
        return nil
    }

    func webView(_ webView: WKWebView, requestMediaCapturePermissionFor origin: WKSecurityOrigin, initiatedByFrame frame: WKFrameInfo, type: WKMediaCaptureType, decisionHandler: @escaping (WKPermissionDecision) -> Void) {
        if type != .microphone, !Avisos.pideCamara(webView) { decisionHandler(.deny); return }   // la Cámara de Alma tiene el turno
        decisionHandler(Avisos.permiso(origin, frame))
    }

    /// El sensor de movimiento (el margen de inclinación del Giro del Hub, Decisión 034): igual que el micrófono, las
    /// páginas de Spacio AM sin preguntar; las demás preguntan.
    func webView(_ webView: WKWebView, requestDeviceOrientationAndMotionPermissionFor origin: WKSecurityOrigin, initiatedByFrame frame: WKFrameInfo, decisionHandler: @escaping (WKPermissionDecision) -> Void) {
        decisionHandler(Avisos.permiso(origin, frame))
    }

    func webView(_ webView: WKWebView, runJavaScriptAlertPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping () -> Void) {
        dialogo(webView, frame, callada: completionHandler) { Avisos.alerta(message, completionHandler, callar: $0) }
    }

    func webView(_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping (Bool) -> Void) {
        dialogo(webView, frame, callada: { completionHandler(false) }) { Avisos.confirmar(message, completionHandler, callar: $0) }
    }

    func webView(_ webView: WKWebView, runJavaScriptTextInputPanelWithPrompt prompt: String, defaultText: String?, initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping (String?) -> Void) {
        dialogo(webView, frame, callada: { completionHandler(nil) }) { Avisos.preguntar(prompt, defaultText, completionHandler, callar: $0) }
    }
}

/// El permiso de micrófono, cámara y movimiento de las páginas (los avisos están en Avisos.swift, compartidos con el App Clip).
extension Avisos {
    /// Micrófono, cámara y sensor de movimiento: las páginas de Spacio AM sin preguntar (ya lo autorizaste para la app), pero
    /// solo si el marco que lo pide también es de Spacio AM; un iframe de afuera u opaco, no; las demás páginas preguntan
    /// (MicrofonoReglas, Juan 12-dic-2026).
    static func permiso(_ origin: WKSecurityOrigin, _ frame: WKFrameInfo) -> WKPermissionDecision {
        switch MicrofonoReglas.decidir(arriba: origin.host, marco: frame.securityOrigin.host) {
        case .dar: return .grant
        case .negar: return .deny
        case .preguntar: return .prompt
        }
    }
}
