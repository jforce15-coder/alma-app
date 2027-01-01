import SwiftUI
import UIKit
import WebKit
import UserNotifications
import Combine

/// «Te toca a ti» (Juan, 13-dic-2026): cuando uno de Los 4 necesita a Juan en su pestaña (entrar, un código, una tarjeta,
/// un captcha, un permiso, un pago o seguir después de esperar el Safari), sale una ventanita flotante sobre cualquier
/// pantalla de la app (inicio, Tablero, Música, pruebas…): la miniatura viva de la pestaña, el color del agente y una frase
/// corta. Un toque la abre a pantalla completa, lista para que Juan actúe; «Listo, sigue» despierta al agente. Se mueve y se
/// cierra; cerrada, vuelve como mucho una vez cada 10 min mientras siga trabado. Con la app en segundo plano, notificación
/// local con la misma frase; al tocarla se abre esa pestaña.
/// Cuándo, cuál, qué dice y dónde se acomoda: TeTocaReglas (Pruebas/TeToca). Vive en su propia ventana, por encima de las
/// pantallas de SwiftUI (como Portal y VentanaTarjeta), así no pelea con lo que esté abierto.
final class TeToca: ObservableObject {
    static let shared = TeToca()

    @Published private(set) var aviso: TeTocaReglas.Aviso?
    /// La ventanita está a la vista.
    @Published private(set) var visible = false
    /// La pestaña abierta a pantalla completa desde la ventanita (o desde la notificación).
    @Published private(set) var abierta: SesionesReglas.Rol?
    /// La foto viva de la pestaña para la ventanita (se renueva cada 2 s mientras se ve). nil en una pantalla de Juan: sale un dibujo.
    @Published private(set) var miniatura: UIImage?

    /// La pantalla de Los 4 abierta: ahí ya sale «Te toca a ti» en la tarjeta (SesionesVista lo pone).
    var panelAbierto = false { didSet { if panelAbierto != oldValue { revisar() } } }

    private var cerrado: [String: Date] = [:]
    private var notificado: [String: Date] = [:]
    private var visto: String?
    /// La dirección del Hub que ya se intentó en la página abierta.
    private var recuperada: String?
    private var subs: Set<AnyCancellable> = []
    private var reloj: Timer?
    private let ventana = VentanaTeToca()

