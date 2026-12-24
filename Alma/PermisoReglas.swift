import Foundation

/// El sí de Juan va atado a lo que él leyó, en la pestaña de cualquier agente: el botón que lo pidió (su número, su página y el
/// `sello` que le puso esa carga de la página) o la dirección que se quería abrir, y vale una vez. El sello lo compara la
/// página en el mismo instante del toque, con el elemento, su texto y su fila (ManosAlma.script, `tocar`): otra carga u otra
/// fila lo vuelven a pedir. Lógica pura: Pruebas/NavegadorIsla.
struct PermisoReglas {
    struct Pregunta: Equatable { let numero: String; let pagina: URL; let sello: String }
    static let abrir = "abrir"
    /// Las preguntas, por el paso que las hizo, y la última.
    private var preguntas: [String: Pregunta] = [:]
    private var ultima: Pregunta?
    /// Cada sí (su número, del Hub) queda con su pregunta la primera vez que se ve: lo que pida permiso después necesita otro.
    private var atados: [String: Pregunta] = [:]
    private var vistos: Set<String> = [], gastados: Set<String> = []

    mutating func pidio(paso: String, numero: String, pagina: URL?, sello: String) {
        ultima = pagina.flatMap { sello.isEmpty ? nil : Pregunta(numero: numero, pagina: $0, sello: sello) }
        if preguntas.count > 40 { preguntas = [:] }
        preguntas[paso] = ultima
    }
    /// Cambió la pestaña: ningún sí de antes vale.
    mutating func olvidar() { preguntas = [:]; ultima = nil; atados = [:] }
    /// La página no llegó a tocar (algo tapaba el botón): ese sí sigue sin usarse.
    mutating func noToco(_ si: String?) { if let si { gastados.remove(si) } }

    /// Un paso que llega con un sí: su sello, y el sí queda gastado. nil: hay que pedirlo. `de`: el paso que hizo la pregunta que
    /// Juan contestó (lo dice el Hub, Decisión 189); un Hub de antes no lo dice y vale la última.
    mutating func gastar(_ si: String?, de paso: String?, numero: String, pagina: URL?) -> String? {
        guard let si, !si.isEmpty else { return nil }
        if vistos.insert(si).inserted { atados[si] = paso.map { preguntas[$0] } ?? ultima }
        guard !gastados.contains(si), let p = atados[si], p.numero == numero, p.pagina == pagina else { return nil }
        gastados.insert(si)
        return p.sello
    }
}
