// Pruebas de lo que Alma hace sin internet (Alma/AccionesLocalesReglas.swift + Alma/acciones-locales.json).
//   swiftc Alma/AccionesLocalesReglas.swift Pruebas/AccionesLocales/main.swift -o /tmp/acciones-locales && /tmp/acciones-locales
// Las corre el robot en cada PR (testflight.yml, «Probar lo que Alma hace sin internet»), desde la carpeta del repo.
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
typealias R = AccionesLocalesReglas
guard let json = FileManager.default.contents(atPath: "Alma/acciones-locales.json"), let r = R(json: json) else {
    print("✗ Alma/acciones-locales.json no está o no se puede leer con la forma de AccionesLocalesReglas.Datos"); exit(1)
}

/// Lo entendido, en una palabra: así las frases de abajo se leen de un vistazo.
func clave(_ e: R.Entendido) -> String {
    switch e {
    case .guardar: return "guardar"
    case .decir(let t): return [R.faltaTiempo: "falta tiempo", R.suelta: "suelta", R.noEntendi: "corto"][t] ?? "charla"
    case .hacer(let a):
        switch a {
        case .hora: return "hora"
        case .fecha: return "fecha"
        case .queHago: return "que hago"
        case .queGuarde: return "que guarde"
        case .mandarGuardados: return "mandar guardados"
        case .borrarGuardados: return "borrar guardados"
        case .temporizadorPoner(let s, let n): return "poner \(s)" + (n.isEmpty ? "" : " " + n)
        case .temporizadorVer: return "ver"
        case .temporizadorQuitar(let c): return "quitar" + (c.isEmpty ? "" : " " + c)
        case .linterna(let on): return on ? "linterna si" : "linterna no"
        case .camara: return "camara"
        case .musicaParar: return "musica parar"
        case .musicaSeguir: return "musica seguir"
        case .musicaSiguiente: return "musica siguiente"
        case .guiaParar: return "guia parar"
        case .guiaSeguir: return "guia seguir"
        case .agenda(let m): return m ? "agenda manana" : "agenda hoy"
        case .llegadas(let m): return m ? "llegadas manana" : "llegadas hoy"
        case .salidas(let m): return m ? "salidas manana" : "salidas hoy"
        case .hospedados: return "hospedados"
        case .decisiones: return "decisiones"
        }
    }
}

// MARK: - Las que sí

