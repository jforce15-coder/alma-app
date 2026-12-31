import Foundation

/// «Te toca a ti» (Juan, 13-dic-2026): «me debería llegar como notificación cuando alguno de los 4 fantásticos se trabe en
/// alguna pantalla […] en cualquiera de las pantallas en donde yo esté […] como un pip […] y si la persona acepta, hace tap
/// en la pantalla pip y se abre la pantalla para que uno de los 4 fantásticos pueda seguir trabajando».
/// Reglas puras (Pruebas/TeToca): cuándo hay aviso, cuál va primero, qué dice, cuándo vuelve a salir si Juan lo cierra y
/// dónde se acomoda la ventanita. Las usa TeToca.swift (la ventanita flotante, nativa, sobre cualquier pantalla de la app).
enum TeTocaReglas {

    /// Lo que necesita el agente de Juan.
    enum Que: String, CaseIterable {
        case clave, codigo, tarjeta, captcha, acceso, permiso, pago, safari, llave, boton
        /// Pantallas privadas, dar acceso (una pantalla de «permitir» de un sitio) y la espera del Safari: Juan lo hace en
        /// la pestaña y toca «Listo, sigue».
        var conListo: Bool { [.clave, .codigo, .tarjeta, .captcha, .llave, .acceso, .safari, .boton].contains(self) }
        /// Las pantallas privadas (las que puede ver la pestaña o contar el Hub como pausa).
        var privada: Bool { [.clave, .codigo, .tarjeta, .captcha, .llave].contains(self) }
        /// Lo que Juan hace dentro de la página: tocar Los 4 en la isla o en la barra la abre grande de una vez.
        var abreGrande: Bool { privada || self == .acceso }
        /// Lo que ve la página (la pestaña o el Hub): las privadas, el pago y dar acceso (EnfoqueReglas.Motivo).
        var dePagina: Bool { EnfoqueReglas.Motivo(rawValue: rawValue) != nil }
    }

    /// Lo que se sabe de un agente: lo que cuenta el Hub (sesVista_) y lo que ve su pestaña en este aparato.
    struct Agente: Equatable {
        var rol: String
        var nombre: String
        var estado: String = ""
        var espera: String = ""
        var sitio: String = ""
        /// La pantalla privada que sabe el Hub (motivo: clave, codigo, tarjeta, captcha).
        var pausa: String? = nil
        /// Lo que ve la pestaña de este aparato: la pantalla privada (NavegadorReglas.Motivo) o, si no hay, el pago o dar
        /// acceso del modo enfoque (EnfoqueReglas.Visto.deJuan).
        var privadaLocal: String? = nil
        /// Un botón que toca Juan con su dedo : «Eliminar · Ana».
        var boton: String? = nil
        /// Lo que pidió permiso (un borrado), si lo pidió.
        var pide: String? = nil
        /// Duerme esperando el respaldo de Safari hace más de 90 s (Hub sesiones.js, espera_safari).
        var esperaSafari = false
        /// Lo que espera pagar (Hub sesVista_ compra): «Comida · US$ 14 · en sitio.com», y si la Tarjeta de Alma puede
        /// pagarla con el sí de Juan («Aprobar compra», Hub Decisión 071).
        var compra: String? = nil
        var conTarjeta = false
        /// Con la pausa «pago»: la tarjeta del teléfono quedó puesta, o puesta a medias (Hub sesVista_ pausa.puesta y .medias). Un
        /// «pago» de otro paso no trae la marca y no habla de tu tarjeta.
        var puesta = false
        var medias = false
        /// Lo que acompaña a un pedido específico del Hub (pideClaro_): dónde está, cómo es, qué no tocar.
        var explica = ""
    }

