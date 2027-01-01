// Pruebas del Progreso de cada pedido en la app (Alma/ProgresoReglas.swift; Juan, 17-dic-2026, Hub Decisión 100): leer
// «progreso_lista» del Hub, qué fijado sigue vivo (la hora de quitarse la pone el Hub: 1 h después de «En tu app»), a quién
// le toca en la rotación, qué dice la Actividad en vivo «progreso», los 7 puntos de la línea, los enlaces y el toque.
// Corren solas, sin iOS:
//   swiftc Alma/ProgresoReglas.swift Alma/ActividadReglas.swift Alma/IslaFondoReglas.swift Pruebas/Progreso/main.swift -o /tmp/progreso && /tmp/progreso
// Las corre el robot en cada PR (testflight.yml, «Probar Progreso»).
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
typealias P = ProgresoReglas
let ahora = Date(timeIntervalSince1970: 1_797_000_000)
let ms = ahora.timeIntervalSince1970 * 1000

func etapa(_ k: String, _ t: String, _ rol: String, _ quien: String, n: Int, tono: String = "curso", hecho: Bool = false, desvio: Bool = false) -> [String: Any] {
    ["k": k, "t": t, "rol": rol, "quien": quien, "n": n, "tono": tono, "frase": "Así va", "hecho": hecho, "desvio": desvio]
}
// Lo que manda el Hub (la misma forma que progresoLista_ en apps-script/progreso.js)
let respuesta: [String: Any] = [
    "ok": true, "ahora": ms, "max": 5,
    "etapas": [
        ["k": "recibido", "t": "Recibido", "rol": "coordinador"], ["k": "analizando", "t": "Analizando", "rol": "coordinador"],
        ["k": "construyendo", "t": "Construyendo", "rol": "buscador"], ["k": "probando", "t": "Probando", "rol": "revisor"],
        ["k": "unido", "t": "Unido", "rol": "navegador"], ["k": "publicado", "t": "Publicado", "rol": "navegador"],
        ["k": "en_app", "t": "En tu app", "rol": "navegador"], ["k": "choco", "t": "Chocó", "rol": "revisor"]
    ] as [[String: Any]],
    "linea": ["recibido", "analizando", "construyendo", "probando", "unido", "publicado", "en_app"],
    "pedidos": [
        ["id": "pjabc123", "nombre": "Progreso de cada pedido", "corto": "Progreso", "etapa": etapa("probando", "Probando", "revisor", "Revisor", n: 3),
         "log": [["k": "recibido", "t": "Recibido", "ts": ms - 3_600_000, "frase": "Llegó"], ["k": "probando", "t": "Probando", "ts": ms - 60_000, "frase": "Revisa"], ["k": "x", "ts": 0]] as [[String: Any]],
         "prs": ["https://github.com/jforce15-coder/Hub-Spacioam/pull/1", "javascript:alert(1)"], "fijado": true] as [String: Any],
        ["id": "pjsin", "nombre": "Sin etapa", "etapa": [String: Any]()] as [String: Any]
    ] as [[String: Any]],
    "fijados": [
        ["id": "pjabc123", "corto": "Progreso", "etapa": etapa("probando", "Probando", "revisor", "Revisor", n: 3)] as [String: Any],
        ["id": "pjchoco", "corto": "Sala", "etapa": etapa("choco", "Chocó", "revisor", "Revisor", n: 3, desvio: true)] as [String: Any],
        ["id": "pjlisto", "corto": "Pagar", "etapa": etapa("en_app", "En tu app", "navegador", "Navegador", n: 6, tono: "listo", hecho: true), "quitar_en": ms + 1_800_000] as [String: Any],
        ["id": "pjviejo", "corto": "Viejo", "etapa": etapa("en_app", "En tu app", "navegador", "Navegador", n: 6, tono: "listo", hecho: true), "quitar_en": ms - 1] as [String: Any]
    ] as [[String: Any]]
]

// Leer la respuesta del Hub
let l = P.leer(respuesta)!
do {
    revisa(P.leer(nil) == nil && P.leer(["ok": false]) == nil, "sin «ok» no se lee nada")
    revisa(l.pedidos.count == 1 && l.pedidos[0].id == "pjabc123", "un pedido sin etapa se salta")
    revisa(l.pedidos[0].log.count == 2, "un paso sin hora se salta")
    revisa(l.pedidos[0].prs == ["https://github.com/jforce15-coder/Hub-Spacioam/pull/1"], "solo enlaces de GitHub")
    revisa(l.fijados.count == 4 && l.fijados[0].quitarEn == nil && l.fijados[2].quitarEn != nil, "los fijados con su hora de quitarse (o sin ella)")
    revisa(l.linea.count == 7 && l.rolDe["construyendo"] == "buscador" && l.max == 5, "la línea de 7 y de quién es cada etapa")
    revisa(P.lineaRoles(l) == [0, 0, 1, 3, 2, 2, 2], "los roles de la línea: Coordinador, Buscador, Revisor y Navegador (el que une)")
    let raro = P.etapa(["k": "x", "rol": "pirata", "n": 99] as [String: Any])!
    revisa(raro.rol == "coordinador" && raro.n == 6 && raro.tono == "curso", "un rol o lugar raro no rompe la línea")
}

