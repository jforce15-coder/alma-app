import Foundation

/// QUÉ SUENA Y EN QUÉ ORDEN (Juan, 16-dic-2026: «quiero escuchar o quiero los últimos 10… empieza a reproducir los últimos 10
/// mandados»; al entrar, lo nuevo primero). T4 · Escuchar. Lógica pura: Pruebas/ClubsCola.
///   · Tocar el centro: lo nuevo en orden, de lo más viejo a lo más nuevo (desde lo último que oíste). Si ya estás al día,
///     vuelven a sonar las últimas diez.
///   · «Últimas 10»: de la décima más reciente a la última (o las que haya).
///   · La cola guarda ids, no notas: una nota borrada mientras suena la cola se salta al llegar a ella.
///   · Lo que terminó de sonar (o de verse) queda oído; si paras a la mitad, la que sonaba no cuenta y la próxima vez sigues
///     desde ahí.
///   · Una sola forma de no sonar: puedoSonar de la Ventanilla, que se pregunta al empezar y antes de cada nota. Sus motivos
///     se juntan aquí (puedeSonar): una llamada con Alma (supuesto S11) o la pantalla que se está grabando (la capa privada
///     de Clubs: lo del grupo no sale del teléfono). Un motivo nuevo entra como un argumento más, nunca como otra vía.
///   · El centro reacciona con la envolvente que viaja con la nota (supuesto S10): el nivel de cada instante sale de aquí.
enum ClubsColaReglas {
    /// Cuántas suenan con «Últimas 10».
    static let ultimas = 10
    /// Cuánto se queda en el centro lo que no suena (una foto, un texto, un Moment), en segundos (T4: el texto se muestra 3 s;
    /// leerlo con la voz local de Alma llega solo si Juan lo pide).
    static let mostrar: Double = 3
    /// La pausa entre una nota y la siguiente (la del banco v2: 340 ms).
    static let pausa: Double = 0.34

    /// De dónde salió la cola.
    enum Modo: Equatable {
        /// Tocar el centro: lo nuevo (o, al día, las últimas diez).
        case centro
        /// El botón «Últimas 10».
        case ultimas
    }

    /// Lo que no has oído, de lo más viejo a lo más nuevo (así se escucha en orden).
    static func nuevas(_ notas: [ClubsNota]) -> [ClubsNota] {
        notas.filter { !$0.vista }.sorted { $0.creada < $1.creada }
    }

    /// Las últimas diez (o las que haya), de la décima más reciente a la última.
    static func ultimasDiez(_ notas: [ClubsNota]) -> [ClubsNota] {
        Array(notas.sorted { $0.creada < $1.creada }.suffix(ultimas))
    }

    /// Lo que suena al tocar el centro: lo nuevo en orden; al día, las últimas diez.
    static func alTocarElCentro(_ notas: [ClubsNota]) -> [ClubsNota] {
        let n = nuevas(notas)
        return n.isEmpty ? ultimasDiez(notas) : n
    }

    /// Una cola: los ids en el orden en que suenan y cuál toca (k).
    struct Cola: Equatable {
        var modo: Modo
        var ids: [String]
        /// La que suena ahora (o la que sigue). k == ids.count: se acabó.
        var k = 0

        var actual: String? { k >= 0 && k < ids.count ? ids[k] : nil }
        /// «2 de 5» (nada si la cola es de una sola nota).
        var posicion: String? { ids.count > 1 ? "\(min(k, ids.count - 1) + 1) de \(ids.count)" : nil }
    }

    /// La cola de un modo con las notas de ahora.
    static func cola(_ modo: Modo, notas: [ClubsNota]) -> Cola {
        let lista = modo == .centro ? alTocarElCentro(notas) : ultimasDiez(notas)
        return Cola(modo: modo, ids: lista.map(\.id))
    }

    /// Lo que pasa al pedir la siguiente nota.
    enum Paso: Equatable {
        /// Suena esta nota (la cola queda apuntando a ella).
        case suena(ClubsNota)
        /// Ya no queda nada en la cola.
        case fin
        /// No puede sonar (puedoSonar dijo que no): la cola se para.
        case callada
    }

    /// La siguiente nota de la cola desde k, saltando las que ya no están en el grupo. Si no puede sonar, nada suena.
    static func paso(_ c: inout Cola, en notas: [ClubsNota], puedoSonar: Bool) -> Paso {
        guard puedoSonar else { return .callada }
        let porId = Dictionary(notas.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        while c.k < c.ids.count {
            if let n = porId[c.ids[c.k]] { return .suena(n) }
            c.k += 1
        }
        return .fin
    }

    /// La nota que sonaba terminó (o se vio entera): devuelve su id (queda oída) y la cola pasa a la siguiente.
    static func termino(_ c: inout Cola) -> String? {
        guard let id = c.actual else { return nil }
        c.k += 1
        return id
    }

    /// Las notas con las oídas marcadas («N nuevas» baja).
    static func marcar(_ notas: [ClubsNota], oidas: Set<String>) -> [ClubsNota] {
        notas.map { n in
            var m = n
            if oidas.contains(n.id) { m.vista = true }
            return m
        }
    }

    /// La única cuenta de si una nota puede sonar (la usa puedoSonar de la Ventanilla, dentro de Alma y fuera): no suena en
    /// una llamada con Alma ni mientras se graba la pantalla.
    static func puedeSonar(enLlamada: Bool, pantallaGrabada: Bool) -> Bool {
        !enLlamada && !pantallaGrabada
    }

    /// La línea del grupo cuando no puede sonar.
    static let noSuena = "Ahora no suena: hay una llamada o se está grabando la pantalla."

    /// Cuánto dura en el centro: lo que suena, lo que dura su voz (su duración o su envolvente, lo que sea más largo); lo
    /// demás, `mostrar`. Nunca menos de un instante.
    static func duracion(_ n: ClubsNota) -> Double {
        guard n.tipo.suena else { return mostrar }
        let porEnvolvente = Double(n.envolvente.count) / Double(ClubsModelo.envolventePorSegundo)
        let d = max(n.duracion.isFinite ? n.duracion : 0, porEnvolvente)
        return max(0.5, d)
    }

    /// El nivel de la voz en el segundo `t` de la nota (0…1), entre dos puntos de su envolvente; fuera de ella, 0.
    static func nivel(_ envolvente: [Float], en t: Double) -> Double {
        guard t.isFinite, t >= 0, !envolvente.isEmpty else { return 0 }
        let x = t * Double(ClubsModelo.envolventePorSegundo)
        let i = Int(x.rounded(.down))
        guard i < envolvente.count else { return 0 }
        let a = Double(envolvente[i])
        let b = i + 1 < envolvente.count ? Double(envolvente[i + 1]) : a
        let v = a + (b - a) * (x - Double(i))
        return v.isFinite ? min(1, max(0, v)) : 0
    }

    /// Cuánto lleva la nota (0…1), para la rayita del centro.
    static func avance(transcurrido: Double, duracion: Double) -> Double {
        guard duracion > 0, transcurrido.isFinite else { return 0 }
        return min(1, max(0, transcurrido / duracion))
    }
}
