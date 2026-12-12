import Combine
import SwiftUI
import UIKit

extension Notification.Name {
    /// La lista tipo chat del Modo Alice (ListaAlice) como hoja encima del inicio en línea.
    static let abrirListaAlice = Notification.Name("alma.alice.lista")
    /// Los ajustes del Modo Alice (AjustesAlice) como hoja encima del inicio en línea.
    static let abrirAjustesAlice = Notification.Name("alma.alice.ajustes")
}

/// El Modo Alice en línea (Juan, 12-dic-2026): al tocar «Traducción», el inicio del Hub mismo se vuelve Modo Alice (la
/// píldora del menú pasa a Pausar + Terminar, fichas de idiomas arriba, la roca se queda). Nada de pantalla nueva: el motor
/// es el de siempre (ModoAlice.swift) y aquí está el puente con la página. La lógica pura en AliceReglas.swift («En línea»).
///   · Página → app (Puente.swift, { accion: "alice", que }): encender (destino opcional) · apagar · pausa · destino ·
///     estado · lista · ajustes. Sin «que», la pantalla nativa ModoAliceVista como siempre.
///   · App → página (window.AlmaAlice.evento): estado en cada cambio (con los idiomas en el primero tras encender), linea con
///     cada traducción nueva, oyendo (máx. 4 por segundo) y nivel (máx. 10 por segundo, solo encendido).
///   · Al fondo o bloqueado el motor sigue como siempre; oyendo y nivel no se mandan mientras la página no se ve. Al volver,
///     la app manda un estado.
///   · Los traductores de Apple (TraductorAppleVista) se montan en ContentView con TraductoresAlice mientras la pantalla
///     nativa no está abierta (esa monta los suyos): nunca dos a la vez.
final class AliceEnLinea {
    static let shared = AliceEnLinea()

    /// Lo que va a la página (lo pone Puente: AlmaAlice.evento).
    var alEvento: (([String: Any]) -> Void)?
    /// La pantalla nativa ModoAliceVista está abierta (ContentView): la página de abajo no se ve, sin oyendo ni nivel.
    var pantallaAbierta = false

    private let a = ModoAlice.shared
    /// La página ya usa el contrato en línea: desde aquí se le mandan los eventos.
    private var conectada = false
    private var ultimoEstado: AliceReglas.EstadoWeb?
    private var conIdiomas = false
    /// Pidió encender y el motor todavía no contesta (permisos, micrófono): el estado espera a que encienda o avise.
    private var esperandoEncender = false
    private var avisoTocado = false
    private var vueltaEncender = 0
    private var emitidas = Set<Int>()
    private var programado = false
    private var ultimoOyendo = ""
    private var ultimoNivel = -1.0
    private var frenoOyendo = AliceReglas.Freno(porSegundo: AliceReglas.oyendoPorSegundo)
    private var frenoNivel = AliceReglas.Freno(porSegundo: AliceReglas.nivelPorSegundo)
    private var oyendoLuego = false, nivelLuego = false
    private var bolsa = Set<AnyCancellable>()

