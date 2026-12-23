// Pruebas de «maneja el teléfono con la voz», parte 1 (Alma/TelefonoReglas.swift).
//   swiftc Alma/TelefonoReglas.swift Alma/AccionesLocalesReglas.swift Pruebas/Telefono/main.swift -o /tmp/telefono && /tmp/telefono
// Las corre el robot en cada PR (testflight.yml, «Probar maneja el teléfono»), desde la carpeta del repo.
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
typealias R = TelefonoReglas
guard let json = FileManager.default.contents(atPath: "Alma/acciones-locales.json"), let locales = AccionesLocalesReglas(json: json) else {
    print("✗ Alma/acciones-locales.json no está o no se puede leer"); exit(1)
}
let r = R()

/// Lo entendido, en pocas palabras. «-»: no es de aquí, sigue el camino de siempre.
func clave(_ f: String) -> String {
    switch r.entender(f, reglas: locales) {
    case nil: return "-"
    case .decir(let t)?: return t == R.aQuien ? "a quien" : t == R.queDigo ? "que digo" : t == R.cuantoBrillo ? "cuanto" : "decir"
    case .hacer(.llamar(let n, let v))?: return (v ? "facetime " : "llamar ") + n
    case .hacer(.mensaje(let n, let t, let w))?: return (w ? "whatsapp " : "sms ") + n + " | " + t
    case .hacer(.ir(let d, let m))?: return m.rawValue + " " + d
    case .hacer(.brillo(.subir))?: return "brillo +"
    case .hacer(.brillo(.bajar))?: return "brillo -"
    case .hacer(.brillo(.nivel(let v)))?: return "brillo \(Int((v * 100).rounded()))"
    }
}

// MARK: - Las que sí

let si: [(String, String)] = [
    // Llamar: solo cuando dice que es desde su teléfono, o «quiero llamar»
    ("Quiero llamar a Gabriel", "llamar gabriel"), ("Alma, quiero llamar a Gabriel López, por favor", "llamar gabriel lopez"), ("Quiero marcarle a mi mamá", "llamar mama"),
    ("Márcale a Gabriel desde mi teléfono", "llamar gabriel"), ("Llama a Flor desde mi celular", "llamar flor"), ("Llámale a Flor desde mi iPhone", "llamar flor"),
    ("Llama desde mi teléfono a Flor", "llamar flor"), ("Call Gabriel from my phone", "llamar gabriel"), ("I want to call Gabriel", "llamar gabriel"), ("Quero ligar para Gabriel", "llamar gabriel"),
    // FaceTime: Alma no hace FaceTime, no hace falta «desde mi teléfono»
    ("Hazle un FaceTime a Gabriel", "facetime gabriel"), ("FaceTime a mi mamá", "facetime mama"), ("FaceTime Gabriel", "facetime gabriel"), ("Llama a Flor por FaceTime", "facetime flor"),
    ("Videollamada a Flor por FaceTime", "facetime flor"),
    // Mensaje listo: con su canal, o «quiero escribirle»
    ("Mándale un mensaje a Gabriel desde mi teléfono que voy tarde", "sms gabriel | Voy tarde"),
    ("Mándale un mensaje desde mi teléfono a Gabriel que llego en diez minutos", "sms gabriel | Llego en diez minutos"),
    ("Escríbele a Flor desde mi WhatsApp que ya llegué", "whatsapp flor | Ya llegué"),
    ("Mándale un WhatsApp a Flor desde mi teléfono que ¿a qué hora salimos?", "whatsapp flor | ¿a qué hora salimos?"),
    ("Mándale un mensaje a Gabriel por SMS que estoy afuera, por favor", "sms gabriel | Estoy afuera"),
    ("Quiero escribirle a Gabriel que ya voy", "sms gabriel | Ya voy"), ("Quiero mandarle un WhatsApp a Flor que ya salí", "whatsapp flor | Ya salí"),
    ("Mándale un mensaje a Gabriel desde mi teléfono que abra WhatsApp", "sms gabriel | Abra WhatsApp"),
    ("Mándale un mensaje a Gabriel desde mi teléfono que le dije que sí", "sms gabriel | Le dije que sí"),
    // Ir a un lugar, en la app que dijo
    ("Llévame al aeropuerto en Waze", "waze aeropuerto"), ("Llévame a la oficina en Google Maps", "google oficina"), ("¿Cómo llego a Antigua en Mapas?", "apple antigua"),
    ("Abre Waze y llévame a la zona 10", "waze zona 10"), ("Abre Google Maps para ir a Cayalá", "google cayala"), ("Pon Waze rumbo a la casa de mi mamá", "waze casa de mi mama"),
    ("Take me to the airport in Waze", "waze the airport"), ("Navega a Cayalá con Waze", "waze cayala"),
    // Brillo
    ("Sube el brillo", "brillo +"), ("Más brillo", "brillo +"), ("Baja el brillo", "brillo -"), ("Bájale al brillo", "brillo -"), ("Brillo al máximo", "brillo 100"),
    ("Pon el brillo al cincuenta por ciento", "brillo 50"), ("Brillo al 30%", "brillo 30"), ("Brillo a la mitad", "brillo 50"), ("Brillo al mínimo", "brillo 5"),
    ("Pon el brillo al setenta y cinco", "brillo 75"), ("Turn up the brightness", "brillo +"),
    // Falta un dato
    ("Brillo al tope de la luna", "cuanto"), ("Hazle un FaceTime a Gabriel y a Flor", "a quien"),
]
for (f, quiere) in si { let es = clave(f); revisa(es == quiere, "«\(f)» → \(quiere)" + (es == quiere ? "" : " (salió: \(es))")) }

