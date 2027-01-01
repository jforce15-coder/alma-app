import Foundation

/// Coro de espera (Juan, 17-nov-2026): la lógica pura, sin audio (se prueba sola: Pruebas/CoroTrabajo).
/// «El typing es el sonido mientras se procesa la solicitud; el eco es el sonido de espera, como el de las operadoras.»
/// Mientras corre una herramienta suena primero el tecleo de ElevenLabs (viene en la voz del agente). Si pasa de 2,5 s,
/// el tecleo se baja y entra el coro de Juan (Recursos/Sonidos/alma-trabaja.wav). Aquí se decide CUÁNDO y A QUÉ VOLUMEN;
/// CoroTrabajo.swift solo lo toca.
/// · Lleva la cuenta de las herramientas que corren (por tool_call_id): suena desde la primera y para al terminar la última.
/// · Las largas (pasar a Claudio o volver con Alma: se espera la conversación nueva) entran de inmediato. Mientras suena,
///   la voz del agente (el tecleo) baja a 0,12; Alma hablando se oye completa.
/// · Entradas y salidas suaves (Juan, 19-nov-2026: «fade in y fade out, ease in y ease out, más suave, que no entre ni se
///   corte de golpe»): entra en 1,2 s y sale en 1,2 s con curva coseno (arranca y termina despacio, sin escalón); una
///   interrupción o colgar ya no lo apaga en seco: sale en 0,35 s con la misma curva.
/// · Mientras Alma habla baja 10 dB (en 250 ms) y vuelve en 600 ms; mientras Juan habla baja 6 dB.
/// · Las que no esperan respuesta (nivel_weebo, mostrar_gif…) y las de fondo no cuentan. Ninguna cuenta más de 75 s
///   (secretaria corta a los 60) ni el cambio de agente más de 12 s: si una respuesta nunca llega, el coro no se queda.
/// Música de espera (Juan, 4-dic-2026): «el coro lo vamos a quitar temporalmente y vamos a poner en su lugar música lo-fi
/// funky». En vez del coro suena una de 4 canciones lo-fi (Recursos/Sonidos/musica-espera-1…4.m4a, loops sin costura de
/// 40 a 48 s, −24 LUFS como el coro, hechas para la app: sin derechos de nadie).
/// · Una canción por llamada, distinta de la llamada anterior (`cancion`): en una llamada nunca cambia el ritmo.
/// · Cada vez que entra, desde otro momento de la canción (`tramo`: 8 tramos de 2 compases, nunca el mismo dos veces seguidas).
/// · Ya no se encima con el final de la voz: entra solo cuando Alma terminó de decir su frase y pasó una pausa de 1 s
///   (`puedeEntrar`), con la misma entrada suave; si Alma da un aviso de progreso, baja mientras habla y vuelve; al terminar
///   la última herramienta sale con la misma salida suave.
/// `musica = false` vuelve al coro (alma-trabaja.wav sigue en la app).
struct CoroReglas {
    /// Temporal (Juan, 4-dic-2026): música lo-fi en lugar del coro.
    static let musica = true
    /// Voz local e híbrida (Juan, 10-dic-2026: «hoy la voz híbrida y local no tiene esa música de espera… es necesario»):
    /// la misma música, en el mismo momento que con ElevenLabs. La voz local no tiene herramientas: cuando la respuesta
    /// rápida pasa a la secretaria (Alma dijo su puente, «Claro, ya lo hago.»), ClaudioLocal avisa que se puso a trabajar
    /// con esta herramienta de mentira, y al llegar la respuesta (o si Juan sigue hablando) avisa que terminó. Cuenta como
    /// cualquier herramienta: entra a los 2,5 s, después de la voz y su pausa de 1 s. En la charla normal no suena. Mientras
    /// suena, la voz local ya no teclea (la música reemplaza al tecleo).
    static let trabajoLocal = "trabajo_local"
    static func idTrabajoLocal(_ n: Int) -> String { trabajoLocal + "_\(n)" }
    static func esTrabajoLocal(_ nombre: String) -> Bool { nombre == trabajoLocal }
    static let canciones = ["musica-espera-1", "musica-espera-2", "musica-espera-3", "musica-espera-4"]
    static let tramos = 8
    /// Después de que Alma termina de hablar, cuánto silencio antes de que entre la música.
    static let pausa: TimeInterval = 1.0
    static let umbral: TimeInterval = 2.5
    static let umbralLarga: TimeInterval = 0
    static let tecleo: Float = 0.12
    /// Las que siempre son espera larga: cambiar de agente (la app pide al Hub la conversación nueva).
    static let largas: Set<String> = ["hablar_con_claudio", "volver_con_alma"]
    static let entrada: TimeInterval = 1.2
    static let salida: TimeInterval = 1.2
    /// Interrupción, cambio de agente o colgar: sale rápido pero sin cortar en seco.
    static let corte: TimeInterval = 0.35
    static let tope: TimeInterval = 75
    static let topeLarga: TimeInterval = 12
    static let bajaAlma: Float = -10
    static let bajaJuan: Float = -6
    static let rampaBaja: TimeInterval = 0.25
    static let rampaSube: TimeInterval = 0.6
    /// Herramientas de cliente que no esperan respuesta o contestan al instante: nunca suenan.
    /// Las de fondo (enviar_confirmado, claudio_pedido: async, la conversación sigue) tampoco: no hay espera.
    static let sinEspera: Set<String> = ["nivel_weebo", "mostrar_gif", "pasar_a_maricarmen", "mostrar_tarjeta_club",
                                         "mostrar_en_chat", "skip_turn", "end_call", "enviar_confirmado", "claudio_pedido",
                                         "poner_voz", "reproducir_voz", "tema_cocina", "abrir_pantalla",
                                         "pedir_transporte"]   // poner_voz (Hub #779) y la muestra de voz (Hub #781): lo que suena es la voz misma, sin coro encima; pedir_transporte
                                         // trae su propio lo-fi (TransporteEnCurso.swift)

