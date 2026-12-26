import Foundation

/// Lo que ve un cerebro: los textos de la pantalla y lo que ya se hizo. Nunca la foto: si algún día un cerebro de afuera la
/// necesita, eso lo decide Juan y la persona tiene que verlo antes.
struct MandoMirada: Sendable {
    let pantalla: MandoPantalla
    let app: MandoApp?
    let hechas: [MandoAccion]
}

enum MandoDecision: Equatable, Sendable {
    case listo
    case hacer(MandoAccion)
    /// Todavía no aparece: que se mire otra vez.
    case mirarOtraVez(String)
    case noPuedo(String)
}

/// Quien decide los toques. Es nuestro y no sabe de ningún proveedor: hoy piensa el teléfono (MandoCerebroLocal); mañana
/// puede ser Alma por el Hub, sin tocar las manos ni las reglas. Un cerebro propone una acción por pantalla y
/// MandoReglas.revisar tiene la última palabra.
protocol MandoCerebro: Sendable {
    /// Si queda algo por hacer. Se pregunta antes de mirar: con la orden cumplida no hace falta leer la pantalla.
    func falta(_ hechas: [MandoAccion]) -> Bool
    func siguiente(_ m: MandoMirada) async throws -> MandoDecision
}

enum MandoPaso: Equatable, Sendable {
    case abrir(MandoApp)
    case inicio
    case tocar(String)
    case deslizar(MandoDireccion)
    case escribir(String)
    case esperar(Double)
}

enum MandoLectura: Equatable, Sendable {
    case plan([MandoPaso])
    case noEntendi(String)
}

/// Entiende órdenes sencillas en español, sin IA y sin internet: «abre Reloj, toca Alarmas, baja y vuelve al inicio».
/// Si un pedazo no se entiende, no empieza nada.
enum MandoOrdenes {
    private static let abrir: Set = ["abre", "abrir", "abri", "abreme", "abra"]
    private static let tocar: Set = ["toca", "tocar", "toque", "tocale", "presiona", "presionar", "pulsa", "pulsar", "oprime"]
    private static let bajar: Set = ["baja", "bajar", "baje"]
    private static let subir: Set = ["sube", "subir", "suba"]
    private static let deslizar: Set = ["desliza", "deslizar", "deslice"]
    private static let escribir: Set = ["escribe", "escribir", "escriba", "escribi"]
    private static let volver: Set = ["vuelve", "volver", "regresa", "regresar", "ve"]
    private static let esperar: Set = ["espera", "esperar", "espere"]
    private static let verbos = abrir.union(tocar).union(bajar).union(subir).union(deslizar).union(escribir).union(volver).union(esperar)
    private static let uniones: Set = ["y", "e", "luego", "despues", "entonces"]
    private static let cortesia: Set = ["alma", "hola", "oye", "hey", "porfa", "porfavor"]
    static let maximoLetras = 160

    static func leer(_ orden: String) -> MandoLectura {
        let limpia = orden.replacingOccurrences(of: "por favor", with: "", options: .caseInsensitive)
        var palabras = limpia.split(whereSeparator: \.isWhitespace).map(String.init)
        while let p = palabras.first, cortesia.contains(MandoReglas.llano(p)) { palabras.removeFirst() }
        guard !palabras.isEmpty else { return .noEntendi("") }
        // Un paso nuevo empieza en un verbo que va primero, o después de una coma, un punto o una «y», y fuera de comillas.
        var inicios: [Int] = [], entreComillas = false
        for (i, p) in palabras.enumerated() {
            if !entreComillas, verbos.contains(MandoReglas.llano(p)) {
                let antes = i == 0 ? "," : palabras[i - 1]
                if antes.last.map({ ",.;".contains($0) }) == true || uniones.contains(MandoReglas.llano(antes)) { inicios.append(i) }
            }
            for c in p where "\"“”«»".contains(c) { entreComillas = c == "\"" ? !entreComillas : "“«".contains(c) }
        }
        guard inicios.first == 0 else { return .noEntendi(palabras.prefix(6).joined(separator: " ")) }
        var plan: [MandoPaso] = []
        for (n, desde) in inicios.enumerated() {
            let hasta = n + 1 < inicios.count ? inicios[n + 1] : palabras.count
            var trozo = Array(palabras[desde..<hasta])
            while trozo.count > 1, let u = trozo.last, uniones.contains(MandoReglas.llano(u)) || u == "," { trozo.removeLast() }
            guard let pasos = paso(trozo) else { return .noEntendi(trozo.joined(separator: " ")) }
            plan += pasos
        }
        return plan.count <= MandoReglas.maximoAcciones ? .plan(plan) : .noEntendi("tantos pasos juntos")
    }