// MARK: - Las que no: siguen al Hub (Alma llama o escribe desde su número, o es otra cosa)

let no = [
    "Llama a Gabriel", "Llámale a Flor", "Márcale a Gabriel", "Mándale un mensaje a Gabriel que voy tarde", "Mándale un WhatsApp a Flor que ya llegué", "Dile a Gabriel que voy tarde",
    "Escríbele a Flor", "Llévame a casa", "Llévame al aeropuerto", "¿Cómo llego a Antigua?", "Abre Waze", "Abre Mapas",
    "Tengo que llamar a Gabriel mañana", "Quiero llamar a Gabriel mañana", "Quiero llamar a Gabriel y decirle que voy tarde", "Quiero hablar con Claudio", "Quiero llamar a Claudio",
    "Quiero llamar a Alma", "No le marques a Gabriel desde mi teléfono", "No subas el brillo", "Quiero llamar", "Llama a Gabriel desde mi teléfono y luego a Flor",
    "Llévame a la oficina y luego a casa en Waze", "¿Qué es el brillo?", "Pon música", "Abre WhatsApp y escríbele a Flor",
]
for f in no { let es = clave(f); revisa(es == "-", "«\(f)» no es de aquí" + (es == "-" ? "" : " (salió: \(es))")) }

// MARK: - Contactos

let agenda = [
    R.Contacto(nombre: "Gabriel López", pila: "Gabriel", apodo: "", telefonos: [("_$!<Home>!$_", "5555 0102"), ("_$!<Mobile>!$_", "+502 5555 0101")]),
    R.Contacto(nombre: "Gabriel Ruiz", pila: "Gabriel", apodo: "Gabo", telefonos: [("iPhone", "5555 0103")]),
    R.Contacto(nombre: "Flor Pérez", pila: "Flor", apodo: "", telefonos: [("_$!<Work>!$_", "(502) 5555-0104")]),
    R.Contacto(nombre: "Mamá", pila: "Mamá", apodo: "", telefonos: [("_$!<Mobile>!$_", "+34 555 010 105")]),
    R.Contacto(nombre: "Sin Teléfono", pila: "Sin", apodo: "", telefonos: []),
]
revisa(R.elegir("gabriel lopez", en: agenda) == .uno(nombre: "Gabriel López", numero: "+50255550101"), "el nombre completo gana y se usa el celular")
revisa(R.elegir("gabriel", en: agenda) == .varios(["Gabriel López", "Gabriel Ruiz"]), "dos Gabriel: pregunta el apellido")
revisa(R.elegir("gabo", en: agenda) == .uno(nombre: "Gabriel Ruiz", numero: "55550103"), "el apodo")
revisa(R.elegir("flor", en: agenda) == .uno(nombre: "Flor Pérez", numero: "50255550104"), "el nombre de pila, sin el celular usa el que hay")
revisa(R.elegir("mama", en: agenda) == .uno(nombre: "Mamá", numero: "+34555010105"), "sin acentos")
revisa(R.elegir("sin telefono", en: agenda) == .sinNumero("Sin Teléfono"), "sin número")
revisa(R.elegir("pedro", en: agenda) == .ninguno, "no está")
revisa(R.fraseEleccion(.varios(["Gabriel López", "Gabriel Ruiz"]), dicho: "gabriel") == "Tengo 2 con ese nombre. Dime el nombre con apellido.", "la frase de varios")
let frases = [R.fraseEleccion(.varios(["Gabriel López", "Gabriel Ruiz"]), dicho: "gabriel"), R.fraseEleccion(.sinNumero("Sin Teléfono"), dicho: "sin"), R.fraseEleccion(.ninguno, dicho: "pedro")].compactMap { $0 }
revisa(!frases.contains { $0.contains("López") || $0.contains("Ruiz") || $0.contains("Teléfono") }, "ninguna frase lleva un nombre de la agenda que la persona no dijo")