// Los fijados vivos y la rotación
do {
    let v = P.vivos(l.fijados, ahora: ahora)
    revisa(v.map { $0.id } == ["pjabc123", "pjchoco", "pjlisto"], "el que pasó su hora (1 h sin revisar) se quita solo")
    revisa(P.vivos(l.fijados, ahora: ahora.addingTimeInterval(1_800_001)).count == 2, "el completado se va a la hora que puso el Hub")
    revisa(P.turno(0, ahora: ahora) == 0, "sin fijados, turno 0")
    let t0 = P.turno(3, ahora: ahora), t1 = P.turno(3, ahora: ahora.addingTimeInterval(P.rotarCada))
    revisa(t1 == (t0 + 1) % 3, "cada \(Int(P.rotarCada)) s le toca al siguiente")
    revisa(P.turno(3, ahora: Date(timeIntervalSince1970: -7)) >= 0, "nunca un turno negativo")
    let k = Int(ahora.timeIntervalSince1970 * 1000 / 6000) % 3
    revisa(t0 == k, "el mismo turno que js/progreso-isla.js (Date.now() / ROTAR_MS)")
}

// La Actividad en vivo
do {
    let colores: [UInt32] = [0xFF9A62, 0x22DD77, 0x3D8BFF, 0xFFC800]
    let lin = P.lineaRoles(l)
    revisa(P.actividad([], ahora: ahora, linea: lin, color: { colores[$0] }) == nil, "sin fijados vivos no hay Actividad (se termina)")
    revisa(P.actividad([l.fijados[3]], ahora: ahora, linea: lin, color: { colores[$0] }) == nil, "solo uno vencido: tampoco")
    let e = P.actividad(l.fijados, ahora: ahora, linea: lin, color: { colores[$0] })!
    let isla = e.progreso!
    revisa(isla.items.count == 3 && isla.linea == lin, "lleva los vivos (como mucho \(P.maxIsla)) y la línea de roles")
    let x = isla.items[isla.turno]
    revisa(e.titulo == x.corto && e.linea.contains(x.etapa) && e.linea.contains("/3"), "dice el del turno, su etapa y «k/3»")
    revisa(e.color == colores[x.rol], "del color de quien hace su etapa")
    revisa(e.hechos == x.n && e.total == 6, "su lugar en la línea de 7")
    revisa(!e.listo, "no está listo mientras uno siga en camino")
    revisa(e.enlace == P.enlace(id: x.id), "tocarla abre la línea de ese pedido")
    revisa(isla.actual == x && isla.rol(2) == 1 && isla.rol(99) == 0, "el actual y el rol de cada punto")
    let solo = P.actividad([l.fijados[2]], ahora: ahora, linea: lin, color: { colores[$0] })!
    revisa(solo.listo && !solo.linea.contains("/"), "todos en tu app: lista; con uno solo no hay «k/n»")
    let dec = P.Fijado(id: "pjdec", corto: "Voz", etapa: P.etapa(etapa("decision", "Espera tu decisión", "coordinador", "Coordinador", n: 1, tono: "decision"))!, quitarEn: nil)
    revisa(P.actividad([dec], ahora: ahora, linea: lin, color: { colores[$0] })!.teToca, "«Espera tu decisión» es Te toca")
    let largo = P.Fijado(id: "pjlargo", corto: String(repeating: "Pedido larguísimo ", count: 40),
                         etapa: P.etapa(etapa("construyendo", String(repeating: "Construyendo ", count: 40), "buscador", "Buscador", n: 2))!, quitarEn: nil)
    let mucho = P.actividad(Array(repeating: largo, count: 5), ahora: ahora, linea: lin, color: { colores[$0] })!
    revisa(mucho.progreso!.items.count == P.maxIsla, "nunca más de \(P.maxIsla) en la isla")
    revisa(ActividadReglas.bytes(mucho, tipo: .progreso) < ActividadReglas.bytesMax, "cabe en los 4 KB de Apple aunque los nombres sean largos")
    revisa(ActividadReglas.dato(.progreso) == .etapas && !ActividadReglas.icono(.progreso).isEmpty, "en la pastilla: Los 4 y la línea")
    revisa(ActividadReglas.quedaTrasTerminar(.progreso) == 0, "al soltar el último se va enseguida")
}

