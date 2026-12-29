import Foundation

/// «Qué puede este equipo» (Ajustes › Voces locales; Juan, 23-dic-2026): qué hace este iPhone o iPad sin internet, en palabras
/// simples. Lógica pura, con sus pruebas en Pruebas/EsteEquipo; quien mira el equipo y lo pinta es VocesLocalesVista.swift.
/// Solo informa: aquí nada enciende el modelo de Apple, pide permisos ni baja algo.
enum EsteEquipoReglas {

    struct Renglon: Equatable, Identifiable {
        let titulo: String
        let frase: String
        /// Sirve ahora mismo sin internet.
        let listo: Bool
        var id: String { titulo }
    }

    // MARK: - Lo que se ve del equipo

    /// Con qué hablaría Alma sin internet.
    enum Voz: Equatable { case neural, bajando(Double), iphone }

    /// El dictado en español que usa Alma (es-MX).
    enum Dictado: Equatable {
        case listo, porPedir, sinPermiso, conInternet

        /// Sin permiso, iOS no deja usarlo: eso va primero, aunque el equipo sepa.
        static func ver(permiso: Bool?, enElEquipo: Bool) -> Dictado {
            if permiso == false { return .sinPermiso }
            if !enElEquipo { return .conInternet }
            return permiso == nil ? .porPedir : .listo
        }
    }

    /// Lo de hoy que quedó guardado: sus partes (las de LoDeHoyReglas) y de cuándo son («hoy a las 5»).
    struct LoGuardado: Equatable {
        let partes: [String]
        let cuando: String
    }

    // MARK: - Los renglones

    static func renglones(voz: Voz, dictado: Dictado, modeloListo: Bool, modelo: String, loDeHoy: LoGuardado?) -> [Renglon] {
        [deVoz(voz), deDictado(dictado), Renglon(titulo: "Modelo de Apple", frase: modelo, listo: modeloListo), deLoDeHoy(loDeHoy)]
    }

    static func deVoz(_ v: Voz) -> Renglon {
        let frase: String
        switch v {
        case .neural: frase = "Alma habla sin internet con su voz neural."
        case .bajando(let f):
            let p = f.isFinite ? Int(min(1, max(0, f)) * 100) : 0
            frase = "La voz neural se está bajando (\(p) %). Mientras, Alma habla con la voz del iPhone, también sin internet."
        case .iphone: frase = "Alma habla sin internet con la voz del iPhone. La voz neural todavía no está en este equipo."
        }
        return Renglon(titulo: "Voz", frase: frase, listo: true)
    }

    static func deDictado(_ d: Dictado) -> Renglon {
        let frase: String
        switch d {
        case .listo: frase = "Entiende lo que dices en español sin internet."
        case .porPedir: frase = "Este equipo puede entenderte sin internet. Falta tu permiso: Alma lo pide la primera vez que le hablas."
        case .sinPermiso: frase = "Falta el permiso. Dalo en Ajustes › Privacidad y seguridad › Reconocimiento de voz › Alma."
        case .conInternet: frase = "Por ahora este equipo necesita internet para entender lo que dices en español."
        }
        return Renglon(titulo: "Dictado", frase: frase, listo: d == .listo)
    }

    /// Solo se nombra lo que Alma sabe contestar sin señal (LoDeHoyReglas.Pregunta); lo demás guardado no se promete.
    static let contesta: [(parte: String, nombre: String)] = [("agenda", "tu agenda"), ("reservas", "quién llega y quién sale"), ("decisiones", "tus decisiones")]

    static func deLoDeHoy(_ g: LoGuardado?) -> Renglon {
        let nombres = contesta.filter { c in g?.partes.contains(c.parte) == true }.map { $0.nombre }
        guard let g, let ultimo = nombres.last else {
            return Renglon(titulo: "Lo de hoy", frase: "No hay nada guardado en este equipo. Se guarda solo cuando abres Alma con internet, si tu usuario lo tiene.", listo: false)
        }
        let lista = nombres.count == 1 ? ultimo : nombres.dropLast().joined(separator: ", ") + " y " + ultimo
        return Renglon(titulo: "Lo de hoy", frase: "Alma te contesta sin internet \(lista). Guardado \(g.cuando).", listo: true)
    }
}
