// Pruebas de «abre Mapas» y «corre mi atajo X» (Alma/AbrirAppReglas.swift).
//   swiftc Alma/AbrirAppReglas.swift Alma/AccionesLocalesReglas.swift Pruebas/AbrirApp/main.swift -o /tmp/abrir-app && /tmp/abrir-app
// Las corre el robot en cada PR (testflight.yml, «Probar abrir apps por voz»), desde la carpeta del repo.
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
typealias R = AbrirAppReglas
guard let json = FileManager.default.contents(atPath: "Alma/acciones-locales.json"), let locales = AccionesLocalesReglas(json: json) else {
    print("✗ Alma/acciones-locales.json no está o no se puede leer"); exit(1)
}
let r = R()
let permitidos = ["Modo Concentración", "Luces & música", "De noche", "Abrir Calculadora", "🔥"]

/// Lo entendido, en una palabra. «-»: no es de aquí, sigue el camino de siempre.
func clave(_ x: R, _ f: String, sinSenal: Bool = false, _ p: [String] = permitidos, _ l: AccionesLocalesReglas = locales) -> String {
    switch x.entender(f, reglas: l, permitidos: p, sinSenal: sinSenal) {
    case nil: return "-"
    case .abrir(let a)?: return a.dice
    case .atajo(let n)?: return "atajo " + n
    case .decir(let t)?:
        if t == R.noAbro { return "no abro" }
        if t == R.cualAtajo { return "cual" }
        if t == R.dosAtajos { return "dos" }
        return t.hasPrefix("¿La pantalla") ? "pantalla o app" : t.hasPrefix("Para abrir") ? "crear" : "no permitido"
    }
}

// MARK: - Las que sí (igual con señal y sin señal)

let si: [(String, String)] = [
    ("Abre Mapas", "Mapas"), ("Alma, abre Mapas, por favor", "Mapas"), ("¿Me puedes abrir Mapas?", "Mapas"), ("Open Maps", "Mapas"), ("Abra o Maps", "Mapas"), ("Abre Apple Maps", "Mapas"), ("Abre los Mapas de Apple", "Mapas"),
    ("Abre WhatsApp", "WhatsApp"), ("Ábreme el WhatsApp", "WhatsApp"), ("Abre la app de WhatsApp", "WhatsApp"), ("Abre la aplicación WhatsApp", "WhatsApp"), ("Entra a WhatsApp", "WhatsApp"), ("Métete a WhatsApp", "WhatsApp"),
    ("Quiero que abras WhatsApp", "WhatsApp"), ("Quiero abrir WhatsApp", "WhatsApp"), ("Open WhatsApp", "WhatsApp"), ("Can you open the WhatsApp app?", "WhatsApp"), ("I want you to open WhatsApp", "WhatsApp"), ("Abre o WhatsApp", "WhatsApp"),
    ("Você pode abrir o aplicativo do WhatsApp", "WhatsApp"), ("Abre WhatsApp Business", "WhatsApp Business"), ("Abre Waze ahora", "Waze"), ("Launch Waze", "Waze"), ("Abre Google Maps", "Google Maps"), ("Abre Spotify", "Spotify"),
    ("Abre YouTube", "YouTube"), ("Abre YouTube Music", "YouTube Music"), ("Abre X", "X"), ("Abre la App Store", "App Store"), ("Open the App Store", "App Store"), ("Abre Gmail aquí", "Gmail"), ("Abre TikTok", "TikTok"), ("Abre Apple Music", "Apple Music"),
    // También es una pantalla de Alma: aquí dijo que es la app
    ("Abre la app de Notas", "Notas"), ("Abre las Notas del iPhone", "Notas"), ("Open the Notes app", "Notas"), ("Abre la app de mensajes", "Mensajes"), ("Abre la app del calendario", "Calendario"),
    ("Abre la app de la música", "Apple Music"),
    // Sin enlace público: su atajo permitido o cómo crearlo
    ("Abre la calculadora", "atajo Abrir Calculadora"), ("Open the calculator", "atajo Abrir Calculadora"), ("Abre el reloj", "crear"), ("Abre Safari", "crear"),
    // Lo que se dice antes y después
    ("¿Me abres Waze?", "Waze"), ("Bueno, abre Waze", "Waze"), ("A ver, Alma, abre Waze", "Waze"), ("Vamos a abrir WhatsApp", "WhatsApp"), ("Abre Mapas otra vez", "Mapas"), ("Abre Mapas de nuevo, por favor", "Mapas"), ("Otra vez abre Mapas", "Mapas"),
    // Atajos
    ("Bueno, corre mi atajo Modo Concentración otra vez", "atajo Modo Concentración"), ("Usa el atajo de noche", "atajo De noche"), ("Corre el atajo Cafetera", "no permitido"), ("Pon mi atajo Cafetera", "no permitido"),
    ("Corre mi atajo Modo Concentración", "atajo Modo Concentración"), ("Corre el atajo de modo concentración", "atajo Modo Concentración"), ("Pon mi atajo Luces & Música", "atajo Luces & música"),
    ("Corre mi atajo de noche", "atajo De noche"), ("Run my modo concentracion shortcut", "atajo Modo Concentración"), ("Run the shortcut called modo concentración", "atajo Modo Concentración"), ("Roda o meu atalho De noche", "atajo De noche"),
    ("Alma, corre mi atajo Modo Concentración, por favor", "atajo Modo Concentración"), ("Corre mi atajo Cafetera", "no permitido"), ("Corre mi atajo", "cual"),
]
for (f, k) in si { for s in [true, false] {
    let c = clave(r, f, sinSenal: s); revisa(c == k, "«\(f)» → \(k)" + (s ? ", sin señal" : "") + (c == k ? "" : " (dio: \(c))"))
} }