    struct Aviso: Equatable {
        var rol: String
        var nombre: String
        var que: Que
        var sitio: String
        var detalle: String = ""
        /// «Aprobar compra»: el sí de Juan la paga con la Tarjeta de Alma (TeToca: botones Sí · No).
        var tarjeta = false
        /// La tarjeta del teléfono ya quedó puesta (Hub Decisión 071): Juan ve el total, toca Pagar y después «Listo, sigue».
        var puesta = false
        /// Quedó a medias: la página no tomó algún dato o no contestó.
        var medias = false
        /// Con «boton»: dónde está, cómo es y qué no tocar (Agente.explica).
        var explica = ""
        /// Con la tarjeta puesta, el pago también se cierra con «Listo, sigue» y se abre grande: lo toca Juan en la página.
        var conListo: Bool { que.conListo || puesta }
        var abreGrande: Bool { que.abreGrande || puesta }
        /// El mismo aviso (para no repetirlo): el agente, qué necesita y dónde.
        var clave: String { rol + "|" + que.rawValue + "|" + sitio + (que == .boton ? "|" + detalle : "") }
        private var donde: String { sitio.isEmpty ? "la página" : sitio }
        /// Lo corto, en la ventanita: «Navegador · Inicia sesión en airbnb.com».
        /// Las frases de lo que ve la página son las del modo enfoque (EnfoqueReglas.frase: las mismas del JS y del Hub).
        var frase: String { nombre + " · " + accion }
        var accion: String {
            switch que {
            case .permiso: return detalle.isEmpty ? "¿Le das permiso?" : "¿Le das permiso? " + detalle
            case .safari: return "Espera el Safari"
            case .pago where puesta && medias: return "Revisa tu tarjeta en " + donde + ": faltó algún dato"
            case .pago where puesta: return "Tu tarjeta ya está puesta: mira el total y toca Pagar en " + donde
            case .boton: return detalle.isEmpty ? "Toca tú el botón en " + donde : detalle
            case .pago where tarjeta: return "Aprobar compra" + (detalle.isEmpty ? "" : ": " + detalle)
            default: return EnfoqueReglas.frase(EnfoqueReglas.Motivo(rawValue: que.rawValue) ?? .clave, sitio: sitio)
            }
        }
        /// Lo que se lee al abrir la instrucción (InstruccionReglas.de(accion, detalle: mas)). Vacío: va entera en `ayuda`.
        var mas: String {
            switch que {
            case .clave, .codigo, .captcha: return "Los agentes no miran. Apenas entres, siguen solos y te llevan a donde hace falta; si no, toca «Listo, sigue»."
            case .tarjeta, .llave: return "Los agentes no miran. Cuando termines, toca «Listo, sigue»."
            case .boton: return (explica.isEmpty ? "Los agentes no lo tocan." : explica) + " Al terminar, toca «Listo, sigue»."
            case .acceso, .permiso, .pago, .safari: return ""
            }
        }
        /// Lo de arriba de la pestaña abierta: qué hacer y cómo seguir.
        var ayuda: String {
            switch que {
            case .clave, .codigo, .tarjeta, .captcha, .llave: return accion + ". Los agentes no miran; cuando termines, toca «Listo, sigue»."
            case .acceso: return accion + ". Los agentes nunca lo aceptan por ti; cuando termines, toca «Listo, sigue»."
            case .permiso: return accion + ". Mira la pestaña y dile sí o no."
            case .pago where puesta: return accion + ". Alma no lo toca; cuando termines, toca «Listo, sigue»."
            case .pago where tarjeta: return accion + ". Si dices sí, se usa la Tarjeta de Alma; si no, no se compra. Con la de tu teléfono, Alma la llena y tú tocas Pagar."
            case .pago: return accion + ". Los agentes nunca pagan: si quieres, págalo tú en la pestaña."
            case .boton: return "Tócalo tú en la página: " + accion + ". Los agentes no lo tocan. Al terminar, toca «Listo, sigue»."
            case .safari: return "Se quedó esperando el Safari. Si hace falta, entra en su pestaña aquí y toca «Listo, sigue»: sigue desde la app."
            }
        }
    }

    /// Estados en los que un agente tiene un encargo abierto (Hub cuatro.js). Libre o terminado no avisa.
    static let activos: Set<String> = ["trabajando", "durmiendo", "trabado"]

    private static func motivo(_ m: String?) -> Que? {
        guard let m, let q = Que(rawValue: m), q.dePagina else { return nil }
        return q
    }