    /// Desde SesionesAgentes.arrancar (el arranque de la app).
    func arrancar() {
        guard subs.isEmpty else { return }
        SesionesAgentes.shared.$vista.receive(on: DispatchQueue.main).sink { [weak self] _ in self?.revisar() }.store(in: &subs)
        let nc = NotificationCenter.default
        nc.publisher(for: UIApplication.didEnterBackgroundNotification).sink { [weak self] _ in self?.alFondo() }.store(in: &subs)
        nc.publisher(for: UIApplication.didBecomeActiveNotification).sink { [weak self] _ in self?.revisar() }.store(in: &subs)
        // La pantalla privada que ve la pestaña cambia sin latido; la miniatura se renueva; los 10 min se cumplen solos.
        reloj = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in self?.revisar(); self?.fotografiar() }
    }

    // MARK: - Lo que se sabe de los 4

    private func datos(_ rol: SesionesReglas.Rol) -> [String: Any] {
        ((SesionesAgentes.shared.vista["agentes"] as? [[String: Any]]) ?? []).first { ($0["rol"] as? String) == rol.rawValue } ?? [:]
    }

    private func agentes() -> [TeTocaReglas.Agente] {
        SesionesReglas.Rol.allCases.map { rol in
            let d = datos(rol)
            let sitio = (d["sitio"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? SesionesReglas.sitio(SesionesAgentes.shared.pestanas[rol]?.direccion ?? "")
            return TeTocaReglas.Agente(rol: rol.rawValue, nombre: rol.nombre, estado: d["estado"] as? String ?? "", espera: d["espera"] as? String ?? "",
                                       sitio: sitio, pausa: (d["pausa"] as? [String: Any])?["motivo"] as? String,
                                       privadaLocal: SesionesAgentes.shared.pestanas[rol].flatMap { $0.privada?.rawValue ?? $0.deJuan },
                                       boton: TeToca.boton(SesionesAgentes.shared.pestanas[rol]?.toca, d["pausa"] as? [String: Any]),
                                       pide: TeToca.pide(d["pide"] as? [String: Any]),
                                       esperaSafari: (d["espera_safari"] as? Bool) == true,
                                       compra: TeTocaReglas.compra(d["compra"] as? [String: Any]).linea,
                                       conTarjeta: TeTocaReglas.compra(d["compra"] as? [String: Any]).tarjeta,
                                       puesta: ((d["pausa"] as? [String: Any])?["puesta"] as? Bool) == true,
                                       medias: ((d["pausa"] as? [String: Any])?["medias"] as? Bool) == true,
                                       explica: (d["pausa"] as? [String: Any])?["detalle"] as? String ?? "")
        }
    }

    /// El botón que toca Juan: el de la pestaña de este aparato o el que cuenta el Hub.
    static func boton(_ t: String?, _ pausa: [String: Any]?) -> String? {
        t ?? ((pausa?["motivo"] as? String) == "boton" ? pausa?["que"] as? String ?? "" : nil)
    }
    /// Lo que pidió permiso, en una línea: «Borrar las fotos viejas · Apartamento …».
    private static func pide(_ p: [String: Any]?) -> String? {
        guard let p else { return nil }
        let que = p["que"] as? String ?? ""
        guard let anuncio = p["anuncio"] as? String, !anuncio.isEmpty else { return que }
        return que + " · " + anuncio
    }

    func revisar() {
        let a = TeTocaReglas.primero(agentes())
        cerrado = TeTocaReglas.olvidar(cerrado, vigente: a?.clave)
        if a != aviso { aviso = a }
        // Abierta desde la notificación con la app recién encendida: la página llega con el primer latido.
        if let r = abierta, let tab = SesionesAgentes.shared.pestanas[r], tab.enBlanco, let u = datos(r)["url"] as? String, u != recuperada {
            recuperada = u; tab.recuperar(hub: u)
        }
        let activa = UIApplication.shared.applicationState == .active
        let delante = a?.que == .boton && SesionesAgentes.shared.tocaDelante   // ya lo mira en su pestaña, con su aviso (AvisoTeToca)
        let ver = activa && abierta == nil && !delante && TeTocaReglas.mostrar(a, cerrado: cerrado, ahora: Date(), panelAbierto: panelAbierto)
        if ver != visible { visible = ver }
        if ver, let a, visto != a.clave {
            visto = a.clave
            UINotificationFeedbackGenerator().notificationOccurred(.warning)
            fotografiar()
        }
        if a == nil { visto = nil; miniatura = nil }
        if !activa, let a { notificar(a) }
        ventana.poner(visible ? .ventanita : abierta != nil ? .completa : .nada)
    }

    // MARK: - Lo que hace Juan

    /// Toque en la ventanita (o en la notificación): la pestaña a pantalla completa, lista para tocar y escribir.
    func abrir(_ rol: SesionesReglas.Rol) {
        guard let tab = SesionesAgentes.shared.pestana(rol) else { return }
        if let r = abierta, r != rol { SesionesAgentes.shared.pestanas[r]?.ir(.tarjeta) }
        abierta = rol
        tab.ir(.aviso)
        recuperada = datos(rol)["url"] as? String
        tab.recuperar(hub: recuperada)
        revisar()
    }
    /// La X de la ventanita: vuelve a avisar como mucho cada 10 min mientras siga trabado.
    func cerrar() {
        if let a = aviso { cerrado[a.clave] = Date() }
        revisar()
    }
    /// «Listo, sigue»: la pestaña vuelve a leer y el agente despierta (Hub op listo; con el Safari, cancela esa tarea).
    func listoSigue() {
        if let r = abierta { SesionesAgentes.shared.listo(r) }
        salir()
    }
    /// El sí o el no de Juan a un permiso (borrar), desde la pestaña abierta.
    func permiso(si: Bool) {
        if let r = abierta { SesionesAgentes.shared.permiso(r, si: si) }
        salir()
    }
    /// El sí o el no de Juan a «Aprobar compra» (Hub op compra, Decisión 071). Si el Hub dice que no (pasa el máximo
    /// mensual, falta configurarla), el motivo queda a la vista en la pestaña y Juan puede pagar él.
    func compra(si: Bool) {
        guard let r = abierta else { return }
        nota = nil
        SesionesAgentes.shared.compra(r, si: si) { [weak self] error in
            if let error { self?.nota = error } else { self?.salir() }
        }
    }
    /// El motivo de un «no» del Hub a la compra (en la pestaña abierta).
    @Published private(set) var nota: String?
    /// Cerrar la pestaña sin avisar (Juan lo hará después): el aviso sigue y vuelve en 10 min.
    func salir() {
        if let r = abierta { SesionesAgentes.shared.pestanas[r]?.ir(.tarjeta) }
        if let a = aviso, abierta != nil { cerrado[a.clave] = Date() }
        nota = nil
        abierta = nil
        revisar()
    }

    /// Tocaron la notificación «Te toca a ti» (Notificaciones.swift).
    func desdeNotificacion(_ rol: String) {
        guard let r = SesionesReglas.Rol(rawValue: rol) else { return }
        // Con la app recién abierta, la escena tarda un momento.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { self.abrir(r) }
    }

    // MARK: - La foto de la ventanita

    private func fotografiar() {
        guard visible, let a = aviso, let rol = SesionesReglas.Rol(rawValue: a.rol), let tab = SesionesAgentes.shared.pestanas[rol] else { return }
        // Una pantalla de Juan (una llave, una contraseña, un pago) no se fotografía: sale el dibujo.
        let c = WKSnapshotConfiguration(); c.snapshotWidth = 480
        tab.fotoDeAhora(c) { [weak self] img in if self?.aviso?.rol == a.rol { self?.miniatura = img } }
    }

    // MARK: - En segundo plano

    private func alFondo() {
        revisar()
        if let a = aviso { notificar(a) }
    }

    private func notificar(_ a: TeTocaReglas.Aviso) {
        // Con la Actividad en vivo del encargo a la vista, «Te toca» avisa por ella (alerta en la isla); nunca las dos.
        guard ActividadReglas.notificarTambien(actividadViva: IslaActividades.shared.encargoVivo) else { return }
        let ahora = Date()
        guard TeTocaReglas.notificar(a, ultima: notificado[a.clave], ahora: ahora) else { return }
        notificado[a.clave] = ahora
        let n = UNMutableNotificationContent()
        n.title = "Te toca a ti"
        n.body = a.frase
        n.sound = .default
        n.threadIdentifier = "alma.tetoca"
        n.userInfo = ["tetoca": a.rol]
        let pedido = UNNotificationRequest(identifier: "alma.tetoca." + a.rol, content: n, trigger: nil)
        let c = UNUserNotificationCenter.current()
        c.getNotificationSettings { s in
            switch s.authorizationStatus {
            case .authorized, .provisional, .ephemeral: c.add(pedido)
            case .notDetermined: c.requestAuthorization(options: [.alert, .sound, .badge]) { ok, _ in if ok { c.add(pedido) } }
            default: break
            }
        }
    }
}

// MARK: - La ventana propia

/// La ventana de «Te toca a ti»: por encima de todo. Con la ventanita, solo la ventanita recibe toques (lo demás pasa a la
/// pantalla de abajo); con la pestaña abierta, ocupa todo y es la ventana principal (para que salga el teclado).
final class VentanaTeToca {
    enum Modo { case nada, ventanita, completa }
    private var ventana: VentanaQueDejaPasar?
    private var raiz: RaizTeToca?
    private var modo: Modo = .nada

    func poner(_ m: Modo) {
        guard m != modo else { return }
        let antes = modo
        modo = m
        if m == .nada {
            raiz?.poner(.nada)
            ventana?.isHidden = true
            if antes == .completa { principal()?.makeKey() }
            return
        }
        instalar()
        guard let v = ventana, let r = raiz else { return }
        v.isHidden = false
        r.poner(m)
        if m == .completa { v.makeKey() } else if antes == .completa { principal()?.makeKey() }
    }

    private func instalar() {
        guard ventana == nil else { return }
        let escenas = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        guard let escena = escenas.first(where: { $0.activationState == .foregroundActive }) ?? escenas.first else { return }
        let v = VentanaQueDejaPasar(windowScene: escena)
        v.windowLevel = .alert - 1   // encima de las pantallas de la app; Portal y la tarjeta de la caja van más arriba
        v.backgroundColor = .clear
        let r = RaizTeToca()
        v.rootViewController = r
        v.raiz = r
        ventana = v; raiz = r
    }

    private func principal() -> UIWindow? {
        UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap { $0.windows }
            .first { $0.windowLevel == .normal && !($0 is VentanaQueDejaPasar) }
    }
}

/// Deja pasar los toques que no caen en la ventanita.
final class VentanaQueDejaPasar: UIWindow {
    weak var raiz: RaizTeToca?
    override func hitTest(_ p: CGPoint, with e: UIEvent?) -> UIView? {
        let v = super.hitTest(p, with: e)
        return v === rootViewController?.view ? nil : v
    }
}

/// La raíz: la ventanita (se arrastra y se pega al borde) o la pestaña a pantalla completa.
final class RaizTeToca: UIViewController {
    private let host = UIHostingController(rootView: CapaTeToca())
    private var modo: VentanaTeToca.Modo = .nada
    private var punto: CGPoint?
    /// Mueve la ventanita. Con la página grande se apaga: le quitaba los toques a la página al deslizar.
    private lazy var arrastre = UIPanGestureRecognizer(target: self, action: #selector(arrastrar(_:)))

    override func loadView() {
        let v = UIView(); v.backgroundColor = .clear
        view = v
    }
    override func viewDidLoad() {
        super.viewDidLoad()
        host.view.backgroundColor = .clear
        addChild(host)
        view.addSubview(host.view)
        host.didMove(toParent: self)
        host.view.isHidden = true
        arrastre.cancelsTouchesInView = true
        host.view.addGestureRecognizer(arrastre)
        host.view.layer.shadowColor = UIColor.black.cgColor
        host.view.layer.shadowOpacity = 0.16
        host.view.layer.shadowRadius = 18
        host.view.layer.shadowOffset = CGSize(width: 0, height: 8)
    }

    func poner(_ m: VentanaTeToca.Modo) {
        modo = m
        arrastre.isEnabled = m == .ventanita
        host.view.isHidden = m == .nada
        if m == .ventanita { host.view.alpha = 0; host.view.transform = CGAffineTransform(scaleX: 0.86, y: 0.86) }
        acomodar(animado: false)
        if m == .ventanita {
            UIView.animate(withDuration: 0.42, delay: 0, usingSpringWithDamping: 0.82, initialSpringVelocity: 0.4) {
                self.host.view.alpha = 1; self.host.view.transform = .identity
            }
        } else { host.view.alpha = 1; host.view.transform = .identity }
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        acomodar(animado: false)
    }

    private var area: (x0: Double, y0: Double, x1: Double, y1: Double) {
        let b = view.bounds, s = view.safeAreaInsets
        return (Double(s.left + 12), Double(s.top + 12), Double(b.width - s.right - 12), Double(b.height - s.bottom - 12))
    }
    private var tamano: CGSize {
        let t = TeTocaReglas.tamano(esPad: traitCollection.userInterfaceIdiom == .pad)
        return CGSize(width: t.ancho, height: t.alto)
    }

    private func acomodar(animado: Bool) {
        guard modo != .nada else { return }
        if modo == .completa {
            host.view.layer.shadowOpacity = 0
            host.view.frame = view.bounds
            return
        }
        host.view.layer.shadowOpacity = 0.16
        let t = tamano, a = area
        // La primera vez: abajo a la derecha, por encima de las barras de abajo.
        let p0 = punto ?? CGPoint(x: a.x1 - Double(t.width), y: a.y1 - Double(t.height) - 70)
        let d = TeTocaReglas.acomodar(x: Double(p0.x), y: Double(p0.y), ancho: Double(t.width), alto: Double(t.height), area: a)
        punto = CGPoint(x: d.x, y: d.y)
        let f = CGRect(origin: punto!, size: t)
        if animado {
            UIView.animate(withDuration: 0.38, delay: 0, usingSpringWithDamping: 0.8, initialSpringVelocity: 0.3) { self.host.view.frame = f }
        } else { host.view.frame = f }
    }

    @objc private func arrastrar(_ g: UIPanGestureRecognizer) {
        guard modo == .ventanita else { return }
        let dt = g.translation(in: view)
        switch g.state {
        case .changed:
            host.view.center = CGPoint(x: host.view.center.x + dt.x, y: host.view.center.y + dt.y)
            g.setTranslation(.zero, in: view)
        case .ended, .cancelled:
            let v = g.velocity(in: view)
            punto = CGPoint(x: host.view.frame.minX + v.x * 0.12, y: host.view.frame.minY + v.y * 0.12)
            acomodar(animado: true)
        default: break
        }
    }
}

// MARK: - Lo que se ve

// El color de punto de cada uno (SesionesReglas.Rol.color) vive con la pieza de Los 4: Alma/Piezas/PiezaLos4.swift
// (Una pieza por cosa, Hub Decisión 136).

struct CapaTeToca: View {
    @ObservedObject private var t = TeToca.shared
    @ObservedObject private var agentes = SesionesAgentes.shared
    /// La instrucción de arriba, abierta entera.
    @State private var leyendo = false
    /// La letra sobre el fondo de Alma (TemaReglas.tintaSobre): «Te toca a ti» en coral de letra, nunca coral sobre claro.
    private var tinta: Tema.Tintas { Tema.tintas(sobre: TemaReglas.fondo) }

    var body: some View {
        Group {
            if let rol = t.abierta, let tab = agentes.pestana(rol) { completa(rol, tab) }
            else if let a = t.aviso, let rol = SesionesReglas.Rol(rawValue: a.rol) { ventanita(a, rol) }
            else { Color.clear }
        }
    }

    // La ventanita: miniatura viva arriba, el color y la frase abajo, la X para cerrarla.
    private func ventanita(_ a: TeTocaReglas.Aviso, _ rol: SesionesReglas.Rol) -> some View {
        VStack(spacing: 0) {
            ZStack {
                Color.white
                if let img = t.miniatura {
                    Image(uiImage: img).resizable().aspectRatio(contentMode: .fill)
                } else {
                    Image(systemName: a.que.privada ? "hand.raised" : "safari").font(.system(size: 28, weight: .light)).foregroundStyle(rol.color)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipped()
            HStack(alignment: .top, spacing: 8) {
                ChispaCuatro(rol: rol, lado: 16).padding(.top, 1)
                VStack(alignment: .leading, spacing: 1) {
                    Text("Te toca a ti").font(Tema.letra(TemaReglas.nota, .seminegrita)).foregroundStyle(tinta.acento)
                    Text(a.frase).font(Tema.letra(TemaReglas.cuerpo, .medio)).foregroundStyle(tinta.principal).lineLimit(2)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 12).padding(.vertical, 10)
            .background(Color.almaFondo)
        }
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(rol.color.opacity(0.85), lineWidth: 2))
        .overlay(alignment: .topTrailing) {
            Button { t.cerrar() } label: {
                // La X sobre la miniatura: un aviso de vidrio redondo (antes, tinta fija sobre vidrio que se ponía negro).
                AvisoTema(forma: .capsula) { c in
                    Image(systemName: "xmark").font(.system(size: 12, weight: .bold)).foregroundStyle(c.principal)
                        .frame(width: 28, height: 28)
                }
            }
            .padding(8)
            .accessibilityLabel("Cerrar el aviso")
        }
        .contentShape(Rectangle())
        .onTapGesture { t.abrir(rol) }
        .accessibilityElement(children: .contain)
        .accessibilityHint("Toca para abrir la pestaña")
    }

    // La página de Juan, a pantalla completa (26-dic-2026): una sola barra arriba con cerrar y «Listo, sigue», siempre a la
    // vista, y la página de borde a borde. El teclado sube encima sin encogerla: WebKit deja el campo elegido a la vista él
    // solo, también en un marco de otro dominio. Antes la página se encogía a una franja con cada cambio de teclado.
    private func completa(_ rol: SesionesReglas.Rol, _ tab: PestanaAgente) -> some View {
        let a = t.aviso?.rol == rol.rawValue ? t.aviso : nil
        let llevando: String? = agentes.llevando[rol]   // «Listo, ya entraste. Te llevo»
        let mas: String = llevando == nil ? a?.mas ?? "" : ""
        let frase: String = llevando ?? (mas.isEmpty ? rol.nombre : a?.accion ?? rol.nombre)
        let texto = InstruccionReglas.de(frase, detalle: mas)
        return VStack(spacing: 0) {
            HStack(spacing: 10) {
                Button { t.salir() } label: {
                    Image(systemName: "chevron.down").font(.system(size: 15, weight: .semibold)).foregroundStyle(tinta.principal)
                        .frame(width: 44, height: 44).contentShape(Rectangle())
                }
                .accessibilityLabel("Cerrar la pestaña")
                ChispaCuatro(rol: rol, lado: 18)
                // Lo que le toca, completo con un toque sobre la misma página (InstruccionReglas): nunca cortado sin salida.
                InstruccionLos4(texto: texto, nota: llevando == nil && a?.que.privada == true ? "Los agentes no miran" : SesionesReglas.sitio(tab.direccion),
                                tinta: tinta.principal, suave: tinta.suave, abierta: $leyendo, aparte: true)
                Spacer(minLength: 4)
                if llevando == nil, a?.conListo ?? true {
                    Button { t.listoSigue() } label: { Text("Listo, sigue").font(.system(size: 15, weight: .semibold)).fixedSize() }
                        .buttonStyle(.borderedProminent).tint(Tema.color(TemaReglas.rellenoConLetra(TemaReglas.coral))).buttonBorderShape(.capsule)
                        .frame(minHeight: 44)
                }
            }
            .padding(.leading, 6).padding(.trailing, 12).padding(.vertical, 6).frame(minHeight: 56)
            if let a, a.mas.isEmpty, llevando == nil {
                Text(a.ayuda).font(Tema.letra(TemaReglas.cuerpo)).foregroundStyle(tinta.principal)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 16).padding(.bottom, 8)
            }
            if let n = t.nota {
                Text(n).font(Tema.letra(TemaReglas.nota)).foregroundStyle(Color.red)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 16).padding(.bottom, 8)
            }
            PestanaViva(tab: tab, lugar: .aviso).ignoresSafeArea(.container, edges: .bottom)
                .overlay(alignment: .top) {   // encima de la página: abrirla no la encoge ni la mueve
                    if leyendo, texto.seAbre {
                        InstruccionCompleta(texto: texto, tinta: tinta.principal)
                            .padding(.horizontal, 16).padding(.top, 4).padding(.bottom, 14)
                            .background(Color.almaFondo).shadow(color: .black.opacity(0.12), radius: 10, y: 6)
                            .contentShape(Rectangle()).onTapGesture { leyendo = false }
                            .accessibilityHidden(true)   // la frase de arriba ya lo dice todo
                    }
                }
                .onChange(of: texto) { _, _ in leyendo = false }
            if a?.que == .permiso {
                PermisoBotones(si: { t.permiso(si: true) }, no: { t.permiso(si: false) }).padding(12)
            } else if a?.que == .pago, a?.tarjeta == true {
                CompraBotones(si: { t.compra(si: true) }, no: { t.compra(si: false) }).padding(12)
            }
        }
        .background(Color.almaFondo.ignoresSafeArea())
        .ignoresSafeArea(.keyboard)
    }
}

/// «Aprobar compra» (Hub Decisión 071): «Sí, con la Tarjeta de Alma» · «No». Misma letra clara que PermisoBotones.
struct CompraBotones: View {
    let si: () -> Void
    let no: () -> Void
    var body: some View {
        HStack(spacing: 10) {
            Button(action: si) {
                Text("Sí, con la Tarjeta de Alma").font(.system(size: 16, weight: .semibold)).foregroundStyle(Color.white).padding(.horizontal, 8)
            }
            .buttonStyle(.borderedProminent).tint(.almaTinta)
            .accessibilityLabel("Sí, con la Tarjeta de Alma")
            Button(action: no) {
                Text("No").font(.system(size: 16, weight: .medium)).foregroundStyle(Color.almaTinta).padding(.horizontal, 8)
            }
            .buttonStyle(.bordered).tint(.almaTinta)
            .accessibilityLabel("No comprar")
        }
        .environment(\.colorScheme, .light)
    }
}

/// Los botones Sí · No de un permiso del navegador (las Sesiones de los 4 y «Te toca»). Una sola pieza para que siempre
/// se lean: letra blanca sobre tinta y esquema claro, también con el iPhone en modo oscuro. Antes el «Sí» heredaba la
/// letra tinta de su tarjeta y quedaba oscuro sobre oscuro (Juan, 13-dic-2026). Hay un paso en testflight.yml.
struct PermisoBotones: View {
    let si: () -> Void
    let no: () -> Void
    var body: some View {
        HStack(spacing: 10) {
            Button(action: si) {
                Text("Sí").font(.system(size: 16, weight: .semibold)).foregroundStyle(Color.white).padding(.horizontal, 8)
            }
            .buttonStyle(.borderedProminent).tint(.almaTinta)
            .accessibilityLabel("Sí, dar permiso")
            Button(action: no) {
                Text("No").font(.system(size: 16, weight: .medium)).foregroundStyle(Color.almaTinta).padding(.horizontal, 8)
            }
            .buttonStyle(.bordered).tint(.almaTinta)
            .accessibilityLabel("No dar permiso")
        }
        .environment(\.colorScheme, .light)
    }
}