// Los 7 puntos
do {
    revisa(P.puntos(n: 3, hecho: false, desvio: false) == [.hecho, .hecho, .hecho, .ahora, .futuro, .futuro, .futuro], "los de antes hechos, el de ahora, los que vienen")
    revisa(P.puntos(n: 3, hecho: false, desvio: true) == [.hecho, .hecho, .hecho, .futuro, .futuro, .futuro, .futuro], "en un desvío el de ahora va abajo, en el lazo")
    revisa(P.puntos(n: 6, hecho: true, desvio: false) == [.hecho, .hecho, .hecho, .hecho, .hecho, .hecho, .ahora], "en tu app: todos hechos y el último brilla")
    revisa(P.puntos(n: -4, hecho: false, desvio: false).first == .ahora && P.puntos(n: 40, hecho: false, desvio: false).count == 7, "nunca fuera de la línea")
}

// Enlaces y el toque
do {
    revisa(P.enlace(id: "pjabc123") == "alma://progreso?id=pjabc123", "el enlace de un pedido")
    revisa(P.enlace(id: "x y<script>") == P.pantalla, "un id raro abre solo la pantalla")
    revisa(P.esPantalla(URL(string: "alma://progreso")!) && !P.esPantalla(URL(string: "alma://isla?tipo=progreso")!), "alma://progreso es la pantalla")
    revisa(P.idDe(URL(string: "alma://progreso?id=pjabc123")!) == "pjabc123" && P.idDe(URL(string: "alma://progreso?id=%3Cb%3E")!) == nil, "el id solo si es limpio")
    revisa(P.toque(l.fijados[2]) == .visto("pjlisto") && P.toque(l.fijados[0]) == .abrir("pjabc123"), "tocar uno en tu app lo quita; si no, abre su línea")
}

