import os
import SwiftUI
import UIKit

/// LA CAPA PRIVADA DE CLUBS (T12; Juan, 16-dic-2026: «lo que pasa dentro del chat del grupo es 100 % privado, como un grupo de
/// WhatsApp»; supuestos S12 y S13; Hub Decisión 067). Todo lo del grupo va dentro de ClubsPrivado { … }: la pantalla del grupo
/// (ClubsGrupoVista) y cada cosa que se abre encima (la hoja de Moments, una .sheet o una .fullScreenCover: hay un check).
/// Lo que hace, en un solo lugar (la lógica: ClubsPrivadoReglas):
///   · Capa segura: el contenido se dibuja dentro de la vista de adentro de un campo de contraseña (isSecureTextEntry), que
///     iOS deja en negro en capturas, grabaciones y al duplicar la pantalla. Se busca por su capa, no por su nombre; si no
///     está (otra versión de iOS), el contenido se monta igual sin ella y se anota: nunca se cae ni deja de verse.
///   · Grabando o duplicando la pantalla (ClubsPantalla.seGraba): tapado con el vidrio del Tema, «Pausado mientras se graba
///     la pantalla». La nota que suena para por su única vía (ventanilla.puedoSonar, en ClubsReproductor), no aquí.
///   · Selector de apps (la app deja de estar activa): tapado, para que la tarjeta de Alma no muestre caras ni notas.
///   · Captura: con alCapturar (solo la pantalla del grupo, para avisar una vez), el grupo anota quién la intentó (S13).
/// No hay forma de guardar, compartir, copiar ni arrastrar nada del grupo (checks de «Probar Clubs»). Nada impide fotografiar
/// la pantalla con otro teléfono. La única salida permitida es agregar la Reunión del grupo al calendario.
struct ClubsPrivado<Contenido: View>: View {
    private let contenido: Contenido
    private let alCapturar: (() -> Void)?

    init(alCapturar: (() -> Void)? = nil, @ViewBuilder contenido: () -> Contenido) {
        self.contenido = contenido()
        self.alCapturar = alCapturar
    }

    var body: some View {
        ClubsCapaSegura(contenido: contenido, alCapturar: alCapturar)
    }
}

/// El puente a UIKit: un controlador (no una vista) para que lo de adentro pueda abrir hojas y la cámara como siempre.
struct ClubsCapaSegura<Contenido: View>: UIViewControllerRepresentable {
    let contenido: Contenido
    let alCapturar: (() -> Void)?

    func makeUIViewController(context: Context) -> ClubsCapaControlador<Contenido> {
        ClubsCapaControlador(contenido: contenido, alCapturar: alCapturar)
    }

    func updateUIViewController(_ c: ClubsCapaControlador<Contenido>, context: Context) {
        c.poner(contenido, alCapturar: alCapturar)
    }
}

/// Monta el contenido dentro de la capa segura (o sin ella) y el tapado encima. Todo en el hilo principal.
final class ClubsCapaControlador<Contenido: View>: UIViewController {
    typealias R = ClubsPrivadoReglas

    private let adentro: UIHostingController<Contenido>
    private let tapado: UIHostingController<ClubsTapadoVista>
    /// El campo de contraseña dueño de la capa segura: se queda vivo mientras viva este controlador.
    private let campo = UITextField()
    private var alCapturar: (() -> Void)?
    private var observadores: [NSObjectProtocol] = []
    private var activa = true
    private var mostrado: R.Estado = .normal
    private(set) var montaje: R.Montaje = .sinCapa

    init(contenido: Contenido, alCapturar: (() -> Void)?) {
        adentro = UIHostingController(rootView: contenido)
        tapado = UIHostingController(rootView: ClubsTapadoVista(estado: .normal))
        self.alCapturar = alCapturar
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { return nil }

    deinit {
        observadores.forEach { NotificationCenter.default.removeObserver($0) }
    }

    func poner(_ contenido: Contenido, alCapturar: (() -> Void)?) {
        adentro.rootView = contenido
        self.alCapturar = alCapturar
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .clear
        adentro.view.backgroundColor = .clear
        tapado.view.backgroundColor = .clear

        let lienzo = ClubsCapa.lienzo(de: campo)
        montaje = lienzo == nil ? .sinCapa : .capaSegura
        let caja: UIView
        if let l = lienzo {
            l.frame = view.bounds
            l.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            view.addSubview(l)
            caja = l
        } else {
            caja = view
        }
        meter(adentro, en: caja)
        meter(tapado, en: view)
        tapado.view.isHidden = true

        let c = NotificationCenter.default
        observadores = [
            c.addObserver(forName: UIScreen.capturedDidChangeNotification, object: nil, queue: .main) { [weak self] _ in self?.revisar() },
            c.addObserver(forName: UIApplication.willResignActiveNotification, object: nil, queue: .main) { [weak self] _ in
                self?.activa = false
                self?.revisar()
            },
            c.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
                self?.activa = true
                self?.revisar()
            },
            c.addObserver(forName: UIApplication.userDidTakeScreenshotNotification, object: nil, queue: .main) { [weak self] _ in
                guard let self, self.viewIfLoaded?.window != nil else { return }
                self.alCapturar?()
            }
        ]
        activa = UIApplication.shared.applicationState == .active
        revisar()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        revisar()
    }