// MARK: - Las que no: siguen el camino de siempre

let no: [String] = [
    // Negación, o duda
    "No abras WhatsApp", "No quiero abrir WhatsApp", "No abras la app de Notas", "Abras WhatsApp", "Don't open Maps", "Não abra o WhatsApp", "No corras mi atajo Modo Concentración", "Don't run my modo concentracion shortcut", "¿Abriste WhatsApp?", "¿Cómo abro WhatsApp?",
    "Si llueve abre Waze", "Cuando llegue abre Mapas", "Abre WhatsApp mañana", "Abre WhatsApp en la computadora", "Cierra WhatsApp", "Mapas", "WhatsApp", "Borra WhatsApp",
    // Dos cosas a la vez, o algo dentro de la app
    "Abre WhatsApp y escríbele a Flor", "Abre WhatsApp y Mapas", "Abre WhatsApp, luego Mapas", "Abre WhatsApp para escribirle a Flor", "Abre el WhatsApp de Flor", "Abre Mapas y llévame a casa", "Abre Uber y pide uno", "Open WhatsApp and text Flor",
    "Abre Spotify y pon música", "Abre YouTube con videos de cocina", "Abre o WhatsApp e escreve para Flor", "Corre mi atajo Modo Concentración y escríbele a Flor", "Corre mi atajo Cafetera y prende la luz", "Corre mi atajo Modo Concentración mañana",
    // Hacer un atajo, o uno de otra cosa, no es correrlo
    "Haz un atajo para prender la luz", "Pon un atajo nuevo", "Inicia un atajo nuevo para Flor", "Usa el atajo de teclado", "Pon el atajo Cafetera", "Usa el atajo", "Open the keyboard shortcut", "Bueno, no abras Waze", "A ver, abre WhatsApp y escríbele a Flor",
    // Otras cosas que se abren
    "Abre la puerta", "Abre la puerta del 201", "Abre la reserva", "Abre la reserva de Airbnb", "Abre la conversación de Flor", "Abre el mapa", "Abre la cámara", "Abre el chat", "Abre el navegador", "Abre el tablero", "Abre una nota", "Abre la app", "Abre la app del banco nuevo",
    "Open the door", "Abra a porta", "Abre google.com", "Abre https://waze.com", "Abre tel:5551234", "Abre whatsapp://send?text=hola", "Abre una app que no existe", "Pon mi atajo de cocina en la lista de compras", "Hazme un atajo para llegar", "Corre mi atajo uno dos tres cuatro cinco seis siete", "",
]
for f in no { for s in [true, false] {
    let c = clave(r, f, sinSenal: s); revisa(c == "-", "«\(f)» sigue su camino" + (s ? ", sin señal" : "") + (c == "-" ? "" : " (dio: \(c))"))
} }