let si: [(String, String)] = [
    ("¿Qué hora es?", "hora"),
    ("Alma, dime la hora, por favor", "hora"),
    ("What time is it?", "hora"),
    ("What's the time?", "hora"),
    ("Que horas são?", "hora"),
    ("¿Qué día es hoy?", "fecha"),
    ("¿A qué fecha estamos?", "fecha"),
    ("What day is it today?", "fecha"),
    ("Que dia é hoje?", "fecha"),
    ("¿Qué puedes hacer sin internet?", "que hago"),
    ("¿Qué puedes hacer?", "que hago"),
    ("What can you do offline?", "que hago"),
    ("O que você pode fazer sem internet?", "que hago"),
    ("¿Qué guardaste?", "que guarde"),
    ("Léeme mis pedidos guardados", "que guarde"),
    ("What did you save?", "que guarde"),
    ("O que você guardou?", "que guarde"),
    ("Manda lo guardado", "mandar guardados"), ("Mándame los pedidos guardados", "mandar guardados"), ("Send the saved requests", "mandar guardados"), ("Manda os pedidos guardados", "mandar guardados"),
    ("Borra lo guardado", "borrar guardados"), ("Borra lo que guardaste", "borrar guardados"), ("Delete my saved requests", "borrar guardados"),
    // Una respuesta suelta contesta a algo de antes: no se guarda (mandada después, confirmaría lo que hubiera pendiente)
    ("Sí", "suelta"), ("Sí, mándalo", "suelta"), ("Mándalo", "suelta"), ("Dale", "suelta"), ("Hazlo", "suelta"), ("La B", "suelta"), ("La segunda", "suelta"), ("Opción 2", "suelta"), ("Ajá", "suelta"),
    ("Cancela", "suelta"), ("No", "suelta"), ("Sí, claro", "suelta"), ("La que recomiendas", "suelta"), ("Yes, send it", "suelta"), ("Pode mandar", "suelta"), ("Está bien", "suelta"),
    // Ni el ruido ni una palabra sola: no llenan los 20 lugares
    ("Mmm", "corto"), ("Eh, este", "corto"), ("Para", "corto"), ("Sigue", "corto"), ("Stop", "corto"), ("Y la", "corto"),
    ("Pon un temporizador de 10 minutos", "poner 600"),
    ("Oye Alma, ¿me puedes poner un temporizador de diez minutos para la pasta?", "poner 600 pasta"),
    ("Pon un temporizador para la pasta de 10 minutos", "poner 600 pasta"),
    ("Temporizador de una hora y media", "poner 5400"),
    ("Ponme un temporizador de media hora", "poner 1800"),
    ("Pon un temporizador de hora y media", "poner 5400"),
    ("Pon un temporizador de treinta y cinco minutos", "poner 2100"),
    ("Pon un temporizador de 2 minutos y 30 segundos", "poner 150"),
    ("Pon un temporizador de 1.5 horas", "poner 5400"),
    ("Pon un temporizador de 10min", "poner 600"),
    ("Pon un temporizador de una hora con quince minutos", "poner 4500"),
    ("Set a timer for 5 minutes", "poner 300"),
    ("Set a ten minute timer for the eggs", "poner 600 eggs"),
    ("Start a timer for an hour and a half", "poner 5400"),
    ("Set a timer for twenty five minutes, please", "poner 1500"),
    ("Coloca um temporizador de vinte e cinco minutos", "poner 1500"),
    ("Coloca um temporizador de meia hora para o bolo", "poner 1800 bolo"),
    ("Pon un temporizador", "falta tiempo"),
    ("Set a timer", "falta tiempo"),
    ("Coloca um temporizador", "falta tiempo"),
    ("¿Cuánto le falta al temporizador?", "ver"),
    ("How much time is left on the timer?", "ver"),
    ("Quanto falta no temporizador?", "ver"),
    ("Quita el temporizador", "quitar"),
    ("Cancela el temporizador de la pasta", "quitar pasta"),
    ("Quita todos los temporizadores", "quitar todos"),
    ("Cancel the pasta timer", "quitar pasta"),
    ("Cancel all timers", "quitar todos"),
    ("Cancela o temporizador", "quitar"),
    ("Cancela todos os temporizadores", "quitar todos"),
    ("Prende la linterna", "linterna si"),
    ("Turn on the flashlight", "linterna si"),
    ("Turn the flashlight on", "linterna si"),
    ("Flashlight on", "linterna si"),
    ("Liga a lanterna", "linterna si"),
    ("Apaga la linterna", "linterna no"),
    ("Turn off the flashlight", "linterna no"),
    ("Turn the torch off", "linterna no"),
    ("Torch off", "linterna no"),
    ("Desliga a lanterna", "linterna no"),
    ("Abre la cámara", "camara"),
    ("Open the camera", "camara"),
    ("Abra a câmera", "camara"),
    ("Para la música", "musica parar"),
    ("Pon la música en pausa", "musica parar"),
    ("Pause the music", "musica parar"),
    ("Turn the music off", "musica parar"),
    ("Pare a música", "musica parar"),
    ("Sigue con la música", "musica seguir"),
    ("Que sigue la música", "musica seguir"),
    ("Resume the music", "musica seguir"),
    ("Continua a música", "musica seguir"),
    ("Siguiente canción", "musica siguiente"),
    ("Salta esta canción", "musica siguiente"),
    ("Next song", "musica siguiente"),
    ("Skip this song", "musica siguiente"),
    ("Próxima música", "musica siguiente"),
    ("Pula essa música", "musica siguiente"),
    ("Para la guía", "guia parar"),
    ("Cancela la navegación", "guia parar"),
    ("Stop the navigation", "guia parar"),
    ("Pare a navegação", "guia parar"),
    ("Sigue con la guía", "guia seguir"),
    ("¿Cómo sigue la ruta?", "guia seguir"),
    ("¿Cuál es el siguiente paso de la ruta?", "guia seguir"),
    ("¿Cuánto falta para llegar?", "guia seguir"),
    ("Resume the navigation", "guia seguir"),
    ("What's the next turn?", "guia seguir"),
    ("Continua a navegação", "guia seguir"),
    ("Quanto falta para chegar?", "guia seguir"),
    // Lo de hoy guardado (Hub Decisión 173): solo se lee
    ("¿Qué tengo hoy?", "agenda hoy"),
    ("Alma, ¿qué hay en mi agenda?", "agenda hoy"),
    ("Dime mi agenda de hoy", "agenda hoy"),
    ("La agenda", "agenda hoy"),
    ("¿Cómo está mi día?", "agenda hoy"),
    ("What's on my calendar today?", "agenda hoy"),
    ("What do I have today?", "agenda hoy"),
    ("O que eu tenho hoje?", "agenda hoy"),
    ("Minha agenda de hoje", "agenda hoy"),
    ("¿Qué tengo mañana?", "agenda manana"),
    ("¿Qué hay en mi agenda para mañana?", "agenda manana"),
    ("Mi agenda de mañana", "agenda manana"),
    ("What's on my schedule tomorrow?", "agenda manana"),
    ("O que tenho amanhã?", "agenda manana"),
    ("¿Quién llega hoy?", "llegadas hoy"),
    ("¿Qué llegadas hay hoy?", "llegadas hoy"),
    ("Las llegadas de hoy", "llegadas hoy"),
    ("Who's arriving today?", "llegadas hoy"),
    ("Quem chega hoje?", "llegadas hoy"),
    ("¿Quiénes llegan mañana?", "llegadas manana"),
    ("¿Cuántas llegadas tenemos mañana?", "llegadas manana"),
    ("Dime las llegadas de mañana", "llegadas manana"),
    ("Who is checking in tomorrow?", "llegadas manana"),
    ("Quem chega amanhã?", "llegadas manana"),
    ("¿Quién sale hoy?", "salidas hoy"),
    ("¿Qué salidas hay hoy?", "salidas hoy"),
    ("Dime las salidas de hoy", "salidas hoy"),
    ("Who is checking out today?", "salidas hoy"),
    ("Quem sai hoje?", "salidas hoy"),
    ("¿Quién se va mañana?", "salidas manana"),
    ("¿Cuántas salidas hay mañana?", "salidas manana"),
    ("Las salidas de mañana", "salidas manana"),
    ("Who's leaving tomorrow?", "salidas manana"),
    ("Quem sai amanhã?", "salidas manana"),
    ("¿Quién está hospedado?", "hospedados"),
    ("¿Qué casas están ocupadas hoy?", "hospedados"),
    ("Who is staying tonight?", "hospedados"),
    ("Quem está hospedado?", "hospedados"),
    ("¿Qué decisiones tengo pendientes?", "decisiones"),
    ("¿Cuántas decisiones me faltan?", "decisiones"),
    ("What decisions are pending?", "decisiones"),
    ("Quais decisões eu tenho?", "decisiones"),
    ("Hola", "charla"),
    ("Gracias, Alma", "charla"),
    ("Ok", "charla"),
    ("Adiós", "charla"),
]
for (f, k) in si { let c = clave(r.entender(f)); revisa(c == k, "«\(f)» → \(k)" + (c == k ? "" : " (dio: \(c))")) }
// Lo de hoy nunca va a una notificación: se sabe cuáles son
for (f, k) in si {
    guard case .hacer(let a) = r.entender(f) else { continue }
    let deHoy = ["agenda", "llegadas", "salidas", "hospedados", "decisiones"].contains { k.hasPrefix($0) }
    revisa(a.esDeLoDeHoy == deHoy, "«\(f)» " + (deHoy ? "es" : "no es") + " de lo de hoy")
}

