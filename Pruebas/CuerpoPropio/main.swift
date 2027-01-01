import Foundation

// La figura propia: el archivo «.almafigura» se lee solo si está completo y sano. Todo aquí es de mentira (una caja de pie): el
// cuerpo de una persona nunca entra al repo.
typealias R = CuerpoPropioReglas
var fallas = 0
func di(_ bien: Bool, _ que: String) { if !bien { fallas += 1; print("✗ \(que)") } }

/// La huella de la prueba: basta con que cambie si cambian los datos.
func huella(_ d: Data) -> String { String(d.reduce(UInt64(1469598103934665603)) { ($0 ^ UInt64($1)) &* 1099511628211 }, radix: 16) }
func bytes<T>(_ v: [T]) -> Data { v.withUnsafeBytes { Data($0) } }
func jpg(_ a: Int, _ h: Int) -> Data { Data([0xFF, 0xD8, 0xFF, 0xE0, 0, 4, 0, 0, 0xFF, 0xC0, 0, 11, 8, UInt8(h >> 8), UInt8(h & 255), UInt8(a >> 8), UInt8(a & 255), 1, 1, 0x11, 0, 0xFF, 0xD9, 0, 0]) }

struct P { var nombre: String, tipo: String, por: Int, cuantos: Int, escala: Any?, datos: Data }
let n = 1_200
/// Una caja de 1.75 m: alcanza para que sea «de pie y del alto que dice».
func piel(alto: Double = 1.75) -> Data {
    var v: [Int16] = []
    for i in 0..<n { v += [Int16((i % 2 == 0 ? -0.3 : 0.3) / 0.0000625), Int16(min(32767, alto * Double(i) / Double(n - 1) / 0.0000625)), Int16((i % 3 == 0 ? -0.12 : 0.12) / 0.0000625)] }
    return bytes(v)
}
func base() -> [P] {
    [P(nombre: "piel.p", tipo: "i16", por: 3, cuantos: n, escala: 0.0000625, datos: piel()),
     P(nombre: "foto", tipo: "jpg", por: 1, cuantos: jpg(1170, 2532).count, escala: nil, datos: jpg(1170, 2532)),
     P(nombre: "lentes.p", tipo: "f32", por: 3, cuantos: 60, escala: nil, datos: bytes([Float](repeating: 0.1, count: 180))),
     P(nombre: "lentes.i", tipo: "u16", por: 3, cuantos: 60, escala: nil, datos: bytes((0..<180).map { UInt16($0 % 60) }))]
}
func arma(_ ps: [P] = base(), valores: [String: Any] = ["lentes_siempre": 1, "tono": [0.7, 0.5, 0.4], "corte": "corto"], _ cambia: (inout [String: Any]) -> Void = { _ in }, marca: String = "ALMAFIG1") -> Data {
    var datos = Data(), lista: [[String: Any]] = []
    for p in ps {
        var x: [String: Any] = ["nombre": p.nombre, "tipo": p.tipo, "por": p.por, "cuantos": p.cuantos, "desde": datos.count, "largo": p.datos.count]
        if let e = p.escala { x["escala"] = e }
        lista.append(x); datos.append(p.datos)
        while datos.count % 4 != 0 { datos.append(0) }
    }
    var c: [String: Any] = ["formato": "alma-figura", "version": 1, "motor": 1, "id": "3F2504E0-4F89-41D3-9A0C-0305E82C3301", "creada": "2026-12-31", "estatura": 1.75, "puntos": n,
                            "piezas": lista, "valores": valores, "foto": "foto", "sha256": huella(datos)]
    cambia(&c)
    let j = try! JSONSerialization.data(withJSONObject: c)
    var d = Data(marca.utf8) + bytes([UInt32(j.count).littleEndian]) + j
    while d.count % 4 != 0 { d.append(0) }
    return d + datos
}
func falla(_ d: Data) -> R.Fallo? { do { _ = try R.lee(d, huella: huella); return nil } catch { return error as? R.Fallo } }
func con(_ i: Int, _ f: (inout P) -> Void) -> [P] { var b = base(); f(&b[i]); return b }

