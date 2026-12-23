// Pruebas de la lógica pura del oído del Modo calle (Alma/OidoCalle.swift). Corren solas, sin iOS:
//   swiftc Alma/OidoCalle.swift Alma/JuntaVozReglas.swift Pruebas/OidoCalle/main.swift -o /tmp/oido && /tmp/oido
// Las corre el robot en cada PR (testflight.yml, «Probar el oído del Modo calle»).
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}

let tasa = 16000.0
/// Un trozo de seno (una voz de mentira) de `seg` segundos con esta amplitud.
func seno(_ amp: Float, seg: Double, hz: Double = 220) -> [Float] {
    (0..<Int(seg * tasa)).map { amp * Float(sin(2 * Double.pi * hz * Double($0) / tasa)) }
}
func pico(_ x: [Float]) -> Float { x.map { abs($0) }.max() ?? 0 }
func rms(_ x: [Float]) -> Float { (x.reduce(0) { $0 + $1 * $1 } / Float(max(1, x.count))).squareRoot() }

// MARK: - Ganancia

do {
    // Lo de Juan: audífonos Bluetooth, la voz al 1 % (pico 0,01). Trozos de 256 ms (4096 a 16 kHz).
    var g = GananciaCalle()
    var ultimo: [Float] = []
    for _ in 0..<8 { var t = seno(0.01, seg: 0.256); _ = g.procesar(&t, seg: 0.256); ultimo = t }
    revisa(g.ganancia > 10, "voz al 1 %: la ganancia sube (×\(g.ganancia))")
    revisa(pico(ultimo) > 0.1 && pico(ultimo) <= GananciaCalle.techo, "voz al 1 %: después llega a \(Int(pico(ultimo) * 100)) %, sin saturar")
    revisa(abs(rms(ultimo) - GananciaCalle.objetivo) < 0.01, "voz al 1 %: el RMS llega al objetivo (\(rms(ultimo)))")
}
do {
    var g = GananciaCalle()
    for _ in 0..<8 { var t = seno(0.001, seg: 0.256); _ = g.procesar(&t, seg: 0.256) }
    revisa(g.ganancia == GananciaCalle.maxima, "voz muy baja: la ganancia no pasa de ×20 (×\(g.ganancia))")
}
do {
    var g = GananciaCalle()
    var t = seno(0.9, seg: 0.256); let antes = t
    _ = g.procesar(&t, seg: 0.256)
    revisa(g.ganancia == 1 && t == antes, "voz fuerte: no se toca (×1)")
}
do {
    // Limitador: una voz baja con un golpe fuerte en medio del trozo.
    var g = GananciaCalle()
    var t = seno(0.005, seg: 0.256); t[2000] = 0.6
    _ = g.procesar(&t, seg: 0.256)
    revisa(pico(t) <= GananciaCalle.techo + 0.0001, "golpe fuerte: el limitador no deja pasar del techo (\(pico(t)))")
}
do {
    // Después de una voz fuerte, la ganancia vuelve a subir despacio (≈ 2 s) y en rampa (sin saltos).
    var g = GananciaCalle()
    var a = seno(0.3, seg: 0.256); _ = g.procesar(&a, seg: 0.256)
    var primera: (desde: Float, hasta: Float)?, seg = 0.0
    while primera == nil, seg < 4 {
        var b = seno(0.005, seg: 0.256); let r = g.procesar(&b, seg: 0.256); seg += 0.256
        if r.hasta > 1 { primera = r }
    }
    revisa(seg >= 1.5, "no sube enseguida después de una voz fuerte (empieza a los \(seg) s)")
    if let r = primera { revisa(r.desde == 1 && r.hasta > 1 && r.hasta < 2, "sube en rampa: de ×\(r.desde) a ×\(r.hasta)") }
    else { revisa(false, "la ganancia vuelve a subir antes de 4 s") }
    let antes = g.ganancia
    var c = seno(0.3, seg: 0.256); let r2 = g.procesar(&c, seg: 0.256)
    revisa(r2.desde == r2.hasta && r2.hasta < antes && pico(c) <= GananciaCalle.techo, "baja de golpe con la voz fuerte (sin saturar)")
}
do {
    var g = GananciaCalle()
    var t = [Float](repeating: 0, count: 4096)
    _ = g.procesar(&t, seg: 0.256)
    revisa(t.allSatisfy { $0 == 0 } && g.ganancia == 1, "micrófono mudo: sigue en cero (el vigía lo nota)")
}
do {
    // Intercalado (2 canales): las dos muestras de cada cuadro reciben la misma ganancia.
    var x: [Float] = [0.1, 0.2, 0.1, 0.2]
    x.withUnsafeMutableBufferPointer { GananciaCalle.aplicar($0.baseAddress!, cuenta: 2, paso: 2, desde: 2, hasta: 2) }
    revisa(x == [0.2, 0.4, 0.2, 0.4], "intercalado: los dos canales con la misma ganancia")
    let m = x.withUnsafeBufferPointer { GananciaCalle.medir($0.baseAddress!, cuenta: 2, paso: 2) }
    revisa(abs(m.pico - 0.2) < 1e-6, "medir: solo el primer canal")
}

