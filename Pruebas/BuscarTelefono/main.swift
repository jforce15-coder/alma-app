// Pruebas de Buscar en mi teléfono (Alma/BuscarTelefonoReglas.swift; Juan, 31-dic-2026). Datos inventados: nada de Juan.
//   swiftc Alma/BuscarTelefonoReglas.swift Pruebas/BuscarTelefono/main.swift -o /tmp/buscar-telefono && /tmp/buscar-telefono
// Las corre el robot en cada PR (testflight.yml, «Probar Buscar en mi teléfono»).
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
typealias R = BuscarTelefonoReglas
var cal = Calendar(identifier: .gregorian)
cal.timeZone = TimeZone(identifier: "UTC")!
let ahora = Date(timeIntervalSince1970: 1_798_700_000)
func dia(_ s: String) -> Date { R.dia(s, cal)!.addingTimeInterval(12 * 3600) }
let id = "b" + String(repeating: "a1", count: 16)
func hub(_ x: [String: Any]) -> [String: Any] {
    var p: [String: Any] = ["id": id, "que": ["comprobante", "transferencia", "1250.50"], "desde": "2026-12-01", "hasta": "2026-12-31", "tipo": "todo", "vence_s": 7000]
    for (k, v) in x { p[k] = v }
    return ["ok": true, "pedido": p]
}

// El pedido del Hub
let p = R.pedido(hub([:]), ahora: ahora, calendario: cal)!
revisa(p.que == ["comprobante", "transferencia", "1250.50"] && p.tipo == .todo && p.vence == ahora.addingTimeInterval(7000), "el pedido trae qué buscar y cuándo vence")
revisa(R.enFechas(dia("2026-12-31"), p) && R.enFechas(dia("2026-12-01"), p) && !R.enFechas(dia("2027-01-01"), p) && !R.enFechas(dia("2026-11-30"), p), "las fechas cuentan enteras, de la primera a la última")
revisa(R.pedido(nil, ahora: ahora) == nil && R.pedido(["ok": true, "pedido": NSNull()], ahora: ahora) == nil, "sin pedido no se busca nada")
revisa(R.pedido(hub(["id": "../otro"]), ahora: ahora) == nil && R.pedido(hub(["vence_s": 0]), ahora: ahora) == nil, "un pedido mal armado o vencido tampoco")
revisa(R.pedido(hub(["que": [String](), "desde": ""]), ahora: ahora) == nil, "sin palabras ni fecha no se mira el carrete")
var malo = hub([:]); malo["ok"] = false
revisa(R.pedido(malo, ahora: ahora) == nil, "si el Hub dice que no (otra persona), nada")
revisa(R.pedido(hub(["tipo": "raro"]), ahora: ahora)!.tipo == .todo, "un tipo que no conoce es todo")

// Cuándo: la app cerrada o detrás no busca
revisa(R.puedeEmpezar(alFrente: true, iPhone: true, buscando: false), "abierta y al frente, busca")
revisa(!R.puedeEmpezar(alFrente: false, iPhone: true, buscando: false) && !R.puedeEmpezar(alFrente: true, iPhone: false, buscando: false) && !R.puedeEmpezar(alFrente: true, iPhone: true, buscando: true), "detrás, en el iPad o con otra búsqueda, no")
revisa(R.hayPedido(["busca": id]) && !R.hayPedido(["busca": ""]) && !R.hayPedido([:]) && !R.hayPedido(nil), "el latido dice si hay un pedido")

// Montos y palabras
revisa(["1,250.50", "Q1.250,50", "1250.5", "Q 1,250.50"].allSatisfy { R.numero($0) == "1250.5" }, "el mismo monto escrito de cuatro formas")
revisa(R.numero("1,250.00") == "1250" && R.numero("1.250") == "1250" && R.numero("0.75") == "0.75" && R.numero("sin") == "", "miles, centavos y sin número")
revisa(R.encaja(p, R.Leido(["Comprobantes de pago"])) && R.encaja(p, R.Leido(["TRANSFERÉNCIA"])), "con acento, en plural o en mayúsculas")
revisa(!R.encaja(p, R.Leido(["Fiesta en la playa 2026"])), "lo que no tiene que ver no encaja")
let corto = R.pedido(hub(["que": ["15"]]), ahora: ahora, calendario: cal)!
revisa(!R.encaja(corto, R.Leido(["15 personas"])), "un número de dos cifras solo no alcanza")
revisa(R.puntos(p, R.Leido(["Transferencia por Q1,250.50"])) > R.puntos(p, R.Leido(["Comprobante de transferencia Q99.00"])), "el que trae el monto gana")

// En qué orden se miran
func f(_ i: String, _ d: String, cap: Bool = false, doc: Bool = false, ind: [String]? = nil) -> R.Foto { R.Foto(id: i, fecha: dia(d), captura: cap, documento: doc, indice: ind) }
let carrete = [f("paisaje", "2026-12-20", ind: ["beach"]), f("sin-mirar", "2026-12-19"), f("doc", "2026-12-18", doc: true, ind: ["contrato"]),
               f("cap", "2026-12-10", cap: true), f("sabida", "2026-12-02", cap: true, ind: ["comprobante"]), f("vieja", "2025-01-01", cap: true)]