// Uno sano se abre, y la página solo recibe lo revisado.
do {
    let f = try R.lee(arma(), huella: huella)
    di(f.puntos == n && f.lentes && f.piezas.count == 4 && f.estatura == 1.75, "una figura sana se abre con sus piezas y sus lentes")
    let c = try JSONSerialization.jsonObject(with: f.cabecera) as! [String: Any]
    di((c["piezas"] as! [[String: Any]]).map { $0["nombre"] as! String } == ["lentes.i", "lentes.p", "piel.p"], "la foto no va a la página: la enseña la app")
    di(c["id"] == nil && c["creada"] == nil && c["sha256"] == nil && c["foto"] == nil, "a la página no llega lo que no usa")
    let d = arma(); let p = f.piezas["lentes.p"]!
    di(d.subdata(in: p.desde..<(p.desde + 4)) == bytes([Float(0.1)]), "cada pieza sale de su lugar en el archivo")
    di(try R.lee((Data([1, 2, 3]) + arma()).dropFirst(3), huella: huella).puntos == n, "un pedazo de otros datos se lee igual")
} catch { di(false, "una figura sana se abre (\(error))") }
di(falla(arma { $0["nota"] = "algo nuevo" }) == nil, "una clave que no conocemos no estorba")
di(falla(arma(base() + [P(nombre: "aura.p", tipo: "f64", por: 1, cuantos: 2, escala: nil, datos: Data(count: 16))])) == nil, "una pieza de un tipo nuevo se deja fuera")

// Lo que no es una figura, o es de una versión más nueva.
di(falla(Data("%PDF-1.7 hola, no soy una figura".utf8)) == .noEsFigura && falla(Data()) == .noEsFigura, "otro archivo no es una figura")
di(falla(arma(marca: "ALMAFIG2")) == .masNueva && falla(arma { $0["version"] = 2 }) == .masNueva && falla(arma { $0["motor"] = 2 }) == .masNueva, "una versión más nueva pide actualizar Alma")
di(falla(Data(count: R.maxArchivo + 1)) == .muyPesada, "más de 40 MB no se abre")

// Cortada, cambiada o con números que mienten.
let sana = arma()
for k in [13, 200, 900, sana.count / 2, sana.count - 1] { di(falla(sana.prefix(k)) == .rota, "cortada en \(k) está dañada") }
var tocada = sana; tocada[tocada.count - 200] ^= 1
di(falla(tocada) == .rota, "un solo bit cambiado se nota")
var larga = sana; larga.replaceSubrange(8..<12, with: [0xFF, 0xFF, 0xFF, 0xFF])
di(falla(larga) == .rota, "una cabecera de 4 GB no se cree")
func pieza0(_ c: inout [String: Any], _ k: String, _ v: Any) { var l = c["piezas"] as! [[String: Any]]; l[0][k] = v; c["piezas"] = l }
for (k, v) in [("desde", -4), ("desde", 3), ("desde", 1 << 60), ("largo", 0), ("largo", 1 << 60), ("cuantos", 0), ("cuantos", 1 << 61), ("por", 0), ("por", 17)] as [(String, Int)] {
    di(falla(arma { pieza0(&$0, k, v) }) == .rota, "\(k) = \(v) no se cree")
}
di(falla(arma { pieza0(&$0, "nombre", "../../piel") }) == .rota && falla(arma { pieza0(&$0, "nombre", "Piel p") }) == .rota, "un nombre con rutas o espacios no pasa")
di(falla(arma(base() + [base()[0]])) == .rota, "dos piezas con el mismo nombre no pasan")
di(falla(arma { $0["id"] = "juan" }) == .rota && falla(arma { $0["creada"] = "ayer" }) == .rota, "el id y la fecha tienen su forma")
di(falla(arma { $0["estatura"] = 9 }) == .rota && falla(arma { $0["puntos"] = 1_100 }) == .rota, "la estatura y los puntos cuadran")
di(falla(arma { $0["piezas"] = [] as [Any] }) == .rota, "sin piezas no hay figura")