// MARK: - Voces cortas (respaldo)

/// Pasa audio por el segmentador en cuadros de 20 ms y junta las voces que terminaron.
func segmentar(_ s: inout SegmentadorCalle, _ partes: [(amp: Float, seg: Double)]) -> [SegmentadorCalle.Voz] {
    var voces: [SegmentadorCalle.Voz] = []
    let cuadro = 0.02
    for p in partes {
        let n = Int((p.seg / cuadro).rounded())
        for _ in 0..<n {
            let r = p.amp / Float(2).squareRoot()   // RMS de un seno
            if let v = s.oir(rms: r, pico: p.amp, seg: cuadro) { voces.append(v) }
        }
    }
    return voces
}
let ruido: Float = 0.0004, voz: Float = 0.01

do {
    var s = SegmentadorCalle()
    let v = segmentar(&s, [(ruido, 1.0), (voz, 0.6), (ruido, 0.6)])
    revisa(v.count == 1 && v[0].corta, "«Alma» suelta (0,6 s tras 1 s de silencio): voz corta")
    if let x = v.first { revisa(abs(x.duracion - 0.6) < 0.05, "dura lo que la voz (\(x.duracion) s)") }
}
do {
    var s = SegmentadorCalle()
    let v = segmentar(&s, [(ruido, 1.0), (voz, 3.0), (ruido, 0.6)])
    revisa(v.count == 1 && !v[0].corta, "3 s seguidos (una conversación): no es voz corta")
}
do {
    var s = SegmentadorCalle()
    let v = segmentar(&s, [(ruido, 1.0), (voz, 0.15), (ruido, 0.6)])
    revisa(v.allSatisfy { !$0.corta }, "un golpe de 0,15 s: no es voz corta")
}
do {
    var s = SegmentadorCalle()
    let v = segmentar(&s, [(ruido, 1.0), (voz, 1.0), (ruido, 0.32), (voz, 0.6), (ruido, 0.6)])
    revisa(v.count == 2 && v[0].corta && !v[1].corta, "sin 0,4 s de silencio antes: la segunda no cuenta")
}
do {
    var s = SegmentadorCalle()
    let v = segmentar(&s, [(ruido, 1.0), (voz, 0.3), (ruido, 0.1), (voz, 0.3), (ruido, 0.6)])
    revisa(v.count == 1 && v[0].corta && abs(v[0].duracion - 0.7) < 0.05, "«Al… ma» con un hueco de 0,1 s: una sola voz")
}
do {
    // Lo de Juan: cinco «Alma» con una pausa corta (1,2 s), al 1 %.
    var s = SegmentadorCalle()
    var partes: [(amp: Float, seg: Double)] = [(ruido, 1.0)]
    for _ in 0..<5 { partes += [(voz, 0.5), (ruido, 1.2)] }
    let v = segmentar(&s, partes)
    revisa(v.count == 5 && v.allSatisfy { $0.corta }, "cinco «Alma» con pausa: cinco voces cortas (\(v.count))")
}
do {
    // Un ruido que no se va (el metro): termina siendo fondo y no dispara voces cortas.
    var s = SegmentadorCalle()
    let v = segmentar(&s, [(ruido, 1.0), (voz, 60), (voz, 1.0)])
    revisa(v.allSatisfy { !$0.corta }, "ruido constante: nunca es voz corta")
}
do {
    var s = SegmentadorCalle()
    _ = segmentar(&s, [(ruido, 1.0)])
    s.reiniciar()
    let v = segmentar(&s, [(voz, 0.5), (ruido, 0.6)])
    revisa(v.allSatisfy { !$0.corta }, "recién vuelto a esperar: hace falta silencio antes (no la cola de la voz de Alma)")
}

