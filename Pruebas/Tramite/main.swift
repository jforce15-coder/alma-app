// Pruebas del trámite de Los 4 con sus pasos (Hub Decisión 124): leer lo que manda el Hub, la pantalla de la acción que se
// minimiza, se cierra y retoma, las respuestas rápidas, fijar en la isla y el paso previo del Plan del trámite.
// Corren solas, sin iOS, desde la raíz:
//   swiftc Alma/TramiteReglas.swift Alma/TramitePlanReglas.swift Alma/ProgresoReglas.swift Alma/ActividadReglas.swift \
//     Alma/IslaFondoReglas.swift Pruebas/Tramite/main.swift -o /tmp/tramite && /tmp/tramite
// Las corre el robot en cada PR (testflight.yml, «Probar el trámite con sus pasos»).
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
typealias T = TramiteReglas
let t0 = Date(timeIntervalSince1970: 1_766_000_000)

/// Lo que manda el Hub (tramitesRevisar_): el trámite de la nacionalidad con el previo de los antecedentes.
func hub(estado: String, teToca: [String: Any]? = nil, hechos: Int = 1, ahora: Int = 1) -> [String: Any] {
    var d: [String: Any] = ["id": "tr:c4pabc-1", "pedido": "c4pabc-1", "que": "Trámite de la nacionalidad española", "estado": estado,
        "ahora": ahora, "hechos": hechos, "total": 4,
        "pasos": [["t": "Pedir los antecedentes penales de Guatemala", "estado": "listo", "previo": true, "toca": "pago"],
                  ["t": "Abrir la sede del Ministerio de Justicia", "estado": "los4", "previo": false, "toca": ""],
                  ["t": "Pagar la tasa 790", "estado": estado == "te_toca" ? "te_toca" : "los4", "previo": false, "toca": "pago"],
                  ["t": "Ir a la jura", "estado": "los4", "previo": false, "toca": "cita"]]]
    if let teToca { d["te_toca"] = teToca }
    return d
}

// 1 · Leer
do {
    let l = T.lista(["tramites": [hub(estado: "los4"), ["id": "malo"], ["id": "tr:x", "pedido": ""]]])
    revisa(l.count == 1 && l[0].pasos.count == 4 && l[0].pasos[0].previo && l[0].pasos[0].estado == .listo, "lee el trámite y descarta lo que no sirve")
    revisa(T.linea(l[0]) == "Paso 2 de 4 · Los 4" && abs(T.avance(l[0]) - 0.25) < 0.001, "en curso: «Paso 2 de 4 · Los 4» y la barra con los pasos listos")
    let tt = T.leer(hub(estado: "te_toca", teToca: ["i": 2, "t": "Pagar la tasa 790", "porque": "Paga tú: Los 4 nunca pagan", "abrir": "https://sede.agenciatributaria.gob.es"], ahora: 2))!
    revisa(tt.teToca?.paso == 2 && tt.teToca?.abrir?.host == "sede.agenciatributaria.gob.es" && T.linea(tt) == "Te toca a ti · Pagar la tasa 790", "te toca: el paso, el porqué y la página oficial")
    revisa(T.pagina("http://x.com") == nil && T.pagina("https://sede.gob.es@estafa.com/") == nil && T.pagina("https://sede.mjusticia.gob.es/x") != nil, "solo abre https y sin la @ escondida")
    revisa(T.Estado.allCases.map(\.texto) == ["Los 4", "Te toca a ti", "Listo", "Atorado"], "los cuatro estados de un paso, con las palabras del Hub")
}

// 2 · La pantalla de la acción: minimizar, cerrar y retomar
do {
    let tr = T.leer(hub(estado: "los4"))!
    let a = T.abrir(tr, ahora: t0)
    revisa(a.modo == .abierta && a.paso == 1, "abre en el paso de ahora")
    let m = T.cambiar(a, a: .minimizada, ahora: t0)
    revisa(T.leerRetomar(T.guardar(m)) == m, "lo que se guarda vuelve igual (solo el id, el paso y cómo estaba)")
    revisa(T.alVolver(m, tramites: [tr], ahora: t0.addingTimeInterval(60))?.modo == .minimizada, "minimizada sigue minimizada al volver (queda en la isla)")
    let c = T.cambiar(a, a: .cerrada, ahora: t0)
    revisa(T.alVolver(c, tramites: [tr], ahora: t0.addingTimeInterval(60))?.modo == .cerrada, "cerrada no se abre sola (y el trámite sigue)")
    let toca = T.leer(hub(estado: "te_toca", teToca: ["i": 2, "t": "Pagar la tasa 790", "porque": "Paga tú"], ahora: 2))!
    let v = T.alVolver(c, tramites: [toca], ahora: t0.addingTimeInterval(120))
    revisa(v?.modo == .abierta && v?.paso == 2, "si le tocó a Juan mientras estaba cerrada: abre en ese paso")
    var listo = tr; listo.estado = .listo
    revisa(T.alVolver(m, tramites: [listo], ahora: t0) == nil && T.alVolver(m, tramites: [], ahora: t0) == nil, "terminado o ya no está: no se retoma")
    revisa(T.alVolver(m, tramites: [tr], ahora: t0.addingTimeInterval(8 * 86400)) == nil, "lo guardado de hace más de 7 días ya no vale")
    revisa(T.leerRetomar("{\"id\":\"otra\",\"paso\":0,\"modo\":\"abierta\",\"ts\":0}".data(using: .utf8)) == nil, "un id que no es de trámite no se retoma")
}

