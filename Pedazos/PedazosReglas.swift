import Foundation

/// Pedazos, la app aparte que mide el **modelo por pedazos** en el iPhone, el iPad y la computadora (Juan, 23-dic-2026: la
/// idea; 27-dic-2026: «Sí, constrúyela»). El truco: un modelo grande que no cabe en la memoria se parte en capas; las que
/// caben se quedan en la memoria y las demás se leen del disco, pedazo por pedazo, cada vez que el modelo escribe una
/// palabra. Que sirva o no depende de tres cosas de cada equipo: qué tan rápido lee su disco, cuánta memoria deja y cuánto
/// aguanta antes de calentarse. Esta app las mide con un modelo de prueba (números inventados, del tamaño elegido) y dice
/// cuántas palabras por segundo daría un modelo de verdad de ese tamaño.
///
/// Lógica pura, sin iOS: se prueba sola (Pruebas/Pedazos, paso «Probar Pedazos» de testflight.yml). Lo que toca el equipo
/// vive en PedazosMotor.swift; la pantalla, en PedazosVista.swift.
///   · Nada sale del equipo: sin red, sin sesión, sin llaves, sin datos de nadie.
///   · El modelo de prueba se borra al terminar, al parar y al abrir la app (si quedó de una vez que se cerró a medias).
///   · Todo tiene tope: el tamaño (lo que deja el disco con su margen), la duración (10 minutos) y el calor (se para solo).
enum PedazosReglas {

    static let bundle = "com.spacioam.pedazos"
    static let nombre = "Pedazos"

    static let mb: Int64 = 1 << 20
    static let gb: Int64 = 1 << 30

    // MARK: - El modelo de prueba

    /// Las capas de un modelo de 7 a 8 mil millones de parámetros (Llama, Qwen y Mistral de ese tamaño usan 28 a 32).
    static let capas = 32
    /// La parte de la memoria libre que el modelo puede ocupar quieto; lo demás es del sistema y de la app.
    static let fraccionMemoria = 0.5
    /// Lo que no cabe se lee del disco en pedazos de este tamaño, siempre en el mismo búfer.
    static let pedazo: Int64 = 16 * mb
    /// Lo que siempre se deja libre en el disco.
    static let margenDisco: Int64 = 3 * gb
    /// Los tamaños que se ofrecen (GB). Nunca más del doble de la memoria del equipo: más grande ya no enseña nada nuevo.
    static let tamanos = [1, 2, 4, 8, 16, 32]

    /// Cómo se reparte un modelo de `tamano` bytes en un equipo con `memoriaLibre` bytes libres.
    struct Plan: Equatable {
        let tamano: Int64
        let capas: Int
        let capaBytes: Int64
        /// Capas que se quedan en la memoria todo el tiempo (las primeras).
        let residentes: Int

        var delDisco: Int { capas - residentes }
        var cabeEntero: Bool { residentes == capas }
        /// Lo que se lee del disco por cada palabra.
        var bytesPorPalabra: Int64 { Int64(delDisco) * capaBytes }
        /// La memoria que el modelo ocupa quieto (sin contar el búfer de lectura).
        var memoriaQuieta: Int64 { Int64(residentes) * capaBytes }
    }

    /// El tamaño de una capa se redondea hacia abajo a MB enteros: el disco se lee sin caché (F_NOCACHE), que pide bloques
    /// alineados, y los números son de 4 bytes. El búfer de lectura también ocupa memoria, por eso se descuenta.
    static func plan(tamano: Int64, memoriaLibre: Int64, capas: Int = PedazosReglas.capas,
                     fraccion: Double = PedazosReglas.fraccionMemoria) -> Plan {
        let c = max(1, capas)
        let capa = max(mb, (max(0, tamano) / Int64(c)) / mb * mb)
        let presupuesto = Int64(Double(max(0, memoriaLibre)) * min(max(fraccion, 0), 1)) - pedazo
        let residentes = presupuesto > 0 ? Int(min(Int64(c), presupuesto / capa)) : 0
        return Plan(tamano: capa * Int64(c), capas: c, capaBytes: capa, residentes: residentes)
    }

