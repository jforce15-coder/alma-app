import Foundation

/// «Alma» en el Compartir del iPhone (Juan, 22-dic-2026: «deberíamos de buscar una forma sencilla en donde podamos importar
/// una nota del teléfono, del iPhone, a nuestra sección de notas»; Hub Decisión 148, specs/2026-12-22-notas T2).
/// La extensión (CompartirAlma) no tiene internet ni la sesión del Hub: deja el texto en el llavero compartido
/// (CompartirLlavero) y se cierra. Al volver a Alma, la página del inicio lo pide (Puente «notasCompartidas») y la app se lo
/// entrega; se borra del llavero solo cuando la página contesta que ya lo guardó. Entregar dos veces no duplica: la nota
/// lleva el mismo id. Lógica pura, sin iOS: se prueba sola en Pruebas/Compartir (testflight.yml, «Probar Compartir a Notas»).
enum CompartirReglas {
    static let accion = "notasCompartidas"
    static let grupoLlavero = "P873UDT96V.com.spacioam.alma.compartido"
    static let servicioLlavero = "com.spacioam.alma.notas"
    static let guardada = "Guardada en Notas"
    static let vacia = "Aquí no hay texto para guardar."
    static let sinAdjuntos = "Guardé el texto. Las fotos y los archivos se quedan en la nota original."
    /// La app Notas del iPhone, en «Colaborar», comparte un enlace a la nota y no lo que dice: no se guarda como si fuera ella.
    static let soloEnlace = "Solo llegó el enlace de la nota. En Compartir, cambia «Colaborar» por «Enviar copia» y toca Alma otra vez."
    static let noPude = "No pude guardarla. Copia el texto y pégalo en Notas de Alma."

    /// Lo que se guarda: el texto y, si vino, el enlace que no esté ya en él. nil si no hay nada.
    static func texto(_ partes: [String], enlace: String?) -> String? {
        var t: [String] = []
        for p in partes.map({ $0.trimmingCharacters(in: .whitespacesAndNewlines) }) where !p.isEmpty && !t.contains(p) { t.append(p) }
        if let e = enlace?.trimmingCharacters(in: .whitespacesAndNewlines), !e.isEmpty, !t.contains(where: { $0.contains(e) }) { t.append(e) }
        return t.isEmpty ? nil : t.joined(separator: "\n")
    }

    static func esNotaDeICloud(_ enlace: String?) -> Bool {
        guard let u = URL(string: (enlace ?? "").trimmingCharacters(in: .whitespacesAndNewlines)), let h = u.host?.lowercased() else { return false }
        return h == "share.icloud.com" || (h == "www.icloud.com" || h == "icloud.com") && u.path.hasPrefix("/notes")
    }
    /// ¿Llegó solo el enlace de una nota de iCloud, sin nada de lo que dice?
    static func faltaLaNota(_ partes: [String], enlace: String?) -> Bool {
        let t = partes.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        return t.allSatisfy(esNotaDeICloud) && (esNotaDeICloud(enlace) || !t.isEmpty)
    }

    /// El id de la nota, el mismo en el llavero, en el aparato y en el Hub (allá: ^n[a-z0-9]{6,30}$).
    static func nuevoId(_ u: UUID = UUID()) -> String { "n" + u.uuidString.lowercased().filter { $0 != "-" }.prefix(20) }
    static func esId(_ s: String) -> Bool { s.range(of: "^n[a-f0-9]{20}$", options: .regularExpression) != nil }

    /// Se la entrega a la página: contesta true cuando ya quedó guardada ahí. El texto va como JSON, nunca como código.
    static func js(id: String, texto: String) -> String? {
        guard esId(id), let d = try? JSONSerialization.data(withJSONObject: [texto, id]), let s = String(data: d, encoding: .utf8) else { return nil }
        let seguro = s.replacingOccurrences(of: "\u{2028}", with: "\\u2028").replacingOccurrences(of: "\u{2029}", with: "\\u2029")
        return "!!(window.AlmaNotas && AlmaNotas.recibir.apply(null, \(seguro)))"
    }
}