// 3 · Respuestas rápidas (Abrir · Más tarde · Ya lo hice)
do {
    let pag = T.leer(hub(estado: "te_toca", teToca: ["i": 2, "t": "Pagar la tasa 790", "porque": "Paga tú", "abrir": "https://sede.agenciatributaria.gob.es"], ahora: 2))!
    revisa(T.rapidas(pag).map(\.texto) == ["Abrir", "Más tarde", "Ya lo hice"], "las tres respuestas, «Abrir» primero")
    if case .abrirPagina(let u)? = T.rapidas(pag).first { revisa(u.host == "sede.agenciatributaria.gob.es", "Abrir lleva a la página oficial") } else { revisa(false, "Abrir lleva a la página oficial") }
    let pes = T.leer(hub(estado: "te_toca", teToca: ["i": 0, "t": "Antecedentes", "porque": "Entra con tu cuenta", "rol": "navegador", "abrir": "https://x.gob.gt"], ahora: 0))!
    revisa(T.rapidas(pes).first == .abrirPestana("navegador"), "si un agente lo espera, Abrir lleva a su pestaña (ahí está la página lista)")
    let y = T.cuerpoYaLoHice(pag), ya = y?["tramite_ya"] as? [String: Any]
    revisa(y?["action"] as? String == "cuatro" && ya?["pedido"] as? String == "c4pabc-1" && ya?["paso"] as? Int == 2, "«Ya lo hice» va al Hub con el pedido y el paso")
    revisa(T.rapidas(T.leer(hub(estado: "los4"))!).isEmpty, "sin «te toca», no hay respuestas rápidas")
}

// 4 · Fijar en la isla (el mismo progreso_fijar) y la Actividad en vivo
do {
    let tr = T.leer(hub(estado: "los4"))!
    let f = T.cuerpoFijar(tr, fijar: true)
    revisa(f["action"] as? String == "progreso_fijar" && f["id"] as? String == "tr:c4pabc-1" && f["fijar"] as? Bool == true, "fijar manda progreso_fijar con el id del trámite")
    revisa(T.cuerpoFijar(tr, fijar: false)["fijar"] as? Bool == false && T.textoFijar(fijado: true) == "Quitar de la isla" && T.textoFijar(fijado: false) == "Fijar en la isla", "se quita igual")
    revisa(ProgresoReglas.idDe(URL(string: ProgresoReglas.enlace(id: tr.id))!) == tr.id, "el toque en la isla abre ese trámite")
    let etapa = ProgresoReglas.Etapa(k: "decision", t: "Te toca a ti", rol: "coordinador", quien: "Coordinador", n: 3, tono: "decision", frase: "Pagar la tasa 790", hecho: false, desvio: false)
    let act = ProgresoReglas.actividad([ProgresoReglas.Fijado(id: tr.id, corto: "Nacionalidad", etapa: etapa, quitarEn: nil)], ahora: t0, linea: [0, 0, 1, 3, 2, 2, 2], color: { _ in 0xFFFFFF })
    revisa(act?.teToca == true && ActividadReglas.alerta(antes: nil, ahora: act!, appActiva: false), "fijado y le toca: la Actividad en vivo pasa a «Te toca a ti» y alerta con la app cerrada")
    revisa(T.esTramite(tr.id) && !T.esTramite("p123"), "se distingue un trámite de un pedido")
}

// 5 · El paso previo en el Plan del trámite
do {
    let p = TramitePlanReglas.leer(["que": "La nacionalidad", "pasos": [["t": "Pedir los antecedentes penales de Guatemala", "previo": true, "nivel": "oficial"], ["t": "Abrir la sede", "nivel": "oficial"]]])!
    revisa(p.pasos[0].previo && TramitePlanReglas.marca(p.pasos[0]) == "Paso previo · empieza ya · Oficial" && TramitePlanReglas.marca(p.pasos[1]) == "Oficial", "el previo se marca («Paso previo · empieza ya»)")
    let pg = TramitePlanReglas.pagina(p, pareceSecreto: { _ in false })
    let pasos = pg?["pasos"] as? [[String: String]]
    revisa(pasos?[0]["previo"] == "si" && pasos?[1]["previo"] == nil, "«Empezar» manda el previo marcado")
}

print(fallos == 0 ? "Todo bien." : "\(fallos) fallaron.")
exit(fallos == 0 ? 0 : 1)
