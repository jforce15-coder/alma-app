import ActivityKit

/// Una Actividad en vivo de Alma (ActividadReglas.swift): la comparten la app, que la empieza, cambia y termina
/// (IslaActividades.swift), y la extensión de la isla, que la dibuja (IslaAlma/IslaAlma.swift). Lo estático es solo el tipo;
/// lo que cambia es ActividadReglas.Estado. Si cambias un campo aquí o en el Estado, una Actividad ya abierta con la versión
/// anterior se termina al abrir la app (IslaActividades.adoptar).
struct ActividadAlma: ActivityAttributes {
    typealias ContentState = ActividadReglas.Estado
    /// ActividadReglas.Tipo (rawValue).
    var tipo: String

    var clase: ActividadReglas.Tipo { ActividadReglas.Tipo(rawValue: tipo) ?? .encargo }
}
