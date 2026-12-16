import Foundation

/// LA REUNIÓN DEL GRUPO (Juan, 16-dic-2026: «si se define una reunión… con el Mapa, que nos guíe… y la hora para agregarla a
/// nuestro calendario»). La tarjeta sale cuando hay una reunión acordada y se va 2 horas después de su hora (T1). T6 le pone
/// el texto de la tarjeta («Martes · 7:00 pm · Gimnasio del parque», como el banco v2), cuánto falta y el evento que va a la
/// hoja del calendario del iPhone (EventKitUI, sin pedir permiso de leer el calendario). La hora se dice en la zona de la
/// reunión (de fábrica la del calendario de Alma); si el teléfono está en otra, la tarjeta dice de qué ciudad es la hora.
/// Lógica pura: Pruebas/ClubsReunion.
enum ClubsReunionReglas {
    /// La zona de la hora cuando el grupo no dice otra (la del calendario de Alma).
    static let zonaDeFabrica = "Europe/Madrid"
    /// La tarjeta se va este tiempo después de la hora de la reunión (segundos).
    static let seVaTras: TimeInterval = 2 * 3600
    /// Lo que dura el evento en el calendario (la reunión no dice cuándo termina): 1 hora.
    static let duracion: TimeInterval = 3600

    /// ¿Sale la tarjeta ahora?
    static func sale(_ r: ClubsReunion?, ahora: Date) -> Bool {
        guard let r else { return false }
        return ahora.timeIntervalSince(r.cuando) < seVaTras
    }

    /// El momento en que la tarjeta se va (la vista despierta a esa hora; nada de otro bucle).
    static func seVa(_ r: ClubsReunion) -> Date { r.cuando.addingTimeInterval(seVaTras) }

    /// La zona de la reunión; si la que trae no existe, la de fábrica.
    static func zona(_ r: ClubsReunion) -> TimeZone {
        TimeZone(identifier: r.zona) ?? TimeZone(identifier: zonaDeFabrica) ?? TimeZone(secondsFromGMT: 3600)!
    }

    private static let dias = ["Domingo", "Lunes", "Martes", "Miércoles", "Jueves", "Viernes", "Sábado"]
    private static let meses = ["ene", "feb", "mar", "abr", "may", "jun", "jul", "ago", "sep", "oct", "nov", "dic"]

    private static func calendario(_ z: TimeZone) -> Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = z
        return c
    }

    /// El día de la reunión en su zona: «Hoy», «Mañana», «Ayer», el nombre del día si es en menos de una semana
    /// («Martes») o el día con su fecha («Martes 29 dic»).
    static func dia(_ r: ClubsReunion, ahora: Date) -> String {
        let c = calendario(zona(r))
        let n = c.dateComponents([.day], from: c.startOfDay(for: ahora), to: c.startOfDay(for: r.cuando)).day ?? 0
        let nombre = dias[(c.component(.weekday, from: r.cuando) + 6) % 7]
        switch n {
        case 0: return "Hoy"
        case 1: return "Mañana"
        case -1: return "Ayer"
        case 2...6: return nombre
        default: return nombre + " \(c.component(.day, from: r.cuando)) " + meses[c.component(.month, from: r.cuando) - 1]
        }
    }

    /// La hora en la zona de la reunión, como el banco: «7:00 pm», «12:30 pm», «12:00 am».
    static func hora(_ r: ClubsReunion) -> String {
        let c = calendario(zona(r))
        let h = c.component(.hour, from: r.cuando), m = c.component(.minute, from: r.cuando)
        let h12 = h % 12 == 0 ? 12 : h % 12
        return "\(h12):" + (m < 10 ? "0\(m)" : "\(m)") + (h < 12 ? " am" : " pm")
    }

    /// La ciudad de la zona («Europe/Madrid» → «Madrid»).
    static func ciudad(_ r: ClubsReunion) -> String {
        (zona(r).identifier.split(separator: "/").last.map(String.init) ?? zona(r).identifier).replacingOccurrences(of: "_", with: " ")
    }

    /// ¿El teléfono está en otra hora que la reunión (ese día)? Entonces la tarjeta dice de qué ciudad es la hora.
    static func otraHora(_ r: ClubsReunion, aqui: TimeZone) -> Bool {
        aqui.secondsFromGMT(for: r.cuando) != zona(r).secondsFromGMT(for: r.cuando)
    }

    /// La línea de la tarjeta: «Martes · 7:00 pm · Gimnasio del parque» (con «7:00 pm hora de Madrid» si el teléfono está
    /// en otra zona).
    static func linea(_ r: ClubsReunion, ahora: Date, aqui: TimeZone) -> String {
        let h = otraHora(r, aqui: aqui) ? hora(r) + " hora de " + ciudad(r) : hora(r)
        return [dia(r, ahora: ahora), h, r.lugar].joined(separator: " · ")
    }

    /// Cuánto falta: «en 3 días», «en 5 h», «en 20 min», «ahora», «empezó hace 40 min».
    static func falta(_ r: ClubsReunion, ahora: Date) -> String {
        let s = r.cuando.timeIntervalSince(ahora)
        if s <= -60 {
            let m = Int(-s / 60)
            return m < 60 ? "empezó hace \(m) min" : "empezó hace \(m / 60) h"
        }
        if s < 60 { return "ahora" }
        if s < 3600 { return "en \(Int(s / 60)) min" }
        if s < 86400 { return "en \(Int(s / 3600)) h" }
        let d = Int(s / 86400)
        return d == 1 ? "en 1 día" : "en \(d) días"
    }

    /// Lo que dice VoiceOver de la tarjeta.
    static func etiqueta(_ r: ClubsReunion, ahora: Date, aqui: TimeZone) -> String {
        let h = otraHora(r, aqui: aqui) ? hora(r) + " hora de " + ciudad(r) : hora(r)
        return "Reunión acordada: \(r.titulo), \(dia(r, ahora: ahora).lowercased()) a las \(h), en \(r.lugar); \(falta(r, ahora: ahora))."
    }

    /// El evento para «Agregar a mi calendario»: el título y el lugar de la reunión, su hora en su zona, 1 hora, y en las
    /// notas el grupo.
    static func evento(_ r: ClubsReunion, grupo: String) -> ClubsEventoReunion {
        ClubsEventoReunion(titulo: r.titulo, lugar: r.lugar, inicio: r.cuando, fin: r.cuando.addingTimeInterval(duracion),
                           zona: zona(r).identifier, notas: "Reunión del grupo «\(grupo)» · Clubs de Alma")
    }
}

/// Lo que va a la hoja del calendario del iPhone (ClubsReunionVista lo pasa a un EKEvent).
struct ClubsEventoReunion: Equatable {
    var titulo: String
    var lugar: String
    var inicio: Date
    var fin: Date
    var zona: String
    var notas: String
}