// Las secciones, los filtros y decidir ahí mismo (Hub Decisión 143: el Hub manda grupo, lugar, turno, motivo y accion)
do {
    func ped(_ id: String, _ g: String, _ e: [String: Any], _ extra: [String: Any] = [:]) -> [String: Any] {
        var d: [String: Any] = ["id": id, "nombre": "Pedido " + id, "etapa": e, "grupo": g]
        for (k, v) in extra { d[k] = v }
        return d
    }
    let elegir: [String: Any] = ["tipo": "elegir", "pregunta": "¿Cómo se ve?", "proyecto_id": "pjd1", "prueba": "pr:pjd1",
                                 "grupos": [["grupo": "forma", "titulo": "Forma", "opciones": [["k": "A", "t": "Una"], ["k": "B", "t": "Dos"]]]] as [[String: Any]]]
    let opciones: [String: Any] = ["tipo": "opciones", "pregunta": "¿Cuál?", "opciones": ["Uno", "Dos"], "recomendada": "Dos", "id": "pj:pjd2~q1"]
    let r: [String: Any] = ["ok": true, "max": 5, "lugares": 3, "grupos": ["trabajando", "cola", "decision", "frenada", "lista"],
        "etapas": [] as [[String: Any]], "linea": [] as [String], "fijados": [] as [[String: Any]],
        "pedidos": [
            ped("pjt1", "trabajando", etapa("construyendo", "Construyendo", "buscador", "Buscador", n: 2), ["lugar": 1]),
            ped("pjc1", "cola", etapa("recibido", "Recibido", "coordinador", "Coordinador", n: 0), ["turno": 1]),
            ped("pjc2", "cola", etapa("recibido", "Recibido", "coordinador", "Coordinador", n: 0), ["turno": 2]),
            ped("pjd1", "decision", etapa("decision", "Te espera", "coordinador", "Coordinador", n: 0, tono: "decision"), ["accion": elegir]),
            ped("pjd2", "decision", etapa("decision", "Te espera", "coordinador", "Coordinador", n: 0, tono: "decision"), ["accion": opciones]),
            ped("pjf1", "frenada", etapa("detenido", "Detenido", "coordinador", "Coordinador", n: 0, tono: "detenido"), ["motivo": "Falta la llave",
                "accion": ["tipo": "hecho", "pregunta": "Pon la llave", "pasos": ["Abre Ajustes"], "id": "pj:pjf1", "url": "javascript:alert(1)"] as [String: Any]]),
            ped("pjviejo", "rara", etapa("en_app", "Listo", "navegador", "Navegador", n: 6, tono: "listo", hecho: true))
        ] as [[String: Any]]]
    let s = P.leer(r)!
    revisa(s.lugares == 3 && s.grupos.count == 5, "las secciones y los lugares vienen del Hub")
    revisa(s.pedidos[0].lugar == 1 && s.pedidos[2].turno == 2 && s.pedidos[5].motivo == "Falta la llave", "cada uno con su lugar, su turno o su motivo")
    revisa(s.pedidos[6].grupo == "lista", "una sección rara cae a la que dice su etapa")
    revisa(P.resumen(s) == "2 te esperan · 1 de 3 lugares · 2 en cola" && P.libres(s) == 2, "el resumen: primero lo que te espera, luego los lugares y la cola")
    // Lo que se publica está en Trabajando pero no ocupa un lugar: usados lo cuenta el Hub (y sin el dato, solo lo que trae lugar)
    var r2 = r; var ps = r2["pedidos"] as! [[String: Any]]
    ps.append(ped("pjpub", "trabajando", etapa("publicado", "Publicado", "navegador", "Navegador", n: 5), ["lugar": 0]))
    r2["pedidos"] = ps
    let s2 = P.leer(r2)!
    revisa(s2.usados == 1 && P.libres(s2) == 2 && P.resumen(s2).contains("1 de 3 lugares"), "un pedido publicándose no ocupa un lugar")
    r2["usados"] = 2
    revisa(P.leer(r2)!.usados == 2 && P.libres(P.leer(r2)!) == 1, "usados lo manda el Hub y la app solo lo lee")
    let todas = P.secciones(s, filtro: "todas")
    revisa(todas.map { $0.grupo } == ["trabajando", "cola", "decision", "frenada", "lista"], "primero lo que trabaja, luego la cola, lo que te espera, lo frenado y lo listo")
    let solo = P.secciones(s, filtro: "decision")
    revisa(solo.count == 1 && solo[0].pedidos.map { $0.id } == ["pjd1", "pjd2"], "el filtro filtra de verdad: solo lo que te espera")
    var sinCola = s; sinCola.pedidos.removeAll { $0.grupo == "cola" }
    revisa(!P.secciones(sinCola, filtro: "todas").contains { $0.grupo == "cola" } && P.secciones(sinCola, filtro: "cola").first?.pedidos.isEmpty == true, "con todas, la sección vacía no sale; con su filtro sí (vacía)")
    let a1 = s.pedidos[3].accion!, a2 = s.pedidos[4].accion!, a3 = s.pedidos[5].accion!
    revisa(a1.tipo == "elegir" && a1.grupos[0].opciones.map { $0.k } == ["A", "B"], "elegir: las letras de la prueba")
    let c1 = P.cuerpo(a1, eleccion: "B")
    revisa(c1?["action"] as? String == "pruebaElegir" && c1?["proyecto_id"] as? String == "pjd1" && c1?["grupo"] as? String == "forma" && c1?["opcion"] as? String == "B", "elegir la B va por pruebaElegir")
    revisa(P.cuerpo(a1, eleccion: "Z") == nil, "una letra que no está no se manda")
    let c2 = P.cuerpo(a2, eleccion: "Dos")
    revisa(c2?["action"] as? String == "pendienteResponder" && c2?["id"] as? String == "pj:pjd2~q1" && c2?["texto"] as? String == "Dos", "una opción va por pendienteResponder con su pregunta")
    revisa(P.cuerpo(a2, eleccion: "  ") == nil, "sin texto no se manda nada")
    let c3 = P.cuerpo(a3, eleccion: "")
    revisa(c3?["action"] as? String == "pendienteResolver" && c3?["id"] as? String == "pj:pjf1" && a3.url.isEmpty, "«Ya lo hice» va por pendienteResolver; un enlace raro no se abre")
    // Reintentar va por el mismo cuerpo (progreso_reintentar)
    let ar = P.accion(["tipo": "reintentar", "pregunta": "El video se atoró", "id": "mo1"])!
    let cr = P.cuerpo(ar, eleccion: "")
    revisa(cr?["action"] as? String == "progreso_reintentar" && cr?["id"] as? String == "mo1", "Reintentar va por progreso_reintentar con su id")
    revisa(P.accion(["tipo": "opciones", "pregunta": "¿?", "opciones": ["A"], "id": "pj:x~q1", "quedan": 2])?.quedan == 2 && a2.quedan == 1, "cuántas preguntas quedan (sin dato, 1)")
    // Elegir sin esperar (Hub Decisión 137): con su cid y su hora, guardada en el aparato hasta el ok
    let e1 = P.elegida(a1, opcion: "B", grupo: "forma", cid: "c1", creada: 1700)!
    let ce = P.cuerpo(de: e1)
    revisa(ce["cid"] as? String == "c1" && ce["creada"] as? Int == 1700 && ce["action"] as? String == "pruebaElegir" && ce["opcion"] as? String == "B", "elegir lleva cid y creada")
    revisa(P.elegida(a1, opcion: "Z", grupo: "forma", cid: "c", creada: 1) == nil && P.elegida(a2, opcion: "Dos", grupo: "", cid: "c", creada: 1) == nil, "solo letras de la prueba y solo en elegir")
    var cola = P.encolar([], e1)
    cola = P.encolar(cola, P.Elegida(cid: "c2", creada: 1800, proyecto: "pjd1", grupo: "forma", opcion: "A"))
    cola = P.encolar(cola, P.Elegida(cid: "c3", creada: 1900, proyecto: "pjd1", grupo: "color", opcion: "C"))
    revisa(cola.count == 2 && P.elegidas(cola, proyecto: "pjd1") == ["forma": "A", "color": "C"] && P.elegidas(cola, proyecto: "otro").isEmpty, "la misma pregunta se queda con lo último; cada grupo por su lado")
    // Después del ok la letra sigue marcada (Hub Decisión 137: nunca se desmarca) hasta que el Hub ya no ofrece ese grupo
    let cid2 = cola.first { $0.grupo == "forma" }!.cid
    let tras = P.llego(cola, cid: cid2)
    revisa(P.elegidas(tras, proyecto: "pjd1")["forma"] == "A" && P.porMandar(tras).count == 1, "después del ok la letra sigue marcada y ya no se vuelve a mandar")
    revisa(P.elegidas(P.podar(tras, lista: s), proyecto: "pjd1")["forma"] == "A", "mientras el Hub siga ofreciendo ese grupo, la marca se queda")
    var sinGrupo = s; sinGrupo.pedidos[3].accion = nil
    let podada = P.podar(tras, lista: sinGrupo)
    revisa(P.elegidas(podada, proyecto: "pjd1")["forma"] == nil && P.elegidas(podada, proyecto: "pjd1")["color"] == "C", "cuando el Hub ya la tiene, se va la que llegó; la que falta por mandar se queda")
    let datos = try? JSONEncoder().encode(cola)
    revisa(datos.flatMap { try? JSONDecoder().decode([P.Elegida].self, from: $0) } == cola, "la cola se guarda y se lee igual en el aparato")
}

