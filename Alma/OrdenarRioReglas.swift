import Foundation

/// Ordenar el teléfono · C · Río (Juan eligió C el 14-dic-2026 en el banco «Ordenar el teléfono › Alma ordenando», proyecto
/// pjmxns2goo703). Un solo botón «Ordenar» analiza y ordena en álbumes de una vez; Alma al centro; lo que sobra (lo que ya
/// decide OrdenarReglas.sugerencias) va a «Para revisar». Al final, «Libera X GB».
/// Lógica pura, sin iOS (Pruebas/OrdenarRio): las tres fases en una sola barra, el contador «2 473 de 8 300», cuándo se le
/// cuenta el avance a la isla y qué dice la tarjeta final. Lo que se mueve en la pantalla ya no es el río de miniaturas
/// (Juan, 15-dic-2026: «No debería ser la misma foto viajando alrededor de la pantalla»): es Los 4 trabajando,
/// OrdenarEscenaReglas.swift.
enum OrdenarRioReglas {
    typealias O = OrdenarReglas

    // MARK: - Las carpetas del río

    /// Las 3 carpetas por año y «Para revisar» (el resumen por año). Las carpetas que se ven en la escena son las de la
    /// Forma de ordenar (OrdenarEscenaReglas.plan).
    enum Carpeta: Int, CaseIterable {
        case esteAnio, pasado, antes, revisar

        func titulo(hoy: Date) -> String {
            let a = O.calendario.component(.year, from: hoy)
            switch self {
            case .esteAnio: return String(a)
            case .pasado: return String(a - 1)
            case .antes: return "\(a - 2) y antes"
            case .revisar: return "Para revisar"
            }
        }
    }

    /// Lo que sobra va a «Para revisar»; si no, por su año. Sin fecha, a «antes» (no se sabe: mejor con lo viejo).
    static func carpeta(_ f: O.Foto, sobra: Bool, hoy: Date) -> Carpeta {
        if sobra { return .revisar }
        guard let d = f.fecha else { return .antes }
        let a = O.calendario.component(.year, from: d), h = O.calendario.component(.year, from: hoy)
        if a >= h { return .esteAnio }
        return a == h - 1 ? .pasado : .antes
    }

    /// Cuántas van a cada carpeta (en el orden de Carpeta.allCases). Suman todas las fotos.
    static func cuentas(_ fotos: [O.Foto], sobran: Set<String>, hoy: Date) -> [Int] {
        var r = [Int](repeating: 0, count: Carpeta.allCases.count)
        for f in fotos { r[carpeta(f, sobra: sobran.contains(f.id), hoy: hoy).rawValue] += 1 }
        return r
    }

    /// Lo que dice cada carpeta mientras se llena: su parte del avance (nunca más que su total).
    static func lleno(_ total: Int, avance: Double) -> Int {
        let a = avance.isFinite ? min(1, max(0, avance)) : 0
        return min(total, Int((Double(max(0, total)) * a).rounded()))
    }

    // MARK: - Una sola barra para las tres fases

    enum Fase: Equatable { case leyendo, mirando, armando }

    /// Lo que pesa cada fase en la barra: leer es rápido (15 %); mirar de qué es cada foto con Vision es lo largo (60 %, si
    /// hace falta: lo ya mirado se guarda); armar los álbumes, el resto. Sin mirar, armar va del 15 % al 100 %: nunca salta
    /// para atrás.
    static let pesoLeer = 0.15
    static let pesoMirar = 0.6

    static func avance(_ fase: Fase, hechos: Int, total: Int, conMirar: Bool) -> Double {
        let u = total > 0 ? min(1, max(0, Double(hechos) / Double(total))) : 0
        let m = conMirar ? pesoMirar : 0
        switch fase {
        case .leyendo: return pesoLeer * u
        case .mirando: return pesoLeer + pesoMirar * u
        case .armando: return pesoLeer + m + (1 - pesoLeer - m) * u
        }
    }

    /// Cuántas fotos van, según el avance (0…total).
    static func hechos(avance: Double, total: Int) -> Int { lleno(total, avance: avance) }

    /// «2 473 de 8 300».
    static func contador(avance: Double, total: Int) -> String {
        "\(ActividadReglas.miles(hechos(avance: avance, total: total))) de \(ActividadReglas.miles(max(0, total)))"
    }