    private init() {
        // Cualquier cambio del motor (llega antes del cambio: se mira en la vuelta siguiente, ya con el valor nuevo).
        a.objectWillChange.sink { [weak self] _ in self?.programar() }.store(in: &bolsa)
        a.$aviso.dropFirst().sink { [weak self] _ in self?.avisoTocado = true }.store(in: &bolsa)
        NotificationCenter.default.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            guard let self, self.conectada else { return }
            self.revisar(forzar: true)   // al volver, un estado (salvo a medio encender: ver revisar)
        }
    }

    /// Un pedido de la página (ya revisado: solo del marco principal).
    func manejar(_ p: AliceReglas.PedidoWeb) {
        // La primera vez: lo que ya estaba en la lista (de la pantalla nativa) no se manda como nuevo.
        if !conectada { conectada = true; emitidas = Set(a.lineas.map { $0.id }) }
        switch p {
        case .encender(let destino):
            if let destino { a.destino = destino }
            conIdiomas = true
            if a.activo { revisar(forzar: true); return }
            guard !esperandoEncender else { return }   // dos toques seguidos: un solo encendido
            esperandoEncender = true; avisoTocado = false; vueltaEncender += 1
            let mia = vueltaEncender
            a.encender()
            // Por si nada contesta (un permiso que no vuelve): a los 20 s la página recibe el estado como esté.
            DispatchQueue.main.asyncAfter(deadline: .now() + 20) { [weak self] in
                guard let self, self.esperandoEncender, self.vueltaEncender == mia else { return }
                self.esperandoEncender = false; self.revisar(forzar: true)
            }
            return
        case .apagar: esperandoEncender = false; a.apagar()
        case .pausa: a.alternarPausa()
        case .destino(let d): a.destino = d
        case .estado: conIdiomas = true
        case .lista: NotificationCenter.default.post(name: .abrirListaAlice, object: nil); return
        case .ajustes: NotificationCenter.default.post(name: .abrirAjustesAlice, object: nil); return
        case .pantalla, .nada: break
        }
        // La respuesta: el estado ya con el cambio hecho.
        DispatchQueue.main.async { [weak self] in self?.revisar(forzar: true) }
    }

    private var estadoActual: AliceReglas.EstadoWeb {
        let nombre: String
        switch a.estado {
        case .apagado: nombre = "apagado"
        case .escuchando: nombre = "escuchando"
        case .pausado: nombre = "pausado"
        }
        return AliceReglas.EstadoWeb(estado: nombre, destino: a.destino, oigo: a.oigo, detectar: a.detectar, hablando: a.hablando,
                                     oye: a.oye, habla: a.habla, aviso: a.aviso, dichas: a.dichas)
    }

    /// Una sola revisión por vuelta, por muchos cambios que lleguen juntos.
    private func programar() {
        guard conectada, !programado else { return }
        programado = true
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.programado = false
            self.revisar()
        }
    }

    private func revisar(forzar: Bool = false) {
        guard conectada else { return }
        let e = estadoActual
        var mandarEstado = forzar || e != ultimoEstado
        // A medio encender (los permisos de iOS, el micrófono) la página no ve un «apagado»: el estado sale cuando enciende
        // o cuando el motor avisa por qué no pudo. El aviso de permisos también hace que la app «vuelva».
        if esperandoEncender {
            if e.activo || avisoTocado { esperandoEncender = false; mandarEstado = true } else { mandarEstado = false }
        }
        if mandarEstado {
            ultimoEstado = e
            mandar(AliceReglas.eventoEstado(e, conIdiomas: conIdiomas))
            conIdiomas = false
        }
        // Las traducciones nuevas, en orden (al encender, la lista empieza vacía).
        if a.lineas.isEmpty { emitidas = [] }
        let ls = a.lineas.map { AliceReglas.LineaWeb(id: $0.id, original: $0.original, traducida: $0.traducida, propia: $0.propia) }
        for l in AliceReglas.lineasNuevas(ls, emitidas: emitidas) { emitidas.insert(l.id); mandar(AliceReglas.eventoLinea(l)) }
        if emitidas.count > 600 { emitidas = emitidas.intersection(ls.map { $0.id }) }
        mandarOyendo()
        mandarNivel()
    }

    /// ¿La página se ve? (la app adelante y sin la pantalla nativa encima)
    private var seVe: Bool { !pantallaAbierta && UIApplication.shared.applicationState == .active }

    /// Lo que va oyendo, máx. 4 por segundo; lo que se frena sale después con el último texto.
    private func mandarOyendo() {
        let t = a.oyendo
        guard t != ultimoOyendo, a.activo, seVe else { return }
        let ahora = Date()
        if frenoOyendo.deja(ahora) { ultimoOyendo = t; mandar(AliceReglas.eventoOyendo(t)); return }
        guard !oyendoLuego else { return }
        oyendoLuego = true
        DispatchQueue.main.asyncAfter(deadline: .now() + frenoOyendo.falta(ahora)) { [weak self] in
            self?.oyendoLuego = false; self?.mandarOyendo()
        }
    }

    /// El nivel de la voz de Alma para la roca, máx. 10 por segundo y solo encendido.
    private func mandarNivel() {
        let n = Double(a.nivel)
        guard abs(n - ultimoNivel) >= 0.01, a.activo, seVe else { return }
        let ahora = Date()
        if frenoNivel.deja(ahora) { ultimoNivel = n; mandar(AliceReglas.eventoNivel(n, hablando: a.hablando)); return }
        guard !nivelLuego else { return }
        nivelLuego = true
        DispatchQueue.main.asyncAfter(deadline: .now() + frenoNivel.falta(ahora)) { [weak self] in
            self?.nivelLuego = false; self?.mandarNivel()
        }
    }

    private func mandar(_ e: [String: Any]) { alEvento?(e) }
}

/// Las sesiones de la traducción de Apple (iOS 18+) para el Modo Alice en línea: las mismas vistas invisibles que monta la
/// pantalla nativa (TraductorAppleVista), aquí en ContentView. Con la pantalla nativa abierta (`oculto`) no se montan: esa
/// tiene las suyas.
struct TraductoresAlice: View {
    let oculto: Bool
    @ObservedObject private var apple = ModoAlice.shared.apple

    var body: some View {
        ZStack {
            #if canImport(Translation)
            if !oculto {
                if #available(iOS 18.0, *) {
                    ForEach(apple.pares, id: \.self) { par in TraductorAppleVista(par: par, apple: apple) }
                }
            }
            #endif
        }
        .frame(width: 1, height: 1)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
