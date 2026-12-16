import Foundation

/// Fotos de ejemplo e «Importar todas las coincidencias» (T5 de «Ordenar por categorías»; Juan, 16-dic-2026: «el usuario
/// puede agregar una nueva categoría y puede meter unas 5 fotos que pertenezcan a esa categoría, y después debería tener un
/// botón para importar todas las coincidencias»). La lógica pura, solo con números: cuáles fotos se comparan (las
/// candidatas, sacadas del índice de fotos por tipo y etiquetas), desde qué distancia una foto se parece a los ejemplos y los
/// textos del avance. Las huellas de imagen y sus distancias las calcula CoincidenciasFotos (Vision, en el teléfono y sin
/// internet). Nada de esto sale del teléfono. Pruebas: Pruebas/Coincidencias/main.swift.
enum CoincidenciasReglas {
    typealias O = OrdenarReglas
    typealias C = CategoriasReglas

    /// Desde cuántas fotos de ejemplo se enciende el botón (supuesto S5: Juan dijo «unas 5»; la pantalla pide 5).
    static let minimoEjemplos = 3
    static let ejemplosPedidos = 5
    /// Con cuántos ejemplos se compara como mucho (los más nuevos): más no mejora y cada uno es una distancia por foto.
    static let maxEjemplos = 12
    /// Si el índice da menos candidatas que esto (por tipo o etiqueta), se comparan todas las fotos.
    static let minimoCandidatas = 200
    /// El lado de la miniatura para la huella (la misma de Vision en Ordenar).
    static let ladoHuella = 299.0

    /// La distancia de corte: la mediana de las distancias entre los ejemplos × 1,25 (lo que se parece tanto como se
    /// parecen ellos entre sí), nunca más que `tope` (para no traer de todo) ni menos que `piso` (si los ejemplos son casi la
    /// misma foto, que igual traiga las de la misma cocina). Huellas de la revisión 2 de Vision: distancias de 0 a ~1,4.
    static let factor = 1.25
    static let tope = 0.6
    static let piso = 0.3

    /// Si ya se puede tocar «Importar todas las coincidencias».
    static func puedeImportar(_ ejemplos: Int) -> Bool { ejemplos >= minimoEjemplos }

    /// Lo que dice una categoría sin ejemplos suficientes.
    static func textoEjemplos(_ n: Int) -> String {
        n <= 0 ? "Mete \(ejemplosPedidos) fotos de ejemplo" : "Mete \(ejemplosPedidos) fotos de ejemplo (llevas \(n))"
    }

    /// Los ejemplos con los que se compara: los más nuevos, como mucho maxEjemplos.
    static func ejemplos(de c: String, _ e: C.Estado) -> [String] { Array(C.ejemplos(de: c, e).prefix(maxEjemplos)) }

    /// Las 2 etiquetas de Vision con más confianza de una foto (las que cuentan).
    static func principales(_ f: O.Foto) -> Set<String> {
        Set(f.etiquetas.filter { $0.confianza >= O.confianzaMinima }.sorted { $0.confianza > $1.confianza }.prefix(2).map { $0.id })
    }

    /// Las fotos que se comparan con los ejemplos: nunca videos (las huellas son de imagen), ni lo que ya está en la
    /// categoría (`ya`), ni lo que el usuario quitó antes (`noVan`, supuesto S7), ni los ejemplos. De esas, las del mismo
    /// tipo o con una etiqueta principal en común con algún ejemplo; si son menos de minimoCandidatas, todas. De la más nueva
    /// a la más vieja (si se para a medias, lo reciente ya se miró).
    static func candidatas(ejemplos: [O.Foto], fotos: [O.Foto], ya: Set<String>, noVan: Set<String>) -> [String] {
        let deEjemplo = Set(ejemplos.map { $0.id })
        let base = fotos.filter { !$0.esVideo && !ya.contains($0.id) && !noVan.contains($0.id) && !deEjemplo.contains($0.id) }
        let tipos = Set(ejemplos.map { O.tipo($0) })
        var etiquetas = Set<String>()
        for f in ejemplos { etiquetas.formUnion(principales(f)) }
        let parecidas = base.filter { tipos.contains(O.tipo($0)) || !principales($0).isDisjoint(with: etiquetas) }
        let elegidas = parecidas.count < minimoCandidatas ? base : parecidas
        return elegidas.sorted { (($0.fecha ?? .distantPast), $0.id) > (($1.fecha ?? .distantPast), $1.id) }.map { $0.id }
    }

    static func mediana(_ xs: [Double]) -> Double? {
        guard !xs.isEmpty else { return nil }
        let s = xs.sorted(), m = s.count / 2
        return s.count % 2 == 1 ? s[m] : (s[m - 1] + s[m]) / 2
    }

    /// La distancia de corte con las distancias entre los ejemplos (todos con todos). Sin distancias: el tope.
    static func umbral(_ distanciasEntreEjemplos: [Double]) -> Double {
        guard let m = mediana(distanciasEntreEjemplos) else { return tope }
        return max(piso, min(tope, m * factor))
    }

    /// Una foto se trae si su distancia al ejemplo más parecido no pasa del corte.
    static func coincide(_ distanciaMinima: Double, umbral: Double) -> Bool { distanciaMinima <= umbral }

    /// Lo encontrado, de lo más parecido a lo menos.
    static func porParecido(_ encontradas: [String: Double]) -> [String] {
        encontradas.sorted { $0.value != $1.value ? $0.value < $1.value : $0.key < $1.key }.map { $0.key }
    }

    /// «1 200», «48»: miles con espacio duro (como ActividadReglas.miles; aquí aparte para que la prueba compile sola).
    static func miles(_ n: Int) -> String {
        let s = String(abs(n))
        var r = ""
        for (i, ch) in s.enumerated() {
            if i > 0 && (s.count - i) % 3 == 0 { r.append("\u{00A0}") }
            r.append(ch)
        }
        return (n < 0 ? "-" : "") + r
    }

    /// La línea del avance: «Miré 1 200 de 3 400 · traje 48».
    static func textoAvance(miradas: Int, total: Int, traidas: Int) -> String {
        "Miré \(miles(miradas)) de \(miles(total)) · traje \(miles(traidas))"
    }

    /// Lo que queda escrito al terminar o al parar.
    static func textoFin(miradas: Int, total: Int, traidas: Int, parada: Bool) -> String {
        let traje = traidas == 0 ? "no encontré ninguna parecida" : traidas == 1 ? "traje 1" : "traje \(miles(traidas))"
        if parada { return "Paraste: miré \(miles(miradas)) de \(miles(total)) y \(traje)." }
        return "Listo: miré \(miles(total)) y \(traje)." + (traidas > 0 ? " Quita las que no van." : "")
    }
}
