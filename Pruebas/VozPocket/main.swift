// Pruebas de la voz gratis (Alma/VozPocketReglas.swift; Pocket TTS, Juan, 18-nov-2026).
//   swiftc Alma/FonemasES.swift Alma/VozKokoroReglas.swift Alma/VozPocketReglas.swift Pruebas/VozPocket/main.swift -o /tmp/voz-pocket
//   /tmp/voz-pocket <carpeta con tokenizer.model y bundle.json de Pocket>
// Las corre el robot en cada PR (testflight.yml, «Probar la voz gratis»): baja esos dos archivos chicos con su suma.
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
typealias G = VozPocketReglas
let carpeta = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "Modelos/Pocket")

// MARK: - El tokenizador: lo mismo que sentencepiece (los números salen de sentencepiece 0.2 con el tokenizer.model)

if let d = try? Data(contentsOf: carpeta.appendingPathComponent("tokenizer.model")), let tk = TokenizadorPocket(modelo: d) {
    revisa(tk.cuantas == 4000, "el tokenizador trae sus 4000 piezas")
    let casos: [(String, [Int64])] = [
        ("Hola Juan, ¿cómo vas?", [3393, 1470, 261, 302, 1142, 610, 296]),
        ("Ya revisé las limpiezas de mañana y todo está en orden.", [856, 2079, 463, 287, 1108, 1011, 265, 262, 260, 982, 269, 325, 314, 268, 1444, 264]),
        ("La huésped del 1104 llega el viernes a las 3:30 p. m.", [406, 1209, 1235, 661, 424, 293, 260, 344, 344, 320, 539, 570, 270, 2512, 281, 266, 287, 260, 490, 62, 490, 320, 304, 264, 260, 528, 264]),
        ("¡Qué maravilla! Ñandú, pingüino… «comillas».", [260, 198, 165, 629, 1602, 1430, 37, 260, 199, 149, 376, 424, 799, 261, 304, 873, 199, 192, 2295, 230, 132, 170, 260, 198, 175, 1304, 1764, 198, 191, 264]),
        ("Spacio AM 😀 100 %", [555, 1062, 355, 1169, 260, 244, 163, 156, 132, 260, 344, 320, 320, 260, 41]),
    ]
    for (t, esperado) in casos {
        let sale = tk.codificar(t)
        revisa(sale == esperado, "tokens de «\(t)»" + (sale == esperado ? "" : "\n    sale:   \(sale)\n    espera: \(esperado)"))
    }
    revisa(tk.codificar("") == [], "nada: sin tokens")
    let largo = "Hola Juan, ya revisé las limpiezas de mañana, hablé con Recepción Brunelo, confirmé la llegada del viernes, pedí las toallas nuevas y dejé listo el apartamento de la terraza para el fin de semana largo, y mañana temprano te mando la lista de lo que falta comprar para las tres llegadas del sábado, con los precios"
    let partes = G.trozos(largo) { tk.codificar(G.preparar($0).texto).count }
    revisa(partes.count >= 2 && partes.allSatisfy { tk.codificar(G.preparar($0).texto).count <= G.maxTokensPorTrozo }, "una oración larguísima, en trozos de hasta \(G.maxTokensPorTrozo) tokens")
    revisa(partes.joined(separator: " ").split(separator: " ") == largo.split(separator: " "), "los trozos no pierden palabras")
    // La oración entera (Juan, 25-nov-2026): las oraciones típicas de Alma (154-170 letras, con comas) entran en un trozo;
    // con 50 tokens se partían («…la de la terraza,» + «A las ocho de la noche.»).
    let tipicas = [
        "Hoy tienes tres llegadas en Brunelo, la del ciento cuatro a las tres de la tarde, la del doscientos uno a las cinco y la última, la de la terraza, a las ocho de la noche.",
        "Si quieres, le escribo a Recepción Brunelo para que tengan lista la llave, y te aviso en cuanto me contesten, así no tienes que estar pendiente del teléfono.",
        "Para esta noche hay dos cosas pendientes: confirmar la limpieza del apartamento de la terraza y responderle al dueño del once cero cuatro sobre el pago del mes.",
    ]
    let cuenta = { (s: String) in tk.codificar(G.preparar(s).texto).count }
    revisa(tipicas.allSatisfy { G.trozos($0, cuenta: cuenta) == [$0] } && cuenta(tipicas[0]) > 50,
           "una oración de Alma de hasta ~180 letras va entera al modelo (antes se partía en 50 tokens)")
    let oracionLarga = String(repeating: String(tipicas[0].dropLast()) + ", y ", count: 2) + "nada más."
    let tz = G.trozos(oracionLarga, cuenta: cuenta)
    let preparados = tz.enumerated().map { G.prepararTrozo($0.element, primero: $0.offset == 0, ultimo: $0.offset == tz.count - 1) }
    revisa(tz.count >= 2 && preparados.dropFirst().allSatisfy { $0.texto.first?.isLowercase == true || $0.texto.first?.isNumber == true }
           && preparados.dropLast().allSatisfy { !$0.texto.hasSuffix(".") } && preparados.last?.texto.hasSuffix(".") == true,
           "una oración larguísima: solo el primer trozo con mayúscula y solo el último con punto (sigue la misma lectura)")
} else { revisa(false, "se lee el tokenizer.model de \(carpeta.path)") }
revisa(TokenizadorPocket(modelo: Data([0x0a, 0x05, 0x01])) == nil, "un archivo roto no es un tokenizador")