// MARK: - Decidir el respaldo

do {
    let v = SegmentadorCalle.Voz(duracion: 0.6, silencioAntes: 1, pico: 0.01, corta: true)
    revisa(RespaldoCalle.revisar(v, ahora: 100, esperando: true, dictadoEnTelefono: true, ultimoGatillo: nil, finUltima: nil), "voz corta sin detector: al dictado")
    revisa(!RespaldoCalle.revisar(v, ahora: 100, esperando: true, dictadoEnTelefono: true, ultimoGatillo: 99.5, finUltima: nil), "el detector ya la oyó: no se repite")
    revisa(RespaldoCalle.revisar(v, ahora: 100, esperando: true, dictadoEnTelefono: true, ultimoGatillo: 90, finUltima: nil), "el detector se disparó hace rato: sí va")
    revisa(!RespaldoCalle.revisar(v, ahora: 100, esperando: true, dictadoEnTelefono: true, ultimoGatillo: nil, finUltima: 98.5), "menos de 2 s desde la última revisión: no")
    revisa(RespaldoCalle.revisar(v, ahora: 100, esperando: true, dictadoEnTelefono: true, ultimoGatillo: nil, finUltima: 97.9), "más de 2 s: sí")
    revisa(!RespaldoCalle.revisar(v, ahora: 100, esperando: false, dictadoEnTelefono: true, ultimoGatillo: nil, finUltima: nil), "no está esperando «Alma»: no")
    revisa(!RespaldoCalle.revisar(v, ahora: 100, esperando: true, dictadoEnTelefono: false, ultimoGatillo: nil, finUltima: nil), "dictado con internet: no (no se manda audio por cada voz)")
    var larga = v; larga.corta = false
    revisa(!RespaldoCalle.revisar(larga, ahora: 100, esperando: true, dictadoEnTelefono: true, ultimoGatillo: nil, finUltima: nil), "voz larga: no")
    revisa(RespaldoCalle.segundosParaDictado(v) <= 3 && RespaldoCalle.segundosParaDictado(v) >= v.duracion + SegmentadorCalle.cola, "al dictado va la voz entera, sin pasar de 3 s")
}

// MARK: - La pista de los audífonos

revisa(PistaCalle.audifonosBajos(esAudifono: true, picoVoz: 0.06), "audífonos y la voz al 6 % con ganancia: pista")
revisa(!PistaCalle.audifonosBajos(esAudifono: true, picoVoz: 0.3), "audífonos y la voz al 30 %: sin pista")
revisa(!PistaCalle.audifonosBajos(esAudifono: false, picoVoz: 0.02), "micrófono del iPhone: sin pista")
revisa(!PistaCalle.audifonosBajos(esAudifono: true, picoVoz: nil), "sin voz reciente: sin pista")

// MARK: - La revisión de «Alma» por el dictado (TestFlight 142: no contestaba en 3,5 s)

