import Foundation

/// La isla con señal y batería (Hub Decisión 157: docs/decisiones/157-isla-con-bateria-y-senal.md; Juan eligió el 18-dic-2026
/// «A · Isla ancha: todo adentro, en blanco»). En el inicio del iPhone la isla de la página se ensancha y muestra adentro la
/// señal y la pila, sin la hora de iOS. Esta es la parte pura: qué nivel de señal hay y qué se le manda a la página
/// (AlmaIsla.aparato). La «señal» es la calidad de la conexión de la app: iOS no le da a una app las barras del celular.
/// Los mismos números que el Hub (AlmaIslaReglas.senalNivel, js/alma-isla-reglas.js).
enum IslaAparatoReglas {
    /// La función de la página que recibe el paquete (Hub js/alma-isla.js).
    static let funcion = "AlmaIsla.aparato"
    /// Un corte de la voz en este último rato baja la señal a 1 (en segundos).
    static let corteSeg: TimeInterval = 60
    /// Al volver el internet, la señal se ve en 2 hasta que está estable: los mismos 20 s con que la voz de respaldo
    /// devuelve la voz de siempre (RespaldoReglas.estable): una sola idea de «señal estable» (Consejo, 22-dic-2026).
    static let estableSeg: TimeInterval = 20

    /// LA regla de la señal (la página solo la pinta): 0 sin red · 1 con cortes en el último minuto o en modo de datos
    /// bajos · 2 recién volvió el internet (aún no estable) · 3 buena. Pasar de Wi-Fi a datos no quita barras: con datos
    /// del celular la señal puede ser buena.
    static func senalNivel(hayRed: Bool, conCortes: Bool, limitada: Bool, recienVolvio: Bool) -> Int {
        if !hayRed { return 0 }
        if conCortes || limitada { return 1 }
        return recienVolvio ? 2 : 3
    }

    /// ¿Pasó algo hace menos de `dura` segundos? (nil: nunca)
    static func reciente(_ cuando: Date?, ahora: Date, dura: TimeInterval) -> Bool {
        guard let c = cuando else { return false }
        let d = ahora.timeIntervalSince(c)
        return d >= 0 && d < dura
    }

    /// Cuánto falta para que lo reciente deje de serlo (nil: ya no lo es): para un solo reloj, no un sondeo.
    static func faltan(_ cuando: Date?, ahora: Date, dura: TimeInterval) -> TimeInterval? {
        guard reciente(cuando, ahora: ahora, dura: dura), let c = cuando else { return nil }
        return dura - ahora.timeIntervalSince(c)
    }

    /// La batería de UIDevice (0...1; menos de 0 = no se sabe) en por ciento entero, o nil.
    static func bateria(_ nivel: Float) -> Int? {
        guard nivel.isFinite, nivel >= 0 else { return nil }
        return max(0, min(100, Int((nivel * 100).rounded())))
    }

    struct Paquete: Equatable {
        let bateria: Int
        let cargando: Bool
        let senal: Int
        var dic: [String: Any] { ["bateria": bateria, "cargando": cargando, "senal": senal] }
    }

    /// Lo que se manda a la página, o nil si aún no se sabe la batería (la página nunca dibuja una pila vacía).
    static func paquete(nivel: Float, cargando: Bool, senal: Int) -> Paquete? {
        guard let b = bateria(nivel) else { return nil }
        return Paquete(bateria: b, cargando: cargando, senal: max(0, min(3, senal)))
    }

    /// Solo se manda si cambió algo que se ve (el por ciento entero, cargando o el nivel): nada de mandar cada segundo.
    static func debeMandar(_ antes: Paquete?, _ ahora: Paquete?, forzar: Bool = false) -> Bool {
        guard let a = ahora else { return false }
        return forzar || a != antes
    }
}