    /// La memoria libre para la app. En la computadora (app de iPad en una Mac), iOS no la dice (vale 0): se toma la mitad
    /// de la memoria del equipo.
    static func memoriaLibre(disponible: Int64, fisica: Int64) -> Int64 {
        disponible > 0 ? disponible : max(0, fisica / 2)
    }

    struct Opcion: Equatable {
        let gb: Int
        /// true: cabe entero en la memoria (no hace falta el truco).
        let cabe: Bool
        var bytes: Int64 { Int64(gb) * PedazosReglas.gb }
    }

    /// Los tamaños que este equipo puede probar: los que caben en el disco con su margen y no pasan del doble de su memoria.
    static func opciones(memoriaFisica: Int64, memoriaLibre: Int64, discoLibre: Int64) -> [Opcion] {
        tamanos.compactMap { g in
            let b = Int64(g) * gb
            guard b <= discoLibre - margenDisco, b <= max(gb, memoriaFisica * 2) else { return nil }
            return Opcion(gb: g, cabe: plan(tamano: b, memoriaLibre: memoriaLibre).cabeEntero)
        }
    }

    /// La que se elige sola: la más chica que ya no cabe entera (la que de verdad prueba el truco); si todas caben, la más grande.
    static func recomendada(_ o: [Opcion]) -> Opcion? { o.first(where: { !$0.cabe }) ?? o.last }

    // MARK: - La duración

    static let duraciones = [1, 3, 10]
    static let topeMinutos = 10
    static func segundos(minutos: Int) -> Double { Double(min(max(1, minutos), topeMinutos)) * 60 }

    // MARK: - El calor

    /// Los cuatro niveles de calor de iOS (ProcessInfo.ThermalState: nominal, fair, serious, critical).
    enum Calor: Int, Comparable, CaseIterable {
        case tranquilo = 0, tibio, caliente, muyCaliente

        init(estado: Int) { self = Calor(rawValue: min(max(estado, 0), 3)) ?? .tranquilo }

        var nombre: String {
            switch self {
            case .tranquilo: return "tranquilo"
            case .tibio: return "tibio"
            case .caliente: return "caliente"
            case .muyCaliente: return "muy caliente"
            }
        }

        static func < (a: Calor, b: Calor) -> Bool { a.rawValue < b.rawValue }
    }

    /// Con «muy caliente» se para solo: iOS ya está frenando el equipo y la medida dejaría de valer.
    static func debeParar(_ c: Calor) -> Bool { c == .muyCaliente }

    // MARK: - Por qué terminó

    enum Fin: Equatable {
        case completa, parada, calor, memoria, atras, disco(String)

        var frase: String {
            switch self {
            case .completa: return "Medida completa."
            case .parada: return "La paraste tú; el resultado es de lo que alcanzó a medir."
            case .calor: return "Se paró sola: el equipo llegó a muy caliente."
            case .memoria: return "Se paró sola: iOS pidió memoria."
            case .atras: return "Se paró: la app se fue atrás. Déjala en pantalla mientras mide."
            case .disco(let m): return "No pude usar el disco: \(m)"
            }
        }
    }

    // MARK: - Las muestras

    /// Una muestra, más o menos cada segundo.
    struct Muestra: Equatable {
        let segundo: Double
        let palabrasPorSegundo: Double
        /// MB por segundo leídos del disco (0 si todo cabe en la memoria).
        let lecturaMBs: Double
        let memoria: Int64
        let calor: Calor
        /// 0…1; nil si el equipo no la da (la computadora, el simulador).
        let bateria: Double?
    }

    /// Lo que va midiendo el motor. Cada palabra pasa por todo el modelo, así que las palabras se cuentan por bytes:
    /// (bytes procesados) ÷ (tamaño del modelo), y salen fracciones aunque una palabra tarde varios segundos.
    static func muestra(segundo: Double, antes: (segundo: Double, procesados: Int64, leidos: Int64),
                        procesados: Int64, leidos: Int64, tamano: Int64,
                        memoria: Int64, calor: Calor, bateria: Double?) -> Muestra {
        let dt = max(0.001, segundo - antes.segundo)
        let palabras = tamano > 0 ? Double(max(0, procesados - antes.procesados)) / Double(tamano) / dt : 0
        let lectura = Double(max(0, leidos - antes.leidos)) / Double(mb) / dt
        return Muestra(segundo: segundo, palabrasPorSegundo: palabras, lecturaMBs: lectura, memoria: memoria,
                       calor: calor, bateria: bateria)
    }