do {
    typealias V = VerificacionCalle
    revisa(V.decidir(oyoAlma: true, oyoOtraCosa: false, fin: .sigue, porRespaldo: false, lleva: 0.4) == .confirmar, "el dictado oyó «Alma»: señal")
    revisa(V.decidir(oyoAlma: false, oyoOtraCosa: false, fin: .sigue, porRespaldo: false, lleva: 1) == .esperar, "todavía no contesta (1 s): espera")
    revisa(V.decidir(oyoAlma: false, oyoOtraCosa: false, fin: .sigue, porRespaldo: false, lleva: 3.6) == .aceptarSinConfirmar, "detector y el dictado no contestó en 3,5 s: se acepta sin confirmar")
    revisa(V.decidir(oyoAlma: false, oyoOtraCosa: false, fin: .fallo, porRespaldo: false, lleva: 0.5) == .aceptarSinConfirmar, "detector y el dictado falló: se acepta sin confirmar")
    revisa(V.decidir(oyoAlma: false, oyoOtraCosa: false, fin: .sigue, porRespaldo: true, lleva: 3.6) == .descartar, "respaldo y el dictado no contestó: nada (sin confirmar despertaría con cada tos)")
    revisa(V.decidir(oyoAlma: false, oyoOtraCosa: false, fin: .fallo, porRespaldo: true, lleva: 0.5) == .descartar, "respaldo y el dictado falló: nada")
    revisa(V.decidir(oyoAlma: false, oyoOtraCosa: true, fin: .termino, porRespaldo: false, lleva: 0.6) == .descartar, "el dictado contestó otras palabras: no era «Alma»")
    revisa(V.decidir(oyoAlma: false, oyoOtraCosa: false, fin: .termino, porRespaldo: false, lleva: 0.6) == .descartar, "el dictado dijo que no oyó voz: nada")
    revisa(V.decidir(oyoAlma: false, oyoOtraCosa: true, fin: .sigue, porRespaldo: false, lleva: 3.6) == .descartar, "a los 3,5 s ya dio otras palabras sin «Alma»: no era «Alma»")
}
do {
    var l = LatenciaCalle()
    revisa(l.media == nil && l.texto.contains("todavía"), "latencia: sin medir")
    l.anotar(ms: 600); l.anotar(ms: 800); l.anotarLenta()
    revisa(l.ultima == 800 && l.media == 700 && l.lentas == 1, "latencia: la última, la media y las lentas aparte")
    revisa(l.texto == "el dictado tarda 800 ms (media 700 ms de 2) · 1 sin contestar a tiempo", "latencia en el diagnóstico: «\(l.texto)»")
}

// MARK: - La frase después de «Alma»

