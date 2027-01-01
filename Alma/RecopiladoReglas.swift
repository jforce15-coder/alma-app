import Foundation

/// El **Recopilado** (Moments, R1; Juan, 16-dic-2026: «luego la persona puede hacer un recopilado y hacer una edición escogiendo
/// varios moments»). Lógica pura, sin iOS: se prueba sola en Pruebas/Recopilado (testflight.yml, «Probar el Recopilado»).
///   · Se escogen Moments de cualquier rollo, en orden: tocar uno lo agrega al final con su número; tocarlo otra vez lo quita y
///     los de después suben un número. Con 2 a 20 se puede armar.
///   · Armar hace un Rollo nuevo marcado como Recopilado con esos Moments en ese orden (CamaraRollos.recopilar enlaza o copia
///     cada archivo). Los Moments de origen no se tocan: siguen en su rollo.
///   · El Recopilado se edita y se exporta como cualquier rollo (CamaraEdicion.swift, CamaraVideo.armar): aquí no hay otro
///     armado de video.
/// Palabras (glosario): **Recopilado** (nunca «compilado» ni «reel»), **Moment**, **Rollo**, **Toma**.
enum RecopiladoReglas {
    typealias C = CamaraReglas

    /// Lo menos y lo más que se puede juntar en un Recopilado.
    static let minimo = 2
    static let maximo = 20

    /// Un Moment que se puede escoger: su rollo, su toma y cuándo se grabó.
    struct Elegible: Identifiable, Equatable {
        let rollo: C.Rollo
        let toma: C.Toma
        let creado: Date
        var id: UUID { toma.id }
    }

    /// Todos los Moments de todos los rollos, el más nuevo primero. `fecha` da cuándo se grabó cada uno (la fecha del archivo,
    /// en la app); sin ella, la del rollo. Un Moment que ya está en un Recopilado (misma toma) sale una sola vez: el de su rollo
    /// de origen si todavía existe.
    static func elegibles(_ rollos: [C.Rollo], fecha: (C.Rollo, C.Toma) -> Date? = { _, _ in nil }) -> [Elegible] {
        // Primero los rollos de origen, así gana su copia; entre iguales, el de número más bajo.
        let ordenados = rollos.sorted { a, b in
            let ra = a.recopilado == true, rb = b.recopilado == true
            return ra != rb ? !ra : a.numero < b.numero
        }
        var vistos = Set<UUID>()
        var lista: [(e: Elegible, numero: Int, lugar: Int)] = []
        for r in ordenados {
            for (k, t) in r.tomas.enumerated() where t.momento == true && t.tipo == .video {
                guard vistos.insert(t.id).inserted else { continue }
                lista.append((Elegible(rollo: r, toma: t, creado: fecha(r, t) ?? r.creado), r.numero, k))
            }
        }
        // El más nuevo primero; con la misma hora, el rollo más nuevo y, dentro del rollo, la toma de más abajo.
        return lista.sorted { a, b in
            if a.e.creado != b.e.creado { return a.e.creado > b.e.creado }
            if a.numero != b.numero { return a.numero > b.numero }
            return a.lugar > b.lugar
        }.map { $0.e }
    }

    /// Tocar un Moment: si no estaba, va al final (si cabe); si estaba, se quita y los de después suben un número.
    static func alternar(_ elegidos: [UUID], _ id: UUID) -> [UUID] {
        if elegidos.contains(id) { return elegidos.filter { $0 != id } }
        guard elegidos.count < maximo else { return elegidos }
        return elegidos + [id]
    }

    /// El número que muestra un Moment escogido (1, 2, 3…), o nil si no está escogido.
    static func numero(_ elegidos: [UUID], _ id: UUID) -> Int? { elegidos.firstIndex(of: id).map { $0 + 1 } }

    /// «Armar» se enciende con 2 a 20 Moments.
    static func puedeArmar(_ elegidos: [UUID], minimo: Int = RecopiladoReglas.minimo) -> Bool { (minimo...maximo).contains(elegidos.count) }

    /// Los escogidos, en el orden en que se tocaron (los que ya no existen se saltan).
    static func enOrden(_ elegidos: [UUID], de todos: [Elegible]) -> [Elegible] {
        let porId = Dictionary(todos.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        return elegidos.compactMap { porId[$0] }
    }

    /// Lo que dura el Recopilado: cada Moment entero, uno tras otro.
    static func duracion(_ elegidos: [Elegible]) -> Double { elegidos.reduce(0) { $0 + max(0, $1.toma.duracion) } }

    /// Lo que dice «Tus Moments» debajo de su nombre.
    static func cuenta(_ n: Int) -> String { n == 0 ? "AQUÍ QUEDAN TODOS" : (n == 1 ? "1 MOMENT" : "\(n) MOMENTS") + " · TOCA UNO PARA VERLO" }

    /// «Recopilado 03» (el mismo número que llevaría como rollo).
    static func nombre(numero: Int) -> String { C.nombre(numero, recopilado: true) }

    /// El rollo nuevo: marcado como Recopilado, con cada Moment entero (CamaraReglas.tomaMoment) en ese orden y el mismo nombre
    /// de archivo dentro de su carpeta. La toma conserva su id: así el mismo Moment no sale dos veces al escoger.
    static func armar(_ elegidos: [Elegible], id: UUID = UUID(), numero: Int, creado: Date) -> C.Rollo {
        var r = C.Rollo(id: id, numero: numero, creado: creado)
        r.recopilado = true
        r.tomas = elegidos.map {
            var t = C.tomaMoment(id: $0.toma.id, archivo: $0.toma.archivo, duracion: $0.toma.duracion)
            // Un Moment sin color encima lo sigue diciendo (y su luz); la grabación base se queda en su rollo.
            t.neutro = $0.toma.neutro
            t.medida = $0.toma.medida
            t.zona = $0.toma.zona
            // Si ya está en Fotos, lo sigue recordando aunque se borre su rollo de origen.
            t.enFotos = $0.toma.enFotos
            return t
        }
        return r
    }
}