// Cada pieza por dentro.
di(falla(arma(con(3) { $0.datos = bytes((0..<180).map { UInt16($0 == 77 ? 60 : $0 % 60) }) })) == .rota, "un triángulo a un punto que no existe no pasa")
di(falla(arma(con(2) { $0.datos = bytes([Float](repeating: .nan, count: 180)) })) == .rota, "un número que no es número no pasa")
di(falla(arma(con(0) { $0.datos = piel(alto: 0.3) })) == .rota, "una cara suelta no es un cuerpo")
di(falla(arma(con(0) { $0.escala = 0 })) == .rota, "una escala de cero no pasa")
di(falla(arma(con(1) { $0.datos = jpg(60_000, 60_000) })) == .rota && falla(arma(con(1) { $0.datos = Data(repeating: 7, count: $0.datos.count) })) == .rota, "la foto es un JPG de tamaño normal")
di(falla(arma(Array(base().dropFirst()))) == .rota && falla(arma([base()[0], base()[2], base()[3]])) == .rota, "sin piel o sin foto no hay figura")
let hue = P(nombre: "piel.h", tipo: "u8", por: 4, cuantos: n, escala: nil, datos: Data(repeating: 56, count: n * 4))
var hueMal = hue; hueMal.datos[9] = 57
di(falla(arma(base() + [hue])) == nil && falla(arma(base() + [hueMal])) == .rota, "un punto solo cuelga de un hueso que existe")

// Los lentes: quien los lleva siempre, o sale con ellos o no sale.
di(falla(arma(Array(base().prefix(2)))) == .sinLentes, "si van siempre y no vienen, no se abre")
di(falla(arma(Array(base().prefix(2)), valores: [:])) == nil, "a quien no usa lentes no se le piden")

// Los valores: números, listas y textos cortos. Nada que parezca código.
for v in ["<script>", "a;b", "javascript:x", String(repeating: "a", count: 41), "x\u{0}y", "ñ"] { di(falla(arma(valores: ["corte": v])) == .rota, "el texto «\(v.prefix(12))» no pasa") }
di(falla(arma(valores: ["x": ["a": 1]])) == .rota && falla(arma(valores: ["x": [[[1]]]])) == .rota && falla(arma(valores: ["x": [Int](repeating: 1, count: 65)])) == .rota, "ni objetos, ni tres niveles, ni listas largas")
di(falla(arma(valores: ["__proto__": 1])) == .rota && falla(arma(valores: ["Mal Nombre": 1])) == .rota, "ni nombres raros")
di(falla(arma(valores: ["gesto.cejaF": 0.1, "cejas_": 3])) == nil, "un valor puede llevar mayúscula adentro, como los del motor")
di(falla(arma(valores: ["mapa": [[0.1, 0.2], [0.3, 0.4]]])) == nil, "una lista de listas sí")

// A dónde va el archivo y qué puede pedir la página.
di(R.esFigura("mia.almafigura") && R.esFigura("MIA.ALMAFIGURA") && !R.esFigura("mia.pdf") && !R.esFigura("almafigura"), "por su nombre va a Health y no al chat")
func pide(_ s: String) -> R.Pedido? { R.pedido(URL(string: s)) }
di(pide("alma-cuerpo://figura/") == .pagina && pide("alma-cuerpo://figura/pieza/piel.p") == .pieza("piel.p") && pide("alma-cuerpo://figura/figura.json") == .cabecera, "la página pide lo suyo")
for s in ["https://figura/", "alma-cuerpo://otro/", "alma-cuerpo://figura/pieza/../foto", "alma-cuerpo://figura/pieza/", "alma-cuerpo://figura/x", "alma-cuerpo://figura/?a=1", "file:///etc/hosts"] { di(pide(s) == nil, "\(s) no existe") }
di(R.capa(pinto: false, fallo: false) == .foto && R.capa(pinto: true, fallo: false) == .tresD && R.capa(pinto: true, fallo: true) == .foto, "primero la foto; el 3D cuando ya pintó")
di(R.arma(hayMotor: true, tapada: false, aLaVista: true, caidas: 1) && !R.arma(hayMotor: true, tapada: false, aLaVista: true, caidas: 2) && !R.arma(hayMotor: false, tapada: false, aLaVista: true, caidas: 0), "si se cae dos veces, se queda la foto")
di([R.Fallo.noEsFigura, .muyPesada, .rota, .masNueva, .sinLentes, .sinCara, .sinEspacio, .noSeGuardo].allSatisfy { !$0.texto.isEmpty && !$0.texto.contains("—") }, "cada falla se dice")