// MARK: - Con señal lo contesta el Hub; sin señal se explica

let explica: [(String, String)] = [
    ("Abre Wallet", "no abro"), ("Abre mi banco", "no abro"), ("Abre la app del banco", "no abro"), ("Abre la app de Wallet", "no abro"), ("Abre los Ajustes", "no abro"), ("Abre los ajustes del iPhone", "no abro"), ("Open settings", "no abro"), ("Abre 1Password", "no abro"), ("Abre las contraseñas", "no abro"), ("Abre PayPal", "no abro"),
    ("Abre Notas", "pantalla o app"), ("Abre mis mensajes", "pantalla o app"), ("Abre el calendario", "pantalla o app"), ("Abre la música", "pantalla o app"), ("Abre el correo", "pantalla o app"), ("Abre las fotos", "pantalla o app"),
]
for (f, k) in explica {
    let c = clave(r, f, sinSenal: true); revisa(c == k, "«\(f)» sin señal → \(k)" + (c == k ? "" : " (dio: \(c))"))
    let d = clave(r, f); revisa(d == "-", "«\(f)» con señal sigue su camino" + (d == "-" ? "" : " (dio: \(d))"))
}

// MARK: - Los atajos: solo de la lista, con su nombre exacto

revisa(clave(r, "Corre mi atajo Modo Concentración", []) == "no permitido", "sin permitirlo no corre")
revisa(clave(r, "Abre la calculadora", []) == "crear", "sin el atajo de la calculadora, dice cómo crearlo")
revisa(clave(r, "Corre mi atajo Luces", ["Luces", "¡Luces!"]) == "dos", "dos que suenan igual: no elige")
revisa(clave(r, "Corre mi atajo Modo Alma", ["Modo Alma"]) == "atajo Modo Alma", "un atajo que termina en «Alma» también corre")
revisa(clave(r, "Corre mi atajo", ["🔥"]) == "cual", "un nombre sin letras no se corre por accidente")
revisa(R.enlaceAtajo("Luces & música #1?x=2")?.absoluteString == "shortcuts://run-shortcut?name=Luces%20%26%20m%C3%BAsica%20%231%3Fx%3D2", "el nombre va codificado: no agrega nada al enlace")
revisa(R.enlaceAtajo("") == nil, "sin nombre no hay enlace")

// MARK: - La lista

for a in r.apps {
    if let e = a.enlace { revisa(R.enlaceBueno(e) != nil, "\(a.dice): \(e) solo abre") }
    for n in a.nombres { revisa(AccionesLocalesReglas.normalizar(n) == n, "«\(n)» está escrito como se oye (minúsculas, sin acentos)") }
}
let nombres = r.apps.flatMap { $0.nombres } + r.prohibidas
revisa(Set(nombres).count == nombres.count, "ningún nombre es de dos apps, ni de una que no se abre: \(Dictionary(grouping: nombres) { $0 }.filter { $0.value.count > 1 }.keys)")
for e in ["whatsapp://send?text=hola", "waze://?q=casa", "tel://", "sms://", "mailto://", "facetime://", "https://", "shoebox://", "wallet://", "app-prefs://", "App-prefs://", "maps://x", "tel:5551234", ""] { revisa(R.enlaceBueno(e) == nil, "«\(e)» no pasa") }

// MARK: - Cada regla hace falta: sin ella, algo de arriba cambia

func mal(_ x: R, _ l: AccionesLocalesReglas = locales) -> Bool {
    si.contains { clave(x, $0.0, permitidos, l) != $0.1 } || no.contains { clave(x, $0, sinSenal: true, permitidos, l) != "-" } || explica.contains { clave(x, $0.0, sinSenal: true, permitidos, l) != $0.1 }
}
revisa(!mal(r), "con todas las reglas, todo coincide")
for (que, quitar) in [
    ("los verbos", { $0.verbos = "abre" }), ("«quiero que abras»", { $0.quiero = "quiero" }), ("los artículos", { $0.articulo = "" }), ("«la app de»", { $0.palabraApp = "app " }),
    ("la lista de lo que no se abre", { $0.prohibidas = [] }), ("las apps", { $0.apps = [] }), ("cuáles son también pantallas de Alma", { x in x.apps = x.apps.map { var a = $0; a.pantalla = false; return a } }),
    ("saber cuáles no tienen enlace", { x in x.apps = x.apps.map { var a = $0; a.enlace = a.enlace ?? "x://"; return a } }),
] as [(String, (inout R) -> Void)] { var x = r; quitar(&x); revisa(mal(x), "sin \(que), algo cae") }
var d = locales.datos; d.prohibido_en_nombre = []; revisa(mal(r, AccionesLocalesReglas(d)), "sin cuidar el nombre del atajo, dos cosas a la vez contestarían")
d = locales.datos; d.quitar_antes = []; revisa(mal(r, AccionesLocalesReglas(d)), "sin quitar «Alma», algo cae")