// La línea del trámite (Hub Decisión 124; Juan, 29-dic-2026, banco «Trámite en la isla»: B · Línea de pasos; los
// pasos con el mismo estilo de Progreso).
do {
    let pi = { (e: String, r: Int) in P.PasoIsla(e: e, r: r) }
    revisa(P.puntosTramite([pi("l", 1), pi("l", 2), pi("w", 3), pi("4", 0), pi("t", 2)]) == [.hecho(1), .hecho(2), .ahora(3), .futuro(0), .teToca], "la línea: listos chicos, el que el Hub marca trabaja, los demás por venir y lila el tuyo")
    revisa(P.puntosTramite([pi("l", 1), pi("a", 2), pi("4", 2), pi("4", 0)]) == [.hecho(1), .atorado, .futuro(2), .futuro(0)], "atorado en rojo y, sin «w», nadie trabaja")
    revisa(P.puntosTramite([pi("w", 9)]) == [.ahora(3)], "un rol fuera de rango se queda dentro de Los 4")
    let tj: [String: Any] = [
        "ok": true, "linea": ["recibido"], "etapas": [] as [[String: Any]],
        "pedidos": [["id": "tr:c4x", "nombre": "Trámite de ejemplo", "corto": "Trámite", "grupo": "decision",
                     "etapa": etapa("decision", "Te toca a ti", "coordinador", "Coordinador", n: 3, tono: "decision"),
                     "tramite": ["pedido": "c4x", "te_toca": ["i": 1, "t": "Pagar tasa", "abrir": "https://example.org"] as [String: Any],
                                 "pasos": [["t": "Cita", "estado": "listo", "rol": "navegador"], ["t": "Pagar tasa", "estado": "te_toca", "rol": "navegador", "porque": "Paga tú"],
                                           ["t": "Entregar", "estado": "los4", "rol": "coordinador", "previo": true], ["t": "Raro", "estado": "otro"]] as [[String: Any]]] as [String: Any]]] as [[String: Any]],
        "fijados": [["id": "tr:c4x", "corto": "Trámite", "etapa": etapa("detenido", "Atorado", "coordinador", "Coordinador", n: 3, tono: "detenido"),
                     "pasos": [["e": "l", "r": "navegador"], ["e": "a", "r": "navegador"], ["e": "4", "r": "coordinador"], ["e": "x", "r": "revisor"]], "hechos": 1, "total": 3] as [String: Any],
                    ["id": "pjn", "corto": "Normal", "etapa": etapa("probando", "Probando", "revisor", "Revisor", n: 3)] as [String: Any]]]
    let tl = P.leer(tj)!
    let tr = tl.pedidos[0].tramite!
    revisa(tr.pasos.count == 4 && tr.pasos[1].rol == 2 && tr.pasos[1].porque == "Paga tú" && tr.pasos[2].previo && tr.pasos[3].estado == "los4" && tr.teToca == 1 && tr.abrir == "https://example.org", "la hoja del trámite lee cada paso con su rol y su porqué; un estado desconocido va como Los 4 y el índice no se mueve")
    // 12 pasos y te toca el 11: la hoja no corta, así «Ya lo hice» sigue
    let doce: [String: Any] = ["pedido": "c4y", "te_toca": ["i": 11] as [String: Any], "pasos": (0 ..< 12).map { i -> [String: Any] in ["t": "Paso \(i)", "estado": i == 11 ? "te_toca" : "listo"] }]
    revisa(P.tramite(doce)?.teToca == 11 && P.tramite(doce)?.pasos.count == 12, "con 12 pasos y te toca el 11, la hoja trae los 12 y su «Ya lo hice»")
    revisa(tl.fijados[0].pasos.map { $0.e } == ["l", "a", "4"] && tl.fijados[0].hechos == 1 && tl.fijados[0].total == 3 && tl.fijados[1].pasos.isEmpty, "el fijado del trámite trae su línea (sin letras raras); un pedido normal no")
    let ea = P.actividad([tl.fijados[0]], ahora: ahora, linea: [0, 0, 1, 3, 2, 2, 2], color: { _ in 0x123456 })!
    revisa(ea.total == 3 && ea.hechos == 1 && ea.color == P.rojo && P.atorado(ea) && P.actividadDeTramite(ea), "la Actividad de un trámite atorado: cuenta sus 3 pasos y va en rojo")
    revisa(P.marcador(hechos: 1, total: 3, tramite: true) == "2/3" && P.marcador(hechos: 3, total: 6, tramite: false) == "4/7", "el número chico: sus pasos en un trámite, 7 en un pedido")
    let en = P.actividad([tl.fijados[1]], ahora: ahora, linea: [0, 0, 1, 3, 2, 2, 2], color: { _ in 0x123456 })!
    revisa(en.total == 6 && en.color == 0x123456 && !P.actividadDeTramite(en) && en.progreso?.actual?.pasos == nil, "un pedido normal sigue con su línea de 7 de siempre")
    // Una Actividad de antes (sin pasos) se sigue leyendo
    let vieja = #"{"items":[{"id":"pj1","corto":"Uno","etapa":"Probando","quien":"Revisor","rol":3,"n":3,"tono":"curso","hecho":false,"desvio":false}],"turno":0,"linea":[0,0,1,3,2,2,2]}"#
    revisa((try? JSONDecoder().decode(P.Isla.self, from: Data(vieja.utf8)))?.items.first?.pasos == nil, "una Actividad vieja (sin pasos) se decodifica igual")
    // B · Línea de pasos: en la pantalla bloqueada, los pasos con sus palabras
    let pt = { (e: String, t: String) in P.PasoIsla(e: e, r: 2, t: t) }
    let cinco = [pt("l", "Uno"), pt("l", "Dos"), pt("w", "Tres"), pt("4", "Cuatro"), pt("t", "Cinco")]
    revisa(P.renglonesTramite(cinco, max: 4).map { $0.texto } == ["Dos", "Tres", "Cuatro", "Cinco"] && P.renglonesTramite(cinco, max: 4).map { $0.ahora } == [false, true, false, false], "caben 4: el de antes, el de ahora y los que siguen")
    let toca = [pt("l", "Uno"), pt("l", "Dos"), pt("t", "Pagar"), pt("4", "Cuatro")]
    revisa(P.renglonesTramite(toca, max: P.renglonesMax(conBoton: true)) == [P.RenglonTramite(punto: .teToca, texto: "Pagar", ahora: true), P.RenglonTramite(punto: .futuro(2), texto: "Cuatro", ahora: false)], "con su botón caben 2 y el tuyo va primero")
    revisa(P.renglonesTramite([pt("l", "Uno"), pt("l", "Dos")], max: 4).map { $0.ahora } == [false, false], "todo listo: ninguno es el de ahora")
    revisa(P.renglonesTramite([pi("l", 1), pi("w", 2)], max: 4).isEmpty && P.renglonesTramite([], max: 4).isEmpty, "sin palabras (un Hub de antes) no hay lista: se ven los puntos")
    var fb = tl.fijados[0]; fb.pasos = cinco; fb.etapa = P.Etapa(k: "construyendo", t: "Paso 3 de 5", rol: "navegador", quien: "Navegador", n: 2, tono: "curso", frase: "", hecho: false, desvio: false)
    let eb = P.actividad([fb], ahora: ahora, linea: [0, 0, 1, 3, 2, 2, 2], color: { _ in 0 })!
    revisa(eb.linea == "Paso 3 de 5 · Navegador" && eb.progreso?.actual?.fijo == true && eb.progreso?.actual?.pasos?.map { $0.t ?? "" } == ["Uno", "Dos", "Tres", "Cuatro", "Cinco"], "la tarjeta: «Paso 3 de 5 · Navegador», «Fijo» y sus pasos con palabras")
    fb.auto = true
    revisa(P.actividad([fb], ahora: ahora, linea: [0], color: { _ in 0 })!.progreso?.actual?.fijo == false, "el que el Hub enseña solo no dice «Fijo»")
    var otroF = fb; otroF.id = "tr:otro"
    let dos = P.actividad([fb, otroF], ahora: ahora, linea: [0], color: { _ in 0 })!.progreso!
    revisa(dos.items.enumerated().allSatisfy { i, it in (it.pasos ?? []).allSatisfy { ($0.t != nil) == (i == dos.turno) } }, "con varios, solo el que se ve lleva las palabras")
    // El peso: 3 fijados (lo que cabe en la isla) con 8 pasos cada uno, muy por debajo de los 4 KB de Apple
    var f8 = tl.fijados[0]; f8.pasos = Array(repeating: P.PasoIsla(e: "4", r: 2, t: String(repeating: "ñ", count: P.pasoTextoMax)), count: 8); f8.corto = String(repeating: "x", count: 40)
    let pesada = P.actividad(Array(repeating: f8, count: 5), ahora: ahora, linea: [0, 0, 1, 3, 2, 2, 2], color: { _ in 0 })!
    let bytes = (try? JSONEncoder().encode(pesada))?.count ?? 99999
    revisa(bytes < 3500, "la Actividad con 5 fijados × 8 pasos con palabras pesa \(bytes) bytes (< 3500)")
}

