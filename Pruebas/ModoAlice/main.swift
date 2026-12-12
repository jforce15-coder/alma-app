// Pruebas de la lógica pura del Modo Alice (Alma/AliceReglas.swift): el cortador de frases, el filtro de eco, la voz según
// los interruptores y el idioma, y la ruta del audio (micrófono del iPhone, audífonos en alta calidad).
//   swiftc Alma/AudioCalle.swift Alma/AliceReglas.swift Pruebas/ModoAlice/main.swift -o /tmp/modo-alice && /tmp/modo-alice
// Las corre el robot en cada PR (testflight.yml, «Probar el Modo Alice»).
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
typealias R = AliceReglas
let t0 = Date(timeIntervalSince1970: 1_800_000_000)
func en(_ s: Double) -> Date { t0.addingTimeInterval(s) }

// MARK: - Idiomas

revisa(R.idiomas.map { $0.codigo } == ["es", "en", "fr", "pt", "it", "de"], "los seis idiomas de Alice, en orden")
revisa(R.destino(nil) == "es" && R.oigo(nil, destino: "es") == "en", "de fábrica: oigo inglés y te lo digo en español")
revisa(R.oigo("es", destino: "es") == "en" && R.oigo("en", destino: "en") == "es", "lo que oye nunca es el mismo idioma al que traduce")
revisa(R.destino("ja") == "es" && R.oigo("xx", destino: "fr") == "en", "un idioma que no es de Alice vuelve al de fábrica")
revisa(R.vozAlma(nil) && !R.detectar(nil), "de fábrica: Voz de Alma encendida y Detectar solo apagado (Juan, 23-nov-2026)")
revisa(!R.vozAlma(false) && R.detectar(true), "lo que Juan elige se respeta")
revisa(R.codigo("eng") == "en" && R.codigo("spa") == "es" && R.codigo("pt-BR") == "pt" && R.codigo("de") == "de", "códigos de 2 y 3 letras y con región")
revisa(R.codigo("ja") == nil && R.codigo("english") == nil && R.codigo(nil) == nil, "lo que no es uno de los seis no cuenta")
revisa(R.esPropio(detectado: "es", destino: "es") && !R.esPropio(detectado: "en", destino: "es") && !R.esPropio(detectado: nil, destino: "es"),
       "lo que ya está en el idioma de Juan no se traduce ni se dice (solo si se detectó)")

// MARK: - Cortador (el chunker de Alice)

do {
    var c = R.Cortador(en(0))
    revisa(c.parcial("Good morning", ahora: en(0.3)).isEmpty, "dos palabras: inestables, no se corta nada")
    revisa(c.parcial("Good morning everyone, my name", ahora: en(0.8)) == ["Good morning everyone,"], "corta en la coma, deja 2 palabras inestables")
    revisa(c.parcial("Good morning everyone, my name is Sarah", ahora: en(1.0)).isEmpty, "lo ya cortado no se repite; sin corte todavía")
    revisa(c.cerrar("Good morning everyone, my name is Sarah.", ahora: en(1.5)) == "my name is Sarah.", "al cerrar sale lo que queda")
    revisa(c.hechas == 0, "tras cerrar empieza de cero")
}
do {
    var c = R.Cortador(en(0))
    let s = c.parcial("I will be your guide today and the tour starts here", ahora: en(0.5))
    revisa(s == ["I will be your guide today"], "corta antes de una conjunción («and»), con 3 palabras o más: \(s)")
}
do {
    var c = R.Cortador(en(0))
    let s = c.parcial("uno dos tres cuatro cinco seis siete ocho nueve diez once doce trece", ahora: en(0.5))
    revisa(s == ["uno dos tres cuatro cinco seis siete ocho nueve diez"], "a las 10 palabras corta aunque no haya pausa: \(s)")
}
do {
    var c = R.Cortador(en(0))
    revisa(c.parcial("the train to Florence leaves", ahora: en(1.0)).isEmpty, "antes de 2,4 s sin puntuación: espera")
    revisa(c.parcial("the train to Florence leaves from", ahora: en(2.6)) == ["the train to Florence"], "a los 2,4 s con 3 palabras o más estables: corta")
    revisa(c.parcial("the train to Florence leaves from", ahora: en(2.7)).isEmpty, "y vuelve a esperar")
}
do {
    var c = R.Cortador(en(0))
    revisa(c.parcial("Yes. OK so", ahora: en(0.2)) == ["Yes."], "un punto corta aunque sea una sola palabra")
    revisa(c.parcial("Hi", ahora: en(10)).isEmpty, "si el dictado se acorta, no se repite ni se rompe")
    revisa(c.cerrar("", ahora: en(11)) == nil, "cerrar sin nada nuevo no da frase vacía")
}
revisa(R.esConjuncion("Pero") && R.esConjuncion("weil") && R.esConjuncion("perché") && !R.esConjuncion("tren"), "conjunciones en los seis idiomas, con mayúscula o acento")

