// Pruebas de Alma minimizada (Alma/MinimizadaReglas.swift; Juan, 10-dic-2026).
//   swiftc Alma/AudioCalle.swift Alma/MinimizadaReglas.swift Pruebas/Minimizada/main.swift -o /tmp/minimizada && /tmp/minimizada
// Las corre el robot en cada PR (testflight.yml, «Probar Alma minimizada»).
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
typealias M = MinimizadaReglas
let t0 = Date(timeIntervalSince1970: 1_800_000_000)
func en(_ s: TimeInterval) -> Date { t0.addingTimeInterval(s) }

// MARK: - ¿Está minimizada?
revisa(M.entra(appActiva: false, hablando: true, calle: false, conferencia: false, otraSuena: true), "llamada viva, app al fondo y un video sonando: minimizada")
revisa(!M.entra(appActiva: true, hablando: true, calle: false, conferencia: false, otraSuena: true), "con la app a la vista no cambia nada")
revisa(!M.entra(appActiva: false, hablando: true, calle: false, conferencia: false, otraSuena: false), "teléfono bloqueado sin otra app sonando: la llamada sigue como siempre")
revisa(!M.entra(appActiva: false, hablando: false, calle: false, conferencia: false, otraSuena: true), "sin llamada viva no hay minimizada")
revisa(!M.entra(appActiva: false, hablando: true, calle: true, conferencia: false, otraSuena: true), "la llamada del Modo calle no cambia")
revisa(!M.entra(appActiva: false, hablando: true, calle: false, conferencia: true, otraSuena: true), "la llamada de la conferencia no cambia")
revisa(M.sale(appActiva: true, hablando: true), "sale al volver la app a la vista")
revisa(M.sale(appActiva: false, hablando: false), "sale al terminar la llamada")
revisa(!M.sale(appActiva: false, hablando: true), "un video en pausa un momento no la saca")

// MARK: - Lo que se le dice a Alma
revisa(M.notaEntra.contains("skip_turn") && M.notaEntra.contains("sigue ahí") && M.notaEntra.contains("aunque no diga «Alma»"),
       "la nota de minimizada: callada con skip_turn, sin «¿sigues ahí?», contesta lo que va para ella sin «Alma»")
revisa(!M.notaSale.isEmpty, "al volver a la vista, Alma lo sabe")

// MARK: - ¿Alma suena o va a sonar?
revisa(M.almaVa(ahora: en(10), finVozAlma: en(12), textoAlma: .distantPast, aviso: .distantPast), "su voz sigue sonando")
revisa(M.almaVa(ahora: en(12.3), finVozAlma: en(12), textoAlma: .distantPast, aviso: .distantPast), "la colita de 0,5 s tras su voz cuenta")
revisa(!M.almaVa(ahora: en(13), finVozAlma: en(12), textoAlma: .distantPast, aviso: .distantPast), "pasada la colita, Alma calla")
revisa(M.almaVa(ahora: en(11), finVozAlma: .distantPast, textoAlma: en(10), aviso: .distantPast), "llegó su texto: su voz viene detrás")
revisa(!M.almaVa(ahora: en(13), finVozAlma: .distantPast, textoAlma: en(10), aviso: .distantPast), "un texto de hace 3 s sin voz ya no cuenta")
revisa(M.almaVa(ahora: en(13), finVozAlma: .distantPast, textoAlma: .distantPast, aviso: en(10)), "la app le pasó un aviso: Alma va a hablar")
revisa(!M.almaVa(ahora: en(15), finVozAlma: .distantPast, textoAlma: .distantPast, aviso: en(10)), "un aviso de hace 5 s ya no cuenta")