// MARK: - Las que no: se guardan, no se hacen

let no: [String] = [
    // Negación
    "No pongas un temporizador de 10 minutos", "No prendas la linterna", "No apagues la linterna", "No pares la música", "No abras la cámara",
    "Don't set a timer for 5 minutes", "Don't turn on the flashlight", "Do not stop the music", "Não liga a lanterna", "Não coloca um temporizador de 5 minutos",
    // Dos cosas a la vez
    "Pon un temporizador de 10 minutos y prende la linterna", "Prende la linterna y escríbele a Flor", "Para la música y abre la cámara",
    "Pon un temporizador de 5 minutos para la pasta y apaga la música", "Set a timer for 5 minutes and stop the music", "Turn on the flashlight and call Flor",
    "Coloca um temporizador de 5 minutos e liga a lanterna", "Pon un temporizador de 10 minutos para escribirle a Flor que ya voy",
    "Quita el temporizador y pon otro de 5 minutos", "Set a timer for 5 minutes for eggs then text Flor",
    // Duda: habla de eso, pero no lo pide así
    "¿Qué hora es en Madrid?", "¿A qué hora llega el huésped?", "¿Qué día es la llegada de mañana?", "¿Pusiste un temporizador de 10 minutos?", "Si llueve pon un temporizador de 10 minutos",
    "Pon un temporizador a las 5", "Pon un temporizador de 1.500 segundos", "Pon un temporizador de 5 minutos 5 minutos", "Pon un temporizador de diez",
    "Prende la luz", "Prende la luz de la sala", "Compra una linterna", "Se rompió la cámara", "La cámara de la entrada no funciona", "Abre la puerta",
    "Pon una canción de cumpleaños para Flor", "Para mañana compra música", "¿Cómo pongo un temporizador?", "Guíame a casa", "Cuál es el siguiente paso del proyecto",
    "Sí le digo a Flor que venga", "No hay jabón en el 201",
    // Lo de hoy: preguntar sí, cambiar o mandar no
    "Escríbele al que llega hoy", "Cancela la llegada de hoy", "Agrega a mi agenda una reunión", "¿Quién llega hoy a la 1104?", "Avísale al equipo quién sale hoy",
    "Borra mi agenda de mañana", "Who is arriving today at 1104", "Toma la decisión de los colores", "Mueve la salida de hoy", "Dile a Ana quién llega mañana",
    // Pedidos de siempre
    "Escríbele a Flor que ya voy", "Llama a Recepción", "Anota que falta jabón en el 201", "Borra la reserva", "Send a message to Flor", "Manda un WhatsApp al equipo",
]
for f in no { let c = clave(r.entender(f)); revisa(c == "guardar", "«\(f)» se guarda" + (c == "guardar" ? "" : " (dio: \(c))")) }
revisa(r.entender("   ") == .guardar && r.entender("") == .guardar, "vacío: no hace nada")