    private func meter(_ hijo: UIViewController, en caja: UIView) {
        addChild(hijo)
        hijo.view.frame = caja.bounds
        hijo.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        caja.addSubview(hijo.view)
        hijo.didMove(toParent: self)
    }

    /// Tapa o destapa según lo que pasa (grabando · selector · normal).
    private func revisar() {
        let e = R.estado(pantallaGrabada: ClubsPantalla.seGraba, activa: activa)
        guard e != mostrado else { return }
        mostrado = e
        tapado.rootView = ClubsTapadoVista(estado: e)
        let tapa = R.tapado(e)
        tapado.view.isHidden = !tapa
        adentro.view.accessibilityElementsHidden = tapa
        if tapa { UIAccessibility.post(notification: .screenChanged, argument: tapado.view) }
    }
}

/// La capa segura de iOS: la vista de adentro de un campo de contraseña. Se busca por su capa (la primera capa del campo que
/// es de una de sus vistas; en iOS 17 y después, la primera), nunca por su nombre, que cambió entre versiones.
enum ClubsCapa {
    private static let registro = Logger(subsystem: "Clubs", category: "privado")

    /// La vista segura, ya sacada del campo y lista para recibir el contenido; nil si esta versión de iOS no la tiene (se
    /// anota y el grupo se monta sin ella).
    static func lienzo(de campo: UITextField) -> UIView? {
        campo.isSecureTextEntry = true
        let vistas = campo.subviews
        let capas = campo.layer.sublayers ?? []
        let i = ClubsPrivadoReglas.capaSegura(capas.map { capa in vistas.firstIndex { $0.layer === capa } })
        guard let i, vistas.indices.contains(i) else {
            registro.notice("\(ClubsPrivadoReglas.notaSinCapa, privacy: .public)")
            return nil
        }
        let l = vistas[i]
        l.removeFromSuperview()
        l.subviews.forEach { $0.removeFromSuperview() }
        l.isUserInteractionEnabled = true
        l.backgroundColor = .clear
        return l
    }
}

/// El tapado: el fondo del Tema, lleno (en el selector de apps no se ve nada del grupo), y al centro el vidrio del Tema con
/// por qué. Una sola roca: aquí no se dibuja ninguna.
struct ClubsTapadoVista: View {
    let estado: ClubsPrivadoReglas.Estado
    @Environment(\.colorScheme) private var esquema

    var body: some View {
        let fondo = ClubsTema.fondo(esquema == .dark)
        ZStack {
            Tema.color(fondo)
            if let texto = ClubsPrivadoReglas.texto(estado) {
                AvisoTema { t in
                    HStack(spacing: 10) {
                        Image(systemName: ClubsPrivadoReglas.icono(estado))
                            .font(.system(size: 15, weight: .semibold))
                            .accessibilityHidden(true)
                        Text(texto)
                            .font(Tema.letra(TemaReglas.cuerpo, .seminegrita))
                            .multilineTextAlignment(.center)
                    }
                    .foregroundStyle(t.principal)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 14)
                }
                .padding(.horizontal, 24)
            }
        }
        .ignoresSafeArea()
        .accessibilityElement(children: .combine)
    }
}

/// La línea de las historias cuando alguien intentó tomar una captura (S13): «Tú intentaste tomar una captura». No es una
/// nota: no suena ni cuenta como nueva.
struct ClubsLineaCaptura: View {
    let captura: ClubsCaptura
    let grupo: ClubsGrupo
    let tintas: Tema.Tintas

    var body: some View {
        let p = grupo.persona(captura.de)
        HStack(spacing: 6) {
            Image(systemName: "eye.slash")
                .font(.system(size: 11, weight: .semibold))
                .accessibilityHidden(true)
            Text(ClubsPrivadoReglas.lineaCaptura(nombre: p?.nombre ?? "", soyYo: p?.soyYo ?? false))
                .font(Tema.letra(TemaReglas.nota))
        }
        .foregroundStyle(tintas.suave)
        .padding(.horizontal, 20)
        .padding(.bottom, 6)
    }
}
