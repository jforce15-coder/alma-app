import Foundation

/// Los Pasos del pedido (Juan, 24-dic-2026): a la derecha del navegador, mientras Los 4 trabajan en esa pestaña, los pasos que
/// ya dieron, el de ahora, lo que falta y el destino. Eligió mirando el banco: «primero se pone C, luego de un tiempo pasa a B y
/// si el usuario quiere, puede regresar al estilo C nuevamente o quedarse en B».
///   · C (fotos): la página de cada paso, en chiquito, con su nombre. B (carril): un botón por paso.
///   · Solo lo que se sabe: un paso hecho es uno que contestó bien; el de ahora y lo que falta los dice el agente (Hub:
///     `paso`, `faltan` y las partes del plan); cómo terminó lo dice el Hub (`cerrados`). Nunca un porcentaje.
///   · «Volver aquí» detiene a Los 4 y abre esa página pidiéndola de nuevo, nunca un formulario enviado ni una dirección que
///     hace algo. No da permisos ni cuenta como el «Listo» de Juan (PrestamoReglas).
/// Lógica pura: Pruebas/PasosPedido.
enum PasosPedidoReglas {
    // MARK: - El pedido

    enum Fase: Equatable { case trabaja, toca(String), falla(String), llego, termino(String) }
    enum Estado: Equatable { case hecho, ahora, toca, falla, falta }

    struct Paso: Equatable {
        var nombre: String
        var hecho = false
        /// La página donde quedó.
        var url: String?
        /// A esa página se llegó con un formulario enviado.
        var envio = false
        /// Tocó o escribió algo, o lo hizo Juan: volver no lo deshace.
        var cambio = false
    }

    struct Linea: Equatable {
        let pedido: String
        /// El sitio del préstamo: «Volver aquí» no sale de él.
        let sitio: String
        let destino: String
        private(set) var pasos: [Paso] = []
        private(set) var faltan: [String] = []
        private(set) var fase = Fase.trabaja
        /// Lo que hacen sin cambiar de página (leer, esperar) o mientras piensan el paso que sigue.
        private(set) var mira = PasosPedidoReglas.leyendo
        private var visto = false

        init(pedido: String, sitio: String, destino: String) {
            self.pedido = pedido; self.sitio = sitio; self.destino = PasosPedidoReglas.corto(destino, 80)
        }

        var viva: Bool { switch fase { case .trabaja, .toca: return true; default: return false } }
        /// Hay un paso a medias.
        var enPaso: Bool { pasos.last.map { !$0.hecho } ?? false }

        /// Los 4 empiezan un paso. Uno que no salió no se cuenta como dado: lo reemplaza el que sigue.
        mutating func corre(dice: String, accion: String) {
            guard viva else { return }
            fase = .trabaja
            let n = PasosPedidoReglas.nombre(dice: dice, accion: accion)
            if PasosPedidoReglas.soloMira.contains(accion) {
                if enPaso { pasos.removeLast() }
                mira = n; return
            }
            if pasos.last?.nombre == n { pasos[pasos.count - 1].hecho = false }
            else {
                if enPaso { pasos.removeLast() }
                pasos.append(Paso(nombre: n))
            }
            if ["tocar", "escribir"].contains(accion) { pasos[pasos.count - 1].cambio = true }
            faltan.removeAll { PasosPedidoReglas.igual($0, n) }
        }
        /// El paso contestó. `url`: la página donde quedó, si es de la pestaña prestada.
        mutating func corrio(ok: Bool, url: String?, envio: Bool) {
            guard fase == .trabaja, enPaso, ok else { return }
            let i = pasos.count - 1
            pasos[i].hecho = true; pasos[i].url = url; pasos[i].envio = envio
            mira = PasosPedidoReglas.pensando
        }
        /// Le toca a Juan: cuál botón, o vacío si es una pantalla privada.
        mutating func leToca(_ que: String) {
            guard viva else { return }
            if que.isEmpty, enPaso { pasos.removeLast() }   // no se sabe si ese paso alcanzó a salir: lo que sigue es de Juan
            if !enPaso { pasos.append(Paso(nombre: que.isEmpty ? PasosPedidoReglas.tuParte : que)) }
            fase = .toca(que)
        }
        /// Juan dijo «Listo»: ese paso lo hizo él.
        mutating func dijoListo() {
            guard case .toca = fase else { return }
            fase = .trabaja; mira = PasosPedidoReglas.pensando
            if enPaso { pasos[pasos.count - 1].hecho = true; pasos[pasos.count - 1].cambio = true }
        }

