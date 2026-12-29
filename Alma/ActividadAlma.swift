import ActivityKit

/// Una Actividad en vivo de Alma (ActividadReglas.swift): la comparten la app, que la empieza, cambia y termina
/// (IslaActividades.swift), y la extensión de la isla, que la dibuja (IslaAlma/IslaAlma.swift). Lo estático es solo el tipo;
/// lo que cambia es ActividadReglas.Estado. iOS le da a la versión nueva lo que guardó la anterior: por eso el Estado se lee
/// aunque le falte un campo (su init(from:)), y aquí, en lo estático, no se agrega ninguno obligatorio.
struct ActividadAlma: ActivityAttributes {
    typealias ContentState = ActividadReglas.Estado
    /// ActividadReglas.Tipo (rawValue).
    var tipo: String

    var clase: ActividadReglas.Tipo { ActividadReglas.Tipo(rawValue: tipo) ?? .encargo }
}