// MARK: - bundle.json: los estados del modelo

if let d = try? Data(contentsOf: carpeta.appendingPathComponent("bundle.json")), let e = G.estados(d) {
    revisa(e.flujo.count == 18 && e.mimi.count == 56, "18 estados del modelo principal (6 capas) y 56 del decodificador")
    revisa(e.flujo[0].entrada == "state_0" && e.flujo[0].salida == "out_state_0" && e.flujo[0].forma == [2, 1, 1000, 16, 64] && e.flujo[0].relleno == "nan",
           "el primero: la caché de la capa 0, llena de NaN")
    revisa(e.flujo.contains { $0.tipo == "int64" } && e.mimi.contains { $0.tipo == "bool" }, "también hay int64 y bool")
} else { revisa(false, "se lee bundle.json de \(carpeta.path)") }
revisa(G.estados(Data("{\"sample_rate\": 16000}".utf8)) == nil, "otro modelo: no sirve")

// MARK: - El texto

revisa(G.preparar("  hola Juan\n").texto == "Hola Juan." && G.preparar("hola Juan").despues == 5, "mayúscula, punto y frase corta: 3 + 2 cuadros tras el fin")
revisa(G.preparar("¿Cómo vas con las limpiezas de hoy?") == ("¿Cómo vas con las limpiezas de hoy?", 3), "con signo final no se agrega punto; frase larga: 1 + 2")
revisa(G.preparar("   ").texto.isEmpty, "solo espacios: nada")
revisa(G.maxCuadros(tokens: 15) == 88 && G.maxCuadros(tokens: 0) == 25, "cuántos cuadros como mucho (como el modelo)")
revisa(G.trozos("  ") { $0.count } == [], "nada que decir: sin trozos")
revisa(G.prepararTrozo("hoy tienes tres llegadas,", primero: true, ultimo: false) == ("Hoy tienes tres llegadas,", G.despuesEntreTrozos)
       && G.prepararTrozo("a las ocho de la noche", primero: false, ultimo: true) == ("a las ocho de la noche.", 3)
       && G.prepararTrozo("la del ciento cuatro,", primero: false, ultimo: false) == ("la del ciento cuatro,", 1)
       && G.prepararTrozo("hola Juan", primero: true, ultimo: true) == G.preparar("hola Juan"),
       "a media oración: sin mayúscula nueva, sin punto y un solo cuadro tras el aviso de fin")
revisa(G.cabe(posicion: 250, tokens: 80) && G.cabe(posicion: 500, tokens: 40) && !G.cabe(posicion: 800, tokens: 40),
       "la memoria del modelo (1000 posiciones): una oración de Alma cabe con la voz; si no, empieza otra vez desde la voz")
revisa(!G.finValido(paso: 3, tokens: 15) && G.finValido(paso: 15, tokens: 15), "el aviso de fin no vale al empezar la frase")

// MARK: - Las voces que trae la app