        /// Lo que cuenta el Hub en cada latido: lo que falta y si el pedido ya cerró. Un Hub de antes no dice cómo cerró:
        /// entonces solo se dice que terminaron, no que se llegó.
        mutating func pon(_ v: [String: Any]) {
            guard viva else { return }
            let m = v["mapa"] as? [String: Any], mio = (m?["pedido"] as? String) == pedido
            if mio { visto = true }
            if let c = v["cerrados"] as? [[String: Any]] {
                if let e = c.first(where: { ($0["id"] as? String) == pedido })?["estado"] as? String { cierra(e); return }
            } else if visto, !mio { cierra(""); return }
            guard mio, let m else { return }
            let nav = ((v["agentes"] as? [[String: Any]]) ?? []).first { ($0["rol"] as? String) == "navegador" }
            let suyos = (nav?["faltan"] as? [String]) ?? []
            let partes = ((m["partes"] as? [[String: Any]]) ?? []).filter { ($0["estado"] as? String) == "libre" }.compactMap { $0["que"] as? String }
            var l: [String] = []
            for x in suyos + partes {
                let t = PasosPedidoReglas.corto(x, 60)
                if t.isEmpty || Los4AyudaReglas.pareceSecreto(x) || l.count >= PasosPedidoReglas.faltanTope || l.contains(where: { PasosPedidoReglas.igual($0, t) }) { continue }
                if enPaso, PasosPedidoReglas.igual(pasos[pasos.count - 1].nombre, t) { continue }
                l.append(t)
            }
            if l != faltan { faltan = l }
        }
        mutating func cierra(_ estado: String) {
            guard viva else { return }
            switch estado {
            case "hecho": fase = .llego
            case "trabado": fase = .falla("Los 4 no pudieron seguir.")
            case "tope": fase = .falla("Llegaron al tope de gasto.")
            case "cancelado": fase = .termino("Cancelaste el pedido.")
            case "pendiente": fase = .termino("Los 4 pararon. Quedó pendiente.")
            default: fase = .termino("Los 4 terminaron este pedido.")
            }
            if case .falla = fase { if !enPaso { pasos.append(Paso(nombre: PasosPedidoReglas.siguiente)) } }
            else if enPaso { pasos.removeLast() }
            if fase == .llego { faltan = [] }
        }

        /// Lo que se pinta, en orden y sin el destino.
        var nodos: [(nombre: String, estado: Estado)] {
            var l = pasos.map { p -> (nombre: String, estado: Estado) in
                if p.hecho { return (p.nombre, .hecho) }
                switch fase { case .toca: return (p.nombre, .toca); case .falla: return (p.nombre, .falla); default: return (p.nombre, .ahora) }
            }
            if fase == .trabaja, !enPaso { l.append((mira, .ahora)) }
            return l + faltan.map { ($0, .falta) }
        }
        /// Cuál es el de ahora (en los nodos); al llegar, el destino.
        var actual: Int { fase == .llego ? nodos.count : max(0, (nodos.firstIndex { $0.estado != .hecho } ?? nodos.count) ) }
    }

    static let soloMira: Set<String> = ["leer", "enlaces", "esperar", "bajar"]
    static let faltanTope = 6
    static let leyendo = "Leer tu pedido", pensando = "Ver qué sigue", tuParte = "Tu parte", siguiente = "El paso que seguía"

    /// Cómo se llama un paso: lo que dijo el agente; sin eso (o con algo que parece un secreto), la acción.
    static func nombre(dice: String, accion: String) -> String {
        let t = corto(dice, 90)
        if t.count >= 3, !Los4AyudaReglas.pareceSecreto(dice) { return t }
        return ["abrir": "Abrir la página", "atras": "Regresar", "tocar": "Tocar un botón", "escribir": "Escribir"][accion] ?? "Mirar la página"
    }
    static func corto(_ t: String, _ n: Int) -> String {
        var s = t.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        while s.hasSuffix(".") { s.removeLast() }
        return s.count > n ? String(s.prefix(n - 1)).trimmingCharacters(in: .whitespaces) + "…" : s
    }
    private static func igual(_ a: String, _ b: String) -> Bool { Los4ToqueReglas.sinAcentos(a) == Los4ToqueReglas.sinAcentos(b) }

    // MARK: - Volver