// MARK: - «¿Los mando?»

// Frena todo, aunque ya pregunte por el grupo siguiente; un «no» solo, no
for f in ["Espera", "No, espera", "Espérate", "Cancela", "Cancélalos", "Para", "Páralos", "Stop"] { revisa(r.frena(f), "«\(f)» frena todo") }
for f in ["No", "No, gracias", "Ahora no", "Mejor no", "No no", "Sí", "Bórralos", "Gracias", "Para la música", "Cancela el temporizador"] { revisa(!r.frena(f), "«\(f)» no frena todo") }

// Ya van saliendo: qué los para
let paran: [(String, R.Negativa)] = [
    ("No", .clara), ("Espera", .clara), ("Cancela", .clara), ("No, espera", .clara), ("Para", .clara), ("Páralos", .clara), ("Stop", .clara), ("Mejor no", .clara), ("Ya no los mandes", .clara), ("Bórralos", .clara),
    ("No, dile que mejor mañana", .dudosa), ("Sí, sí", .ninguna), ("Sí", .ninguna), ("Gracias", .ninguna), ("¿Qué hora es?", .ninguna), ("Para la música", .ninguna), ("Pon un temporizador para la pasta", .ninguna),
]
for (f, q) in paran { let g = r.negativa(f); revisa(g == q, "«\(f)» → \(q)" + (g == q ? "" : ", salió \(g)")) }