for v in [G.claudio, G.maricarmen, G.alma, G.almaAguda, G.almaGrave] {
    let u = URL(fileURLWithPath: "Alma/Recursos/Voces/\(v.id).bin")
    let e = (try? Data(contentsOf: u)).flatMap { G.embeddings($0) }
    revisa(e != nil && e!.count / G.condicion > 100 && e!.count / G.condicion < 400, "la voz \(v.nombre) viene en la app (\(e.map { $0.count / G.condicion } ?? 0) filas de 1024)")
}
revisa(G.voz(.claudio) == G.claudio && G.voz(.maricarmen).nombre == "Maricarmen (gratis)", "cada personaje con su voz gratis")
revisa(G.voz(.alma).id == G.vozAlma(G.varianteAlma(UserDefaults.standard.string(forKey: G.claveVarianteAlma))).id && G.voz(.alma).personaje == .alma && G.voz(.alma).id != G.maricarmen.id,
       "Voz local conversacional: Alma con su propia voz gratis, distinta de la de Maricarmen")
let ea = (try? Data(contentsOf: URL(fileURLWithPath: "Alma/Recursos/Voces/alma_gratis.bin"))).flatMap { G.embeddings($0) }
let em = (try? Data(contentsOf: URL(fileURLWithPath: "Alma/Recursos/Voces/maricarmen_gratis.bin"))).flatMap { G.embeddings($0) }
revisa(ea != nil && em != nil && Array(ea!.prefix(G.condicion)) == Array(em!.prefix(G.condicion)) && ea! != em!,
       "la voz de Alma empieza con el mismo BOS del modelo y no es la de Maricarmen")

// MARK: - La voz de Alma: de fábrica la más grave y pausada (Juan, 25-nov-2026), o neutral o más aguda

revisa(G.varianteDeFabrica == .grave && G.varianteAlma(nil) == .grave && G.varianteAlma("") == .grave && G.varianteAlma("Z") == .grave,
       "quien no elige (o trae algo raro guardado) queda con la más grave y pausada (Juan, 25-nov-2026)")
revisa(G.varianteAlma("B") == .neutral && G.varianteAlma("A") == .aguda && G.varianteAlma("C") == .grave, "lo guardado → su variante")
revisa(G.VarianteAlma.allCases == [.grave, .neutral, .aguda] && G.VarianteAlma.grave.nombre == "Más grave y pausada (recomendada)"
       && G.VarianteAlma.neutral.nombre == "Neutral" && G.VarianteAlma.aguda.nombre == "Más aguda",
       "el selector: «Más grave y pausada (recomendada)» primero, luego «Neutral» y «Más aguda»")
revisa(G.voz(.alma, variante: .neutral) == G.alma && G.alma.id == "alma_gratis", "la neutral es alma_gratis (la de #187)")
revisa(G.voz(.alma, variante: .aguda).id == "alma_gratis_aguda" && G.voz(.alma, variante: .grave).id == "alma_gratis_grave",
       "elegir A o C cambia el archivo de voz de Alma")
revisa(G.VarianteAlma.allCases.allSatisfy { G.voz(.claudio, variante: $0) == G.claudio && G.voz(.maricarmen, variante: $0) == G.maricarmen },
       "la variante de Alma no toca a Claudio ni a Maricarmen")
revisa(G.vocesAlma.allSatisfy { $0.personaje == .alma } && Set(G.vocesAlma.map(\.id)).count == 3, "tres voces de Alma, distintas")
let ud = UserDefaults.standard, antes = ud.string(forKey: G.claveVarianteAlma)
ud.removeObject(forKey: G.claveVarianteAlma)
let sinElegir = G.voz(.alma)
ud.set("A", forKey: G.claveVarianteAlma); let conA = G.voz(.alma)
ud.set("C", forKey: G.claveVarianteAlma); let conC = G.voz(.alma)
ud.set("B", forKey: G.claveVarianteAlma); let conB = G.voz(.alma)
if let antes { ud.set(antes, forKey: G.claveVarianteAlma) } else { ud.removeObject(forKey: G.claveVarianteAlma) }
revisa(sinElegir == G.almaGrave && conA == G.almaAguda && conC == G.almaGrave && conB == G.alma,
       "toda la voz local de Alma (voz(.alma)) usa la variante guardada; sin elegir, la más grave y pausada")
let bins = G.vocesAlma.compactMap { voz -> [Float]? in
    (try? Data(contentsOf: URL(fileURLWithPath: "Alma/Recursos/Voces/" + voz.id + ".bin"))).flatMap { G.embeddings($0) }
}
revisa(bins.count == 3 && bins.allSatisfy { Array($0.prefix(G.condicion)) == Array(bins[0].prefix(G.condicion)) }
       && bins[0] != bins[1] && bins[0] != bins[2] && bins[1] != bins[2],
       "las tres voces de Alma: mismo BOS del modelo y cada una distinta")