    /// Lo que está haciendo, en palabras simples, debajo del contador.
    static func queHace(_ fase: Fase) -> String {
        switch fase {
        case .leyendo: return "Leyendo tus fotos"
        case .mirando: return "Mirando de qué es cada foto (en tu teléfono)"
        case .armando: return "Armando los álbumes"
        }
    }

    // MARK: - La pantalla (Empezar → Ordenando → Listo → Revisar → Vaciar)

    enum Pantalla: Equatable { case empezar, ordenando, listo, vaciar }

    /// Ordenando mientras trabaja; Listo con los álbumes armados; Vaciar después de mover a Eliminado (el recordatorio de
    /// vaciarlo con «Abrir Fotos»). Lo demás (sin permiso, cancelado, falló) vuelve a Empezar con su botón «Ordenar».
    static func pantalla(trabajando: Bool, ordenado: Bool, eliminadas: Int) -> Pantalla {
        if trabajando { return .ordenando }
        if eliminadas > 0 { return .vaciar }
        return ordenado ? .listo : .empezar
    }

    // MARK: - La tarjeta final: «Libera 6,2 GB»

    static func libera(bytes: Int64) -> String { "Libera " + O.texto(bytes: bytes) }

    /// «412 fotos: 214 repetidas, 121 de ráfagas y 77 capturas de hace más de 30 días. Tú decides cuáles se van.» (y «8
    /// descargas viejas»: Limpieza segura, Juan 15-dic-2026).
    static func detalleSobra(_ s: [O.Sugerencia], sin guardar: Set<String> = []) -> String {
        let quedan = s.filter { !guardar.contains($0.id) }
        guard !quedan.isEmpty else { return "No sobra nada: todo quedó en su lugar." }
        func n(_ m: O.Motivo) -> Int { quedan.filter { $0.motivo == m }.count }
        var partes: [String] = []
        let d = n(.duplicado), r = n(.rafaga), c = n(.capturaVieja), dv = n(.descargaVieja)
        if d > 0 { partes.append(d == 1 ? "1 repetida" : "\(ActividadReglas.miles(d)) repetidas") }
        if r > 0 { partes.append(r == 1 ? "1 de una ráfaga" : "\(ActividadReglas.miles(r)) de ráfagas") }
        if c > 0 { partes.append((c == 1 ? "1 captura" : "\(ActividadReglas.miles(c)) capturas") + " de hace más de \(O.diasCaptura) días") }
        if dv > 0 { partes.append(dv == 1 ? "1 descarga vieja" : "\(ActividadReglas.miles(dv)) descargas viejas") }
        let mc = n(.malaCalidad)
        if mc > 0 { partes.append(mc == 1 ? "1 borrosa" : "\(ActividadReglas.miles(mc)) borrosas o de mala calidad") }
        let lista = partes.count > 1 ? partes.dropLast().joined(separator: ", ") + " y " + partes.last! : (partes.first ?? "")
        let total = quedan.count == 1 ? "1 foto" : "\(ActividadReglas.miles(quedan.count)) fotos"
        return lista.isEmpty ? "\(total). Tú decides cuáles se van." : "\(total): \(lista). Tú decides cuáles se van."
    }

    /// El recordatorio después de mover a Eliminado (la pantalla Vaciar).
    static func tituloVaciar(cantidad: Int) -> String {
        cantidad == 1 ? "1 foto en Eliminado" : "\(ActividadReglas.miles(cantidad)) fotos en Eliminado"
    }

    static func textoVaciar(bytes: Int64) -> String {
        "Para liberar los \(O.texto(bytes: bytes)) ya, vacía Eliminado en Fotos. Si no, iOS las borra solo en 30 días."
    }

    // MARK: - La isla (Actividad en vivo de limpieza)

    /// Se le cuenta el avance a la isla la primera vez, al terminar, y si no, cuando sube al menos 1 % y pasaron 2 s
    /// (iOS limita los cambios seguidos de una Actividad en vivo).
    static func islaToca(antes: Double?, ahora: Double, ultima: Date?, reloj: Date) -> Bool {
        guard let a = antes, let u = ultima else { return true }
        if ahora >= 1 && a < 1 { return true }
        return Int(ahora * 100) > Int(a * 100) && reloj.timeIntervalSince(u) >= 2
    }
}