revisa(R.turno(carrete, p).ids == ["sabida", "cap", "doc", "sin-mirar"], "primero lo que el índice ya sabe, luego capturas y documentos; el paisaje y lo de otra fecha no se abren")
revisa(R.turno(carrete, R.pedido(hub(["tipo": "capturas"]), ahora: ahora, calendario: cal)!).ids == ["sabida", "cap"], "solo capturas, si pidió capturas")
revisa(R.turno(carrete, R.pedido(hub(["tipo": "archivos"]), ahora: ahora, calendario: cal)!).ids.isEmpty, "si pidió archivos, las fotos no se abren")
let muchas = (0..<900).map { f("c\($0)", "2026-12-05", cap: true) }
revisa(R.turno(muchas, p).ids.count == R.maxLeer && R.turno(muchas, p).recorte && !R.turno(carrete, p).recorte, "con demasiadas, mira un tope y lo dice")

// Lo que sale: el caso del comprobante
let img = Data(repeating: 7, count: 2000)
func cosa(_ i: String, gente: Bool?, clase: R.Clase = .captura, imagen: Data? = img, texto: String = "Transferencia inventada") -> R.Cosa {
    R.Cosa(id: i, clase: clase, fecha: dia("2026-12-03"), nombre: "nombre-\(i).pdf", texto: texto, imagen: imagen, personas: gente)
}
let e = R.entrega(p, [cosa("A", gente: false), cosa("familia", gente: true), cosa("no-se", gente: nil), cosa("B", gente: false, clase: .archivo)], noPude: [.archivosNube, .fotosLimitado], calendario: cal)
let l = e.cuerpo["cosas"] as! [[String: Any]]
revisa(l.count == 2 && e.salen == ["A", "B"] && e.quedan == ["familia", "no-se"] && (e.cuerpo["con_personas"] as? Int) == 2, "con personas, o sin saberlo, se queda en el teléfono y se dice cuántas")
revisa(l[0]["nombre"] == nil && l[1]["nombre"] as? String == "nombre-B.pdf" && l[0]["fecha"] as? String == "2026-12-03", "de una foto no sale ni su identificador; de un archivo, su nombre")
revisa(Set(e.cuerpo.keys) == ["que", "id", "cosas", "con_personas", "no_pude"] && l.allSatisfy { Set($0.keys).isSubset(of: ["clase", "fecha", "texto", "imagen", "nombre"]) }, "nada más que eso: ni índice, ni lista, ni ubicación")
revisa((e.cuerpo["no_pude"] as! [String]) == ["fotos_limitado", "archivos_nube"], "dice lo que no pudo mirar")
let todo = String(decoding: try! JSONSerialization.data(withJSONObject: e.cuerpo), as: UTF8.self)
revisa(!todo.contains("familia") && !todo.contains("no-se"), "de las que se quedan no sale ningún dato")
let tope = R.entrega(p, (0..<10).map { cosa("x\($0)", gente: false, texto: String(repeating: "a", count: 9000)) }, noPude: [], calendario: cal)
revisa(tope.salen.count == R.maxCosas && (tope.cuerpo["cosas"] as! [[String: Any]]).allSatisfy { ($0["texto"] as! String).count == R.letras }, "como mucho 4 cosas y 4,000 letras")
let grande = R.entrega(p, [cosa("g", gente: false, imagen: Data(count: R.bytesImagen + 1), texto: "")], noPude: [], calendario: cal)
revisa(grande.salen.isEmpty && grande.quedan.isEmpty, "una imagen que no se pudo reducir no sale")

// Permiso negado: se entrega vacío y se dice por qué
let sin = R.entrega(p, [], noPude: [.fotosSinPermiso, .archivosSinCarpeta], calendario: cal)
revisa((sin.cuerpo["cosas"] as! [[String: Any]]).isEmpty && (sin.cuerpo["no_pude"] as! [String]) == ["fotos_sin_permiso", "archivos_sin_carpeta"], "sin permiso ni carpeta, no sale nada y lo dice")
revisa(R.NoPude.allCases.allSatisfy { !$0.frase.isEmpty && !$0.frase.contains("no existe") }, "cada motivo tiene su frase")

// La respuesta de Alma
let r = R.respuesta(["ok": true, "respuesta": "Sí, está pagado.", "usadas": [2, 7, 0]], salen: ["A", "B"])
revisa(r == R.Respuesta(texto: "Sí, está pagado.", usadas: ["B"]), "marca la que usó y no se cae con números raros")
revisa(R.respuesta(["ok": false, "error": "sin_pedido"], salen: []) == nil && R.respuesta(nil, salen: []) == nil, "si el Hub no contesta, no inventa")

// El orden y los archivos
let orden = R.ordenar([R.Candidata(id: "foto", puntos: 4, fecha: dia("2026-12-30"), clase: .foto), R.Candidata(id: "cap", puntos: 4, fecha: dia("2026-12-01"), clase: .captura),
                       R.Candidata(id: "monto", puntos: 9, fecha: nil, clase: .foto)])
revisa(orden.map { $0.id } == ["monto", "cap", "foto"], "lo que más encaja primero; luego capturas antes que fotos")
revisa(R.lector("Recibo.PDF") == .pdf && R.lector("a.heic") == .imagen && R.lector("a.csv") == .texto && R.lector("a.zip") == .ninguno, "qué archivos sabe leer")
revisa(R.nombreDeNube(".recibo.pdf.icloud") == "recibo.pdf" && R.nombreDeNube(".oculto") == nil && R.nombreDeNube("recibo.pdf") == nil, "reconoce lo que está en iCloud sin bajar")

print(fallos == 0 ? "Buscar en mi teléfono: todo bien." : "Buscar en mi teléfono: \(fallos) fallas.")
exit(fallos == 0 ? 0 : 1)