// MARK: - Los silencios (Voz local conversacional)

let voz = [Float](repeating: 0.2, count: G.muestrasPorCuadro), mudo = [Float](repeating: 0, count: G.muestrasPorCuadro)
let susurro = [Float](repeating: 0.005, count: G.muestrasPorCuadro)   // callado (rms < 0,01), pero no cero: se ven los fundidos
let cuadros = { (c: [Float], n: Int) in Array(repeating: c, count: n).flatMap { $0 } }
var pu = G.Pulido()
let r1 = G.recortar(cuadros(susurro, 4) + voz + voz, &pu)
revisa(r1.count == 3 * G.muestrasPorCuadro && pu.hablo && pu.callado == 0 && r1[0] == 0 && r1[G.muestrasPorCuadro] == 0.2,
       "del silencio del inicio de la oración solo suena el último cuadro, con fundido de entrada (una pausa sola entre oraciones)")
let r2 = G.recortar(cuadros(susurro, 10) + voz, &pu)
let c = G.muestrasPorCuadro
revisa(G.maxCuadrosCallado == 3 && r2.count == (G.maxCuadrosCallado + 1) * c,
       "un silencio de 0,8 s a media oración suena 0,24 s (una pausa de coma, no de «vuelve a leer»)")
revisa(r2[2 * c - 1] == 0 && r2[2 * c] == 0 && r2[c - 1] == 0.005 && r2[3 * c] == 0.2 && r2[3 * c - 1] == 0.005,
       "en el corte, lo que suena se apaga y lo que sigue entra con fundido (sin golpe); sigue el último cuadro antes de la voz")
let r2b = G.recortar(cuadros(susurro, 2) + voz, &pu)
revisa(r2b.count == 3 * c && r2b[2 * c] == 0 && r2b[2 * c + G.muestras(G.segundosUnion)] == 0.2,
       "una pausa justo del largo de la cabeza: la voz que sigue entra con fundido")
_ = G.recortar(cuadros(susurro, 1), &pu)
let r3 = G.recortar(cuadros(susurro, 5), &pu)
revisa(r3.count == 1 * c && pu.callado == 6 && pu.pendiente != nil, "el silencio se cuenta de un trozo al otro (el último cuadro espera a la voz)")

// MARK: - Pulir cada oración: fundidos y nivel (Juan, 25-nov-2026: «sin saltos ni bajadas bruscas»)

func tono(_ amp: Float, _ seg: Double, desde: Int = 0) -> [Float] {
    (0..<Int(Double(G.hz) * seg)).map { amp * Float(sin(2 * Double.pi * 200 * Double($0 + desde) / Double(G.hz))) }
}
func rmsDb(_ a: ArraySlice<Float>) -> Float { 20 * log10(G.rms(Array(a)) + 1e-9) }
/// Lo que suena, de 6 en 6 cuadros (como llega del decodificador).
func porTrozos(_ a: [Float], _ f: ([Float]) -> [Float]) -> [Float] {
    stride(from: 0, to: a.count, by: 6 * c).flatMap { f(Array(a[$0..<Swift.min(a.count, $0 + 6 * c)])) }
}
var po = G.Pulido()
let en = tono(0.0669, 1.0)
let sale = porTrozos(en) { G.pulir($0, &po) } + G.cerrar(&po)
revisa(sale.count == en.count && sale.first == 0 && sale.last == 0,
       "cada oración entra y sale con fundido (\(G.segundosOracion) s) y no pierde nada")
revisa(abs(rmsDb(sale[4800..<19200]) - rmsDb(en[4800..<19200])) < 0.5, "la voz que ya está en el nivel queda igual (no se aplasta)")

