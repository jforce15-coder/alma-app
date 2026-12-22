import Foundation

/// Tu tarjeta en este iPhone (Hub: Decisión 071, enmienda del 22-dic-2026; Juan: «una sección en settings en donde tengamos
/// una tarjeta y podamos subirla tomándole fotos o de una forma sencilla»). Reglas puras (Pruebas/TarjetaTelefono): qué se
/// lee de lo que ve la cámara, si lo escrito sirve, cómo se nombra sin enseñarla y qué dice Face ID antes de pagar.
/// La guarda TarjetaTelefono.swift (llavero) y la pinta TarjetaTelefonoVista.swift. Nada de aquí escribe en el registro.
enum TarjetaTelefonoReglas {

    /// Lo único que se ve sin Face ID (la pantalla y Ajustes): marca, últimos 4 y vencimiento.
    struct Resumen: Codable, Equatable {
        let marca: String
        let ultimos4: String
        let mes: Int
        let anio: Int
        var nombre: String { marca + " •••• " + ultimos4 }
        var vence: String { String(format: "%02d/%02d", mes, anio % 100) }
    }

    static func resumen(_ t: TarjetaReglas.Tarjeta) -> Resumen {
        Resumen(marca: marca(t.numero) ?? "Tarjeta", ultimos4: String(t.numero.suffix(4)), mes: t.mes, anio: t.anio)
    }

    /// Lo que la página del Hub recibe para pintar su fila: nunca el número ni el código.
    static func paraPagina(_ r: Resumen?, ahora: Date = Date()) -> [String: Any] {
        guard let r else { return ["tipo": "estado", "hay": false] }
        return ["tipo": "estado", "hay": true, "nombre": r.nombre, "vence": r.vence, "vencida": !TarjetaReglas.vigente(mes: r.mes, anio: r.anio, ahora: ahora)]
    }

    static func marca(_ numero: String) -> String? {
        let n2 = Int(numero.prefix(2)) ?? 0, n4 = Int(numero.prefix(4)) ?? 0
        if numero.hasPrefix("4") { return "Visa" }
        if (51...55).contains(n2) || (2221...2720).contains(n4) { return "Mastercard" }
        if n2 == 34 || n2 == 37 { return "American Express" }
        if n4 == 6011 || n2 == 65 { return "Discover" }
        if n2 == 36 || n2 == 38 { return "Diners Club" }
        return nil
    }
    static func cifrasCodigo(_ numero: String) -> Int { marca(numero) == "American Express" ? 4 : 3 }

    // MARK: - Escribirla

    static func cifras(_ s: String) -> String { s.compactMap { $0.wholeNumberValue }.filter { (0...9).contains($0) }.map { String($0) }.joined() }

    /// El número mientras se escribe: grupos de 4 (American Express, 4 · 6 · 5), sin pasar de 19 cifras.
    static func agrupar(_ s: String) -> String {
        let d = Array(cifras(s).prefix(19)), amex = marca(String(d)) == "American Express"
        var o = ""
        for (i, c) in d.enumerated() {
            if amex ? (i == 4 || i == 10) : (i > 0 && i % 4 == 0) { o += " " }
            o.append(c)
        }
        return o
    }

    /// El vencimiento mientras se escribe: «0729» → «07/29», «7/29» → «07/29», «07/2029» → «07/29».
    static func conBarra(_ s: String) -> String {
        if let v = vencimiento(s), s.contains("/") { return String(format: "%02d/%02d", v.mes, v.anio % 100) }
        let d = String(cifras(s).prefix(4))
        if d.count > 2 { return String(d.prefix(2)) + "/" + String(d.dropFirst(2)) }
        return s.contains("/") ? String(s.prefix(3)) : d
    }

    static func vencimiento(_ s: String) -> (mes: Int, anio: Int)? {
        var p: [String] = s.components(separatedBy: "/").map { cifras($0) }
        if p.count == 1, p[0].count == 4 { p = [String(p[0].prefix(2)), String(p[0].suffix(2))] }
        guard p.count == 2, let m = Int(p[0]), (1...12).contains(m), p[1].count == 2 || p[1].count == 4, let a = Int(p[1]) else { return nil }
        return (m, a < 100 ? 2000 + a : a)
    }

    /// Lo escrito, listo para guardar, o la frase que dice qué corregir.
    static func armar(numero: String, vence: String, codigo: String, ahora: Date = Date()) -> (tarjeta: TarjetaReglas.Tarjeta?, no: String?) {
        let n = cifras(numero), c = cifras(codigo)
        guard SesionesReglas.pareceTarjeta(n) else { return (nil, "Revisa el número: no es el de una tarjeta.") }
        guard let v = vencimiento(vence) else { return (nil, "Escribe el vencimiento con mes y año, como 07/29.") }
        guard TarjetaReglas.vigente(mes: v.mes, anio: v.anio, ahora: ahora) else { return (nil, "Esa tarjeta ya venció.") }
        guard c.count == cifrasCodigo(n) else { return (nil, "El código de seguridad tiene \(cifrasCodigo(n)) cifras.") }
        return (TarjetaReglas.Tarjeta(numero: n, mes: v.mes, anio: v.anio, cvc: c), nil)
    }