    enum Vuelta: Equatable { case si(String), no(String) }
    /// ¿Se puede volver a ese paso? Solo a una página que se abre pidiéndola (GET), del mismo sitio y que no hace nada al abrirla.
    static func volver(_ l: Linea, _ i: Int) -> Vuelta {
        guard l.pasos.indices.contains(i), l.pasos[i].hecho else { return .no("") }
        if case .toca = l.fase { return .no("Primero termina tu parte y toca «Listo»: si vuelves ahora, se pierde.") }
        let p = l.pasos[i]
        if p.envio { return .no("A esta página se llegó enviando un formulario: no se repite.") }
        guard let u = p.url else { return .no("No tengo la página de este paso.") }
        guard PrestamoReglas.enSitio(u, l.sitio) else { return .no("Esa página es de otro sitio.") }
        if DelicadoReglas.enRuta(u) != nil { return .no("Abrir esa página hace algo con tu cuenta: no se repite.") }
        return .si(u)
    }
    /// Un formulario enviado por GET deja sus datos en la dirección: abrirla lo envía otra vez. Va aparte de DormirReglas.Envio, que
    /// solo cuenta los que no se pueden volver a pedir. Una página que entra sin saberse de dónde, cuenta como enviada.
    struct Formulario: Equatable {
        private(set) var pagina = false
        private var pendiente: Bool?
        /// La página de ahora, o la que ya viene.
        var enviado: Bool { pagina || pendiente == true }
        /// Recargar deja la marca como estaba.
        mutating func sale(enviado: Bool, recarga: Bool = false, desde: URL?, hacia: URL) {
            let sin = { (u: URL) in u.absoluteString.components(separatedBy: "#")[0] }
            if !enviado, hacia.fragment != nil, let d = desde, sin(d) == sin(hacia) { return }   // un ancla no trae página nueva
            pendiente = enviado || (recarga && pagina)
        }
        mutating func entra() { pagina = pendiente ?? true; pendiente = nil }
        mutating func descarta() { pendiente = nil }
    }
    /// ¿Se puede pedir otra vez desde esta página? nil, sí; si no, qué hacer.
    static func noReintenta(url: URL?, sitio: String) -> String? {
        PrestamoReglas.enSitio(url, sitio) ? nil : "Esta página ya no es de " + sitio + ". Vuelve ahí y toca «Reintentar»."
    }
    static let noDeshace = "Volver no deshace lo que ya se envió, guardó, pagó o borró."
    /// ¿Ya cambió algo desde ese paso?
    static func avisa(_ l: Linea, _ i: Int) -> Bool { l.pasos.indices.contains(i) && l.pasos[i...].contains { $0.cambio || $0.envio } }

    // MARK: - Las fotos

    /// ¿Se toma la foto de la página de este paso? Nunca de una con contraseña, código, tarjeta, captcha, pago o acceso (también
    /// después del «Listo» de Juan), ni de un banco o una cuenta con dinero, ni de una pestaña privada, ni a medio cargar. Sin
    /// foto, un dibujo.
    static func foto(url: String, titulo: String, delicada: Bool, guardaSesion: Bool, cargando: Bool) -> Bool {
        !delicada && guardaSesion && !cargando && url.hasPrefix("https://") && DelicadoReglas.enRuta(url) == nil && !deDinero(url: url, titulo: titulo)
    }
    private static let dinero: Set<String> = [
        "banco", "bancos", "banca", "bancaria", "bancario", "bancarias", "bancarios", "bank", "banks", "banking", "saldo", "saldos", "balance", "balances",
        "pago", "pagos", "payment", "payments", "payout", "payouts", "cobro", "cobros", "billing", "facturacion", "factura", "facturas", "invoice", "invoices",
        "ganancias", "ingresos", "earnings", "income", "nomina", "nominas", "payroll", "salary", "salario", "transaccion", "transacciones", "transaction",
        "transactions", "transferencia", "transferencias", "transfer", "transfers", "movimientos", "statement", "statements", "wallet", "cartera", "billetera",
        "tarjeta", "tarjetas", "iban", "inversion", "inversiones", "investments", "prestamo", "prestamos", "loan", "loans", "credito", "creditos", "credit",
        "hipoteca", "mortgage", "finanzas", "finance", "finances", "impuestos", "taxes"]
    /// Un banco (BloqueoReglas.bancos) o una página que por su dirección o su título habla de dinero. En la duda, sí: solo cuesta un dibujo.
    static func deDinero(url: String, titulo: String) -> Bool {
        guard let u = URL(string: url), let h = u.host?.lowercased() else { return true }
        if BloqueoReglas.bancos.contains(where: { BloqueoReglas.dentro(h, $0) }) { return true }
        if h.split(separator: ".").contains(where: { l in ["bank", "banco", "banca"].contains { l.hasPrefix($0) || l.hasSuffix($0) } }) { return true }
        let junto = (h + " " + u.path + " " + (u.query ?? "") + " " + (u.fragment ?? "") + " " + titulo)
            .replacingOccurrences(of: "([a-z])([A-Z])", with: "$1 $2", options: .regularExpression)
        let palabras = Los4ToqueReglas.sinAcentos(junto).split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map(String.init)
        return palabras.contains { dinero.contains($0) } || (" " + palabras.joined(separator: " ") + " ").contains(" estado de cuenta ")
    }
    /// Terminado el pedido, las fotos no esperan a que Juan quite la línea (con una falla se queda).
    static let fotosTrasFin: TimeInterval = 180
    static func olvidaFotos(terminoHace s: TimeInterval) -> Bool { s >= fotosTrasFin || s < 0 }
    static let fotosTope = 12, fotoAncho = 120.0, fotoAlto = 0.56

