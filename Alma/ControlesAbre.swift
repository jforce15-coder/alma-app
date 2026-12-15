import Foundation

extension Notification.Name {
    /// Un control del Centro de control (ControlesAbre): AlmaApp.swift lo recibe (tiene el Navegador) con la acción en `object`.
    static let controlAlma = Notification.Name("alma.control.abrir")
}

/// Lo que hace la app al tocar un control de Alma en el Centro de control (qué abre cada uno: ControlesReglas.swift). Espera a
/// que la app esté a la vista y su pantalla lista (AccionRapida.cuandoEsteLista, la misma espera de la Cámara desde el ícono)
/// y va por los caminos de siempre: la voz de «Pregúntale a Alma», los enlaces alma:// de .onOpenURL (AlmaApp.abrirEnlace),
/// las páginas del Hub en la pestaña de Alma, el botón Navegador del inicio (.modoNavegador «abrir») y el chat de Alma.
@MainActor
enum ControlesAbre {
    /// El intent del control (ControlAlmaIntent) llega aquí con su id.
    static func pedir(id: String?) {
        guard let c = ControlesReglas.control(id: id) else { return }
        let a = ControlesReglas.ficha(c).accion
        AccionRapida.cuandoEsteLista { NotificationCenter.default.post(name: .controlAlma, object: a) }
    }

    /// AlmaApp.swift: la acción del control, con el Navegador de la app.
    static func hacer(_ a: ControlesReglas.Accion, _ nav: Navegador) {
        switch a {
        case .hablar(let texto):
            PreguntarleAAlma.hablar(texto)
        case .enlace(let e):
            if let u = URL(string: e) { AlmaApp.abrirEnlace(u, nav) }
        case .pagina(let p):
            NotificationCenter.default.post(name: .manosAlma, object: nil)   // si la pantalla de la llamada estaba encima, se baja
            if let u = URL(string: p), let sala = SalaReglas.desdeEnlace(u) { NotificationCenter.default.post(name: .abrirSala, object: nil, userInfo: ["url": sala]) }   // el control «Sala»: su pantalla sin barras (SalaVista.swift)
            else if let u = URL(string: p) { nav.cargarEnAlma(u) }   // en la pestaña de Alma
        case .navegador:
            NotificationCenter.default.post(name: .manosAlma, object: nil)
            NotificationCenter.default.post(name: .modoNavegador, object: "abrir")   // el botón Navegador del inicio
        case .chat:
            NotificationCenter.default.post(name: .manosAlma, object: nil)
            nav.alInicio(ControlesReglas.chatJS)
        }
    }
}
