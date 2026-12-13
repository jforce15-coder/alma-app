import Foundation

/// Login una vez en las pestañas de agente (Juan, 13-dic-2026: «Le hago el login de Airbnb, termina una tarea y en la nueva
/// sesión de navegación me lo vuelve a pedir… Que solo se tenga que hacer login una vez»).
/// Muchos sitios (Airbnb entre ellos) guardan el login en cookies de sesión: sin fecha de vencimiento. Safari las conserva,
/// pero WKWebView las tiene solo en memoria: al cerrar la app o recrear la pestaña se pierden aunque el almacén sea
/// persistente. Por eso la pestaña (AlmacenAgentes, SesionAgente.swift) las vuelve a guardar con fecha: `durable` dice cuál
/// y con qué, sin tocar el nombre, el valor, el dominio, la ruta, secure, httpOnly ni sameSite.
/// Una cookie que la app alargó se renueva mientras la app se use (le quedan menos de `renovarAntes`); si el sitio la borra
/// (cerrar sesión), ya no está en el almacén y no vuelve. «Borrar la sesión» borra todo el almacén y la lista.
/// Reglas puras (Pruebas/SesionGuardada).
enum SesionGuardadaReglas {

    typealias Cookie = [HTTPCookiePropertyKey: Any]

    /// Cuánto dura una cookie de sesión guardada desde que la app la alarga o la renueva.
    static let dura: TimeInterval = 30 * 24 * 3600
    /// Una cookie que la app ya alargó se renueva cuando le queda menos que esto.
    static let renovarAntes: TimeInterval = 10 * 24 * 3600
    /// Como mucho, cuántas cookies alargadas recuerda (solo dominio, ruta y nombre; nunca el valor).
    static let recordarMax = 2000

    /// Quién es la cookie (sin su valor): dominio, ruta y nombre. Es lo que se recuerda de las alargadas.
    static func clave(_ c: Cookie) -> String {
        let dominio = ((c[.domain] as? String) ?? "").lowercased()
        let ruta = (c[.path] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? "/"
        return dominio + "|" + ruta + "|" + ((c[.name] as? String) ?? "")
    }

    /// ¿Es de sesión? Sin fecha de vencimiento ni Max-Age: el sitio quiere que viva solo mientras el navegador esté abierto.
    static func deSesion(_ c: Cookie) -> Bool { c[.expires] == nil && c[.maximumAge] == nil }

    /// La cookie que se vuelve a guardar, o nil si se deja como está:
    ///  · de sesión → la misma con vencimiento `ahora + dura`;
    ///  · una que la app ya alargó (`alargadas`) y vence en menos de `renovarAntes` → la misma, renovada;
    ///  · las demás (las que tienen la fecha del sitio) no se tocan.
    static func durable(_ c: Cookie, alargadas: Set<String>, ahora: Date) -> Cookie? {
        guard let nombre = c[.name] as? String, !nombre.isEmpty, c[.value] != nil,
              let dominio = c[.domain] as? String, !dominio.isEmpty else { return nil }
        if !deSesion(c) {
            guard alargadas.contains(clave(c)), let vence = c[.expires] as? Date,
                  vence > ahora, vence.timeIntervalSince(ahora) < renovarAntes else { return nil }
        }
        // Se arma de nuevo solo con lo que define la cookie: copiar todo traía las marcas internas de «de sesión» (Discard,
        // la versión 1 sin Max-Age) y la cookie nueva seguía muriendo al cerrar la app (la prueba lo vio en la Mac del PR).
        var n: Cookie = [.expires: ahora.addingTimeInterval(dura)]
        for k in copiar { if let v = c[k] { n[k] = v } }
        return n
    }

    /// Lo que se copia tal cual de la cookie del sitio (nombre, valor, dominio, ruta, secure, httpOnly, SameSite y puerto).
    static let copiar: [HTTPCookiePropertyKey] = [.name, .value, .domain, .path, .secure, .sameSitePolicy, .port,
                                                  .comment, .commentURL, .originURL, HTTPCookiePropertyKey("HttpOnly")]

    /// Las alargadas que se siguen recordando: solo las que aún están en el almacén (las que el sitio borró se olvidan).
    static func quedan(_ alargadas: Set<String>, presentes: Set<String>) -> Set<String> {
        let q = alargadas.intersection(presentes)
        return q.count <= recordarMax ? q : Set(q.sorted().prefix(recordarMax))
    }
}
