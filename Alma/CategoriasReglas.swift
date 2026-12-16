import Foundation

/// Ordenar por categorías (Juan, 16-dic-2026: «hoy estamos clasificando por año. Y yo creo que no deberíamos de clasificar por
/// año, sino… por tipo, por categoría… que se agrupen solas al principio, pero que el usuario tenga la capacidad de cambiar
/// esas agrupaciones en cualquier momento»). La lógica pura de las categorías de Ordenar el teléfono: cuáles arma Alma sola
/// al principio, a cuál va cada pieza, los filtros, la vista y los cambios a mano. Sin PhotoKit ni archivos (eso es
/// CategoriasGuardadas y OrdenarFotos). Nada de esto sale del teléfono. Pruebas: Pruebas/Categorias/main.swift.
enum CategoriasReglas {
    typealias O = OrdenarReglas

    /// Una categoría: un grupo de piezas con nombre (Familia, Bancos, Cocina de la casa del lago). `id` no cambia aunque se
    /// renombre (así Alma reconoce su álbum en Fotos por el identificador guardado y no por el título).
    struct Categoria: Codable, Equatable, Identifiable {
        var id: String
        var nombre: String
        /// La armó Alma sola al principio (supuesto S6); las demás las crea el usuario.
        var deFabrica: Bool
    }

    /// La categoría de fábrica de un tipo de foto (los nombres viven en OrdenarReglas.TipoFoto.categoria).
    static func deFabrica(_ t: O.TipoFoto) -> Categoria {
        Categoria(id: "fab-" + t.rawValue, nombre: t.categoria, deFabrica: true)
    }

    /// Las de fábrica, en su orden de siempre.
    static var deFabricaTodas: [Categoria] { O.TipoFoto.allCases.map(deFabrica) }
}