// Una oración que empieza fuerte y se va apagando (lo que hace el modelo): el final sube, pero no queda plana.
var pn = G.Pulido()
let fuerte = tono(0.1, 1.5), suave = tono(0.1 / 3, 1.5, desde: fuerte.count)
let n1 = porTrozos(fuerte + suave) { G.nivelar($0, &pn) }
let caidaAntes = rmsDb(fuerte[24000...]) - rmsDb(suave[24000...]), caidaDespues = rmsDb(n1[24000..<36000]) - rmsDb(n1[60000...])
revisa(caidaAntes > 9 && caidaDespues > 1.5 && caidaDespues < 5, String(format: "la caída de volumen de 9,5 dB queda en %.1f dB (se nivela sin aplastar)", caidaDespues))
var pasoMax: Float = 0
let B = G.hz / 100, fs = fuerte + suave
for k in 1..<(n1.count / B) {
    let g = rmsDb(n1[(k * B)..<((k + 1) * B)]) - rmsDb(fs[(k * B)..<((k + 1) * B)])
    let g0 = rmsDb(n1[((k - 1) * B)..<(k * B)]) - rmsDb(fs[((k - 1) * B)..<(k * B)])
    pasoMax = Swift.max(pasoMax, abs(g - g0))
}
revisa(pasoMax < 0.5, String(format: "la ganancia se mueve despacio: como mucho %.2f dB cada 10 ms (sin bombeo)", pasoMax))
revisa(n1.allSatisfy { abs($0) <= 0.9 + 1e-4 }, "nada pasa de 0,9: sin recortes ni limitador")

// Tras una pausa, la oración que entra fuerte no se sube con la ganancia del final suave de la anterior.
var pp = G.Pulido()
let conPausa = suave + [Float](repeating: 0, count: G.hz * 3 / 10) + fuerte
let n2 = porTrozos(conPausa) { G.nivelar($0, &pp) }
let i0 = suave.count + G.hz * 3 / 10
let gFinSuave = rmsDb(n2[(suave.count - 2400)..<suave.count]) - rmsDb(suave[(suave.count - 2400)...])
let gEntrada = rmsDb(n2[i0..<(i0 + 240)]) - rmsDb(fuerte[0..<240])
revisa(gFinSuave > 3 && gEntrada < 0, String(format: "tras la pausa arranca con su propio nivel: el final suave sube %.1f dB y la entrada fuerte %.1f dB", gFinSuave, gEntrada))
var pg = G.Pulido()
let alto = porTrozos(tono(0.1 / 3, 1.0) + tono(0.85, 0.5, desde: G.hz)) { G.nivelar($0, &pg) }
revisa(alto.allSatisfy { abs($0) <= 0.9 + 1e-4 }, "si de golpe viene algo fuerte tras lo suave, la ganancia baja en ese bloque: nada pasa de 0,9")
revisa(G.yaTermino(eosVisto: true, fin: nil, callado: 10) && !G.yaTermino(eosVisto: false, fin: nil, callado: 30)
       && !G.yaTermino(eosVisto: true, fin: 40, callado: 30) && !G.yaTermino(eosVisto: true, fin: nil, callado: 9),
       "avisó el fin y lleva 0,8 s callado: terminó (no 5 s de nada hasta el tope)")
revisa(G.embeddings(Data(count: 1000)) == nil, "un archivo de otro tamaño no es una voz")
revisa(G.archivos.count == 6 && G.archivos.allSatisfy { $0.sha256.count == 64 && ($0.url.hasPrefix("https://huggingface.co/KevinAHM/pocket-tts-onnx/resolve/\(G.revision)/") || $0.url.hasPrefix(G.version)) },
       "lo que se baja: versión fija y suma de cada archivo")
revisa(G.archivos.first?.url == G.version + "pocket_es_flow_lm_main_q8.onnx", "el modelo principal, recuantizado, de la versión voz-gratis-1")
revisa(G.megas >= 120 && G.megas <= 135, "pesa unos 130 MB (\(G.megas))")
revisa(G.credito.contains("Kyutai") && G.credito.contains("KevinAHM") && G.credito.contains("CC-BY"), "el crédito de la licencia")

// MARK: - Para el oído: la oración larga respira (Juan, 25-nov-2026: «debería haber comas… micropausas»)

let larga = "Hoy tienes tres llegadas en Brunelo, la del ciento cuatro a las tres de la tarde, la del doscientos uno a las cinco y la última, la de la terraza, a las ocho de la noche."
revisa(G.grupos(larga) == ["Hoy tienes tres llegadas en Brunelo,", "la del ciento cuatro a las tres de la tarde,", "la del doscientos uno a las cinco,",
                           "y la última, la de la terraza,", "a las ocho de la noche."],
       "la oración larga en grupos: «…a las cinco,» y «y la última, la de la terraza,» (un grupo de 3 palabras va con el siguiente)")
revisa(G.paraElOido(larga) == "Hoy tienes tres llegadas en Brunelo, , la del ciento cuatro a las tres de la tarde, , la del doscientos uno a las cinco, , y la última, la de la terraza, , a las ocho de la noche.",
       "cada corte de grupo con coma doble (la marca que Pocket respeta)")