    /// id → desde cuándo puede sonar (inicio + su umbral)
    private(set) var activas: [String: Date] = [:]
    private var deLargas: Set<String> = []

    var cuantas: Int { activas.count }

    /// Empezó una herramienta. Devuelve si cuenta (las que no esperan respuesta no cuentan; la misma no cuenta dos veces).
    @discardableResult
    mutating func empieza(_ id: String, nombre: String, ahora: Date) -> Bool {
        guard !id.isEmpty, !nombre.isEmpty, !CoroReglas.sinEspera.contains(nombre), activas[id] == nil else { return false }
        let larga = CoroReglas.largas.contains(nombre)
        activas[id] = ahora.addingTimeInterval(larga ? CoroReglas.umbralLarga : CoroReglas.umbral)
        if larga { deLargas.insert(id) }
        return true
    }

    /// Terminó una herramienta. Devuelve true si con esta ya no queda ninguna.
    @discardableResult
    mutating func termina(_ id: String) -> Bool {
        guard activas.removeValue(forKey: id) != nil else { return false }
        deLargas.remove(id)
        return activas.isEmpty
    }

    /// Una interrupción o colgar: se corta todo.
    mutating func corta() { activas = [:]; deLargas = [] }

    /// Quita las que pasan del tope (una respuesta que nunca llegó).
    mutating func vencer(_ ahora: Date) {
        activas = activas.filter { ahora.timeIntervalSince($0.value) < (deLargas.contains($0.key) ? CoroReglas.topeLarga : CoroReglas.tope) }
        deLargas = deLargas.filter { activas[$0] != nil }
    }

    /// ¿Suena ahora? Solo si alguna herramienta ya pasó su umbral (2,5 s; las largas, de inmediato).
    func debeSonar(_ ahora: Date) -> Bool {
        guard let primera = activas.values.min() else { return false }
        return ahora >= primera
    }

    /// El volumen de la voz del agente (por ahí llega el tecleo): baja mientras suena la espera y Alma no habla.
    static func volumenTecleo(coroSuena: Bool, almaHabla: Bool, normal: Float) -> Float {
        coroSuena && !almaHabla ? min(normal, tecleo) : normal
    }

    /// A cuántos dB debe sonar: Alma hablando manda sobre Juan hablando.
    static func objetivoDb(almaHabla: Bool, juanHabla: Bool) -> Float {
        almaHabla ? bajaAlma : (juanHabla ? bajaJuan : 0)
    }

    static func lineal(_ db: Float) -> Float { powf(10, db / 20) }

    /// Cuánto tarda en ir de un volumen a otro (lineales, 0 = callado): entrar 1,2 s, salir 1,2 s, bajar 250 ms, subir 600 ms.
    static func duracion(desde: Float, hacia: Float) -> TimeInterval {
        if hacia <= 0.0001 { return salida }
        if desde <= 0.0001 { return entrada }
        return hacia < desde ? rampaBaja : rampaSube
    }

    /// La curva ease-in/ease-out (coseno): 0 → 0, 1 → 1, y empieza y termina con velocidad cero (sin escalón).
    static func curva(_ p: Double) -> Double {
        let x = max(0, min(1, p))
        return (1 - cos(Double.pi * x)) / 2
    }

    /// El volumen a `transcurrido` segundos de una rampa de `desde` a `hacia` que dura `duracion`.
    static func nivel(desde: Float, hacia: Float, duracion: TimeInterval, transcurrido: TimeInterval) -> Float {
        guard duracion > 0 else { return hacia }
        return desde + (hacia - desde) * Float(curva(transcurrido / duracion))
    }

    /// La canción de esta llamada: cualquiera menos la de la llamada anterior. `azar` en [0, 1).
    static func cancion(anterior: Int?, cuantas: Int = canciones.count, azar: Double) -> Int {
        guard cuantas > 1 else { return 0 }
        let a = max(0, min(0.999_999, azar))
        guard let ant = anterior, ant >= 0, ant < cuantas else { return Int(a * Double(cuantas)) }
        let k = Int(a * Double(cuantas - 1))
        return k >= ant ? k + 1 : k
    }

    /// Desde qué tramo entra esta vez: cualquiera menos el de la vez anterior en la misma llamada.
    static func tramo(anterior: Int?, azar: Double) -> Int { cancion(anterior: anterior, cuantas: tramos, azar: azar) }

    /// ¿Ya puede entrar? Solo si Alma terminó de hablar (lo último que dijo con palabras ya sonó) y pasó la pausa.
    static func puedeEntrar(ahora: Date, finVoz: Date) -> Bool { ahora.timeIntervalSince(finVoz) >= pausa }
}
