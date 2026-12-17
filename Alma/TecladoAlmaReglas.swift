import Foundation

/// El Teclado de Alma (Juan, 17-dic-2026, camino A; Hub specs/2026-12-17-alma-teclado, ticket T1): una extensión de teclado
/// (TecladoAlma) que en cualquier app del iPad muestra la Barrita de Alma. Con un toque a «Mejora», lee lo seleccionado o lo
/// escrito antes del cursor, lo manda al Hub (tecladoAlma, apps-script/teclado.js) y lo cambia por la versión mejorada en el
/// tono de Juan; «Deshacer» lo devuelve. Nada sale del teclado sin un toque a un botón y el texto no se guarda en ningún lado.
/// El teclado nunca tiene la sesión del Hub: usa la Ficha del teclado (solo sirve para mejorar textos) que la app pide al
/// Hub (TecladoFicha.swift) y deja en el llavero compartido (TecladoLlavero.swift).
/// Lógica pura, sin iOS: se prueba sola en Pruebas/TecladoAlma (testflight.yml, «Probar el Teclado de Alma»).
enum TecladoAlmaReglas {
    /// Letras como mucho por pedido (el Hub corta en lo mismo: TECLADO_LETRAS_ de teclado.js).
    static let tope = 4000
    /// Segundos que se espera al Hub antes de decir que no se pudo.
    static let espera: TimeInterval = 20
    /// El llavero compartido entre la app y el teclado (keychain-access-groups de los dos, project.yml). El equipo va escrito:
    /// el robot firma los permisos tal cual (testflight.yml).
    static let grupoLlavero = "P873UDT96V.com.spacioam.alma.compartido"
    static let servicioLlavero = "com.spacioam.alma.teclado"
    /// La app renueva la ficha cuando le quedan menos de estos días (vence a los 30; TECLADO_FICHA_DIAS_ del Hub).
    static let renovarAntesDias: Double = 7

    // MARK: - Alto de la barrita y de las letras

    static let altoBarrita: Double = 52
    static let altoFila: Double = 50
    static let filas = 4
    /// Barrita sola (con el teclado físico, si Juan esconde las letras) o barrita encima de las letras.
    static func alto(letras: Bool) -> Double { letras ? altoBarrita + Double(filas) * altoFila : altoBarrita }
    /// Las letras se ven sin teclado físico; con él, se esconden. Lo que Juan eligió con el botón de las letras manda.
    static func mostrarLetras(fisico: Bool, eleccion: Bool?) -> Bool { eleccion ?? !fisico }

    // MARK: - Qué se manda

    enum Comando: String { case mejora }

    /// Lo que la barrita hace al tocar Mejora.
    enum Plan: Equatable {
        /// Lo seleccionado: la respuesta lo reemplaza con insertText.
        case seleccion(String)
        /// Lo escrito antes del cursor (lo que el sistema da): se borra hacia atrás y se escribe lo nuevo.
        case antes(String)
        /// Hay texto después del cursor: primero se lleva el cursor al final (tantos caracteres) y se vuelve a planear.
        case alFinal(Int)
        /// No se manda nada; el aviso para la barrita.
        case nada(String)
    }

    static let avisoVacio = "Escribe algo y toca Mejora."
    static let avisoLargo = "Es mucho texto: selecciona un pedazo más corto."

    /// yaMovi: ya se intentó llevar el cursor al final; si todavía queda texto después, se mejora solo lo de antes.
    static func plan(antes: String?, despues: String?, seleccion: String?, yaMovi: Bool) -> Plan {
        let sel = seleccion ?? ""
        if !vacio(sel) { return sel.count > tope ? .nada(avisoLargo) : .seleccion(sel) }
        let d = despues ?? ""
        if !yaMovi && !vacio(d) { return .alFinal(d.count) }
        let a = antes ?? ""
        if vacio(a) { return .nada(avisoVacio) }
        return a.count > tope ? .nada(avisoLargo) : .antes(a)
    }