let casosOido: [(String, String, String)] = [
    ("Para esta noche hay dos cosas pendientes: confirmar la limpieza del apartamento de la terraza y responderle al dueño del once cero cuatro sobre el pago del mes.",
     "Para esta noche hay dos cosas pendientes, , confirmar la limpieza del apartamento de la terraza, , y responderle al dueño del once cero cuatro sobre el pago del mes.",
     "los dos puntos (un byte suelto para Pocket) → corte; antes de «y» en un pedazo largo"),
    ("Si quieres le escribo a Recepción Brunelo para que tengan lista la llave antes de las tres y media y te aviso cuando me contesten.",
     "Si quieres, le escribo a Recepción Brunelo, , para que tengan lista la llave antes de las tres y media, , y te aviso cuando me contesten.",
     "coma tras «Si quieres»; antes de «para que» y de «y»; «las tres y media» no se parte"),
    ("El total del mes es de treinta y cinco mil quetzales y ya quedó pagado ayer en la tarde.",
     "El total del mes es de treinta y cinco mil quetzales, , y ya quedó pagado ayer en la tarde.",
     "«treinta y cinco» no se parte; sí antes de la «y» que une dos ideas"),
    ("Revisé los pagos del mes y todo cuadra salvo el del dueño del once cero cuatro que pidió esperar hasta el viernes porque su banco cambió de sistema.",
     "Revisé los pagos del mes, , y todo cuadra salvo el del dueño del once cero cuatro, , que pidió esperar hasta el viernes, , porque su banco cambió de sistema.",
     "una oración larga sin ninguna coma: antes de «y», «que» y «porque»; «once cero cuatro» entero"),
    ("Mañana temprano la señora Marta revisa el apartamento grande de la terraza nueva del edificio antiguo del centro histórico.",
     "Mañana temprano la señora Marta revisa el apartamento grande, , de la terraza nueva del edificio antiguo del centro histórico.",
     "sin ningún corte natural y más de 14 palabras: cerca de la mitad, nunca tras «el», «de» o «la»"),
    ("Además tienes que confirmar la limpieza.", "Además, tienes que confirmar la limpieza.", "coma tras la frase de entrada"),
    ("Rosa llega primero y Marta la alcanza a las once.", "Rosa llega primero y Marta la alcanza a las once.", "una oración corta queda igual"),
    ("¿Quieres que le avise también al huésped, o prefieres hacerlo tú?", "¿Quieres que le avise también al huésped, o prefieres hacerlo tú?",
     "una pregunta va entera (el modelo ve el «?» desde el principio)"),
    ("Hola.", "Hola.", "lo corto queda igual"),
]
for (de, a, que) in casosOido {
    let sale = G.paraElOido(de)
    revisa(sale == a, que + (sale == a ? "" : "\n    sale:   \(sale)\n    espera: \(a)"))
}
let soloPalabras = { (s: String) in G.palabras(s).map(G.limpia).filter { !$0.isEmpty } }
revisa(([larga] + casosOido.map(\.0)).allSatisfy { soloPalabras(G.paraElOido($0)) == soloPalabras($0) }, "para el oído nunca cambia, quita ni agrega palabras o números")
revisa(G.paraElOido(larga).components(separatedBy: ", ,").count == 5 && !G.paraElOido(larga).contains(", , ,"), "una sola coma doble por corte")
revisa(G.grupos(larga).allSatisfy { G.palabras($0).count >= G.minPalabrasGrupo }, "ningún grupo de menos de 4 palabras")

// MARK: - El ruido

var gen = SystemRandomNumberGenerator()
let r = G.ruido(20000, usando: &gen)
let media = r.reduce(0, +) / Float(r.count), varianza = r.map { ($0 - media) * ($0 - media) }.reduce(0, +) / Float(r.count)
revisa(r.count == 20000 && abs(media) < 0.03 && abs(varianza - G.temperatura) < 0.05, "el ruido: media 0 y varianza 0,7 (\(media), \(varianza))")
revisa(G.ruido(7, temperatura: 0, usando: &gen) == [Float](repeating: 0, count: 7), "sin temperatura: ceros")

print(fallos == 0 ? "\nTodo bien." : "\n\(fallos) fallos.")
exit(fallos == 0 ? 0 : 1)
