import LocalAuthentication
import Security
import SwiftUI
import UIKit
import UserNotifications

/// La Llave del anillo (Juan, 14-dic-2026, proyecto pjmxnprl8n409): con el anillo de Alma conectado y cerca, Alma se abre
/// sin pedir Face ID ni sesión; si el anillo se aleja o se desconecta, Alma se cierra y dice «Dejaste el teléfono».
/// Las reglas (niveles, tiempos, cuándo abrir y cerrar) están en LlaveAnilloReglas.swift con su prueba; aquí va lo de iOS:
/// · Se enciende en Ajustes → Dispositivos → Anillo (Wearables.swift), apagada de fábrica, con el anillo conectado y
///   confirmando con Face ID. Al encenderla se guarda en el llavero el identificador del anillo en este iPhone.
/// · Con la app a la vista pide la señal (RSSI) cada medio segundo (Anillo.leerSenal). En segundo plano iOS no deja leerla
///   seguido: solo avisa si el anillo se desconecta del todo; entonces programa el aviso «Dejaste el teléfono» (15 s).
/// · Alma cerrada es una ventana encima de todo (también de las hojas) con «Entrar con Face ID»: siempre se puede entrar.
/// · Solo dentro de Alma: iOS no deja que una app desbloquee la pantalla del iPhone.
final class LlaveAnillo: ObservableObject {
    static let shared = LlaveAnillo()
    typealias R = LlaveAnilloReglas

    @Published private(set) var estado: R.Estado
    /// El identificador del anillo emparejado para la llave (copia del llavero; nil = llave apagada).
    private var emparejado: String?
    private var reloj: Timer?
    private var ventana: UIWindow?

    /// ¿Está encendida? Sin crear la llave (AlmaApp la arranca solo si lo está).
    static var encendidaGuardada: Bool { LlaveAnilloLlavero.anillo != nil }