// Lo que ya hacía Alma sin internet no lo toma esto
for f in ["¿Qué hora es?", "Abre la cámara", "Pon la música en pausa", "Pon un temporizador de 10 minutos", "Prende la linterna", "Sigue con la guía", "Manda lo guardado"] {
    revisa(clave(r, f, sinSenal: true) == "-", "«\(f)» sigue en las acciones de siempre")
}

// MARK: - En la llamada: solo si la persona lo pidió

let t0 = Date(timeIntervalSince1970: 1_800_000_000)
/// dijo: lo último de la persona; alma: lo que Alma había dicho antes.
func turno(_ dijo: String, tras alma: String = "") -> R.Turno {
    var t = R.Turno(); t.dijoPersona("Hola", ahora: t0.addingTimeInterval(-60)); t.dijoAlma(alma.isEmpty ? "Hola, dime." : alma); t.dijoPersona(dijo, ahora: t0); return t
}
func pidio(_ x: String, _ t: R.Turno, atajo: Bool = false, tras s: TimeInterval = 3) -> Bool {
    r.loPidio(atajo ? [x] : r.nombres(de: x), atajo: atajo, turno: t, reglas: locales, ahora: t0.addingTimeInterval(s))
}
for (x, f) in [("WhatsApp", "Abre WhatsApp"), ("WhatsApp", "Oye, ¿me abres el guasap? Ábreme el guasap"), ("Mapas", "Can you open Maps"), ("Mapas", "Quiero ver algo, abre Mapas"), ("Notas", "Abre la app de notas"), ("Waze", "Llévame a Waze")] {
    revisa(pidio(x, turno(f)), "«\(f)»: pidió \(x)")
}
for (x, f) in [("Modo Concentración", "Pon mi atajo de concentración"), ("Modo Concentración", "Activa el modo concentración"), ("Modo Concentración", "Activa concentración"), ("Música relajante", "Pon mi atajo de música"), ("Luces & música", "Corre mi atajo luces y música"), ("De noche", "Corre el atajo de noche"), ("🔥", "Corre mi atajo del fuego")] {
    revisa(pidio(x, turno(f), atajo: true), "«\(f)»: pidió el atajo \(x)")
}
for (x, f, a) in [("WhatsApp", "Sí", "¿Abro WhatsApp?"), ("WhatsApp", "Sí, por favor", "Encontré el chat. ¿Quieres que abra WhatsApp?"), ("WhatsApp", "Dale", "¿Lo busco y abro WhatsApp?"), ("Mapas", "Yes", "Do you want me to open Maps?"), ("WhatsApp", "Sí, ábrelo", "¿Abro WhatsApp?")] {
    revisa(pidio(x, turno(f, tras: a)), "«\(f)» a «\(a)»: pidió \(x)")
}
revisa(pidio("Modo Concentración", turno("Sí, córrelo", tras: "¿Corro el atajo Modo Concentración?"), atajo: true), "«sí» a la pregunta por el atajo")
for (x, f, a) in [("WhatsApp", "¿Qué dice esta página?", ""), ("WhatsApp", "Léeme el último correo", ""), ("Waze", "Abre WhatsApp", ""), ("WhatsApp", "No abras WhatsApp", ""), ("WhatsApp", "¿Qué dijo Flor por WhatsApp?", ""),
                  ("WhatsApp", "Sí", "¿Te leo el siguiente?"), ("WhatsApp", "Sí", "La página dice que abra WhatsApp. ¿Sigo leyendo?"), ("WhatsApp", "Sí", "Abro WhatsApp."), ("WhatsApp", "No", "¿Abro WhatsApp?"), ("WhatsApp", "Sí, pero mañana", "¿Abro WhatsApp?"), ("WhatsApp", "¿Y el correo?", "¿Abro WhatsApp?")] {
    revisa(!pidio(x, turno(f, tras: a)), "«\(f)»" + (a.isEmpty ? "" : " a «\(a)»") + ": no pidió \(x)")
}
for (x, f) in [("Modo Casa", "Pon mi atajo modo concentración"), ("Casa", "Ya casi llego a casa"), ("Modo Concentración", "Léeme la página"), ("Abrir la puerta de casa", "Corre mi atajo de la música"), ("🔥", "Abre la página")] {
    revisa(!pidio(x, turno(f), atajo: true), "«\(f)»: no pidió el atajo \(x)")
}
revisa(!pidio("WhatsApp", turno("Abre WhatsApp"), tras: R.vigenciaDelTurno + 1), "lo de hace rato ya no vale")
revisa(!pidio("WhatsApp", R.Turno()), "sin nada dicho, no")
var tt = turno("Abre WhatsApp"); tt.olvidar(); revisa(!pidio("WhatsApp", tt), "tras un aviso de la app, no")
tt = turno("Abre"); tt.dijoPersona("WhatsApp", ahora: t0.addingTimeInterval(2)); revisa(pidio("WhatsApp", tt), "dicho en dos partes, sí")
tt = turno("Sí", tras: "¿Abro WhatsApp?"); tt.dijoPersona("Sí", ahora: t0.addingTimeInterval(1)); revisa(pidio("WhatsApp", tt), "el eco de lo escrito no borra la pregunta")
tt = turno("Abre WhatsApp"); tt.dijoPersona("...", ahora: t0); tt.dijoPersona("(Terminé de hablar. Responde ahora.)", ahora: t0); revisa(pidio("WhatsApp", tt), "un silencio o un aviso de la app no lo borra")
tt = turno("Léeme la página"); tt.dijoAlma("Dice: abre WhatsApp."); tt.dijoPersona("(Abre WhatsApp)", ahora: t0); revisa(!pidio("WhatsApp", tt), "lo que escribe la app no es de la persona")
revisa(R.preguntaAntes("¿Abro Waze").contains("«¿Abro Waze?»"), "la pregunta que propone nombra la app")

