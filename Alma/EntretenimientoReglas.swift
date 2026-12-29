import Foundation

/// ENTRETENIMIENTO (Juan, 17-dic-2026: «en esta sección de entretenimiento nos tiene que aparecer un bento box donde aparezca
/// Xbox Play… Netflix, Disney Plus… el IPTV… Right Now Media, y que aquí también tenga un acceso para ir a Moments, para ver
/// Moments de personas cercanas o de mis grupos»). La pantalla vive en el Hub (js/alma-tablero.js, la opción del menú
/// «Entretenimiento»); cada cuadro le manda a la app { accion: "entretenimiento", servicio } (Puente.swift) y aquí se decide
/// qué hace. Lógica pura, sin iOS: Pruebas/Entretenimiento.
///   · Xbox: la pantalla de Xbox con Better xCloud (XboxReglas, XboxVista).
///   · Netflix y Disney+: su app con su enlace universal (en iOS la web no reproduce); si la app no está, su página de la
///     App Store. RightNow Media: su enlace; sin app, la web en Safari (ahí sí reproduce).
///   · IPTV: falta saber qué app usa Juan en el iPad (pregunta abierta, 17-dic-2026); mientras, el cuadro lo dice.
///   · Moments: los de tus grupos viven en Clubs (Hub Decisión 067); abre Clubs.
///   · YouTube y lo demás que abre su página: window.open del Hub, en su propia pestaña (NavegadorReglas.abreAparte), con pantalla completa.
/// Nunca se guardan ni se piden contraseñas: Juan entra él mismo en cada app. Sin logos de terceros: solo el nombre.
enum EntretenimientoReglas {
    enum Servicio: String, CaseIterable {
        case xbox, netflix, disneyplus, iptv, rightnow, moments
    }

    /// Qué hace la app con cada cuadro.
    enum Hacer: Equatable {
        /// la pantalla de Xbox (XboxVista)
        case xbox
        /// Clubs, donde viven los Moments de los grupos
        case moments
        /// la app por su enlace universal; si no abre, siNo (la App Store o la web)
        case abrir(URL, siNo: URL)
        /// todavía no se puede: se dice por qué
        case falta(String)
    }

    /// Lo que dice el cuadro de IPTV mientras Juan no diga qué app usa.
    static let faltaIPTV = "Todavía no sé qué app de IPTV usas en el iPad. Dímelo y la conecto aquí."

    static func hacer(_ servicio: String) -> Hacer? {
        guard let s = Servicio(rawValue: servicio.lowercased()) else { return nil }
        switch s {
        case .xbox: return .xbox
        case .moments: return .moments
        case .iptv: return .falta(faltaIPTV)
        case .netflix: return .abrir(URL(string: "https://www.netflix.com/browse")!, siNo: URL(string: "https://apps.apple.com/app/id363590051")!)
        case .disneyplus: return .abrir(URL(string: "https://www.disneyplus.com/home")!, siNo: URL(string: "https://apps.apple.com/app/id1446075923")!)
        case .rightnow: return .abrir(URL(string: "https://app.rightnowmedia.org/")!, siNo: URL(string: "https://app.rightnowmedia.org/")!)
        }
    }

    /// EL BUSCADOR (Juan, 17-dic-2026: «si yo pongo una película… me debería de buscar en Disney Plus, en Netflix, en IPTV, en
    /// Right Now Media… y abrir directamente la opción para ver esa película»). El Hub dice en qué servicio está (TMDB con datos
    /// de JustWatch, apps-script/entretenimiento.js) y la página manda { servicio, url }. La app abre ese enlace en la app del
    /// servicio (enlace universal) y, si no está, en Safari. Solo https y solo el dominio de ese servicio, sin cuenta ni puerto:
    /// la página no puede hacer que la app abra otra cosa. Nil si no cuadra (entonces la app hace lo del cuadro).
    static let dominios: [Servicio: Set<String>] = [
        .netflix: ["www.netflix.com"],
        .disneyplus: ["www.disneyplus.com"],
        .rightnow: ["app.rightnowmedia.org", "www.rightnowmedia.org"]
    ]

    static func busqueda(_ servicio: String, _ enlace: String) -> URL? {
        guard let s = Servicio(rawValue: servicio.lowercased()), let permitidos = dominios[s],
              let u = URL(string: enlace), u.scheme == "https", let h = u.host?.lowercased(), permitidos.contains(h),
              u.user == nil, u.password == nil, u.port == nil, enlace.count <= 300 else { return nil }
        return u
    }
}