let sobre: [(String, String)] = [
    ("Sí", "mandar"), ("Sí, claro", "mandar"), ("Sí, dale", "mandar"), ("Claro, mándalos", "mandar"), ("Sí, por favor, mándalos", "mandar"), ("Bueno, sí", "mandar"), ("Ok, sí", "mandar"), ("Hazlo", "mandar"),
    ("Sí, por favor", "mandar"), ("Claro que sí", "mandar"), ("Sí, mándalos todos ya", "mandar"), ("Eh, sí", "mandar"), ("Por supuesto que sí", "mandar"), ("Yes, send them", "mandar"), ("Sim", "mandar"), ("Pode mandar", "mandar"),
    ("No", "dejar"), ("No, gracias", "dejar"), ("Todavía no", "dejar"), ("Ahora no", "dejar"), ("No los mandes", "dejar"), ("No los borres", "dejar"), ("Déjalos guardados", "dejar"), ("Not yet", "dejar"), ("Ainda não", "dejar"),
    ("Bórralos", "borrar"), ("No, bórralos", "borrar"), ("Delete them", "borrar"), ("Apaga tudo", "borrar"),
    // Suena a sí o a no, pero no está claro: se pregunta otra vez, nunca va al Hub
    ("Sí, pero cambia la hora", "dudosa"), ("Sí, menos el primero", "dudosa"), ("Mándalos todos menos el último", "dudosa"), ("Manda solo el primero", "dudosa"), ("No, sí", "dudosa"), ("No sé", "dudosa"), ("Ajá", "dudosa"),
    ("Gracias", "dudosa"), ("Cancela", "dudosa"), ("La B", "dudosa"), ("El primero", "dudosa"), ("Creo que sí", "dudosa"), ("Pero no todos", "dudosa"),
    ("¿Qué hora es?", "otra"), ("Borra la reserva", "otra"), ("Escríbele a Flor que ya voy", "otra"), ("Anota que falta jabón en el 201", "otra"),
]
for (f, k) in sobre { let c = r.sobreGuardados(f).rawValue; revisa(c == k, "a «¿Los mando?», «\(f)» → \(k)" + (c == k ? "" : " (dio: \(c))")) }

// MARK: - Cada regla hace falta: sin ella, alguna frase de arriba cambia

func mal(_ x: R) -> Bool {
    si.contains { clave(x.entender($0.0)) != $0.1 } || no.contains { clave(x.entender($0)) != "guardar" } || sobre.contains { x.sobreGuardados($0.0).rawValue != $0.1 }
}
revisa(!mal(r), "con todas las reglas, todo coincide")
for (i, g) in r.datos.reglas.enumerated() {
    var d = r.datos; d.reglas.remove(at: i)
    revisa(mal(R(d)), "sin la regla «\(g.accion)» algo cae")
}
for i in r.datos.charla.indices { var d = r.datos; d.charla.remove(at: i); revisa(mal(R(d)), "sin la cortesía \(i + 1) algo cae") }
for q in ["dejar", "borrar"] { var d = r.datos; d.guardados[q] = []; revisa(mal(R(d)), "sin «\(q)» algo cae") }
do {
    var d = r.datos; d.prohibido_en_nombre = []; d.max_palabras_nombre = 50
    revisa(mal(R(d)), "sin cuidar el nombre del temporizador, dos cosas a la vez pasarían")
    d = r.datos; d.respuestas.si = []; revisa(mal(R(d)), "sin las palabras de sí algo cae")
    d = r.datos; d.respuestas.no = []; revisa(mal(R(d)), "sin las palabras de no algo cae")
    d = r.datos; d.respuestas.quizas = []; revisa(mal(R(d)), "sin los quizás algo cae")
    d = r.datos; d.respuestas.relleno = []; revisa(mal(R(d)), "sin el relleno algo cae")
    d = r.datos; d.respuestas.opciones = []; revisa(mal(R(d)), "sin «la B» algo cae")
    d = r.datos; d.respuestas.ruido = []; revisa(mal(R(d)), "sin el ruido algo cae")
    d = r.datos; d.y_media = []; revisa(mal(R(d)), "sin «y media» algo cae")
    d = r.datos; d.duraciones_fijas = [:]; revisa(mal(R(d)), "sin «media hora» algo cae")
    d = r.datos; d.unir_duracion = []; revisa(mal(R(d)), "sin unir «2 minutos y 30 segundos» algo cae")
    d = r.datos; d.quitar_antes = []; revisa(mal(R(d)), "sin quitar «Alma» algo cae")
    d = r.datos; d.quitar_despues = []; revisa(mal(R(d)), "sin quitar «por favor» algo cae")
}
// Una regla mal escrita no coincide con nada en silencio: se ve aquí.
for f in r.datos.reglas.flatMap({ $0.frases }) + r.datos.charla.flatMap({ $0.frases }) + r.datos.guardados.values.flatMap({ $0 }) + r.datos.respuestas.opciones where (try? NSRegularExpression(pattern: f)) == nil {
    revisa(false, "la regla «\(f)» no es una expresión válida")
}
revisa(R(json: Data("{}".utf8)) == nil, "un archivo de reglas roto no se usa (todo se guarda)")

