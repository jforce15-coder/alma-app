import Foundation

/// El turno al momento (Hub Decisión 079): cuando el Hub dice `turno: true` al recibir un resultado, un «Listo», un permiso
/// o una compra, la app pide ese turno ya (`{action: "cuatro", arrancar: 1}`) en vez de esperar al reloj del Hub.
///  · Uno a la vez: si llega otra señal con uno en camino, queda anotada y se pide una sola vez al terminar.
///  · Si el Hub contesta `reintenta_s` (corría otro turno), se repite a esos segundos, `maximo` veces como mucho.
///  · Sin respuesta (la app se cansó de esperar) no se repite: el Hub termina ese turno igual.
///  · Se corta con la sesión cerrada o la app en segundo plano; lo que conteste un pedido cortado ya no cuenta.
/// Lógica pura: la prueba es Pruebas/TurnoYa. Quien manda y espera es SesionesAgentes.
struct TurnoYa: Equatable {
    static let maximo = 3
    /// Entre 1 y 30 s, diga lo que diga la respuesta: ni una ráfaga ni una espera sin fin.
    static func espera(_ s: Double) -> TimeInterval { min(30, max(1, s)) }

    /// Lo que toca hacer. `vuelta` identifica el pedido: se devuelve en `contesto` y en `toca`.
    enum Paso: Equatable { case nada, pedir(vuelta: Int), repetir(en: TimeInterval, vuelta: Int) }

    private(set) var ocupado = false      // hay uno en camino o esperando su repetición
    private(set) var repetidas = 0
    private(set) var otro = false
    private(set) var vuelta = 0

    /// Llegó una señal de turno. `puede`: hay sesión y la app no está en segundo plano.
    mutating func llego(_ turno: Bool, puede: Bool) -> Paso {
        guard turno else { return .nada }
        guard puede else { cortar(); return .nada }
        if ocupado { otro = true; return .nada }
        return empezar()
    }

    /// El Hub contestó el pedido (`reintenta` = su reintenta_s; nil si no lo trae o si no hubo respuesta).
    mutating func contesto(vuelta v: Int, reintenta: Double?, puede: Bool) -> Paso {
        guard ocupado, v == vuelta else { return .nada }
        guard puede else { cortar(); return .nada }
        if let s = reintenta, s > 0, repetidas < TurnoYa.maximo {
            repetidas += 1
            return .repetir(en: TurnoYa.espera(s), vuelta: vuelta)
        }
        let seguir = otro && !((reintenta ?? 0) > 0)   // con el Hub todavía ocupado tras las 3, no se insiste
        ocupado = false; otro = false
        return seguir ? empezar() : .nada
    }

    /// Pasaron los segundos de la repetición: ¿sigue tocando pedirlo?
    mutating func toca(vuelta v: Int, puede: Bool) -> Bool {
        guard ocupado, v == vuelta else { return false }
        if !puede { cortar() }
        return puede
    }

    /// La sesión se cerró o la app pasó a segundo plano.
    mutating func cortar() { ocupado = false; otro = false; repetidas = 0; vuelta += 1 }

    private mutating func empezar() -> Paso {
        ocupado = true; otro = false; repetidas = 0; vuelta += 1
        return .pedir(vuelta: vuelta)
    }

    /// `turno` y `reintenta_s` de la respuesta (un Hub de antes no los trae: todo sigue como siempre).
    static func turno(_ j: [String: Any]?) -> Bool { (j?["ok"] as? Bool) == true && (j?["turno"] as? Bool) == true }
    static func reintenta(_ j: [String: Any]?) -> Double? { (j?["reintenta_s"] as? NSNumber)?.doubleValue }
}