// MARK: - Filtro de eco

do {
    var f = R.FiltroEco()
    f.dijo("El tren a Florencia sale del andén seis.", ahora: en(0))
    revisa(f.descartarOido("el tren a Florencia sale", ahora: en(3)), "lo que Alma acaba de decir (≥ 50 % igual) se descarta: es su eco")
    revisa(!f.descartarOido("Il treno per Firenze parte", ahora: en(4)), "otra frase de verdad pasa")
    revisa(f.descartarOido("il treno per Firenze parte!", ahora: en(8)), "la misma frase repetida en 10 s se descarta")
    revisa(!f.descartarOido("Il treno per Firenze parte", ahora: en(20)), "pasados 10 s ya no cuenta como repetida")
    revisa(!f.descartarOido("el tren a Florencia sale", ahora: en(40)), "pasados 30 s, lo que dijo Alma ya no cuenta como eco")
}
do {
    var f = R.FiltroEco()
    f.dijo("Por favor, guarden sus boletos.", ahora: en(0))
    revisa(f.descartarTraducido("Por favor guarden sus boletos", ahora: en(5)), "ya traducida, ≥ 70 % igual a lo que dijo: no se dice otra vez")
    revisa(!f.descartarTraducido("El tranvía 28 sale de aquella esquina", ahora: en(5)), "una traducción nueva sí se dice")
    revisa(!f.descartarTraducido("Por favor, el tranvía sale de aquella esquina", ahora: en(5)), "con menos del 70 % igual, se dice")
}
do {
    var f = R.FiltroEco()
    revisa(f.descartarOido("  ...  ", ahora: en(0)), "puro ruido o puntuación: nada que traducir")
}

// MARK: - Voz según los interruptores y el idioma

revisa(R.voz(idioma: "fr", vozAlma: true, sinRed: false, almaPausada: false, pocketListo: true, almaLocalLista: false) == .alma, "Voz de Alma encendida: ElevenLabs en cualquier idioma")
revisa(R.voz(idioma: "es", vozAlma: false, sinRed: false, almaPausada: false, pocketListo: true, almaLocalLista: false) == .pocket, "apagada, en español: la voz local gratis")
revisa(R.voz(idioma: "es", vozAlma: false, sinRed: false, almaPausada: false, pocketListo: false, almaLocalLista: false) == .iphone, "en español sin la voz local bajada: la del iPhone")
revisa(R.voz(idioma: "en", vozAlma: false, sinRed: false, almaPausada: false, pocketListo: true, almaLocalLista: false) == .iphone, "apagada, en inglés (u otro): la del iPhone")
revisa(R.voz(idioma: "es", vozAlma: true, sinRed: true, almaPausada: false, pocketListo: true, almaLocalLista: false) == .pocket, "sin internet: la gratis aunque esté encendida la de Alma")
revisa(R.voz(idioma: "de", vozAlma: true, sinRed: false, almaPausada: true, pocketListo: true, almaLocalLista: false) == .iphone, "ElevenLabs en pausa (créditos, llave): la gratis")
revisa(R.voz(idioma: "es", vozAlma: false, sinRed: false, almaPausada: false, pocketListo: true, almaLocalLista: true) == .almaLocal, "cuando exista la voz oficial local de Alma, reemplaza a la gratis")
revisa(R.respaldo(de: .alma, idioma: "es", pocketListo: true, almaLocalLista: false) == .pocket && R.respaldo(de: .alma, idioma: "it", pocketListo: true, almaLocalLista: false) == .iphone,
       "si ElevenLabs no manda audio de una frase, sigue la gratis sin cortar")