    /// El aviso de un agente, si necesita a Juan. La pantalla privada de su pestaña solo cuenta con un encargo abierto (una
    /// pestaña olvidada en una página de entrar no molesta cuando Los 4 descansan).
    static func aviso(_ a: Agente) -> Aviso? {
        let base = Aviso(rol: a.rol, nombre: a.nombre, que: .clave, sitio: a.sitio)
        if a.estado == "durmiendo", a.espera == "pago" { var x = base; x.que = .pago; x.tarjeta = a.conTarjeta; x.detalle = a.compra ?? ""; return x }
        if let p = a.pide, activos.contains(a.estado) { var x = base; x.que = .permiso; x.detalle = p; return x }
        if let b = a.boton, a.pausa != nil || activos.contains(a.estado) { var x = base; x.que = .boton; x.detalle = b; x.explica = a.explica; return x }
        if let q = motivo(a.pausa) { var x = base; x.que = q; x.puesta = q == .pago && a.puesta; x.medias = x.puesta && a.medias; return x }
        if let q = motivo(a.privadaLocal), activos.contains(a.estado) { var x = base; x.que = q; return x }
        if a.esperaSafari, a.estado == "durmiendo" { var x = base; x.que = .safari; return x }
        return nil
    }

    /// La compra que espera un agente (Hub sesVista_ compra), en una línea, y si la Tarjeta de Alma puede pagarla.
    static func compra(_ c: [String: Any]?) -> (linea: String?, tarjeta: Bool) {
        guard let c else { return (nil, false) }
        let que = (c["que"] as? String) ?? "", sitio = (c["sitio"] as? String) ?? "", moneda = (c["moneda"] as? String) ?? "USD"
        let monto = (c["monto"] as? NSNumber)?.doubleValue ?? 0
        let cifra = monto == monto.rounded() ? String(Int(monto)) : String(format: "%.2f", monto)
        let partes = [que, monto > 0 ? (moneda == "USD" ? "US$" : moneda) + " " + cifra : "", sitio.isEmpty ? "" : "en " + sitio]
        let l = partes.filter { !$0.isEmpty }.joined(separator: " · ")
        return (l.isEmpty ? nil : l, (c["tarjeta"] as? Bool) == true)
    }

    /// Lo más urgente primero: el pago, el permiso, el botón que toca Juan, el captcha, dar acceso, luego entrar, el código y la tarjeta; al final,
    /// el Safari.
    static let orden: [Que] = [.pago, .permiso, .boton, .captcha, .acceso, .llave, .clave, .codigo, .tarjeta, .safari]

    /// El aviso que sale (uno a la vez): el más urgente; con dos iguales, en el orden de Los 4.
    static func primero(_ l: [Agente]) -> Aviso? {
        let avisos = l.compactMap(aviso)
        return avisos.min { (orden.firstIndex(of: $0.que) ?? 99) < (orden.firstIndex(of: $1.que) ?? 99) }
    }

    /// Si Juan la cierra, vuelve a avisar como mucho una vez cada 10 min mientras siga trabado.
    static let repetir: TimeInterval = 600

    /// ¿Se ve la ventanita? No con la pantalla de Los 4 abierta (ahí ya sale «Te toca a ti» en la tarjeta) ni si Juan la
    /// cerró hace menos de 10 min.
    static func mostrar(_ a: Aviso?, cerrado: [String: Date], ahora: Date, panelAbierto: Bool) -> Bool {
        guard let a, !panelAbierto else { return false }
        if let c = cerrado[a.clave], ahora.timeIntervalSince(c) < repetir { return false }
        return true
    }

    /// Lo cerrado se olvida cuando ese aviso ya no está (si vuelve a trabarse después, avisa de nuevo enseguida).
    static func olvidar(_ cerrado: [String: Date], vigente: String?) -> [String: Date] {
        cerrado.filter { $0.key == vigente }
    }

    /// Con la app en segundo plano: una notificación por aviso, otra vez solo pasados 10 min.
    static func notificar(_ a: Aviso, ultima: Date?, ahora: Date) -> Bool {
        guard let u = ultima else { return true }
        return ahora.timeIntervalSince(u) >= repetir
    }

    // MARK: - La ventanita

    /// Tamaño de la ventanita: miniatura arriba y la frase abajo.
    static func tamano(esPad: Bool) -> (ancho: Double, alto: Double) { esPad ? (300, 236) : (220, 184) }

    /// Al soltarla: se pega al borde más cercano (izquierda o derecha) y nunca sale del área segura.
    static func acomodar(x: Double, y: Double, ancho: Double, alto: Double,
                         area: (x0: Double, y0: Double, x1: Double, y1: Double)) -> (x: Double, y: Double) {
        let centro = x + ancho / 2
        let nx = centro < (area.x0 + area.x1) / 2 ? area.x0 : max(area.x0, area.x1 - ancho)
        let ny = min(max(y, area.y0), max(area.y0, area.y1 - alto))
        return (nx, ny)
    }
}
