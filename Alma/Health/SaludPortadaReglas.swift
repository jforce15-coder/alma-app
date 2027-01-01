import Foundation

/// La portada de Health es el 3D (Juan, 29-dic-2026: «la página principal de Health ya no va a ser la que teníamos antes.
/// Sino que va a ser el 3D», «Lo que tenemos actualmente va a permanecer, pero como opciones secundarias»): el cubo a pantalla
/// completa con la silueta, los signos vitales junto a ella y «Ver más datos», que abre la página de antes. Aquí va la
/// cuenta, sin pantalla: qué datos se ven, en qué orden, cómo se leen (y cómo los dice VoiceOver) y si caben al lado de la
/// silueta o van abajo. Qué lectura vale, su hora y qué decir cuando falta: SignosVitalesReglas. Prueba: Pruebas/SaludPortada.
enum SaludPortadaReglas {
    /// Los datos que puede mostrar la portada. Se llaman igual que la medida que abre cada uno (Medida, en SaludVista.swift).
    enum Dato: String, CaseIterable { case ritmo, oxigeno, sueno, pasos, hrv, temperatura }

    /// Un dato ya listo para pintar: su nombre, la cifra, su unidad (vacía si no lleva) y la frase completa para VoiceOver.
    struct Cifra: Equatable, Identifiable {
        let dato: Dato, nombre: String, valor: String, unidad: String, voz: String
        var id: String { dato.rawValue }
    }

    /// Los seis, siempre (Juan, 31-dic-2026: «Los signos vitales y todo esto todavía no está presente»). Antes eran como mucho
    /// tres y el que faltaba no salía: sin datos, la portada no enseñaba ninguno ni decía por qué.
    static let cuantos = 6, porFila = 3
    static let orden: [Dato] = [.ritmo, .oxigeno, .sueno, .pasos, .hrv, .temperatura]

    /// Un lugar por dato, en su orden: ninguno se quita ni se corre porque otro falte.
    static func datos<T>(_ cada: (Dato) -> T) -> [T] { orden.map(cada) }
    /// Los seis en filas de tres: abajo, una sobre otra; acostado, una columna a cada lado de la silueta.
    static func filas<T>(_ t: [T]) -> [[T]] { stride(from: 0, to: t.count, by: porFila).map { Array(t[$0..<min($0 + porFila, t.count)]) } }

    /// Un dato con su cifra, o nil si no hay nada que mostrar.
    static func cifra(_ d: Dato, _ v: Double) -> Cifra? {
        guard v.isFinite, v > 0, v < 1_000_000 else { return nil }
        let n = Int(v.rounded())
        switch d {
        case .temperatura:
            let t = String(format: "%.1f", v)
            guard t != "0.0" else { return nil }
            return Cifra(dato: d, nombre: "Temperatura", valor: t, unidad: "°", voz: "Temperatura: \(t) grados")
        case .ritmo:
            guard n > 0 else { return nil }
            return Cifra(dato: d, nombre: "Pulso", valor: "\(n)", unidad: "lpm", voz: "Pulso: \(n) \(n == 1 ? "latido" : "latidos") por minuto")
        case .oxigeno:
            guard n > 0 else { return nil }
            return Cifra(dato: d, nombre: "Oxígeno", valor: "\(n)", unidad: "%", voz: "Oxígeno en sangre: \(n) por ciento")
        case .sueno:
            guard n > 0 else { return nil }
            let h = n / 60, m = n % 60
            let horas = h == 0 ? "" : "\(h) \(h == 1 ? "hora" : "horas")", minutos = m == 0 ? "" : "\(m) \(m == 1 ? "minuto" : "minutos")"
            let dicho = [horas, minutos].filter { !$0.isEmpty }.joined(separator: " y ")
            return Cifra(dato: d, nombre: "Sueño", valor: "\(h) h " + (m < 10 ? "0\(m)" : "\(m)"), unidad: "", voz: "Sueño: \(dicho)")
        case .pasos:
            guard n > 0 else { return nil }
            return Cifra(dato: d, nombre: "Pasos", valor: miles(n), unidad: "", voz: "Pasos: \(n)")
        case .hrv:
            guard n > 0 else { return nil }
            return Cifra(dato: d, nombre: "Variabilidad", valor: "\(n)", unidad: "ms", voz: "Variabilidad del pulso: \(n) milisegundos")
        }
    }

    /// 8432 → «8 432», como el resto de Health.
    static func miles(_ n: Int) -> String {
        var s = String(max(0, n)), r = ""
        while s.count > 3 { r = " " + String(s.suffix(3)) + r; s = String(s.dropLast(3)) }
        return s + r
    }

    // MARK: Dónde van los datos

    /// De cerca, la silueta ocupa a lo ancho hasta esta parte del alto del cubo (los hombros, en AvatarReglas: la prueba
    /// comprueba que ninguna parte del escaneo pasa de aquí).
    static let silueta = 0.8
    /// En la escena acostada el menú de la página ocupa un lado y ya no cabe todo: se aparta la cara, y los hombros pasan por detrás del
    /// vidrio de las tarjetas. Sin esto los datos iban abajo y tapaban la figura entera.
    static let siluetaEscena = 0.3
    /// La columna de datos al lado de la silueta: su ancho y el aire que lleva a cada lado (pt).
    static let columna = 150.0, margen = 24.0
    /// El alto de cada dato, el hueco entre dos, y lo que la portada ocupa arriba (la firma) y abajo (pt).
    static let altoDato = 84.0, hueco = 10.0, firma = 56.0, pie = 16.0

    /// Los datos van a los lados de la silueta (una columna en cada uno) solo si ahí caben sin tocarla ni cortarse: queda sitio para la columna
    /// (quitando la orilla que el teléfono se guarda a los lados, arriba y abajo: la cámara, las esquinas, la barra) y la
    /// columna entera cabe a lo alto, debajo de la firma. Si no, van abajo, en fila, sobre la neblina. Así sirve en iPhone y
    /// iPad, de pie y acostado, y en una ventana partida. `ancho` y `alto` son los de la pantalla entera (los del cubo).
    static func alLado(ancho: Double, alto: Double, orilla: Double, arriba: Double = 0, abajo: Double = 0, cuantos n: Int = porFila, silueta: Double = silueta) -> Bool {
        guard ancho.isFinite, alto.isFinite, orilla.isFinite, arriba.isFinite, abajo.isFinite, ancho > 0, alto > 0, n > 0 else { return false }
        let libre = (ancho - alto * silueta) / 2 - max(0, orilla)
        return libre >= columna + margen && altoColumna(n) <= alto - max(0, arriba) - firma - max(pie, abajo)
    }

    /// Lo que mide la columna con `n` datos, uno debajo del otro.
    static func altoColumna(_ n: Int) -> Double {
        let k = Double(min(porFila, max(0, n)))
        return k * altoDato + max(0, k - 1) * hueco
    }
}
