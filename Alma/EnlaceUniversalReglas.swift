import Foundation

/// Enlaces universales (Juan, 5-dic-2026): un enlace https://hub.spacioam.com/alma/… tocado en Mensajes, WhatsApp, Mail o
/// Notas abre la app de Alma en esa página, no Safari (sobre todo la Prueba guiada: /alma/inicio.html?prueba=<id>).
///   · iOS solo manda a la app lo que el Hub declara en /.well-known/apple-app-site-association (solo /alma/*) y la app
///     tiene el permiso applinks:hub.spacioam.com (project.yml). Lo demás del Hub (hola, login, kindle…) sigue en Safari.
///   · Aquí se decide qué se acepta: solo https, solo hub.spacioam.com y solo /alma/…; cualquier otro host, esquema o ruta
///     se ignora (seguridad: la app nunca abre por este camino una página que no sea del Hub).
/// Lógica pura, sin iOS: se prueba sola en Pruebas/EnlaceUniversal. La usa AlmaApp.swift (.onOpenURL).
enum EnlaceUniversalReglas {
    /// El único dominio de los enlaces universales (el mismo del permiso applinks: y del archivo del Hub).
    static let dominio = "hub.spacioam.com"
    /// Las rutas que abren la app (las mismas del apple-app-site-association del Hub: «/alma/*»).
    static let prefijo = "/alma/"

    /// La página que la app abre por un enlace universal, o nil si el enlace no es uno (se ignora).
    /// Se arma de nuevo con el dominio fijo: queda solo la ruta, la consulta (?prueba=…) y el ancla (#…).
    static func destino(_ u: URL) -> URL? {
        guard u.scheme?.lowercased() == "https",
              let c = URLComponents(url: u, resolvingAgainstBaseURL: false),
              c.host?.lowercased() == dominio,
              c.user == nil, c.password == nil,
              c.port == nil || c.port == 443 else { return nil }
        let ruta = c.percentEncodedPath
        guard ruta.hasPrefix(prefijo), !ruta.contains("\\") else { return nil }
        // Nada de «..» ni «.» (tampoco codificados): /alma/../login no puede salir de /alma/.
        let tramos = (ruta.removingPercentEncoding ?? ruta).split(separator: "/", omittingEmptySubsequences: false)
        guard !tramos.contains(where: { $0 == ".." || $0 == "." }) else { return nil }
        var limpio = URLComponents()
        limpio.scheme = "https"
        limpio.host = dominio
        limpio.percentEncodedPath = ruta
        limpio.percentEncodedQuery = c.percentEncodedQuery
        limpio.percentEncodedFragment = c.percentEncodedFragment
        return limpio.url
    }
}