    static func textoDe(_ p: Plan) -> String? {
        switch p {
        case .seleccion(let s), .antes(let s): return s
        case .alFinal, .nada: return nil
        }
    }

    /// La respuesta tardó: ¿sigue igual lo que se mandó? Si Juan escribió o movió el cursor mientras, no se toca nada.
    static func sigueIgual(_ p: Plan, antesAhora: String?, seleccionAhora: String?) -> Bool {
        switch p {
        case .seleccion(let s): return (seleccionAhora ?? "") == s
        case .antes(let a): return (antesAhora ?? "") == a && vacio(seleccionAhora ?? "")
        case .alFinal, .nada: return false
        }
    }

    /// Lo único que sale del teclado, y solo después de un toque: el comando, el texto, la ficha y cómo se veía la barrita
    /// (si había teclado físico, si es un iPad y su alto; para medir si sale con el Magic Keyboard). nil = no se manda.
    static func pedido(ficha: String?, comando: Comando, texto: String, fisico: Bool?, ipad: Bool, alto: Int) -> [String: Any]? {
        guard let ficha, fichaValida(ficha), !vacio(texto), texto.count <= tope else { return nil }
        var b: [String: Any] = ["tecladoAlma": 1, "ficha": ficha, "comando": comando.rawValue, "texto": texto, "ipad": ipad, "alto": max(0, alto)]
        if let fisico { b["fisico"] = fisico }
        return b
    }

    /// La ficha que da el Hub: tk_ y 48 letras hexadecimales.
    static func fichaValida(_ f: String?) -> Bool {
        guard let f else { return false }
        return f.range(of: "^tk_[a-f0-9]{48}$", options: .regularExpression) != nil
    }

    /// El teclado solo habla con el Hub (el /exec de Apps Script, el mismo de la app).
    static func urlValida(_ s: String?) -> URL? {
        guard let s, let u = URL(string: s), u.scheme == "https", u.host == "script.google.com" else { return nil }
        return u
    }

    /// ¿Toca pedir otra ficha? Sin ficha, o si vence en menos de renovarAntesDias. vence y ahora en segundos.
    static func renovarFicha(tiene: Bool, vence: Double?, ahora: Double) -> Bool {
        guard tiene, let vence else { return true }
        return vence - ahora < renovarAntesDias * 86_400
    }

    // MARK: - Lo que vuelve y cómo se cambia el texto

    enum Respuesta: Equatable { case texto(String), aviso(String) }
    static let avisoRed = "No pude hablar con Alma. Revisa el internet y toca Mejora otra vez."

    static func respuesta(_ j: [String: Any]?) -> Respuesta {
        guard let j else { return .aviso(avisoRed) }
        if (j["ok"] as? Bool) == true, let t = j["texto"] as? String, !vacio(t) { return .texto(t) }
        if let e = j["error"] as? String, !vacio(e) { return .aviso(String(e.prefix(140))) }
        return .aviso(avisoRed)
    }

    /// El texto nuevo con los mismos espacios y saltos de línea del principio y del final que tenía lo mandado
    /// (el modelo los quita y el texto quedaría pegado al párrafo de antes).
    static func armar(original: String, mejorado: String) -> String {
        let inicio = String(original.prefix(while: { $0.isWhitespace }))
        if inicio.count == original.count { return original }
        let fin = String(original.reversed().prefix(while: { $0.isWhitespace }).reversed())
        return inicio + mejorado.trimmingCharacters(in: .whitespacesAndNewlines) + fin
    }

    /// Cómo pasar de un texto a otro con el cursor al final: cuántos caracteres borrar hacia atrás y qué escribir.
    /// Lo que empieza igual no se toca (menos borrar y escribir).
    struct Edicion: Equatable { let borrar: Int; let poner: String }
    static func edicion(de viejo: String, a nuevo: String) -> Edicion {
        let a = Array(viejo), b = Array(nuevo)
        var i = 0
        while i < a.count && i < b.count && a[i] == b[i] { i += 1 }
        return Edicion(borrar: a.count - i, poner: String(b[i...]))
    }