    static func mediana(_ v: [Double]) -> Double {
        guard !v.isEmpty else { return 0 }
        let o = v.sorted()
        return o.count % 2 == 1 ? o[o.count / 2] : (o[o.count / 2 - 1] + o[o.count / 2]) / 2
    }

    struct Resumen: Equatable {
        let palabrasPorSegundo: Double
        let alPrincipio: Double
        let alFinal: Double
        let lecturaMBs: Double
        let memoriaPico: Int64
        let calorMaximo: Calor
        /// Segundos hasta llegar a «caliente»; nil si no llegó.
        let hastaCaliente: Double?
        /// Puntos de batería que bajó; nil si no se supo.
        let bateriaGastada: Double?
        let segundos: Double

        /// Cuánto bajó la velocidad del principio al final (0…1): el calor frena el equipo.
        var caida: Double { alPrincipio > 0 ? max(0, 1 - alFinal / alPrincipio) : 0 }
    }

    /// El resumen de una medida. Las primeras 2 muestras no cuentan para la velocidad (el disco y la memoria todavía se
    /// acomodan), salvo que no haya más.
    static func resumir(_ m: [Muestra]) -> Resumen? {
        guard let ultima = m.last else { return nil }
        let utiles = m.count > 4 ? Array(m.dropFirst(2)) : m
        let cuarto = max(1, utiles.count / 4)
        let vel = utiles.map(\.palabrasPorSegundo)
        let baterias = m.compactMap(\.bateria)
        let gastada: Double? = baterias.count >= 2 ? max(0, (baterias.first! - baterias.last!) * 100) : nil
        return Resumen(palabrasPorSegundo: mediana(vel),
                       alPrincipio: mediana(Array(vel.prefix(cuarto))),
                       alFinal: mediana(Array(vel.suffix(cuarto))),
                       lecturaMBs: mediana(utiles.map(\.lecturaMBs)),
                       memoriaPico: m.map(\.memoria).max() ?? 0,
                       calorMaximo: m.map(\.calor).max() ?? .tranquilo,
                       hastaCaliente: m.first(where: { $0.calor >= .caliente })?.segundo,
                       bateriaGastada: gastada,
                       segundos: ultima.segundo)
    }

    // MARK: - Lo que quiere decir

    enum Veredicto: Equatable {
        case conversar, tareasCortas, deFondo, noVale

        var frase: String {
            switch self {
            case .conversar: return "Sirve para conversar: escribe más rápido de lo que se lee."
            case .tareasCortas: return "Sirve para tareas cortas: una respuesta de un párrafo tarda menos de un minuto."
            case .deFondo: return "Solo para tareas de fondo: un párrafo tarda varios minutos."
            case .noVale: return "No vale la pena en este equipo con este tamaño."
            }
        }
    }

    /// 5 palabras por segundo es más rápido de lo que se lee en voz baja; un párrafo son unas 60 palabras.
    static func veredicto(_ palabrasPorSegundo: Double) -> Veredicto {
        if palabrasPorSegundo >= 5 { return .conversar }
        if palabrasPorSegundo >= 1 { return .tareasCortas }
        if palabrasPorSegundo >= 0.2 { return .deFondo }
        return .noVale
    }

    /// Palabras por segundo que daría un modelo de otro tamaño en este mismo equipo, con lo medido: cada palabra lee lo
    /// que no cabe y calcula sobre todo el modelo.
    static func estimar(_ p: Plan, lecturaBytesPorSegundo: Double, calculoBytesPorSegundo: Double) -> Double {
        let leer = p.bytesPorPalabra > 0 ? (lecturaBytesPorSegundo > 0 ? Double(p.bytesPorPalabra) / lecturaBytesPorSegundo : .infinity) : 0
        let calcular = calculoBytesPorSegundo > 0 ? Double(p.tamano) / calculoBytesPorSegundo : .infinity
        let t = leer + calcular
        return t > 0 && t.isFinite ? 1 / t : 0
    }