    private init() {
        emparejado = LlaveAnilloLlavero.anillo
        var e = R.Estado.inicial(encendida: emparejado != nil)
        e.alFrente = UIApplication.shared.applicationState != .background
        estado = e
        let nc = NotificationCenter.default
        nc.addObserver(forName: .almaAnillo, object: nil, queue: .main) { [weak self] n in
            let tipo = (n.userInfo?["tipo"] as? String) ?? ""
            if ["conectado", "listo", "desconectado", "estado", "error"].contains(tipo) { self?.revisarConexion() }
        }
        nc.addObserver(forName: .almaAnilloSenal, object: nil, queue: .main) { [weak self] n in
            if let r = n.object as? Int { self?.aplicar(.senal(r)) }
        }
        nc.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main) { [weak self] _ in
            self?.aplicar(.segundoPlano); self?.pararReloj()
        }
        nc.addObserver(forName: UIApplication.willEnterForegroundNotification, object: nil, queue: .main) { [weak self] _ in
            guard let self else { return }
            self.revisarConexion(); self.aplicar(.primerPlano); self.arrancarReloj()
        }
        if estado.encendida { _ = Anillo.shared; revisarConexion(); arrancarReloj() }
    }

    // MARK: - Lo que usan las demás partes

    var encendida: Bool { estado.encendida }
    /// Para Ajustes: «Cerca · −70 dBm».
    var senalTexto: String { R.senal(estado) }

    /// ¿La llave del login puede salir sin Face ID ahora? (Puente.swift, «Entrar con Face ID» de la página de entrar)
    var puedeSinFaceID: Bool { R.llaveSinFaceID(estado) }

    /// La página pidió el estado del login: ¿entra sola? Una vez por apertura con el anillo (Puente.swift, accion «estado»).
    func tomarEntradaSola(pantallaEntrar: Bool) -> Bool {
        guard estado.encendida else { return false }
        var e = estado
        let si = R.tomarEntradaSola(&e, pantallaEntrar: pantallaEntrar, t: ahora)
        estado = e
        return si
    }

    /// La página guardó una llave del login nueva (faceGuardar): con la llave del anillo encendida, también su copia.
    func guardoLogin(_ par: Llavero.Par) { if estado.encendida { LlaveAnilloLlavero.guardarLogin(par) } }

    /// El anillo se olvidó (Anillo.olvidar): sin anillo no hay llave.
    static func olvidoElAnillo() { if encendidaGuardada { shared.apagar() } }

    // MARK: - Encender y apagar (Ajustes → Dispositivos → Anillo)

    /// Enciende la llave con el anillo conectado ahora. Pide Face ID: con una llave del login guardada, la lee (y guarda su
    /// copia para el anillo); sin ella, solo confirma. `fin` recibe el error para Juan, o nil si quedó encendida.
    func encender(_ fin: @escaping (String?) -> Void) {
        guard let id = Anillo.shared.idConectado else { fin("Conecta tu anillo primero: que diga «Conectado» arriba."); return }
        let listo: (Llavero.Par?) -> Void = { par in
            if let par { LlaveAnilloLlavero.guardarLogin(par) }
            LlaveAnilloLlavero.guardarAnillo(id)
            guard LlaveAnilloLlavero.anillo == id else { fin("No pude guardar el anillo en el llavero. Intenta de nuevo."); return }
            self.emparejado = id
            var e = R.Estado.inicial(encendida: true)
            e.abierta = true   // Juan la enciende desde adentro: Alma sigue abierta (se arma cuando el anillo esté cerca)
            e.alFrente = UIApplication.shared.applicationState != .background
            self.estado = e
            self.revisarConexion(); self.arrancarReloj(); self.pintar()
            fin(nil)
        }
        if Llavero.hayGuardado {
            Llavero.leer(motivo: "Encender la llave del anillo") { par in
                if let par { listo(par) } else { fin("Face ID no pasó: la llave sigue apagada.") }
            }
        } else {
            confirmar("Encender la llave del anillo") { ok in if ok { listo(nil) } else { fin("Face ID no pasó: la llave sigue apagada.") } }
        }
    }

    /// Apaga la llave: borra el anillo y la copia de la llave del login del llavero. Alma queda como antes.
    func apagar() {
        LlaveAnilloLlavero.borrarTodo()
        emparejado = nil
        estado = R.Estado.inicial(encendida: false)
        pararReloj(); pintar()
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [R.avisoId])
    }

    // MARK: - Alma cerrada

    /// La ventana de Alma cerrada, encima de todo (ContentView.onAppear, junto al Portal).
    func instalar() {
        guard ventana == nil, let escena = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first else { return }
        let v = UIWindow(windowScene: escena)
        v.windowLevel = .alert + 2
        let raiz = UIHostingController(rootView: LlaveAnilloVista(llave: self))
        raiz.view.backgroundColor = UIColor(Color.almaFondo)
        raiz.view.accessibilityViewIsModal = true   // VoiceOver no llega a lo de abajo mientras Alma está cerrada
        v.rootViewController = raiz
        v.isHidden = true
        ventana = v
        pintar()
    }

    /// Entrar con Face ID (o con el código del iPhone si Face ID no pasa): siempre se puede.
    func entrarConFaceID() { confirmar("Entrar a Alma") { [weak self] ok in if ok { self?.aplicar(.faceID) } } }

    private func pintar() {
        guard let v = ventana else { return }
        let cerrada = estado.encendida && !estado.abierta
        if cerrada == !v.isHidden { return }
        if cerrada {
            v.alpha = 1; v.isHidden = false
            _ = UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)   // el teclado se va
        } else {
            UIView.animate(withDuration: 0.25, animations: { v.alpha = 0 }) { _ in
                if self.estado.abierta || !self.estado.encendida { v.isHidden = true }
                v.alpha = 1
            }
        }
    }

    // MARK: - Bluetooth y relojes

    private var ahora: Double { Date().timeIntervalSince1970 }

    private func aplicar(_ ev: R.Evento) {
        guard estado.encendida else { return }
        var e = estado
        let cambio = R.paso(&e, ev, t: ahora)
        let aviso = R.aviso(ev, e)
        if e != estado { estado = e }
        if let aviso { avisar(aviso) }
        if cambio != nil { pintar() }
    }

    private func revisarConexion() {
        guard estado.encendida else { return }
        let ok = R.esElEmparejado(conectado: Anillo.shared.idConectado, guardado: emparejado)
        if ok { aplicar(.conectado(esElEmparejado: true)) }
        else if estado.conectadoEl { aplicar(.desconectado) }
    }

    private func arrancarReloj() {
        guard estado.encendida, estado.alFrente, reloj == nil else { return }
        reloj = Timer.scheduledTimer(withTimeInterval: R.cadaLectura, repeats: true) { [weak self] _ in
            guard let self else { return }
            if self.estado.conectadoEl { Anillo.shared.leerSenal() }
            self.aplicar(.reloj)
        }
    }

    private func pararReloj() { reloj?.invalidate(); reloj = nil }

    /// «Dejaste el teléfono» como notificación local (solo en segundo plano y si las notificaciones están permitidas).
    private func avisar(_ a: R.Aviso) {
        let c = UNUserNotificationCenter.current()
        switch a {
        case .cancelar:
            c.removePendingNotificationRequests(withIdentifiers: [R.avisoId])
        case .programar(let segundos):
            c.getNotificationSettings { st in
                let permiso = st.authorizationStatus
                guard permiso == .authorized || permiso == .provisional || permiso == .ephemeral else { return }
                let n = UNMutableNotificationContent()
                n.title = R.avisoTitulo; n.body = R.avisoCuerpo; n.sound = .default
                n.threadIdentifier = "alma.llave"
                n.interruptionLevel = st.timeSensitiveSetting == .enabled ? .timeSensitive : .active
                c.add(UNNotificationRequest(identifier: R.avisoId, content: n,
                                            trigger: UNTimeIntervalNotificationTrigger(timeInterval: max(1, segundos), repeats: false)))
            }
        }
    }

    /// Face ID, o el código del iPhone si Face ID no está o no pasa.
    private func confirmar(_ motivo: String, _ fin: @escaping (Bool) -> Void) {
        let c = LAContext()
        c.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: motivo) { ok, _ in DispatchQueue.main.async { fin(ok) } }
    }
}