// MARK: - Enlaces: solo de aquí, y codificados

revisa(R.enlaceLlamar("+502 5555-0101", video: false)?.absoluteString == "tel:+50255550101", "tel: solo con dígitos")
revisa(R.enlaceLlamar("5555 0101;999#", video: false)?.absoluteString == "tel:55550101999", "nada de ; ni # (marcaría más)")
revisa(R.enlaceLlamar("+34 555 010 105", video: true)?.absoluteString == "facetime:+34555010105", "FaceTime")
revisa(R.enlaceLlamar("12", video: false) == nil, "un número muy corto no se llama")
revisa(R.enlaceMensaje("55550101", texto: "Voy tarde & ya", whatsapp: false, pais: "GT")?.absoluteString == "sms:55550101&body=Voy%20tarde%20%26%20ya", "sms con el texto codificado")
revisa(R.enlaceMensaje("5555 0101", texto: "Hola", whatsapp: true, pais: "GT")?.absoluteString == "whatsapp://send?phone=50255550101&text=Hola", "WhatsApp suma el país del teléfono")
revisa(R.enlaceMensaje("+34 555 010 105", texto: "Hola", whatsapp: true, pais: "GT")?.absoluteString == "whatsapp://send?phone=34555010105&text=Hola", "WhatsApp con +")
revisa(R.enlaceMensaje("555 010", texto: "Hola", whatsapp: true, pais: "GT")?.absoluteString == "whatsapp://send?text=Hola", "sin saber el país: la persona elige el chat")
revisa(R.enlaceIr("zona 10", .waze)?.absoluteString == "waze://?q=zona%2010&navigate=yes", "Waze")
revisa(R.enlaceIr("a&b=c", .apple)?.absoluteString == "maps://?daddr=a%26b%3Dc&dirflg=d", "un & del destino no agrega nada")
revisa(R.enlaceIr("cayala", .google)?.absoluteString == "comgooglemaps://?daddr=cayala&directionsmode=driving", "Google Maps")

// MARK: - Brillo

revisa(R.brilloNuevo(.subir, actual: 0.5) == 0.75 && R.brilloNuevo(.subir, actual: 0.9) == 1, "sube un cuarto, hasta 1")
revisa(R.brilloNuevo(.bajar, actual: 0.2) == 0.05, "nunca baja a negro")
revisa(R.fraseBrillo(0.75) == "Brillo al 75 por ciento.", "dice cómo quedó")

// MARK: - Las frases salen de cómo quedó

revisa(R.fraseLlamar("Flor", video: false, .abrio).contains("toca Llamar"), "la llamada la confirma la persona")
revisa(R.fraseMensaje("Flor", whatsapp: false, conNumero: true, .abrio).contains("tócale Enviar"), "el mensaje lo manda la persona")
revisa(!R.fraseMensaje("Flor", whatsapp: true, conNumero: true, .noAbrio).contains("Te dejé"), "no dice que lo dejó si no abrió")
revisa(R.fraseIr("cayala", .waze, .fuera).contains("desbloquea"), "fuera de la pantalla lo dice")

print(fallos == 0 ? "\nTodo bien." : "\n\(fallos) fallo(s).")
exit(fallos == 0 ? 0 : 1)