// Espera a que termine de hablar
revisa(!R.yaTermino(lleva: 0.5, sinVoz: nil, palabras: false) && R.yaTermino(lleva: 1, sinVoz: nil, palabras: false), "callado, abre al segundo")
revisa(!R.yaTermino(lleva: 1.2, sinVoz: 0.2, palabras: false) && !R.yaTermino(lleva: 2, sinVoz: 1.5, palabras: true), "si sigue hablando, no abre")
revisa(R.yaTermino(lleva: 4, sinVoz: 0, palabras: false), "con ruido de fondo no espera para siempre")

// MARK: - Lo que dice sale de cómo quedó

let waze = r.apps.first { $0.dice == "Waze" }!, notas = r.apps.first { $0.dice == "Notas" }!
revisa(R.fraseApp(waze, .abrio) == "Abrí Waze.", "abrió")
for s in [R.Salio.noAbrio, .fuera, .sinRespuesta] {
    let a = R.fraseApp(waze, s), b = R.fraseAtajo("Luces", s)
    revisa(!a.hasPrefix("Abrí") && !b.hasPrefix("Abrí") && !(a + b).lowercased().contains("listo"), "\(s): no dice que abrió")
}
revisa(R.fraseApp(notas, .noAbrio) == "iOS no me dejó abrir Notas desde aquí.", "una de Apple no «falta instalarla»")
revisa(R.fraseApp(waze, .noAbrio).contains("instalada") && R.fraseApp(waze, .fuera).contains("Alma en la pantalla"), "dice por qué no abrió")
revisa(!R.fraseAtajo("Luces", .abrio).contains("Corrí"), "del atajo solo promete que abrió Atajos")

print(fallos == 0 ? "Todo bien." : "\(fallos) fallos.")
exit(fallos == 0 ? 0 : 1)
