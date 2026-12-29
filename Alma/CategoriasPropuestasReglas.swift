import Foundation

/// Más categorías propuestas de Ordenar (Hub specs/2026-12-17-ordenar-por-carpetas, T2): además de la categoría de su tipo
/// (CategoriasReglas.categoriaDe), Alma propone, solo con lo que ya se sabe de cada foto en el teléfono:
///   · Viajes: fotos y videos seguidos lejos de casa (dónde y cuándo). Sin nombrar el lugar: eso pediría internet.
///   · Fotos artísticas: la nota de estética de iOS 18 (OrdenarReglas.notaBonita).
///   · Personas y familia: las que tienen caras aunque su tipo sea otro (un paisaje con la familia). Sin saber quién es.
/// La foto SIGUE también en su categoría de siempre (P1 · A, Juan, 16-dic-2026: «una foto puede quedar también en su categoría
/// de antes»): aquí solo se suma; nada se mueve, se borra ni sale del teléfono, y dónde es casa no se guarda ni se muestra.
/// Lógica pura. Pruebas: Pruebas/CategoriasPropuestas/main.swift.
enum CategoriasPropuestasReglas {
    typealias O = OrdenarReglas
    typealias C = CategoriasReglas

    static let viajes = C.Categoria(id: "fab-viajes", nombre: "Viajes", deFabrica: true)
    static let artisticas = C.Categoria(id: "fab-artisticas", nombre: "Fotos artísticas", deFabrica: true)
    /// Nacen solo si hay fotos para ellas y el usuario no tiene ya una con ese nombre (CategoriasReglas.meter).
    static let todas: [C.Categoria] = [viajes, artisticas]

    /// Lejos de casa: desde aquí, en kilómetros, es un viaje (menos es un paseo).
    static let kmLejos = 80.0
    /// Un viaje: al menos estos días distintos y estas fotos, sin un salto de más de `saltoDias` entre una y otra.
    static let minDiasViaje = 2
    static let minFotosViaje = 5
    static let saltoDias = 2
    /// Para saber dónde es casa en un año, el lugar con más días tiene que tener al menos estos. Con menos, vale la casa de
    /// todos los años; y si ni así hay `minDiasCasaSiempre`, no se sabe dónde es casa y no se propone ningún viaje.
    static let minDiasCasa = 20
    static let minDiasCasaSiempre = 10
    /// Un segundo lugar con estos días o más en el mismo año también es casa (quien vive entre dos ciudades).
    static let minDiasOtraCasa = 45

    /// Foto → las categorías que se le suman a la de su tipo.
    static func ademas(_ fotos: [O.Foto]) -> [String: Set<String>] {
        var r: [String: Set<String>] = [:]
        let personas = C.deFabrica(.personas).id
        for f in fotos {
            if esArtistica(f) { r[f.id, default: []].insert(artisticas.id) }
            if conPersonas(f) { r[f.id, default: []].insert(personas) }
        }
        for id in deViaje(fotos) { r[id, default: []].insert(viajes.id) }
        return r
    }

    /// Una foto (no captura, video ni papel) con nota de estética de bonita. Sin nota (iOS 17 o sin mirar), no.
    static func esArtistica(_ f: O.Foto) -> Bool {
        guard !f.esCaptura, !f.esVideo, f.utilitaria != true, let e = f.estetica, e >= O.notaBonita else { return false }
        return O.tipo(f) != .documentos
    }

    /// Se le ven caras y su tipo es otro. Un documento con cara (un pasaporte) sigue solo en Documentos.
    static func conPersonas(_ f: O.Foto) -> Bool {
        guard !f.esCaptura, !f.esVideo, let n = f.caras, n > 0 else { return false }
        let t = O.tipo(f)
        return t != .personas && t != .documentos
    }

    // MARK: - Viajes

    /// Un cuadro del mapa de medio grado (unos 55 km): para contar en cuántos días hubo fotos en cada zona.
    struct Celda: Hashable {
        var x: Int
        var y: Int
        init(_ l: O.Lugar) { x = Int((l.lat * 2).rounded(.down)); y = Int((l.lng * 2).rounded(.down)) }
    }

