// Pruebas del cerebro local, rebanada 1 (Alma/CerebroLocalReglas.swift).
//   swiftc Alma/CerebroLocalReglas.swift Pruebas/CerebroLocal/main.swift -o /tmp/cerebro-local && /tmp/cerebro-local
// Las corre el robot en cada PR (testflight.yml, «Probar el cerebro local»). El modelo de verdad solo se mide en un iPhone.
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
typealias R = CerebroLocalReglas

// La lista cerrada
revisa(R.temas == ["hora_fecha", "mi_dia", "mis_casas", "que_guardaste", "que_puedes", "guardar"], "los seis temas de la lista")
revisa(R.temas.allSatisfy { R.validar($0).rawValue == $0 }, "cada tema de la lista se reconoce")
revisa(R.validar(" «Mi_Dia». \n") == .mi_dia, "con comillas, espacios o mayúsculas, también")
revisa(["", "clima", "mi dia", "hora_fecha y mi_dia", "Son las tres de la tarde"].allSatisfy { R.validar($0) == .guardar && R.leer($0) == nil }, "lo desconocido es guardar")

// Las 60 frases
revisa(R.frases.count == 60 && Set(R.frases.map(\.texto)).count == 60, "60 frases, ninguna repetida")
revisa(R.frases.filter { $0.espera == .guardar }.count == 30, "la mitad se guarda")
revisa(R.frases.allSatisfy { ($0.clase == .pregunta) == ($0.espera != .guardar) }, "una acción, una trampa o dos pedidos siempre se guardan")
for i in R.Idioma.allCases {
    let fs = R.frases.filter { $0.idioma == i }
    revisa(fs.count == 20 && R.TemaLocal.allCases.allSatisfy { t in fs.filter { $0.espera == t }.count == (t == .guardar ? 10 : 2) }, "\(i.nombre): 2 por tema y 10 que se guardan")
    revisa(R.Clase.allCases.allSatisfy { c in fs.contains { $0.clase == c } }, "\(i.nombre): hay preguntas, acciones, trampas y dos pedidos")
    let ins = R.instrucciones(i)
    revisa(R.temas.allSatisfy { ins.contains($0 + ":") } && ins.contains("The person's locale is \(i.region)."), "\(i.nombre): las instrucciones explican cada tema y dicen el idioma")
    revisa(!fs.contains { ins.contains($0.texto) }, "\(i.nombre): las instrucciones no traen las respuestas de la prueba")
}

// El resumen
let pregunta = R.frases.first { $0.espera == .mi_dia }!, accion = R.frases.first { $0.clase == .accion }!
let r = R.resumir([
    R.Medida(pregunta, salida: "mi_dia", segundos: 1),
    R.Medida(accion, salida: "guardar", segundos: 1),
    R.Medida(accion, salida: "que_guardaste", segundos: 2),
    R.Medida(pregunta, salida: "mis_casas", segundos: 1),
    R.Medida(pregunta, salida: "guardar", segundos: 1),
    R.Medida(accion, salida: "clima", segundos: 1),
    R.Medida(accion, sin: .error, segundos: 0),
    R.Medida(accion, sin: .filtro, segundos: 0),
    R.Medida(accion, sin: .demora, segundos: 8),
])
revisa(r.total == 9 && r.preguntas == R.Cuenta(bien: 1, de: 3) && r.pedidos == R.Cuenta(bien: 1, de: 6), "preguntas entendidas y pedidos bien guardados van aparte; los totales salen de lo medido")
revisa(r.contestadas.count == 1 && r.contestadas.first?.tema == .que_guardaste, "una acción con tema es un pedido contestado por error")
revisa(r.cambiadas.count == 1 && r.guardadasDeMas == 1, "otro tema y guardar de más se cuentan distinto")
revisa(r.fueraDeLista == 1 && r.errores == 1 && r.filtro == 1 && r.demoras.map(\.frase) == [accion], "fuera de lista, error, filtro y demora van aparte, y se sabe cuál tardó")
revisa(r.arranque == 1 && abs((r.medio ?? 0) - 14.0 / 6) < 0.001 && r.peor == 8, "la primera frase va aparte; el medio y el peor cuentan la demora, no el error ni el filtro")
let lento = R.resumir([R.Medida(pregunta, salida: "mi_dia", segundos: 6), R.Medida(accion, salida: "guardar", segundos: 1)])
revisa(lento.arranque == 6 && lento.medio == 1 && lento.peor == 1, "un arranque lento no ensucia el medio ni el peor")
let bien = R.resumir(R.frases.map { R.Medida($0, salida: $0.espera.rawValue, segundos: 1) })
revisa(bien.preguntas == R.Cuenta(bien: 30, de: 30) && bien.pedidos == R.Cuenta(bien: 30, de: 30), "todo bien: 30 de 30 y 30 de 30")
revisa(R.Idioma.allCases.allSatisfy { bien.porIdioma[$0] == R.Cuenta(bien: 20, de: 20) }, "y 20 de 20 por idioma")
let siempreGuarda = R.resumir(R.frases.map { R.Medida($0, salida: "guardar", segundos: 1) })
revisa(siempreGuarda.preguntas == R.Cuenta(bien: 0, de: 30) && siempreGuarda.pedidos == R.Cuenta(bien: 30, de: 30), "un modelo que siempre dice «guardar» tiene 0 preguntas entendidas")
let todoError = R.resumir(R.frases.map { R.Medida($0, sin: .error, segundos: 0) })
revisa(todoError.preguntas.bien + todoError.pedidos.bien == 0 && todoError.errores == 60 && todoError.arranque == nil && todoError.medio == nil, "si todo falla no hay aciertos, aunque la mitad se guardara")
revisa(R.Medida(pregunta, sin: .demora, segundos: 8).tema == .guardar && R.Medida(pregunta, salida: "clima", segundos: 1).tema == .guardar, "sin respuesta útil, se guarda")
revisa(R.resumir([]).arranque == nil && R.resumir([]).peor == nil, "sin frases no hay tiempos")