do {
    typealias P = PedidoCalle
    revisa(P.paso(pide: "", quieto: 4.9, lleva: 4.9, cerro: false, aviso: false) == .sigue, "solo «Alma»: a los 4,9 s sigue escuchando (al menos 5 s)")
    revisa(P.paso(pide: "", quieto: 6.1, lleva: 6.1, cerro: false, aviso: false) == .rendirse, "solo «Alma»: a los 6 s se rinde")
    revisa(P.paso(pide: "", quieto: 7, lleva: 7, cerro: false, aviso: true) == .sigue, "un aviso espera 8 s")
    revisa(P.paso(pide: "anota pan", quieto: 0.5, lleva: 2, cerro: false, aviso: false) == .sigue, "con pedido y sin pausa: sigue")
    revisa(P.paso(pide: "anota pan", quieto: 1.5, lleva: 2, cerro: false, aviso: false) == .sigue, "con pedido, 1,5 s quieto todavía no corta (3-dic)")
    revisa(P.paso(pide: "anota pan", quieto: 2.4, lleva: 3, cerro: false, aviso: false) == .mandar, "con pedido, su pausa de 1,8 s y medio segundo por si sigue (JuntaVozReglas): se manda")
    revisa(P.paso(pide: "anota pan y leche", quieto: 0.1, lleva: 25.1, cerro: false, aviso: false) == .sigue, "a los 25 s ya no corta (4-dic: tope 60 s)")
    revisa(P.paso(pide: "anota pan y leche", quieto: 0.1, lleva: 60.1, cerro: false, aviso: false) == .mandar, "60 s como mucho")
    // Juan, 4-dic-2026 («en modo inicio me corta a media explicación»): la pausa depende de lo que lleva dicho.
    let explicacion = "necesito que le hables al huésped del apartamento del edificio de la zona catorce"
    revisa(P.pausa(para: "") == 0.7, "solo «Alma»: despierta rápido")
    revisa(P.pausa(para: "qué hora es") == P.pausaCorta, "orden corta: la pausa corta")
    revisa(P.pausa(para: "escríbele a recepción del edificio") == P.pausaNormal, "pedido normal: la pausa normal")
    revisa(P.pausa(para: explicacion) == P.pausaLarga, "una explicación larga espera más")
    revisa(P.pausa(para: "dile que lamentamos la demora y que") == P.pausaColgando, "colgando en «que»: espera más todavía")
    revisa(P.pausa(para: "dile que lamentamos la demora, pero.") == P.pausaColgando, "colgando aunque el dictado ponga punto")
    revisa(P.pausaCorta >= 1.8 && P.pausaNormal > P.pausaCorta && P.pausaLarga > P.pausaNormal && P.pausaColgando > P.pausaLarga, "las pausas van de menos a más")
    revisa(!P.listo(pide: explicacion, quieto: 2.0), "a media explicación, 2 s quieto no la corta (antes la cortaba a los 1,8 s)")
    revisa(P.listo(pide: explicacion, quieto: 3.1), "la explicación se manda tras su pausa")
    revisa(P.seguir(pide: explicacion, quieto: 0.4), "el dictado cerró solo en una pausa corta: se sigue el mismo pedido")
    revisa(!P.seguir(pide: explicacion, quieto: 3.2), "el dictado cerró tras la pausa: se manda")
    revisa(!P.seguir(pide: "", quieto: 0.1), "solo «Alma»: nada que seguir")
    revisa(!P.seguir(pide: explicacion, quieto: 0.1, lleva: 61), "al tope no se sigue")
    revisa(P.unir("Alma, dile al huésped que lamentamos la demora.", "la persona va en camino") == "Alma, dile al huésped que lamentamos la demora la persona va en camino", "el pedido a medias más lo nuevo, sin el punto del dictado")
    revisa(P.unir("", "hola") == "hola" && P.unir("hola", " ") == "hola", "unir con un lado vacío")
    revisa(P.limpiar("ma, anota pan", despuesDeAlma: nil) == "anota pan", "la cola de «Alma» se quita: «ma, anota pan» → «anota pan»")
    revisa(P.limpiar("Alma anota pan", despuesDeAlma: "anota pan") == "anota pan", "con «Alma» en el texto: lo que sigue")
    revisa(P.limpiar("ma", despuesDeAlma: nil) == "", "solo la cola de «Alma»: no es un pedido")
    revisa(P.limpiar("mamá llega a las tres", despuesDeAlma: nil) == "mamá llega a las tres", "«mamá» no es la cola de «Alma»")
    revisa(P.limpiar("Anota pan", despuesDeAlma: nil) == "Anota pan", "sin cola: tal cual")
    // Los trozos desde el gatillo (un poco antes): «Alma, anota pan» dicho de corrido entra entero a la frase.
    let trozos: [(cuando: Double, trozo: String)] = [(9.0, "al"), (9.5, "ma"), (10.0, "ano"), (10.5, "ta pan")]
    revisa(P.desde(trozos, 10.0 - P.antesDelGatillo) == ["ano", "ta pan"], "la frase empieza en el gatillo, con lo que dijo mientras el dictado revisaba")
}

// MARK: - El botón del caminante y nunca en silencio