// MARK: - El micrófono mientras Alma habla (la causa de los cortes)
let calla = M.pasa(rms: 0.5, almaVa: false, seguido: 0.3, dt: 0.043)
revisa(calla.pasa && calla.seguido == 0, "Alma calla: pasa todo (el video también: Alma decide con skip_turn)")
let video = M.pasa(rms: 0.1, almaVa: true, seguido: 0, dt: 0.043)
revisa(!video.pasa, "el video (más fuerte que el 0,045 de siempre) ya no corta a Alma")
var s: TimeInterval = 0, paso = (pasa: false, seguido: 0.0)
for _ in 0..<5 { paso = M.pasa(rms: 0.3, almaVa: true, seguido: s, dt: 0.043); s = paso.seguido }
revisa(!paso.pasa, "un golpe fuerte de 0,2 s no la corta")
for _ in 0..<8 { paso = M.pasa(rms: 0.3, almaVa: true, seguido: s, dt: 0.043); s = paso.seguido }
revisa(paso.pasa, "una voz muy fuerte y seguida (medio segundo) sí la corta")
let baja = M.pasa(rms: 0.05, almaVa: true, seguido: s, dt: 0.043)
revisa(!baja.pasa && baja.seguido == 0, "al bajar, la cuenta vuelve a cero")

// MARK: - El video baja solo mientras habla Alma
revisa(M.bajarOtras(minimizada: true, almaVa: true, silencioAlma: 0, original: true) == true, "minimizada y Alma va a hablar: el video baja")
revisa(M.bajarOtras(minimizada: true, almaVa: false, silencioAlma: 2, original: true) == false, "minimizada y Alma callada 2 s: el video vuelve a su volumen")
revisa(M.bajarOtras(minimizada: true, almaVa: false, silencioAlma: 1, original: true) == nil, "entre frases (1 s) no se toca: nada de subir y bajar a media respuesta")
revisa(M.bajarOtras(minimizada: false, almaVa: false, silencioAlma: 5, original: true) == true, "de vuelta en la app: lo de la llamada (baja la música)")
revisa(M.bajarOtras(minimizada: false, almaVa: true, silencioAlma: 0, original: true) == nil, "de vuelta en la app, nunca a media voz de Alma")
revisa(M.aplicar(quiere: true, bajando: false, ultimoCambio: en(10), ahora: en(10.2)), "bajar no espera: Alma va a hablar")
revisa(!M.aplicar(quiere: false, bajando: true, ultimoCambio: en(10), ahora: en(10.5)), "subir espera 1 s desde el último cambio (sin rebotes)")
revisa(M.aplicar(quiere: false, bajando: true, ultimoCambio: en(10), ahora: en(11.5)), "subir pasado 1 s")
revisa(!M.aplicar(quiere: true, bajando: true, ultimoCambio: .distantPast, ahora: en(10)), "si ya está así, no se toca la sesión")
revisa(!M.aplicar(quiere: nil, bajando: false, ultimoCambio: .distantPast, ahora: en(10)), "sin decisión, no se toca la sesión")

let llamada = AudioCalle.llamadaBajando
let sube = M.opciones(llamada, bajar: false)
revisa(sube.contains(.mezclar) && !sube.contains(.bajarOtras) && !sube.contains(.pausarHablado), "a su volumen: se mezcla, sin bajar ni pausar")
revisa(sube.contains(.parlante) && sube.contains(.manosLibres) && sube.contains(.audifonos), "el resto de la llamada queda igual (parlante, manos libres, audífonos)")
let bajaO = M.opciones(llamada, bajar: true)
revisa(bajaO.contains(.bajarOtras) && !bajaO.contains(.pausarHablado) && !bajaO.contains(.mezclar), "bajando: baja el video, nunca lo pausa")
revisa(M.puedeTocar(AudioCalle.llamadaBajando) && M.puedeTocar(AudioCalle.escucha), "la llamada que se mezcla se puede tocar")
revisa(!M.puedeTocar(AudioCalle.llamadaSola), "la que no se mezcla (anillo) no se toca")

// MARK: - Avisos y música de espera
revisa(M.comoConferencia(conferencia: false, minimizada: true), "minimizada, los avisos se dicen dentro de la llamada como en conferencia")
revisa(!M.comoConferencia(conferencia: false, minimizada: false), "con la app a la vista, como siempre")
revisa(M.vozParaAviso(minimizada: true, vozJuan: en(10)) == nil, "minimizada, el sonido del video no detiene el aviso")
revisa(M.vozParaAviso(minimizada: false, vozJuan: en(10)) == en(10), "fuera de minimizada, el silencio de Juan cuenta como siempre")
revisa(!M.coroPermitido(true, minimizada: true) && M.coroPermitido(true, minimizada: false), "la música de espera no suena encima del video")

print(fallos == 0 ? "Todo bien" : "\(fallos) fallos")
exit(fallos == 0 ? 0 : 1)
