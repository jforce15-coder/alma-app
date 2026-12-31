import Foundation

/// Tu tarjeta en este iPhone (Hub: Decisión 071, enmienda del 22-dic-2026; Juan: «una sección en settings en donde tengamos
/// una tarjeta y podamos subirla tomándole fotos o de una forma sencilla»). Reglas puras (Pruebas/TarjetaTelefono): qué se
/// lee de lo que ve la cámara, si lo escrito sirve, cómo se nombra sin enseñarla y qué dice Face ID antes de llenarla.
/// La guarda TarjetaTelefono.swift (llavero) y la pinta TarjetaTelefonoVista.swift. Nada de aquí escribe en el registro.
enum TarjetaTelefonoReglas {

    /// Lo único que se ve sin Face ID (la pantalla y Ajustes): marca, últimos 4 y vencimiento.
    struct Resumen: Codable, Equatable {
        let marca: String
        let ultimos4: String
        let mes: Int
        let anio: Int
        /// El correo de la sesión que la agregó: con otra cuenta en este aparato, no hay tarjeta (deQuien).
        let dueno: String
        var nombre: String { marca + " •••• " + ultimos4 }
        var vence: String { String(format: "%02d/%02d", mes, anio % 100) }
    }

    static func resumen(_ t: TarjetaReglas.Tarjeta, dueno: String) -> Resumen {
        Resumen(marca: marca(t.numero) ?? "Tarjeta", ultimos4: String(t.numero.suffix(4)), mes: t.mes, anio: t.anio, dueno: dueno)
    }