    // MARK: - Cómo se escribe

    /// Decimales con coma, como se escribe en español.
    static func numero(_ x: Double, _ decimales: Int = 1) -> String {
        guard x.isFinite else { return "0" }
        return String(format: "%.\(max(0, decimales))f", x).replacingOccurrences(of: ".", with: ",")
    }

    static func tamanoTexto(_ bytes: Int64) -> String {
        let g = Double(bytes) / Double(gb)
        if g >= 1 { return (g == g.rounded() ? numero(g, 0) : numero(g, 1)) + " GB" }
        return numero(Double(bytes) / Double(mb), 0) + " MB"
    }

    static func tiempoTexto(_ segundos: Double) -> String {
        let s = Int(max(0, segundos).rounded())
        return s < 60 ? "\(s) s" : (s % 60 == 0 ? "\(s / 60) min" : "\(s / 60) min \(s % 60) s")
    }

    static func planTexto(_ p: Plan) -> String {
        let base = "\(tamanoTexto(p.tamano)) en \(p.capas) capas"
        if p.cabeEntero { return base + ": cabe entero en la memoria" }
        if p.residentes == 0 { return base + ": todas se leen del disco" }
        return base + ": \(p.residentes) en la memoria y \(p.delDisco) del disco"
    }

    /// El informe que se copia: solo números del equipo y de la medida, nada de nadie.
    static func informe(equipo: String, sistema: String, memoriaFisica: Int64, memoriaLibre: Int64, plan p: Plan,
                        resumen r: Resumen, calculoBytesPorSegundo: Double, fin: Fin) -> String {
        var l: [String] = []
        l.append("\(nombre) · modelo por pedazos")
        l.append("Equipo: \(equipo) · \(sistema) · memoria \(tamanoTexto(memoriaFisica))")
        l.append("Modelo de prueba: \(planTexto(p))")
        l.append("Velocidad: \(numero(r.palabrasPorSegundo)) palabras por segundo (al principio \(numero(r.alPrincipio)); al final \(numero(r.alFinal)))")
        l.append(p.cabeEntero ? "Disco: no hizo falta leer (cabe entero)" : "Lectura del disco: \(numero(r.lecturaMBs, 0)) MB/s")
        l.append("Memoria usada como máximo: \(tamanoTexto(r.memoriaPico))")
        if let c = r.hastaCaliente {
            l.append("Calor: llegó a «\(r.calorMaximo.nombre)»; a «caliente» a los \(tiempoTexto(c))")
        } else {
            l.append("Calor: llegó a «\(r.calorMaximo.nombre)»")
        }
        if r.caida >= 0.15 { l.append("El calor la frenó: bajó \(numero(r.caida * 100, 0)) % del principio al final") }
        if let b = r.bateriaGastada { l.append("Batería: bajó \(numero(b, 0)) puntos en \(tiempoTexto(r.segundos))") }
        l.append("Veredicto: \(veredicto(r.palabrasPorSegundo).frase)")
        let lectura = r.lecturaMBs * Double(mb)
        let otros = tamanos.map { Int64($0) * gb }.filter { $0 != p.tamano && $0 <= max(4 * gb, memoriaFisica * 4) }
        // Sin lectura medida (cabía entero) no se sabe cuánto tardaría lo que no cabe: no se inventa.
        if lectura > 0 && calculoBytesPorSegundo > 0 && !otros.isEmpty {
            let partes = otros.map { t -> String in
                let q = plan(tamano: t, memoriaLibre: memoriaLibre, capas: p.capas)
                return "\(tamanoTexto(t)) ≈ \(numero(estimar(q, lecturaBytesPorSegundo: lectura, calculoBytesPorSegundo: calculoBytesPorSegundo)))"
            }
            l.append("Con otros tamaños (palabras por segundo): " + partes.joined(separator: " · "))
        }
        l.append("Es el mejor caso: un modelo de verdad hace un poco más de cálculo por cada número.")
        l.append(fin.frase)
        return l.joined(separator: "\n")
    }
}