    /// Lo que hizo Alma, solo en memoria mientras la barrita está abierta (para Deshacer).
    struct Cambio: Equatable { let antes: String; let despues: String }
    /// Se puede deshacer si lo que está justo antes del cursor es lo que puso Alma.
    static func puedeDeshacer(_ c: Cambio?, antesAhora: String?) -> Bool {
        guard let c, !c.despues.isEmpty else { return false }
        return (antesAhora ?? "").hasSuffix(c.despues)
    }

    // MARK: - Dónde corre y qué dice la barrita

    /// En un campo de clave, de código de un solo uso o de tarjeta, la barrita no lee nada (el sistema ya quita los teclados
    /// de terceros en las contraseñas; esta es la segunda puerta).
    static func campoPermitido(seguro: Bool, sensible: Bool) -> Bool { !seguro && !sensible }

    static let avisoAcceso = "Para Mejora: Ajustes › General › Teclado › Teclados › Alma › Permitir acceso total."
    static let avisoSinFicha = "Abre Alma una vez con tu sesión para activar Mejora."
    static let avisoCampo = "Aquí no: es un campo de clave o código."
    static let avisoListo = "Listo. ¿No te gusta? Toca Deshacer."
    static let avisoIgual = "Ya estaba bien."
    static let avisoCambio = "El texto cambió mientras pensaba: toca Mejora otra vez."
    static let avisoPensando = "Mejorando…"
    static let avisoDeshecho = "Lo dejé como estaba."
    static let avisoInicio = "Escribe y toca Mejora."

    /// Lo que dice la barrita al abrir y si Mejora se puede tocar.
    static func estado(acceso: Bool, ficha: Bool, permitido: Bool) -> (texto: String, mejora: Bool) {
        if !permitido { return (avisoCampo, false) }
        if !acceso { return (avisoAcceso, false) }
        if !ficha { return (avisoSinFicha, false) }
        return (avisoInicio, true)
    }

    // MARK: - La medida (¿sale la barrita con el Magic Keyboard?)

    /// Solo números y la hora, nunca texto. El teclado la anota en el llavero compartido sin mandar nada; la app la lleva al
    /// Hub al abrirse (TecladoFicha.swift → tecladoFicha { medida }) y el robot la lee con teclado_medida.
    struct Medida: Codable, Equatable {
        var veces = 0, conFisico = 0, sinFisico = 0, mejoras = 0, alto = 0
        var ultima: Double = 0
        var enviadas = 0
    }
    static func anotar(_ m: Medida, fisico: Bool, alto: Int, ahora: Double) -> Medida {
        var r = m
        r.veces += 1
        if fisico { r.conFisico += 1 } else { r.sinFisico += 1 }
        r.alto = max(0, alto)
        r.ultima = ahora
        return r
    }
    static func anotarMejora(_ m: Medida) -> Medida { var r = m; r.mejoras += 1; return r }
    static func hayQueEnviar(_ m: Medida) -> Bool { m.veces > m.enviadas }

    // MARK: - Las letras (sin teclado físico; Apple pide que un teclado escriba, regla 4.4.1)

    static let filasLetras: [[String]] = [
        ["q", "w", "e", "r", "t", "y", "u", "i", "o", "p"],
        ["a", "s", "d", "f", "g", "h", "j", "k", "l", "ñ"],
        ["z", "x", "c", "v", "b", "n", "m"]
    ]
    static let filasNumeros: [[String]] = [
        ["1", "2", "3", "4", "5", "6", "7", "8", "9", "0"],
        ["-", "/", ":", ";", "(", ")", "$", "@", "¿", "?"],
        ["á", "é", "í", "ó", "ú", "¡", "!"]
    ]
    /// La tecla que se escribe: mayúscula si Shift está puesto.
    static func tecla(_ t: String, mayus: Bool) -> String { mayus ? t.uppercased() : t }

    private static func vacio(_ s: String) -> Bool { s.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
}