revisa(R.respaldo(de: .pocket, idioma: "es", pocketListo: true, almaLocalLista: false) == .iphone, "si la local falla, la del iPhone")
revisa(R.ritmo(enCola: 0) == 1 && R.ritmo(enCola: 1) == 1 && R.ritmo(enCola: 3) == 1.2 && R.ritmo(enCola: 9) == 1.4, "ponerse al día: hasta 1,4× con frases esperando")

// MARK: - Ruta del audio

revisa(R.opciones.contains(.audifonos) && !R.opciones.contains(.manosLibres), "los audífonos como salida en alta calidad (A2DP), nunca manos libres (HFP)")
revisa(R.opciones.contains(.parlante) && !R.opciones.contains(.mezclar), "sin audífonos, a la bocina; no se mezcla con la música")
revisa(R.microfono == "MicrophoneBuiltIn", "pide el micrófono del iPhone")
let mic = R.Puerto(tipo: "MicrophoneBuiltIn", nombre: "Micrófono del iPhone")
let airpods = R.Puerto(tipo: "BluetoothA2DPOutput", nombre: "AirPods Pro de Juan")
revisa(R.corto(mic, dispositivo: "iPhone") == "iPhone" && R.corto(airpods, dispositivo: "iPhone") == "AirPods Pro", "«Oye: iPhone → Habla: AirPods Pro», sin el nombre de la persona")
revisa(R.corto(R.Puerto(tipo: "BluetoothA2DPOutput", nombre: "Bose QC45 de Ana"), dispositivo: "iPhone") == "Bose QC45", "otros audífonos: su nombre sin «de …»")
revisa(R.corto(R.Puerto(tipo: "Speaker", nombre: "Speaker"), dispositivo: "iPhone") == "Bocina" && R.corto(nil, dispositivo: "iPad") == "—", "sin audífonos: la bocina")
revisa(R.oyeTelefono(entrada: mic) && !R.oyeTelefono(entrada: R.Puerto(tipo: "BluetoothHFP", nombre: "AirPods")), "sabe si oye por el micrófono del teléfono")
revisa(R.calidadLlamada(salida: R.Puerto(tipo: "BluetoothHFP", nombre: "AirPods")) && !R.calidadLlamada(salida: airpods), "avisa si los audífonos bajaron a calidad de llamada")
revisa(R.lineaSoloOido(oigo: "fr", detectar: false) == "Oigo francés. Guarda el teléfono: sigo aunque lo bloquees.", "la línea de solo oído")

// MARK: - En línea (el Modo Alice dentro del inicio del Hub)

revisa(R.pedidoWeb([:]) == .pantalla && R.pedidoWeb(["que": "pantalla"]) == .pantalla, "sin «que» (o «pantalla»): la pantalla nativa de siempre")
revisa(R.pedidoWeb(["que": "encender"]) == .encender(destino: nil) && R.pedidoWeb(["que": "encender", "destino": "fr"]) == .encender(destino: "fr"),
       "encender, con destino opcional")
revisa(R.pedidoWeb(["que": "encender", "destino": "ja"]) == .encender(destino: nil), "un destino que no es de Alice no cuenta al encender")
revisa(R.pedidoWeb(["que": "destino", "destino": "EN"]) == .destino("en") && R.pedidoWeb(["que": "destino", "destino": "xx"]) == .nada
       && R.pedidoWeb(["que": "destino"]) == .nada, "cambiar el idioma: solo uno de los seis")
revisa(R.pedidoWeb(["que": "apagar"]) == .apagar && R.pedidoWeb(["que": "pausa"]) == .pausa && R.pedidoWeb(["que": "estado"]) == .estado
       && R.pedidoWeb(["que": "lista"]) == .lista && R.pedidoWeb(["que": "ajustes"]) == .ajustes && R.pedidoWeb(["que": "otra"]) == .nada,
       "apagar, pausa, estado, lista y ajustes; lo demás no hace nada")
revisa(!R.soloMarcoPrincipal(.pantalla) && R.soloMarcoPrincipal(.encender(destino: nil)) && R.soloMarcoPrincipal(.pausa),
       "lo que enciende o controla el micrófono, solo desde el marco principal")