    private static func paso(_ trozo: [String]) -> [MandoPaso]? {
        let verbo = MandoReglas.llano(trozo[0])
        let resto = trozo.dropFirst().joined(separator: " ").trimmingCharacters(in: CharacterSet(charactersIn: " ,;.\"“”«»"))
        let r = MandoReglas.llano(resto)
        if abrir.contains(verbo) {
            var nombre = r.split(separator: " ").map(String.init)
            while let p = nombre.first, ["la", "el", "las", "los", "app", "aplicacion", "de"].contains(p) { nombre.removeFirst() }
            return MandoApps.buscar(nombre.joined(separator: " ")).map { [.abrir($0)] }
        }
        if tocar.contains(verbo) {
            var que = resto
            for quita in ["el botón ", "el boton ", "donde dice ", "en ", "el ", "la "] where que.lowercased().hasPrefix(quita) {
                que = String(que.dropFirst(quita.count)); break
            }
            return MandoReglas.llano(que).isEmpty ? nil : [.tocar(que.trimmingCharacters(in: CharacterSet(charactersIn: " \"“”«»")))]
        }
        if bajar.contains(verbo) || subir.contains(verbo) {
            guard ["", "un poco", "mas", "un poco mas", "la pantalla", "la lista"].contains(r) else { return nil }
            // «Baja» es ver lo de más abajo: el dedo va hacia arriba.
            return [.deslizar(bajar.contains(verbo) ? .arriba : .abajo)]
        }
        if deslizar.contains(verbo) {
            let hacia: [(String, MandoDireccion)] = [("arriba", .arriba), ("abajo", .abajo), ("izquierda", .izquierda), ("derecha", .derecha)]
            let vistas = hacia.filter { MandoReglas.dice(r, $0.0) }
            return vistas.count == 1 && r.split(separator: " ").count <= 3 ? [.deslizar(vistas[0].1)] : nil
        }
        if escribir.contains(verbo) {
            guard resto.count <= maximoLetras, MandoReglas.seEscribe(resto) else { return nil }
            var pasos: [MandoPaso] = [], queda = Substring(resto)
            while !queda.isEmpty { pasos.append(.escribir(String(queda.prefix(32)))); queda = queda.dropFirst(32) }
            return pasos
        }
        if volver.contains(verbo) {
            return ["al inicio", "a inicio", "a la pantalla de inicio", "a la pantalla principal"].contains(r) ? [.inicio] : nil
        }
        if esperar.contains(verbo) {
            if ["", "un poco", "un momento", "un segundo"].contains(r) { return [.esperar(2)] }
            let partes = r.split(separator: " ")
            guard partes.count == 2, partes[1].hasPrefix("segundo"), let s = Double(partes[0]), (1...10).contains(s) else { return nil }
            return [.esperar(s)]
        }
        return nil
    }
}

/// El primer cerebro: sigue el plan leído y encuentra lo que hay que tocar por su texto. No manda nada fuera del teléfono.
struct MandoCerebroLocal: MandoCerebro {
    let plan: [MandoPaso]

    func falta(_ hechas: [MandoAccion]) -> Bool { hechas.count < plan.count }

    func siguiente(_ m: MandoMirada) async throws -> MandoDecision { decidir(m) }

    func decidir(_ m: MandoMirada) -> MandoDecision {
        guard falta(m.hechas) else { return .listo }
        switch plan[m.hechas.count] {
        case .abrir(let app): return .hacer(.abrir(app))
        case .inicio: return .hacer(.inicio)
        case .deslizar(let d): return .hacer(.deslizar(d))
        case .escribir(let t): return .hacer(.escribir(t))
        case .esperar(let s): return .hacer(.esperar(s))
        case .tocar(let que): return Self.buscar(que, m.pantalla)
        }
    }

    static func buscar(_ que: String, _ p: MandoPantalla) -> MandoDecision {
        let q = MandoReglas.llano(que)
        let visibles = p.textos.filter { $0.medioY > MandoReglas.franja.lowerBound }
        var hallados = visibles.filter { MandoReglas.llano($0.texto) == q }
        if hallados.isEmpty { hallados = visibles.filter { MandoReglas.dice(MandoReglas.llano($0.texto), q) } }
        // El título de arriba y la pestaña de abajo suelen decir lo mismo: se toca la pestaña.
        if hallados.count > 1 {
            let pestanas = hallados.filter { $0.medioY > 0.88 }
            guard pestanas.count == 1 else { return .noPuedo("Veo «\(que)» \(hallados.count) veces y no sé cuál tocar.") }
            hallados = pestanas
        }
        guard let t = hallados.first else { return .mirarOtraVez("No veo «\(que)» en la pantalla.") }
        return .hacer(.tocar(x: min(0.98, max(0.02, t.medioX)), y: min(MandoReglas.franja.upperBound, t.medioY)))
    }
}
