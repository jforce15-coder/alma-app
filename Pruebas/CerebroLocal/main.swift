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
revisa(r.total == 9 && r.aciertos == 2, "solo acierta lo que el modelo eligió bien")
revisa(r.contestadas.count == 1 && r.contestadas.first?.tema == .que_guardaste, "una acción con tema es una acción contestada por error")
revisa(r.cambiadas.count == 1 && r.guardadasDeMas == 1, "otro tema y guardar de más se cuentan distinto")
revisa(r.fueraDeLista == 1 && r.errores == 1 && r.filtro == 1 && r.demoras == 1, "fuera de lista, error, filtro y demora van aparte")
revisa(abs((r.medio ?? 0) - 15.0 / 7) < 0.001 && r.peor == 8, "el medio y el peor: cuentan la demora, no el error ni el filtro")
let todoError = R.resumir(R.frases.map { R.Medida($0, sin: .error, segundos: 0) })
revisa(todoError.aciertos == 0 && todoError.errores == 60 && todoError.medio == nil, "si todo falla no hay aciertos, aunque la mitad se guardara")
revisa(R.Medida(pregunta, sin: .demora, segundos: 8).tema == .guardar && R.Medida(pregunta, salida: "clima", segundos: 1).tema == .guardar, "sin respuesta útil, se guarda")
revisa(R.resumir([]).peor == nil, "sin frases no hay tiempos")

// El filtro de Apple, por el nombre del error (iOS 26 y iOS 27)
revisa(R.esFiltro("guardrailViolation(FoundationModels.LanguageModelSession.GenerationError.Context(…))") && R.esFiltro("refusal(LanguageModelError.Refusal())"), "el filtro y la negativa se reconocen")
revisa(!R.esFiltro("rateLimited(…)") && !R.esFiltro("assetsUnavailable(…)"), "los demás son errores")

// Lo que se ve y se copia
let antes = R.Foto(memoriaMB: 210, bateria: 80, cargando: false, calor: 0), despues = R.Foto(memoriaMB: 215, bateria: 79, cargando: true, calor: 3)
let t = R.informe(r, antes: antes, despues: despues, ios: "26.4", equipo: "iPhone17,1", sinIdioma: [.pt], parada: "la paraste en la frase 9 de 40", primerError: "rateLimited")
for parte in ["Incompleta: la paraste en la frase 9 de 40", "Aciertos: 2 de 9", "Acciones contestadas por error: 1", "«\(accion.texto)» → que_guardaste",
              "1 por error, 1 por el filtro, 1 por demora, 1 fuera de la lista", "medio 2,14 s, peor 8,00 s", "210 MB → 215 MB", "80 % → 79 % (cargando)",
              "normal → crítica", "portugués", "iPhone17,1, iOS 26.4", "Primer error: rateLimited"] {
    revisa(t.contains(parte), "el resultado dice: " + parte)
}
let vacio = R.informe(todoError, antes: R.Foto(), despues: R.Foto(), ios: "26.0", equipo: "iPad", sinIdioma: [])
revisa(vacio.contains("sin dato") && !vacio.contains("Incompleta") && !vacio.contains("Primer error"), "lo que no se midió dice «sin dato»")
let equipos: [R.Equipo] = [.puede, .iosViejo, .noCompatible, .apagada, .preparando, .sinIdioma, .otro]
revisa(Set(equipos.map(\.frase)).count == equipos.count, "cada motivo tiene su frase")

print(fallos == 0 ? "Todo bien." : "\(fallos) fallos.")
exit(fallos == 0 ? 0 : 1)
