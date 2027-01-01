import Foundation

/// Dónde se detuvo la conexión, paso por paso: con una captura de esta parte se sabe qué falló (Juan no tiene computadora para leer
/// un registro). No guarda códigos de vínculo, nombres ni lo que hay en la pantalla: solo los pasos, el nombre del error y la hora.
/// No sabe nada de las piezas de afuera: MandoMotor traduce. Con su prueba en Pruebas/Mando.
struct MandoDiagnostico: Codable, Equatable {
    enum Paso: String, Codable, CaseIterable {
        case camino, vinculo, modo, piezas, pantalla
        var nombre: String {
            switch self {
            case .camino: "Camino dentro del iPhone"
            case .vinculo: "Vínculo"
            case .modo: "Modo de desarrollador"
            case .piezas: "Piezas de Apple"
            case .pantalla: "Pantalla y toques"
            }
        }
    }
    enum Marca: String, Codable {
        case falta = "Falta", va = "En eso", bien = "Listo", mal = "Se detuvo aquí"
    }
    enum Senal: Equatable {
        case abreCamino, faltaVinculo, vincula, busca, prepara, revisa, lista, baja
        /// `en`: el paso que nombra el error; nil si no lo dice (entonces es el que iba).
        case falla(en: Paso?)
    }

    private(set) var marcas: [Paso: Marca] = [:]
    private(set) var codigo = ""
    private(set) var cuando: Date?

    func marca(_ p: Paso) -> Marca { marcas[p] ?? .falta }
    /// El primero que no está listo: por ahí hay que seguir.
    var sigue: Paso? { Paso.allCases.first { marca($0) != .bien } }

    mutating func recibe(_ s: Senal, codigo: String = "", ahora: Date = Date()) {
        cuando = ahora
        self.codigo = codigo
        switch s {
        case .abreCamino: marcas = [.camino: .va]
        case .faltaVinculo: hasta(.vinculo, .falta)
        case .vincula: hasta(.vinculo, .va)
        case .busca: hasta(.modo, .va)
        // La conexión se abre antes de instalar las piezas: todavía no están listas.
        case .prepara, .baja: hasta(.piezas, .va)
        case .revisa: hasta(.pantalla, .va)
        case .lista: hasta(.pantalla, .bien)
        case .falla(let en?): hasta(en, .mal)
        case .falla(nil): marcas[Paso.allCases.first { marca($0) == .va } ?? sigue ?? .pantalla] = .mal
        }
    }

    /// Si se llegó a un paso, los de antes quedaron listos y los de después faltan.
    private mutating func hasta(_ p: Paso, _ m: Marca) {
        var antes = true
        for q in Paso.allCases {
            if q == p { marcas[q] = m; antes = false } else { marcas[q] = antes ? .bien : .falta }
        }
    }
}