    /// La cuenta de la sesión firmada de Alma (su correo va dentro, en base64, antes de la firma). nil: no se sabe.
    static func cuenta(sesion: String?) -> String? {
        guard let s = sesion, let i = s.lastIndex(of: ".") else { return nil }
        var b = String(s[..<i]).replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        while b.count % 4 != 0 { b += "=" }
        guard let d = Data(base64Encoded: b), let j = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any] else { return nil }
        let e = ((j["p"] as? [String: Any])?["email"] as? String) ?? (j["e"] as? String) ?? ""
        return e.isEmpty ? nil : e.lowercased()
    }
    /// La tarjeta solo existe para la cuenta que la agregó. Con otra, o sin sesión, no hay.
    static func deQuien(_ r: Resumen?, cuenta: String?) -> Resumen? {
        guard let r, let c = cuenta, !c.isEmpty, r.dueno == c else { return nil }
        return r
    }

    /// Lo que la página del Hub recibe para pintar su fila: los últimos 4 y si ya venció. Nunca el número, el código, la marca ni
    /// el vencimiento.
    /// Con los montos del Hub si la app ya los leyó o los acaba de cambiar.
    /// `ajena`: hay una, de otra cuenta; la página esconde la fila.
    static func paraPagina(_ r: Resumen?, montos: Montos? = nil, ajena: Bool = false, ahora: Date = Date()) -> [String: Any] {
        guard let r else { return ajena ? ["tipo": "estado", "hay": false, "ajena": true] : ["tipo": "estado", "hay": false] }
        var p: [String: Any] = ["tipo": "estado", "hay": true, "ultimos4": r.ultimos4]
        p["vencida"] = !TarjetaReglas.vigente(mes: r.mes, anio: r.anio, ahora: ahora)
        if let m = montos { p["dia"] = m.dia; p["mes"] = m.mes }
        return p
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

    /// Lo que se ve después de cada tecla. Al borrar no se reacomoda nada (el cursor se queda donde está); al escribir en medio
    /// de un número tampoco: solo se agrupa cuando se agrega al final.
    static func trasEscribir(_ antes: String, _ ahora: String, agrupa: (String) -> String) -> String {
        guard ahora.count > antes.count, ahora.hasPrefix(antes) || antes.isEmpty || ahora.count - antes.count > 1 else { return ahora }
        return agrupa(ahora)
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
        if let no = noFrente(numero: numero, vence: vence, ahora: ahora) { return (nil, no) }
        guard let v = vencimiento(vence) else { return (nil, malVence) }
        guard c.count == cifrasCodigo(n) else { return (nil, "El código de seguridad tiene \(cifrasCodigo(n)) cifras.") }
        return (TarjetaReglas.Tarjeta(numero: n, mes: v.mes, anio: v.anio, cvc: c), nil)
    }

    private static let malVence = "Escribe el vencimiento con mes y año, como 07/29."

    /// Lo de adelante, antes de darle la vuelta: nil si está bien.
    static func noFrente(numero: String, vence: String, ahora: Date = Date()) -> String? {
        guard SesionesReglas.pareceTarjeta(cifras(numero)) else { return "Revisa el número: no es el de una tarjeta." }
        guard let v = vencimiento(vence) else { return malVence }
        return TarjetaReglas.vigente(mes: v.mes, anio: v.anio, ahora: ahora) ? nil : "Esa tarjeta ya venció."
    }

    /// ¿El número ya tiene todas sus cifras? Entonces se pasa solo al vencimiento.
    static func numeroLleno(_ s: String) -> Bool {
        let n = cifras(s), largo = marca(n) == "American Express" ? 15 : marca(n) == "Diners Club" ? 14 : 16
        return n.count >= largo
    }

    /// El vencimiento con el teclado de números: «7» ya es julio («07»).
    static func venceAlEscribir(_ s: String) -> String {
        if s.count == 1, let d = s.first?.wholeNumberValue, d > 1 { return "0" + String(d) }
        return conBarra(s)
    }

    // MARK: - Los montos (los guarda el Hub: tjaAjustes_)

    /// Hasta cuánto prepara Alma una compra al día sin preguntar y al mes como máximo, en dólares. 0 = nada. Paga Juan.
    struct Montos: Equatable {
        var dia: Double
        var mes: Double
    }
    enum Cual { case dia, mes }
    static let topeMonto: Double = 5000

    static func montos(_ j: [String: Any]?) -> Montos? {
        guard let j, let d = (j["dia"] as? NSNumber)?.doubleValue, let m = (j["mes"] as? NSNumber)?.doubleValue else { return nil }
        return Montos(dia: d, mes: m)
    }

    /// «+» y «−»: al día de 10 en 10, al mes de 50 en 50. El día nunca pasa del mes: al subirlo, el mes lo acompaña.
    static func mover(_ m: Montos, _ cual: Cual, mas: Bool) -> Montos {
        var o = m
        switch cual {
        case .dia:
            o.dia = salto(m.dia, 10, mas)
            if o.dia > o.mes { o.mes = min(topeMonto, (o.dia / 50).rounded(.up) * 50) }
        case .mes:
            o.mes = salto(m.mes, 50, mas)
            if o.dia > o.mes { o.dia = o.mes }
        }
        return o
    }
    private static func salto(_ v: Double, _ paso: Double, _ mas: Bool) -> Double {
        let n = mas ? ((v / paso).rounded(.down) + 1) * paso : ((v / paso).rounded(.up) - 1) * paso
        return min(topeMonto, max(0, n))
    }

    static func dolares(_ v: Double) -> String {
        if v <= 0 { return "Nada" }
        let f = NumberFormatter()
        f.locale = Locale(identifier: "en_US"); f.numberStyle = .decimal
        f.minimumFractionDigits = v == v.rounded() ? 0 : 2; f.maximumFractionDigits = 2
        return "US$" + (f.string(from: NSNumber(value: v)) ?? String(Int(v)))
    }

    /// Qué se le pide al Hub y qué se cree: un guardado a la vez, la respuesta siempre dice lo que el Hub tiene y, si mientras
    /// tanto se movió otra vez, se vuelve a mandar. Así dos respuestas cruzadas nunca dejan la pantalla y el Hub distintos.
    struct Guardado: Equatable {
        private(set) var montos: Montos?
        /// Los últimos que confirmó el Hub.
        private(set) var delHub: Montos?
        private(set) var enCamino = false
        private(set) var fallo = false
        /// Lo que llegó al leerlos. Lo que ya se movió a mano no se pisa.
        mutating func llegaron(_ m: Montos) {
            if montos == nil || montos == delHub { montos = m }
            delHub = m
        }
        mutating func mover(_ cual: Cual, mas: Bool) {
            guard let m = montos else { return }
            montos = TarjetaTelefonoReglas.mover(m, cual, mas: mas)
        }
        /// Lo que hay que mandar ahora; nil si ya va uno en camino o no cambió nada.
        mutating func mandar() -> Montos? {
            guard !enCamino else { return nil }
            fallo = false
            guard let m = montos, m != delHub else { return nil }
            enCamino = true
            return m
        }
        /// La respuesta. true: mientras tanto cambió y hay que mandar otra vez. Si falló, lo elegido se queda a la vista y no se
        /// sabe qué tiene el Hub (pudo guardarlo sin que llegara la respuesta): el siguiente guardado sale siempre.
        mutating func contesto(_ m: Montos?, mandado: Montos) -> Bool {
            enCamino = false
            guard let m else { fallo = true; delHub = nil; return false }
            delHub = m
            if montos == mandado { montos = m }   // el Hub pudo ajustarlo
            return montos != delHub
        }
    }

    /// Qué hace Alma con esos montos, en una frase. Con la tarjeta del teléfono, Alma la llena y Juan toca Pagar.
    static func regla(_ m: Montos, cara: Bool = true) -> String {
        if m.mes <= 0 { return "Alma todavía no la usa: pon hasta cuánto puede preparar al mes." }
        let fin = " Nunca pasa de " + dolares(m.mes) + " al mes. Alma llena la tarjeta con " + (cara ? "tu cara" : "tu huella") + " y tú tocas Pagar. Por ahora, solo compras en dólares."
        if m.dia <= 0 { return "Alma te pregunta antes de preparar cada compra." + fin }
        return "Hasta " + dolares(m.dia) + " al día, Alma prepara las compras que le pidas. Si es más, te pregunta." + fin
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

    // MARK: - La hoja para agregarla

    enum Paso: CaseIterable { case vacia, foto, confirma, mano, codigo, guardada }
    /// Lo que se ve del número: mientras Face ID pregunta (la app está «inactiva» y no se tapa entera), solo puntos.
    static func aLaVista(_ s: String, paso: Paso, preguntando: Bool) -> String {
        paso == .codigo && preguntando ? String(s.map { $0.isNumber ? "•" : $0 }) : s
    }
    /// Con la pantalla grabándose o duplicada se tapa todo paso donde se ve o se escribe la tarjeta, también el del código.
    static func tapaGrabando(_ p: Paso) -> Bool { p == .foto || p == .confirma || p == .mano || p == .codigo }

    // MARK: - Llenarla

    /// La hoja de antes de cada compra (TarjetaLlenarVista.swift): la dirección real de la pestaña y el monto que autorizó el Hub,
    /// a la vista y con un botón. Face ID se cumple solo con mirar el teléfono: el sí es este toque, no la cara.
    struct Hoja: Equatable {
        let titulo = "Llenar tu tarjeta"
        /// La dirección real, en dos: lo que va antes y el sitio que autorizó el Hub, que es lo que se resalta.
        let antes: String
        let sitio: String
        let monto: String
        let nota = "Alma solo la llena. Tú miras el total en la página y tocas Pagar."
        let si = "Llenar"
        let no = "No"
    }
    static func hoja(_ p: TarjetaReglas.Permiso) -> Hoja {
        guard p.host != p.sitio, p.host.hasSuffix("." + p.sitio) else { return Hoja(antes: "", sitio: p.host, monto: monto(p)) }
        return Hoja(antes: String(p.host.dropLast(p.sitio.count)), sitio: p.sitio, monto: monto(p))
    }
    static func monto(_ p: TarjetaReglas.Permiso) -> String {
        let f = NumberFormatter()
        f.locale = Locale(identifier: "en_US"); f.numberStyle = .decimal; f.minimumFractionDigits = 2; f.maximumFractionDigits = 2
        return (p.moneda == "USD" ? "US$" : p.moneda + " ") + (f.string(from: NSNumber(value: p.monto)) ?? String(format: "%.2f", p.monto))
    }
    /// Cómo terminó la hoja.
    enum Toque: CaseIterable { case llenar, no, sinRespuesta, sinPantalla, descansa }
    /// ¿Se lee la tarjeta? nil: sí, y solo con el toque en «Llenar»; con cualquier otra cosa no se lee nada y este es el motivo.
    static func noLee(_ t: Toque) -> String? {
        switch t {
        case .llenar: return nil
        case .no: return "Juan dijo que no: no se llenó nada. No lo pidas otra vez si él no lo pide."
        case .sinRespuesta: return "Juan no tocó «Llenar»: no se llenó nada."
        case .sinPantalla: return "Alma no estaba en la pantalla para preguntarle a Juan: no se llenó nada."
        case .descansa: return "Juan dijo que no hace unos minutos en ese sitio: no se le pregunta otra vez."
        }
    }
    /// Lo que el Hub necesita saber de un «no se leyó»: Juan dijo que no (esa compra no se repite) o nadie contestó.
    static func marca(_ t: Toque) -> [String: Any] {
        switch t {
        case .llenar: return [:]
        case .no: return ["juan_no": true]
        case .sinRespuesta, .sinPantalla, .descansa: return ["no_contesto": true]
        }
    }
    /// Un toque que ya iba en camino cuando la hoja salió (Juan estaba tocando otra cosa) no cuenta, y empieza el respiro otra vez.
    static let respiro: TimeInterval = 1.1

    /// El sí de Juan para UNA lectura: lo crea solo la hoja contestada con «Llenar» (Pregunta.toca), sirve una vez y por unos
    /// segundos. TarjetaTelefono.leer lo gasta: sin él no hay forma de leer la tarjeta.
    final class SiLlenar {
        static let dura: TimeInterval = 5
        private let permiso: TarjetaReglas.Permiso, hasta: Date
        private var gastado = false
        fileprivate init(_ p: TarjetaReglas.Permiso, _ ahora: Date) { permiso = p; hasta = ahora.addingTimeInterval(Self.dura) }
        /// La compra de este sí, la primera vez y a tiempo; después, nil.
        func gastar(ahora: Date = Date()) -> TarjetaReglas.Permiso? {
            guard !gastado else { return nil }
            gastado = true
            return ahora < hasta ? permiso : nil
        }
    }
    /// Una hoja en la pantalla. Solo se abre con una compra ya mirada (TarjetaReglas.Lista) y en un sitio que no descansa.
    struct Pregunta {
        enum Respuesta { case si(SiLlenar), no(Toque) }
        let hoja: Hoja
        private let permiso: TarjetaReglas.Permiso
        private var desde: Date
        init?(_ l: TarjetaReglas.Lista, _ descanso: Descanso, ahora: Date = Date()) {
            guard !descanso.descansa(l.permiso.sitio, ahora: ahora) else { return nil }
            permiso = l.permiso; hoja = TarjetaTelefonoReglas.hoja(l.permiso); desde = ahora
        }
        /// Un dedo tocó la hoja, en cualquier parte: antes de tiempo, el respiro empieza otra vez.
        mutating func dedo(ahora: Date = Date()) { if ahora.timeIntervalSince(desde) < respiro { desde = ahora } }
        /// Un botón, o cómo terminó sola. nil: el toque no cuenta todavía y la hoja sigue.
        mutating func toca(_ t: Toque, ahora: Date = Date()) -> Respuesta? {
            if t == .llenar || t == .no, ahora.timeIntervalSince(desde) < respiro { desde = ahora; return nil }
            return t == .llenar ? .si(SiLlenar(permiso, ahora)) : .no(t)
        }
    }
    /// Después de un «No», la hoja no vuelve a salir para ese sitio (ni lo que cuelga de él) por unos minutos.
    struct Descanso {
        static let dura: TimeInterval = 5 * 60
        private var hasta: [String: Date] = [:]
        mutating func dijoNo(_ sitio: String, ahora: Date = Date()) { hasta = hasta.filter { $0.value > ahora }; hasta[sitio] = ahora.addingTimeInterval(Self.dura) }
        func descansa(_ sitio: String, ahora: Date = Date()) -> Bool {
            hasta.contains { (s, h) in h > ahora && (s == sitio || s.hasSuffix("." + sitio) || sitio.hasSuffix("." + s)) }
        }
    }
    /// Lo que se espera el toque. Con Face ID y las esperas de la página cabe en SesionesReglas.topePaso("tarjeta").
    static let topeHoja: TimeInterval = 25

    /// Lo que dice Face ID, después del toque: el monto y la moneda que autorizó el Hub y la dirección real de la pestaña (nunca con
    /// palabras de la página). «Llenar» y no «Pagar»: el pago lo toca Juan en la página.
    static func motivo(_ p: TarjetaReglas.Permiso) -> String {
        "Llenar tu tarjeta en " + p.host + " para pagar " + p.moneda + " " + String(format: "%.2f", p.monto)
    }
    /// Cómo quedó Face ID si no se leyó: «No llenar» (errSecUserCanceled) es un no de Juan; si se cerró sola o no lo reconoció,
    /// nadie contestó.
    static func toqueFaceID(status: Int32, seCerro: Bool) -> Toque { status == -128 && !seCerro ? .no : .sinRespuesta }
    /// Lo que se espera a Face ID; con la hoja y las esperas de la página cabe en SesionesReglas.topePaso("tarjeta").
    static let topeFaceID: TimeInterval = 25

    /// Cómo está la cara o la huella para Alma.
    enum Estado: Equatable { case lista, noActivada, sinPermiso, bloqueada, noTiene }
    /// El código de LAError (nil: sin error). `tiene`: el aparato trae cara o huella. Bloqueada: demasiados intentos (-8); no
    /// activada: ninguna registrada (-7) o sin código de bloqueo (-5); no disponible (-6) en un aparato que sí la trae: a Alma
    /// se le negó el permiso.
    static func estado(error: Int?, tiene: Bool) -> Estado {
        guard let e = error else { return .lista }
        if e == -8 { return .bloqueada }
        if e == -7 || e == -5 { return .noActivada }
        return tiene ? .sinPermiso : .noTiene
    }
    /// Qué hacer, en una frase. nil: lista.
    static func falta(_ e: Estado, cara: Bool) -> String? {
        let n = cara ? "Face ID" : "Touch ID"
        switch e {
        case .lista: return nil
        case .noActivada: return "Activa " + n + " en Ajustes de este aparato para guardar tu tarjeta: así nadie más la usa."
        case .sinPermiso: return "Alma no tiene permiso para usar " + n + ". Dáselo en Ajustes › Alma y vuelve aquí."
        case .bloqueada: return n + " se bloqueó por varios intentos. Bloquea y desbloquea el aparato con tu código, y vuelve aquí."
        case .noTiene: return "Este aparato no tiene cara ni huella: aquí no se puede guardar una tarjeta."
        }
    }

    static let motivoGuardar = "Guardar tu tarjeta en este aparato"
    static let noGuardoCara = "Todavía no se guardó: falta confirmar que eres tú."
    static let noGuardo = "No se pudo guardar. Revisa que el aparato tenga código de bloqueo y prueba otra vez."
    static let noHay = "No hay una tarjeta en este aparato: esta vez la escribe Juan."
    static let noConfirmo = "Juan no confirmó con su cara o su huella: no se llenó nada."
    static let cambioFaceID = "La cara o la huella registrada cambió y la tarjeta guardada se invalidó: hay que agregarla otra vez en Ajustes › Tú › Tarjeta. Esta vez la escribe Juan."
}
