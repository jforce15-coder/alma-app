import Foundation

/// El sí de Juan va atado a su botón, en la pestaña de cualquier agente: vale para el último botón que lo pidió antes de ese
/// sí (el mismo número, en la misma página y con el mismo texto) y para un solo toque. Otro botón, otra página, un texto que
/// cambió o un segundo toque lo vuelven a pedir. Lógica pura: Pruebas/NavegadorIsla.
struct PermisoReglas {
    struct Boton: Equatable { let numero: String; let pagina: URL; let texto: String }
    /// El último botón que pidió permiso.
    private var pide: Boton?
    /// Cada sí (su número, del Hub) queda con el botón que esperaba cuando se vio por primera vez: lo que pida permiso
    /// después necesita otro sí.
    private var atados: [String: Boton] = [:]
    private var vistos: Set<String> = [], gastados: Set<String> = []

    mutating func pidio(numero: String, pagina: URL?, texto: String) {
        pide = pagina.flatMap { texto.isEmpty ? nil : Boton(numero: numero, pagina: $0, texto: texto) }
    }
    /// Cambió la pestaña, o lo que se pide ahora no es un botón: ningún sí de antes vale para un botón.
    mutating func olvidar() { pide = nil; atados = [:] }
    /// La página no llegó a tocar (algo tapaba el botón): ese sí sigue sin usarse.
    mutating func noToco(_ si: String?) { if let si { gastados.remove(si) } }

    /// Un toque que llega con un sí: el texto que el botón debe tener todavía, y el sí queda gastado. nil: hay que pedirlo.
    mutating func gastar(_ si: String?, numero: String, pagina: URL?) -> String? {
        guard let si, !si.isEmpty else { return nil }
        if vistos.insert(si).inserted { atados[si] = pide }
        guard !gastados.contains(si), let b = atados[si], b.numero == numero, b.pagina == pagina else { return nil }
        gastados.insert(si)
        return b.texto
    }
}