// La foto llena cualquier pantalla y la cabeza (del 15 % al 30 % de la foto) nunca se corta.
for (a, h) in [(390.0, 844.0), (375, 667), (440, 956), (844, 390), (667, 375), (834, 1194), (1194, 834), (1024, 1366), (507, 1210)] {
    let e = R.encuadre(ancho: a, alto: h)
    di(e.alto >= 1 && e.alto - e.sube >= 1 - 1e-9 && 0.15 * e.alto >= e.sube && 0.30 * e.alto - e.sube <= 0.62, "en \(Int(a))x\(Int(h)) la foto llena y la cabeza se ve")
}

// La ropa es regla fija: de cuerpo entero, siempre con short y con la parte de arriba. Un maniquí de dibujo, vestido o no.
typealias Color = (Int, Int, Int)
let ma = 234, mh = 506, fondo: Color = (232, 224, 212), tela: Color = (56, 60, 66), claras: [Color] = [(226, 178, 150), (160, 110, 82), (62, 42, 32)]
func maniqui(piel: Color, top: Color?, short: Color?, fondo f: Color = fondo, cara: Color? = nil) -> [UInt8] {
    var px = [UInt8](repeating: 255, count: ma * mh * 4)
    for y in 0..<mh { for x in 0..<ma {
        let u = Double(x) / Double(ma), v = Double(y) / Double(mh), d = abs(u - 0.5)
        var c = f
        if d < 0.10, v > 0.165, v < 0.32 { c = cara ?? piel }
        if v >= 0.30, v < 0.66, d < 0.18 { c = top ?? piel }
        if v >= 0.32, v < 0.68, d >= 0.22, d < 0.32 { c = piel }
        if v >= 0.655, v < 0.81, d < 0.20, v < 0.71 || d > 0.02 { c = short ?? piel }
        if v >= 0.81, d < 0.18, d > 0.03 { c = piel }
        let i = (y * ma + x) * 4
        px[i] = UInt8(c.0); px[i + 1] = UInt8(c.1); px[i + 2] = UInt8(c.2)
    } }
    return px
}
func mira(_ p: [UInt8], _ a: Int = ma, _ h: Int = mh) -> (R.Visto?, [UInt8]) { var q = p; return (try? R.cuida(&q, ancho: a, alto: h), q) }
/// ¿Queda algún punto que no sea fondo del hombro para abajo?
func limpioAbajo(_ p: [UInt8], _ f: Color = fondo) -> Bool {
    for y in Int(0.35 * Double(mh))..<mh { for x in 0..<ma { let i = (y * ma + x) * 4; if abs(Int(p[i]) - f.0) + abs(Int(p[i + 1]) - f.1) + abs(Int(p[i + 2]) - f.2) > 3 { return false } } }
    return true
}
for piel in claras {
    let vestido = maniqui(piel: piel, top: tela, short: tela), (v, q) = mira(vestido)
    di(v == .entero && q == vestido, "con short y con la parte de arriba sale entero y sin tocar, con la piel \(piel)")
    for (que, t, s) in [("sin nada", nil, nil), ("sin short", tela, nil), ("sin la parte de arriba", nil, tela)] as [(String, Color?, Color?)] {
        let (v, q) = mira(maniqui(piel: piel, top: t, short: s))
        di(v == .busto && limpioAbajo(q), "\(que), con la piel \(piel): solo el busto")
        di(Array(q.prefix(ma * 4 * Int(0.29 * Double(mh)))) == Array(maniqui(piel: piel, top: t, short: s).prefix(ma * 4 * Int(0.29 * Double(mh)))), "la cara queda como vino")
    }
}
di(mira(maniqui(piel: claras[0], top: tela, short: (196, 150, 124))).0 == .busto, "un short del color de la piel no cuenta")
di(mira(maniqui(piel: claras[0], top: tela, short: tela, fondo: (30, 30, 32))).0 == .busto, "con el fondo igual de oscuro no se sabe: solo el busto")
// Con luz fría o en sombra la piel pierde su color y se parece a una tela: sin piel reconocida en brazos y piernas, solo el busto.
for fria in [(52, 48, 47), (30, 27, 26), (110, 104, 112), (140, 130, 142)] as [Color] {
    for (que, t, s) in [("sin nada", nil, nil), ("sin short", tela, nil), ("sin la parte de arriba", nil, tela), ("vestido", tela, tela)] as [(String, Color?, Color?)] {
        let (v, q) = mira(maniqui(piel: fria, top: t, short: s, cara: claras[0]))
        di(v == .busto && limpioAbajo(q), "\(que), con la piel en \(fria) por la luz: solo el busto")
    }
    di(mira(maniqui(piel: fria, top: nil, short: nil)).0 == nil, "con la cara también en \(fria), no se abre")
    for (que, x, y) in [("un brazo", 0.17...0.29, 0.32...0.68), ("el otro brazo", 0.71...0.83, 0.32...0.68), ("una pierna", 0.30...0.48, 0.81...1.0), ("la otra pierna", 0.52...0.70, 0.81...1.0)] {
        var p = maniqui(piel: claras[0], top: tela, short: tela)
        for f in 0..<mh where y.contains(Double(f) / Double(mh)) { for c in 0..<ma where x.contains(Double(c) / Double(ma)) { let i = (f * ma + c) * 4; p[i] = UInt8(fria.0); p[i + 1] = UInt8(fria.1); p[i + 2] = UInt8(fria.2) } }
        di(mira(p).0 == .busto, "con \(que) en \(fria), solo el busto")
    }
}
di(mira(maniqui(piel: (120, 120, 120), top: nil, short: nil)).0 == nil, "en blanco y negro, o sin cara en su lugar, no se abre")
di(mira(maniqui(piel: claras[0], top: tela, short: tela, cara: fondo)).0 == nil && mira([UInt8](repeating: 9, count: 400), 10, 10).0 == nil && mira([], ma, mh).0 == nil && mira([], 0, 0).0 == nil, "otra forma u otro tamaño no se abre")
do {
    let f = try R.lee(arma(valores: ["ropa": "ninguna", "ropa.short": 0, "prenda": 0, "Top".lowercased(): 0, "tope": 2, "tono": [0.7, 0.5, 0.4]]), huella: huella)
    let v = (try JSONSerialization.jsonObject(with: f.cabecera) as! [String: Any])["valores"] as! [String: Any]
    di(Set(v.keys) == ["tope", "tono"], "de la ropa no opina el archivo: \(v.keys.sorted())")
} catch { di(false, "un archivo que habla de ropa se abre sin esa parte (\(error))") }

// Basura al azar: nunca se cae.
var g = SystemRandomNumberGenerator()
for _ in 0..<400 { var d = sana; for _ in 0..<Int.random(in: 1...6, using: &g) { d[Int.random(in: 0..<min(d.count, 1_400), using: &g)] = UInt8.random(in: 0...255, using: &g) }; _ = falla(d) }

print(fallas == 0 ? "Figura propia: todo bien" : "Figura propia: \(fallas) fallas"); exit(fallas == 0 ? 0 : 1)