do {
    typealias B = BotonCalle
    revisa(B.decidir(fase: "quieta") == .escuchar, "botón con el Modo calle apagado: escucha una vez")
    revisa(B.decidir(fase: "esperando") == .escuchar, "botón esperando «Alma»: escucha ya, sin «Alma»")
    revisa(B.decidir(fase: "pausa") == .escuchar, "botón en pausa: vuelve a abrir el micrófono y escucha")
    revisa(B.decidir(fase: "pensando") == .cortarYEscuchar, "botón mientras espera al Hub: deja esa respuesta y escucha")
    revisa(B.decidir(fase: "hablando") == .cortarYEscuchar, "botón mientras Alma habla: se calla y escucha")
    revisa(B.decidir(fase: "llamada") == .nada, "botón en llamada: nada (la llamada ya escucha)")
    revisa(PedidoCalle.limpiar("Alma, anota pan", despuesDeAlma: "anota pan") == "anota pan", "con el botón, si igual dice «Alma», se quita")
    revisa(PedidoCalle.limpiar("Qué pasó con el huésped del 901", despuesDeAlma: nil) == "Qué pasó con el huésped del 901", "con el botón, sin «Alma»: tal cual")
    typealias E = EsperaCalle
    revisa(E.plazo > 20 && E.plazo <= 30, "nunca en silencio: el plazo (\(E.plazo) s) pasa el corte del Hub (15 s + la voz)")
    revisa(E.motivo(red: nil, segundos: 25) == "el Hub no contestó en 25 s", "el motivo sin error de red: cuánto se esperó")
    revisa(E.motivo(red: "NSURLErrorDomain -1009", segundos: 3) == "el Hub no contestó (NSURLErrorDomain -1009)", "el motivo con error de red")
    revisa(E.motivo(red: "  ", segundos: 25.4) == "el Hub no contestó en 25 s", "un error vacío no cuenta")
    // Lo que llega tarde (16-nov-2026: llegó 3 s después de «No me llegó…» y no sonó)
    revisa(E.tarde(esElUltimo: true, segundos: 3, diciendoNoLlego: true, fase: "hablando", oyoAlgo: false) == .alTerminar, "llega mientras suena «No me llegó…»: se dice al terminarla")
    revisa(E.tarde(esElUltimo: true, segundos: 3, diciendoNoLlego: false, fase: "oyendo", oyoAlgo: false) == .decir, "llega mientras escucha y Juan no ha dicho nada: se dice")
    revisa(E.tarde(esElUltimo: true, segundos: 12, diciendoNoLlego: false, fase: "esperando", oyoAlgo: false) == .decir, "llega cuando ya volvió a esperar «Alma»: se dice")
    revisa(E.tarde(esElUltimo: true, segundos: 3, diciendoNoLlego: false, fase: "oyendo", oyoAlgo: true) == .no, "Juan ya está repitiendo: no se le pisa")
    revisa(E.tarde(esElUltimo: false, segundos: 3, diciendoNoLlego: false, fase: "esperando", oyoAlgo: false) == .no, "ya pidió otra cosa: no suena")
    revisa(E.tarde(esElUltimo: true, segundos: E.tardeMax + 1, diciendoNoLlego: false, fase: "esperando", oyoAlgo: false) == .no, "demasiado tarde: queda en el Chat con Alma")
    revisa(E.tarde(esElUltimo: true, segundos: 3, diciendoNoLlego: false, fase: "llamada", oyoAlgo: false) == .no && E.tarde(esElUltimo: true, segundos: 3, diciendoNoLlego: false, fase: "hablando", oyoAlgo: false) == .no, "en una llamada o diciendo otra cosa: no")
    revisa(E.plazo + E.tardeMax >= 40, "la petición espera lo bastante para que lo tardío llegue")
}

print(fallos == 0 ? "Todo bien." : "\(fallos) fallaron.")
exit(fallos == 0 ? 0 : 1)
