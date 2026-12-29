import AVFoundation
import UIKit
import UserNotifications

/// Hace lo que se entendió sin internet (AccionesLocalesReglas.swift) y devuelve la frase, que siempre sale de cómo quedó.
/// Usa las mismas piezas que la llamada con señal (Temporizadores, GuiaCamino, SpotifyAlma, la Cámara). No pide sesión con el
/// Hub, no manda mensajes, no llama y no cambia datos. Lo usan la voz local (ClaudioLocal) y el Modo calle.
final class AccionesLocales {
    static let shared = AccionesLocales()
    typealias R = AccionesLocalesReglas

    /// Las reglas de texto (acciones-locales.json, dentro de la app). nil: no se pudo leer; todo se guarda.
    let reglas: R? = Bundle.main.url(forResource: "acciones-locales", withExtension: "json").flatMap { try? Data(contentsOf: $0) }.flatMap { R(json: $0) }

    /// Sin internet: hace lo que se puede, o guarda el pedido con su id. listo(lo que dice Alma) una sola vez, en el hilo
    /// principal. La primera vez desde que se fue la señal, antes dice que está en modo limitado y qué puede hacer.
    func atender(_ t: String, id: String, intentado: Bool, _ listo: @escaping (String) -> Void) {
        let decir: (String) -> Void = { f in
            guard Senal.shared.avisarLimite() else { listo(f); return }
            listo(f == R.queHago ? R.limitado : R.limitado + " " + f)
        }
        if let e = Telefono.shared.entiende(t) { Telefono.shared.hacer(e, decir); return }   // «quiero llamar a Gabriel», «sube el brillo»
        if let e = AbrirApp.shared.entiende(t, sinSenal: true) { AbrirApp.shared.hacer(e, decir); return }   // «abre Mapas», «corre mi atajo X»
        switch reglas?.entender(t) ?? .guardar {
        case .guardar: decir(PedidosGuardados.shared.guardar(t, id: id, intentado: intentado))
        case .decir(let f): decir(f)
        case .hacer(let a): hacer(a, decir)
        }
    }

    /// ¿Esto se contestaría con lo de hoy? Quien muestra la respuesta como notificación no la muestra (Modo instrucción).
    func esDeLoDeHoy(_ t: String) -> Bool {
        if case .hacer(let a)? = reglas?.entender(t) { return a.esDeLoDeHoy }
        return false
    }

    /// Ya había salido y se fue la señal, y Alma ya habló: se guarda sin decir nada. nil: no era un pedido (un «sí» suelto, ruido).
    func guardarCallado(_ t: String, id: String) -> String? {
        guard reglas.map({ $0.entender(t) == .guardar }) ?? true else { return nil }
        return PedidosGuardados.shared.guardar(t, id: id, intentado: true)
    }

    private func hacer(_ a: R.Accion, _ dado: @escaping (String) -> Void) {
        // Nunca en silencio: si algo no contesta (Spotify dormido), lo dice; y una sola respuesta.
        var contesto = false
        let listo: (String) -> Void = { f in if !contesto { contesto = true; dado(f) } }
        DispatchQueue.main.asyncAfter(deadline: .now() + 10) { listo("Todavía no me contesta. No sé si se hizo.") }
        switch a {
        case .hora: listo(R.fraseHora(Date(), .current))
        case .fecha: listo(R.fraseFecha(Date(), .current))
        case .queHago: listo(R.queHago)
        case .queGuarde: listo(PedidosGuardados.shared.queGuarde)
        // Con algo guardado los atiende antes PedidosGuardados.atiende: aquí solo llega si no hay nada.
        case .mandarGuardados, .borrarGuardados: listo(PedidosGuardadosReglas.queGuarde([], ahora: Date(), .current))
        case .temporizadorPoner(let s, let n): temporizador(["accion": "poner", "segundos": s, "nombre": n], puesto: true, listo)
        case .temporizadorVer: temporizador(["accion": "ver"], puesto: false, listo)
        case .temporizadorQuitar(let c): temporizador(["accion": "cancelar", "cual": c], puesto: false, listo)
        case .linterna(let on): listo(linterna(on))
        case .camara: camara(listo)
        case .musicaParar: SpotifyAlma.shared.pausar { ok in if ok { VigiaMusica.laPidieronParar() }; listo(R.fraseMusica(a, ok: ok, conectada: SpotifyAlma.shared.conectado)) }
        case .musicaSeguir: SpotifyAlma.shared.seguir { ok in listo(R.fraseMusica(a, ok: ok, conectada: SpotifyAlma.shared.conectado)) }
        case .musicaSiguiente: SpotifyAlma.shared.siguiente { ok in listo(R.fraseMusica(a, ok: ok, conectada: SpotifyAlma.shared.conectado)) }
        case .guiaParar:
            let g = GuiaCamino.shared, habia = g.activa
            g.terminar()
            listo(R.fraseGuiaParar(habia: habia, sigue: g.activa))
        case .guiaSeguir:
            let g = GuiaCamino.shared
            listo(R.fraseGuiaSeguir(activa: g.activa, llego: g.llego, destino: g.destino, proximo: g.proximo, faltan: g.faltan, minutos: g.minutosFaltan))
        // Lo de hoy guardado (LoDeHoy.swift, Hub Decisión 173): solo lee la copia cifrada; nada sale del teléfono.
        case .agenda(let m): listo(LoDeHoy.shared.contestar(.agenda(manana: m)))
        case .llegadas(let m): listo(LoDeHoy.shared.contestar(.llegadas(manana: m)))
        case .salidas(let m): listo(LoDeHoy.shared.contestar(.salidas(manana: m)))
        case .hospedados: listo(LoDeHoy.shared.contestar(.hospedados))
        case .decisiones: listo(LoDeHoy.shared.contestar(.decisiones))
        }
    }

    private func temporizador(_ p: [String: Any], puesto: Bool, _ listo: @escaping (String) -> Void) {
        Temporizadores.shared.herramienta(p) { r, error in
            UNUserNotificationCenter.current().getNotificationSettings { s in
                let avisos = s.authorizationStatus != .denied
                DispatchQueue.main.async { listo(R.fraseTemporizador(r, puesto: puesto, error: error, avisos: avisos)) }
            }
        }
    }

    /// La luz de atrás. No pide permiso de cámara: no toma imagen.
    private func linterna(_ on: Bool) -> String {
        guard let c = AVCaptureDevice.default(for: .video), c.hasTorch else { return R.fraseLinterna(prendida: on, quedo: !on, hay: false) }
        if !on || c.isTorchAvailable, (try? c.lockForConfiguration()) != nil {
            c.torchMode = on ? .on : .off
            c.unlockForConfiguration()
        }
        return R.fraseLinterna(prendida: on, quedo: c.torchMode == .on, hay: true)
    }

    private func camara(_ listo: @escaping (String) -> Void) {
        guard UIApplication.shared.applicationState == .active else { listo("Para abrir la cámara, desbloquea el teléfono y abre Alma."); return }
        // Se abre a pantalla completa (ContentView): se sabe si salió porque aparece una pantalla nueva encima.
        let encima: () -> UIViewController? = {
            UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap { $0.windows }.first { $0.isKeyWindow }?.rootViewController?.presentedViewController
        }
        let antes = encima()
        NotificationCenter.default.post(name: .abrirCamara, object: nil)
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
            let ahora = encima()
            listo(ahora != nil && ahora !== antes ? "Ya está la cámara." : "No vi que se abriera la cámara. Ábrela desde la pantalla.")
        }
    }
}