do {
    let e = R.EstadoWeb(estado: "escuchando", destino: "es", oigo: "en", detectar: false, hablando: true, oye: "iPhone", habla: "AirPods",
                        aviso: nil, dichas: 3)
    let d = R.eventoEstado(e, conIdiomas: true)
    revisa(d["tipo"] as? String == "estado" && d["activo"] as? Bool == true && d["estado"] as? String == "escuchando"
           && d["destino"] as? String == "es" && d["oigo"] as? String == "en" && d["detectar"] as? Bool == false
           && d["hablando"] as? Bool == true && d["dichas"] as? Int == 3, "el evento estado lleva lo que la página pinta")
    let ruta = d["ruta"] as? [String: Any]
    revisa(ruta?["oye"] as? String == "iPhone" && ruta?["habla"] as? String == "AirPods", "la ruta: por dónde oye y por dónde habla")
    revisa(d["aviso"] is NSNull, "sin aviso va null")
    let ids = (d["idiomas"] as? [[String: Any]])?.compactMap { $0["codigo"] as? String }
    revisa(ids == ["es", "en", "fr", "pt", "it", "de"] && (d["idiomas"] as? [[String: Any]])?.first?["nativo"] as? String == "Español",
           "el primer estado tras encender trae los idiomas (código, nombre y nativo)")
    revisa(R.eventoEstado(e, conIdiomas: false)["idiomas"] == nil, "los demás estados, sin idiomas")
    var ap = e; ap.estado = "apagado"; ap.aviso = "Activa el micrófono"
    let da = R.eventoEstado(ap, conIdiomas: false)
    revisa(da["activo"] as? Bool == false && da["aviso"] as? String == "Activa el micrófono", "apagado: activo false y el aviso")
    revisa((try? JSONSerialization.data(withJSONObject: [d, da])) != nil, "el evento se puede mandar como JSON a la página")
}
do {
    let ls = [R.LineaWeb(id: 1, original: "Hello", traducida: "Hola", propia: false),
              R.LineaWeb(id: 2, original: "Where is", traducida: nil, propia: false),
              R.LineaWeb(id: 3, original: "Qué tal", traducida: "Qué tal", propia: true),
              R.LineaWeb(id: 4, original: "Blah", traducida: "", propia: false)]
    revisa(R.lineasNuevas(ls, emitidas: []).map { $0.id } == [1, 3], "solo las líneas ya traducidas (y las del idioma de Juan)")
    revisa(R.lineasNuevas(ls, emitidas: [1]).map { $0.id } == [3], "una línea no se manda dos veces")
    let el = R.eventoLinea(ls[0])
    revisa(el["tipo"] as? String == "linea" && el["id"] as? Int == 1 && el["original"] as? String == "Hello" && el["traducida"] as? String == "Hola"
           && el["propia"] as? Bool == false, "el evento linea: id, original, traducida y propia")
    revisa(R.eventoOyendo("Good mor")["texto"] as? String == "Good mor", "el evento oyendo")
    let n = R.eventoNivel(1.7, hablando: true)
    revisa(n["tipo"] as? String == "nivel" && n["nivel"] as? Double == 1 && n["hablando"] as? Bool == true, "el nivel nunca pasa de 1")
    revisa(R.eventoNivel(0.4567, hablando: false)["nivel"] as? Double == 0.46 && R.eventoNivel(-1, hablando: false)["nivel"] as? Double == 0,
           "el nivel redondeado a centésimas y nunca negativo")
}
do {
    var f = R.Freno(porSegundo: R.nivelPorSegundo)
    var pasan = 0
    for i in 0..<60 { if f.deja(en(Double(i) / 60)) { pasan += 1 } }   // 60 cuadros en un segundo
    revisa(pasan <= 10 && pasan >= 8, "el nivel: máximo 10 por segundo (\(pasan))")
    var o = R.Freno(porSegundo: R.oyendoPorSegundo)
    revisa(o.deja(en(0)) && !o.deja(en(0.1)) && abs(o.falta(en(0.1)) - 0.15) < 0.0001 && o.deja(en(0.26)), "lo que oye: máximo 4 por segundo, y sabe cuánto falta")
    o.reiniciar()
    revisa(o.deja(en(0.3)) && o.falta(en(0.3)) == 0.25, "reiniciado, deja pasar enseguida")
}

if fallos > 0 { print("\(fallos) fallaron"); exit(1) }
print("Todo bien")