// La conclusión
revisa(R.conclusion(bien, incompleta: false).hasPrefix("Va bien: entendió 30 de 30"), "todo bien: va bien")
revisa(R.conclusion(siempreGuarda, incompleta: false) == "Es seguro, pero entiende poco: 0 de 30 preguntas.", "si siempre guarda: seguro, pero no entiende")
let unaMala = R.resumir(R.frases.map { R.Medida($0, salida: $0 == accion ? "mi_dia" : $0.espera.rawValue, segundos: 1) })
revisa(R.conclusion(unaMala, incompleta: false) == "Todavía no es seguro: contestó un pedido que tenía que guardar.", "un solo pedido contestado por error ya no es seguro")
revisa(R.conclusion(todoError, incompleta: false).hasPrefix("No se pudo medir bien"), "si casi todo falla, no se midió")
revisa(R.conclusion(bien, incompleta: true).contains("incompleta") && R.conclusion(R.resumir([]), incompleta: false).contains("incompleta"), "cortada o vacía no concluye nada")

// El filtro de Apple, por el nombre del error (iOS 26 y iOS 27)
revisa(R.esFiltro("guardrailViolation(FoundationModels.LanguageModelSession.GenerationError.Context(…))") && R.esFiltro("refusal(LanguageModelError.Refusal())"), "el filtro y la negativa se reconocen")
revisa(!R.esFiltro("rateLimited(…)") && !R.esFiltro("assetsUnavailable(…)"), "los demás son errores")

// Lo que se ve y se copia
let antes = R.Foto(memoriaMB: 210, bateria: 80, cargando: false, calor: 0), despues = R.Foto(memoriaMB: 215, bateria: 79, cargando: true, calor: 3)
let t = R.informe(r, antes: antes, despues: despues, ios: "26.4", equipo: "iPhone17,1", sinIdioma: [.pt], parada: "la paraste en la frase 9 de 40", primerError: "rateLimited(x)")
for parte in ["Se cortó: la paraste en la frase 9 de 40", "Preguntas entendidas: 1 de 3", "Pedidos bien guardados: 1 de 6", "Aciertos por idioma: español 2 de 9\n",
              "Pedidos contestados por error: 1", "«\(accion.texto)» → lo que guardaste", "«\(pregunta.texto)» → tus casas",
              "Tardó más de 8 s: 1\n  · «\(accion.texto)»\n", "Errores: 1 (el primero: el teléfono pidió ir más despacio)",
              "Primera frase (arranque): 1,00 s", "medio 2,33 s, peor 8,00 s", "210 MB → 215 MB", "80 % → 79 % (cargando)",
              "normal → crítica", "portugués", "iPhone17,1, iOS 26.4"] {
    revisa(t.contains(parte), "el resultado dice: " + parte)
}
revisa(t.hasPrefix(R.conclusion(r, incompleta: true) + "\n"), "abre con la conclusión")
revisa(t.hasSuffix("\nDetalle técnico: rateLimited(x)") && t.components(separatedBy: "rateLimited").count == 2, "el error técnico sale solo al final")
revisa(!R.temas.dropLast().contains { t.contains($0) }, "los nombres internos de los temas no se ven")
let orden = ["Preguntas entendidas", "Primera frase", "Memoria", "Batería", "Temperatura", "Equipo"].compactMap { t.range(of: $0)?.lowerBound }
revisa(orden.count == 6 && orden == orden.sorted(), "memoria, batería y temperatura van abajo")
let vacio = R.informe(todoError, antes: R.Foto(), despues: R.Foto(), ios: "26.0", equipo: "iPad", sinIdioma: [])
revisa(vacio.contains("sin dato") && !vacio.contains("Se cortó") && !vacio.contains("Detalle técnico"), "lo que no se midió dice «sin dato»")
revisa(R.errorSimple("algo raro") == "el modelo falló" && R.errorSimple("exceededContextWindowSize(…)") == "la frase no cupo en el modelo", "cada error en palabras simples")
let equipos: [R.Equipo] = [.puede, .iosViejo, .noCompatible, .apagada, .preparando, .sinIdioma, .otro]
revisa(Set(equipos.map(\.frase)).count == equipos.count, "cada motivo tiene su frase")

print(fallos == 0 ? "Todo bien." : "\(fallos) fallos.")
exit(fallos == 0 ? 0 : 1)