    // MARK: - C y B, y cuándo se va

    enum Estilo: Equatable { case fotos, carril }
    struct Reloj: Equatable {
        static let aCarril = 8.0, seVa = 30.0
        private(set) var estilo = Estilo.fotos
        /// Juan volvió a C: el reloj ya no se la quita.
        private(set) var elegida = false
        private var quieta = 0.0
        private(set) var llego = 0.0
        var quedan: Int { max(0, Int((Reloj.seVa - llego).rounded(.up))) }

        /// Juan tocó la línea: los 8 s empiezan otra vez.
        mutating func toco() { quieta = 0 }
        mutating func cambia() {
            estilo = estilo == .fotos ? .carril : .fotos
            elegida = estilo == .fotos; quieta = 0
        }
        /// Pasaron `s` segundos. `abierto`: hay un paso abierto; `volvio`: Juan está en una página de antes. true: ya se va.
        mutating func pasa(_ s: Double, fase: Fase, abierto: Bool, volvio: Bool) -> Bool {
            guard s > 0 else { return false }
            var espera = abierto, seAcabo = false
            switch fase {
            case .toca, .falla: espera = true
            case .llego, .termino: seAcabo = true
            case .trabaja: break
            }
            if espera { quieta = 0 }
            else if estilo == .fotos, !elegida { quieta += s; if quieta >= Reloj.aCarril { estilo = .carril; quieta = 0 } }
            if seAcabo, !abierto, !volvio { llego += s }
            return llego >= Reloj.seVa
        }
    }

    // MARK: - Las medidas

    enum Medida {
        static let tocar = 44.0, carril = 46.0, fotos = 98.0, fotosPad = 150.0
        static let punto = 28.0, puntoFoto = 22.0, foto = 44.0, fotoPad = 66.0, padDesde = 700.0
    }
    static func ancho(_ e: Estilo, pantalla: Double, alto: Double) -> Double {
        e == .carril ? Medida.carril : pantalla >= Medida.padDesde && alto >= 500 ? Medida.fotosPad : Medida.fotos
    }
    /// La página mide siempre lo que le deja B: con C se ve un poco más chica y entera. Así pasar de una a otra no vuelve a
    /// acomodar el texto ni mueve por dónde iba.
    static func pagina(ancho: Double, alto: Double, linea: Double) -> (ancho: Double, alto: Double, escala: Double) {
        guard linea > 0, ancho > linea, ancho > Medida.carril else { return (ancho, alto, 1) }
        let w = ancho - Medida.carril, s = min(1, (ancho - linea) / w)
        return (w, alto / s, s)
    }
    /// En B, con más de 5 pasos, cuántos de los hechos se juntan en «+3».
    static func juntos(_ l: Linea) -> Int { l.nodos.count > 5 ? max(0, min(l.actual, l.nodos.count - 1) - 2) : 0 }

    // MARK: - Lo que se dice

    static func voz(_ l: Linea, _ i: Int, aqui: Bool) -> String {
        let n = l.nodos
        guard n.indices.contains(i) else { return "Destino: " + l.destino + (l.fase == .llego ? ", hecho" : "") }
        let e: [Estado: String] = [.hecho: "hecho", .ahora: "en esto están", .toca: "te toca a ti", .falla: "falló", .falta: "falta"]
        return "Paso \(i + 1) de \(n.count): " + n[i].nombre + ", " + (aqui ? "aquí estás" : e[n[i].estado] ?? "")
    }
    /// Lo que se lee al abrir un paso.
    static func detalle(_ l: Linea, _ i: Int, aqui: Bool) -> String {
        let n = l.nodos
        guard n.indices.contains(i) else {
            switch l.fase {
            case .llego: return "Los 4 dieron el pedido por hecho."
            case .falla(let p), .termino(let p): return p
            default: return "Aquí termina el pedido."
            }
        }
        switch n[i].estado {
        case .hecho:
            if aqui { return "Aquí estás." }
            switch volver(l, i) {
            case .no(let p): return p
            case .si: return avisa(l, i) ? noDeshace : "Los 4 esperan ahí hasta que toques «Seguir»."
            }
        case .ahora: return "En esto están ahora."
        case .toca: if case .toca(let q) = l.fase, !q.isEmpty { return "Toca «" + q + "» en la página y después «Listo»." }; return "Hazlo en la página y toca «Listo»."
        case .falla: if case .falla(let p) = l.fase { return p }; return ""
        case .falta: return "Todavía no empieza."
        }
    }
}