// Al instante (Juan, 24-dic-2026; Hub Decisión 195): la última pantalla y «Ya lo hice» sin esperar
do {
    // La copia: la forma de la lista, sin un solo texto libre, de un solo usuario y por 24 h
    var r = respuesta
    var ps = r["pedidos"] as! [[String: Any]]
    ps[0]["motivo"] = "Motivo secreto"; ps[0]["accion"] = ["tipo": "hecho", "pregunta": "Pregunta secreta", "id": "pj:secreto"] as [String: Any]
    r["pedidos"] = ps
    let fresca = P.leer(r)!
    let d = P.copia(fresca, de: "Bot@X", ahora: ahora)!
    let texto = String(decoding: d, as: UTF8.self)
    revisa(!texto.contains("Progreso de cada pedido") && !texto.contains("pjabc123") && !texto.lowercased().contains("secret") && !texto.contains("Así va") && !texto.contains("Revisor\"") && !texto.contains("github"),
           "la copia no guarda nombres, ids, frases, quién, motivos, preguntas ni enlaces")
    revisa(!texto.lowercased().contains("bot@x") && texto.contains(P.huella("bot@x")), "la copia guarda la huella del dueño, no su correo")
    revisa(P.copia(fresca, de: "", ahora: ahora) == nil, "sin usuario no se guarda copia")
    let c = P.deCopia(d, de: "bot@x", ahora: ahora.addingTimeInterval(3600))!
    revisa(c.copia && c.pedidos.count == fresca.pedidos.count && c.pedidos[0].etapa.n == 3 && c.pedidos[0].etapa.k == "probando" && c.pedidos[0].grupo == fresca.pedidos[0].grupo,
           "la copia trae las secciones y en qué etapa va cada uno")
    revisa(c.pedidos.allSatisfy { $0.nombre.isEmpty && $0.corto.isEmpty && $0.accion == nil && $0.log.isEmpty && $0.etapa.frase.isEmpty } && c.fijados.isEmpty,
           "las filas de la copia no traen nada que tocar")
    revisa(P.lineaRoles(c) == P.lineaRoles(fresca) && c.lugares == fresca.lugares && c.usados == fresca.usados, "la línea de Los 4 y los lugares salen igual")
    revisa(P.deCopia(d, de: "otra@x", ahora: ahora) == nil, "la copia de otra persona no se lee")
    revisa(P.deCopia(d, de: "bot@x", ahora: ahora.addingTimeInterval(P.copiaVida + 1)) == nil, "a las 24 h la copia ya no vale")
    revisa(P.deCopia(d, de: "bot@x", ahora: ahora.addingTimeInterval(-3600)) == nil, "una copia «del futuro» (reloj cambiado) no vale")
    revisa(P.deCopia(Data("{\"ok\":true}".utf8), de: "bot@x", ahora: ahora) == nil && P.deCopia(nil, de: "bot@x", ahora: ahora) == nil, "lo que no es una copia no se lee")
    revisa(P.copia(c, de: "bot@x", ahora: ahora) == nil, "una copia no se vuelve a guardar encima")
    revisa(!P.leer(r)!.copia, "lo que llega del Hub nunca es copia")

    // «Ya lo hice»: se anota en el aparato, uno solo por acción, sale con su cid y su hora, y el recibo decide
    let a = P.accion(["tipo": "hecho", "pregunta": "Pon la llave", "id": "pj:pjf1"])!
    revisa(P.hecho(a, cid: "", creada: 1, de: "bot@x") == nil && P.hecho(a, cid: "c1", creada: 1, de: "") == nil, "sin cid o sin usuario no se anota")
    revisa(P.hecho(P.accion(["tipo": "texto", "pregunta": "¿?", "id": "pj:x"])!, cid: "c1", creada: 1, de: "bot@x") == nil, "solo «Ya lo hice»: responder espera al Hub")
    let h = P.hecho(a, cid: "c1", creada: 1_797_000_000_000, de: "Bot@X")!
    var cola = P.encolar([], h)
    cola = P.encolar(cola, P.hecho(a, cid: "c2", creada: 2, de: "bot@x")!)
    revisa(cola.count == 1 && cola[0].cid == "c1", "doble toque: uno solo, con el primer cid")
    revisa(h.de == P.huella("bot@x") && !h.de.contains("@"), "la cola guarda la huella de quien tocó, no su correo")
    let muchos = (0 ..< 30).reduce([P.Hecho]()) { c, i in P.encolar(c, P.Hecho(cid: "c\(i)", creada: i, id: "pj:\(i)", de: "x")) }
    revisa(muchos.count == P.hechosMax && muchos.last?.id == "pj:29", "la cola tiene tope y se queda con los más nuevos")
    let cu = P.cuerpo(de: h)
    revisa(cu["action"] as? String == "pendienteResolver" && cu["id"] as? String == "pj:pjf1" && cu["cid"] as? String == "c1" && cu["creada"] as? Int == 1_797_000_000_000,
           "sale por el camino de siempre (pendienteResolver) con su cid y su hora")
    revisa(P.enCola(cola, id: "pj:pjf1", de: "bot@x") && !P.enCola(cola, id: "pj:otro", de: "bot@x") && !P.enCola(cola, id: "", de: "bot@x"), "la hoja sabe que ya lo anotaste")
    revisa(!P.enCola(cola, id: "pj:pjf1", de: "otra@x"), "otra persona en el mismo aparato no ve el toque ajeno")
    let hoyMs = Int(ahora.timeIntervalSince1970 * 1000)
    let v = P.vencidos([P.Hecho(cid: "n", creada: hoyMs - 1000, id: "a", de: "x"), P.Hecho(cid: "v", creada: hoyMs - 90_000_000, id: "b", de: "x"), P.Hecho(cid: "f", creada: hoyMs + 3_600_000, id: "c", de: "x")], ahora: ahora)
    revisa(v.siguen.map { $0.cid } == ["n"] && v.vencidos.map { $0.cid } == ["v", "f"], "un toque de hace más de un día (o del futuro) ya no sale: se avisa")
    revisa(P.porMandar(cola, de: "bot@x").count == 1 && P.porMandar(cola, de: "otra@x").isEmpty && P.porMandar(cola, de: "").isEmpty, "solo sale con la sesión de quien lo tocó")
    revisa(P.recibo(["ok": true]) == .llego && P.recibo(["ok": true, "repetido": true]) == .llego, "ok (o repetido) = llegó")
    revisa(P.recibo(nil) == .espera && P.recibo(["ok": false, "error": "El Hub está ocupado con ese mismo toque."]) == .espera, "sin señal u ocupado: espera y sale después")
    revisa(P.recibo(["ok": false, "definitivo": true, "error": "Eso cambió después de tu toque: míralo otra vez."]) == .no("Eso cambió después de tu toque: míralo otra vez.") && P.recibo(["ok": false, "definitivo": true]) == .no("No se pudo anotar."),
           "un no de verdad vuelve el botón con su porqué")
    let enc = try? JSONEncoder().encode(cola)
    revisa(enc.flatMap { try? JSONDecoder().decode([P.Hecho].self, from: $0) } == cola, "la cola se guarda y se lee igual (no se pierde al cerrar la app)")
}

print(fallos == 0 ? "\nTodo bien." : "\n\(fallos) fallo(s).")
exit(fallos == 0 ? 0 : 1)