// MARK: - Lo que dice sale del resultado

var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "America/Guatemala")!
let d1 = cal.date(from: DateComponents(year: 2026, month: 12, day: 23, hour: 15, minute: 5))!
revisa(R.fraseHora(d1, cal) == "Son las 3 y 5 de la tarde.", "la hora")
revisa(R.fraseHora(cal.date(from: DateComponents(year: 2026, month: 12, day: 23, hour: 0, minute: 0))!, cal) == "Son las 12 de la madrugada.", "medianoche")
revisa(R.fraseHora(cal.date(from: DateComponents(year: 2026, month: 12, day: 23, hour: 13, minute: 0))!, cal) == "Es la 1 de la tarde.", "la una")
revisa(R.fraseFecha(d1, cal) == "Hoy es miércoles 23 de diciembre de 2026.", "la fecha")
revisa(R.fraseLinterna(prendida: true, quedo: true, hay: true) == "Linterna prendida." && R.fraseLinterna(prendida: true, quedo: false, hay: true).hasPrefix("No pude"), "la linterna dice cómo quedó")
revisa(R.fraseLinterna(prendida: true, quedo: false, hay: false).contains("no tiene"), "sin linterna, lo dice")
revisa(R.fraseMusica(.musicaParar, ok: false, conectada: false).hasPrefix("No pude") && R.fraseMusica(.musicaParar, ok: true, conectada: true) == "Música en pausa.", "la música, igual")
revisa(R.fraseGuiaParar(habia: false, sigue: false) == "No hay una guía en curso." && R.fraseGuiaParar(habia: true, sigue: true).hasPrefix("No pude"), "la guía, igual")
revisa(R.fraseGuiaSeguir(activa: false, llego: false, destino: "", proximo: "", faltan: "", minutos: 0).contains("hace falta internet"), "empezar una guía necesita internet")
revisa(R.fraseGuiaSeguir(activa: true, llego: false, destino: "el parque", proximo: "Gira a la derecha.", faltan: "200 m", minutos: 4) == "La guía sigue hacia el parque. En 200 m: Gira a la derecha. Faltan 4 min.", "la guía dice el próximo paso")
revisa(!R.fraseTemporizador("No sé cuál quitar: pregúntale cuál (o «todos»).", puesto: false, error: false, avisos: true).contains("pregúntale"), "lo escrito para el modelo no se dice")
revisa(R.fraseTemporizador("Listo.", puesto: true, error: false, avisos: false).contains("deja Alma abierta") && R.fraseTemporizador("Listo.", puesto: true, error: false, avisos: true) == "Listo.", "sin permiso de avisos, dice que no sonaría cerrada")
revisa(R.limitado.contains("modo limitado") && R.limitado.contains(R.queHago) && !R.limitado.lowercased().contains("voz local"), "el modo limitado dice qué puede hacer")

print(fallos == 0 ? "Todo bien." : "\(fallos) fallos.")
exit(fallos == 0 ? 0 : 1)