    /// Los días con fotos de una zona y su centro (el promedio de sus fotos).
    struct Zona {
        var dias = Set<Int>()
        var lat = 0.0
        var lng = 0.0
        var n = 0
        var centro: O.Lugar { O.Lugar(lat: lat / Double(max(1, n)), lng: lng / Double(max(1, n))) }
        mutating func sumar(_ l: O.Lugar, dia: Int) { dias.insert(dia); lat += l.lat; lng += l.lng; n += 1 }
    }

    /// Una foto con fecha y lugar.
    struct Punto {
        var id: String
        var fecha: Date
        var dia: Int
        var anio: Int
        var lugar: O.Lugar
        /// Entra en Viajes (una captura o un papel no, pero sí dicen dónde estabas).
        var cuenta: Bool
    }

    static func puntos(_ fotos: [O.Foto]) -> [Punto] {
        var r: [Punto] = []
        for f in fotos {
            guard let d = f.fecha, let l = f.lugar, l.lat.isFinite, l.lng.isFinite, abs(l.lat) <= 90, abs(l.lng) <= 180 else { continue }
            let dia = Int((d.timeIntervalSince1970 / 86_400).rounded(.down))
            r.append(Punto(id: f.id, fecha: d, dia: dia, anio: O.calendario.component(.year, from: d), lugar: l,
                           cuenta: !f.esCaptura && O.tipo(f) != .documentos))
        }
        return r.sorted { $0.fecha != $1.fecha ? $0.fecha < $1.fecha : $0.id < $1.id }
    }

    /// Las zonas, de la que tiene más días a la que tiene menos (en un empate, siempre el mismo orden).
    static func zonas(_ ps: [Punto]) -> [Zona] {
        var m: [Celda: Zona] = [:]
        for p in ps { m[Celda(p.lugar), default: Zona()].sumar(p.lugar, dia: p.dia) }
        return m.sorted { a, b in
            if a.value.dias.count != b.value.dias.count { return a.value.dias.count > b.value.dias.count }
            return a.key.x != b.key.x ? a.key.x < b.key.x : a.key.y < b.key.y
        }.map { $0.value }
    }

    /// Dónde es casa en cada año. Vacío: no se sabe (y ese año no tiene viajes).
    static func casas(_ ps: [Punto]) -> [Int: [O.Lugar]] {
        var deSiempre: [O.Lugar] = []
        if let z = zonas(ps).first, z.dias.count >= minDiasCasaSiempre { deSiempre = [z.centro] }
        var r: [Int: [O.Lugar]] = [:]
        for (anio, suyos) in Dictionary(grouping: ps, by: { $0.anio }) {
            let zs = zonas(suyos)
            if let z = zs.first, z.dias.count >= minDiasCasa {
                r[anio] = [z.centro] + zs.dropFirst().filter { $0.dias.count >= minDiasOtraCasa }.map { $0.centro }
            } else {
                r[anio] = deSiempre
            }
        }
        return r
    }

    /// Kilómetros entre dos lugares (sobre la esfera).
    static func km(_ a: O.Lugar, _ b: O.Lugar) -> Double {
        let rad = Double.pi / 180
        let dLat = (b.lat - a.lat) * rad
        let dLng = (b.lng - a.lng) * rad
        let s1 = sin(dLat / 2)
        let s2 = sin(dLng / 2)
        let h = s1 * s1 + cos(a.lat * rad) * cos(b.lat * rad) * s2 * s2
        return 2 * 6371 * asin(min(1, h.squareRoot()))
    }

    /// Las fotos de viaje: una seguida de fotos lejos de todas las casas de ese año. Volver a casa o un salto de más de
    /// `saltoDias` cierra el viaje; uno muy corto (una excursión de un día) no cuenta.
    static func deViaje(_ fotos: [O.Foto]) -> Set<String> {
        let ps = puntos(fotos)
        let casa = casas(ps)
        var r = Set<String>()
        var viaje: [Punto] = []
        func cerrar() {
            let suyas = viaje.filter { $0.cuenta }
            if suyas.count >= minFotosViaje && Set(viaje.map { $0.dia }).count >= minDiasViaje { r.formUnion(suyas.map { $0.id }) }
            viaje = []
        }
        for p in ps {
            let cs = casa[p.anio] ?? []
            let lejos = !cs.isEmpty && cs.allSatisfy { km($0, p.lugar) >= kmLejos }
            if !lejos { cerrar(); continue }
            if let u = viaje.last, p.dia - u.dia > saltoDias { cerrar() }
            viaje.append(p)
        }
        cerrar()
        return r
    }
}