    // MARK: - La cámara

    /// Lo que se leyó: el número (pasa Luhn y es de una marca conocida) y el vencimiento, si se ve. El código de seguridad
    /// nunca se lee con la cámara: se escribe a mano.
    struct Lectura: Equatable {
        var numero: String?
        var vence: String?
        var completa: Bool { numero != nil && vence != nil }
        /// Junta otra mirada: lo que ya se vio no se pierde.
        func con(_ o: Lectura) -> Lectura { Lectura(numero: numero ?? o.numero, vence: vence ?? o.vence) }
    }

    static func leer(_ textos: [String], ahora: Date = Date()) -> Lectura {
        let lineas = textos.flatMap { $0.components(separatedBy: .newlines) }.map { $0.trimmingCharacters(in: .whitespaces) }
        return Lectura(numero: numeroEn(lineas), vence: venceEn(lineas, ahora: ahora))
    }

    private static let formas = [#"(?<!\d)\d{4}[ -]?\d{4}[ -]?\d{4}[ -]?\d{4}(?!\d)"#, #"(?<!\d)3[47]\d{2}[ -]?\d{6}[ -]?\d{5}(?!\d)"#, #"(?<!\d)3[68]\d{2}[ -]?\d{6}[ -]?\d{4}(?!\d)"#]

    private static func numeroEn(_ lineas: [String]) -> String? {
        let sirve = { (s: String) -> String? in let d = cifras(s); return SesionesReglas.pareceTarjeta(d) && marca(d) != nil ? d : nil }
        for l in lineas { for f in formas { for x in hallar(f, l) { if let n = sirve(x[0]) { return n } } } }
        // Las tarjetas verticales traen el número en renglones de 4 cifras: se juntan los seguidos.
        var junto = ""
        for l in lineas {
            if l.range(of: #"^\d{4}( \d{4}){0,2}$"#, options: .regularExpression) != nil { junto += cifras(l) } else { junto = "" }
            if junto.count == 16, let n = sirve(junto) { return n }
            if junto.count >= 16 { junto = String(junto.suffix(12)) }
        }
        return nil
    }

    /// El vencimiento: de las fechas mes/año que se ven, la más lejana que siga vigente («desde 01/24 · hasta 07/29»).
    private static func venceEn(_ lineas: [String], ahora: Date) -> String? {
        let hoy = Calendar(identifier: .gregorian).component(.year, from: ahora)
        let v = lineas.flatMap { hallar(#"(?<![\d/-])(0[1-9]|1[0-2]) ?[/-] ?(20\d{2}|\d{2})(?![\d/-])"#, $0) }
            .compactMap { x in vencimiento(x[1] + "/" + x[2]) }
            .filter { TarjetaReglas.vigente(mes: $0.mes, anio: $0.anio, ahora: ahora) && $0.anio <= hoy + 20 }
            .max { ($0.anio, $0.mes) < ($1.anio, $1.mes) }
        return v.map { String(format: "%02d/%02d", $0.mes, $0.anio % 100) }
    }

    private static func hallar(_ patron: String, _ s: String) -> [[String]] {
        guard let re = try? NSRegularExpression(pattern: patron) else { return [] }
        return re.matches(in: s, range: NSRange(s.startIndex..., in: s)).map { m in
            (0..<m.numberOfRanges).map { i in Range(m.range(at: i), in: s).map { String(s[$0]) } ?? "" }
        }
    }

    // MARK: - Pagar

    /// Lo que dice Face ID en cada compra: cuánto y dónde, con lo que autorizó el Hub (nunca con palabras de la página).
    static func motivo(_ p: TarjetaReglas.Permiso) -> String {
        "Pagar US$ " + String(format: "%.2f", p.usd) + " en " + p.sitio
    }
    /// Lo que se espera a Face ID; con las esperas de la página cabe en SesionesReglas.topePaso("tarjeta").
    static let topeFaceID: TimeInterval = 25

    static let sinFaceID = "Activa Face ID en este aparato para guardar tu tarjeta: así nadie más la usa."
    static let noGuardo = "No se pudo guardar. Revisa que el aparato tenga código de bloqueo y prueba otra vez."
    static let noHay = "No hay una tarjeta en este aparato: esta vez paga Juan."
    static let noConfirmo = "Juan no confirmó con Face ID: no se llenó nada."
    static let cambioFaceID = "Face ID cambió y la tarjeta guardada se invalidó: hay que agregarla otra vez en Ajustes. Esta vez paga Juan."
}