/// Lo de la llave del anillo en el llavero de este iPhone (nunca en UserDefaults ni en el repo):
/// · «anillo»: el identificador del anillo emparejado; se lee también en segundo plano (después del primer desbloqueo).
/// · «login»: la copia de la llave del login para entrar sin Face ID con el anillo cerca; solo con el iPhone desbloqueado y
///   con código (si se quita el código del iPhone, iOS la borra).
enum LlaveAnilloLlavero {
    private static let servicio = "com.spacioam.alma.llaveanillo"
    private static func base(_ cuenta: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: servicio, kSecAttrAccount as String: cuenta]
    }

    static var anillo: String? { leer("anillo").flatMap { String(data: $0, encoding: .utf8) } }
    static func guardarAnillo(_ id: String) { guardar("anillo", Data(id.utf8), kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly) }

    static var login: Llavero.Par? { leer("login").flatMap { try? JSONDecoder().decode(Llavero.Par.self, from: $0) } }
    static func guardarLogin(_ par: Llavero.Par) {
        if let d = try? JSONEncoder().encode(par) { guardar("login", d, kSecAttrAccessibleWhenPasscodeSetThisDeviceOnly) }
    }
    static func borrarLogin() { SecItemDelete(base("login") as CFDictionary) }

    static func borrarTodo() {
        SecItemDelete([kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: servicio] as CFDictionary)
    }

    private static func leer(_ cuenta: String) -> Data? {
        var q = base(cuenta); q[kSecReturnData as String] = true; q[kSecMatchLimit as String] = kSecMatchLimitOne
        var r: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &r) == errSecSuccess else { return nil }
        return r as? Data
    }

    private static func guardar(_ cuenta: String, _ datos: Data, _ acceso: CFString) {
        SecItemDelete(base(cuenta) as CFDictionary)
        var q = base(cuenta); q[kSecValueData as String] = datos; q[kSecAttrAccessible as String] = acceso
        SecItemAdd(q as CFDictionary, nil)
    }
}

/// La pantalla de Alma cerrada: qué pasó, qué hacer y «Entrar con Face ID».
struct LlaveAnilloVista: View {
    @ObservedObject var llave: LlaveAnillo

    var body: some View {
        let e = llave.estado
        let dejaste = e.motivo != .alAbrir
        ZStack {
            Color.almaFondo.ignoresSafeArea()
            VStack(spacing: 18) {
                Spacer()
                Image(systemName: dejaste ? "iphone.slash" : "key.fill")
                    .font(.system(size: 40, weight: .regular))
                    .foregroundStyle(dejaste ? Color.almaCoral : Color.almaTinta)
                    .frame(width: 88, height: 88)
                    .background(Circle().fill(Color.almaTinta.opacity(0.06)))
                Text(LlaveAnilloReglas.titulo(e))
                    .font(.custom("Cormorant Garamond", size: 34).weight(.medium))
                    .foregroundStyle(Color.almaTinta)
                    .multilineTextAlignment(.center)
                Text(LlaveAnilloReglas.detalle(e))
                    .font(.custom("Montserrat", size: 15))
                    .foregroundStyle(Color.almaTinta.opacity(0.75))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer()
                Button { llave.entrarConFaceID() } label: {
                    Label("Entrar con Face ID", systemImage: "faceid")
                        .font(.custom("Montserrat", size: 16).weight(.semibold))
                        .frame(maxWidth: 360, minHeight: 52)
                        .background(Capsule().fill(Color.almaTinta))
                        .foregroundStyle(.white)
                }
                .buttonStyle(.plain)
                .accessibilityHint("Abre Alma con Face ID o con el código del iPhone")
            }
            .padding(.horizontal, 28).padding(.bottom, 28)
        }
        .animation(.easeInOut(duration: 0.25), value: e.motivo)
    }
}
