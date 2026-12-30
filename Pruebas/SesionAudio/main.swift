// Pruebas del único administrador del audio (Alma/SesionAudioReglas.swift, Juan, 24-nov-2026: «el audio sí funciona al
// inicio pero se corta»): quién pide qué, la guardia de la música y lo que va al registro.
//   swiftc Alma/AudioCalle.swift Alma/SesionAudioReglas.swift Pruebas/SesionAudio/main.swift -o /tmp/sesion-audio && /tmp/sesion-audio
// Las corre el robot en cada PR (testflight.yml, «Probar la sesión de audio»).
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
typealias R = SesionAudioReglas

let anillo: Set<OpcionAudio> = [.parlante, .manosLibres, .audifonos]   // VozNativa.opciones: no se mezcla
let escucha = AudioCalle.escucha
let bajando = AudioCalle.bajando

// MARK: - ¿Se mezcla?

revisa(R.mezcla(escucha), "la escucha (Modo calle, conferencia) se mezcla: Spotify sigue")
revisa(R.mezcla(bajando), "bajar la música también la deja sonar")
revisa(R.mezcla(AudioCalle.llamadaBajando), "la llamada que baja la música la deja sonar")
revisa(R.mezcla([.pausarHablado, .parlante]), "pausar solo lo hablado (un podcast) deja sonar la música")
revisa(!R.mezcla(anillo), "el audio del anillo no se mezcla: pausa la música")
revisa(!R.mezcla(AudioCalle.llamadaSola), "la llamada sin bajar la música no se mezcla")

// MARK: - La guardia de la música

// El registro del 24-nov, 10:42:57: «La música de otra app paró (al abrir la llamada)».
revisa(R.guardia(.llamada, pide: anillo, musica: true, eligioPausar: false, spotifyConectado: false) == .bajar,
       "llamada con el anillo y música sonando: la música baja en vez de pausarse")
revisa(R.guardia(.llamada, pide: anillo, musica: true, eligioPausar: false, spotifyConectado: true) == .bajar,
       "igual con Spotify en la app: baja, no la pausa")
revisa(R.guardia(.llamada, pide: AudioCalle.llamadaSola, musica: true, eligioPausar: true, spotifyConectado: true) == .pausarSpotify,
       "Juan eligió que la llamada pause la música: con Spotify en la app la pausa Alma (y sabe que fue ella)")
revisa(R.guardia(.llamada, pide: AudioCalle.llamadaSola, musica: true, eligioPausar: true, spotifyConectado: false) == .igual,
       "Juan eligió pausar y no hay Spotify en la app: la pausa iOS, como antes")
revisa(R.guardia(.llamada, pide: anillo, musica: false, eligioPausar: false, spotifyConectado: true) == .igual,
       "sin música: la llamada del anillo toma su audio como siempre (el anillo la pausa o la sigue)")
revisa(R.guardia(.llamada, pide: AudioCalle.llamadaBajando, musica: true, eligioPausar: false, spotifyConectado: true) == .igual,
       "la llamada que ya baja la música: nada que cambiar")
revisa(R.guardia(.anillo, pide: anillo, musica: true, eligioPausar: false, spotifyConectado: true) == .igual,
       "el anillo no lo cambia la guardia: ya espera a que pare la música (AnilloVuelve)")
revisa(R.guardia(.alice, pide: [.parlante, .audifonos], musica: true, eligioPausar: false, spotifyConectado: true) == .igual,
       "el Modo Alice traduce al oído: no se toca")

let puestas = R.aplicar(.bajar, anillo)
revisa(R.mezcla(puestas), "con la guardia, la llamada del anillo se mezcla")
revisa(puestas.contains(.bajarOtras) && puestas.contains(.pausarHablado), "baja la música y pausa solo lo hablado, como la llamada normal")
revisa(puestas.contains(.manosLibres) && puestas.contains(.parlante) && puestas.contains(.audifonos), "la ruta de la llamada no cambia")
revisa(R.aplicar(.igual, anillo) == anillo, "sin guardia, lo pedido")
revisa(R.aplicar(.pausarSpotify, AudioCalle.llamadaSola) == AudioCalle.llamadaSola, "Alma pausa Spotify: las opciones no cambian")

// MARK: - Lo que va al registro

revisa(R.texto(.llamada, antes: true, pone: puestas, guardia: .bajar, musica: true)?.contains("baja en vez de pausarse") == true,
       "la guardia actuó: queda anotado")
revisa(R.texto(.llamada, antes: true, pone: AudioCalle.llamadaSola, guardia: .pausarSpotify, musica: true)?.contains("Alma pausa Spotify") == true,
       "Alma pausó Spotify: queda anotado")
revisa(R.texto(.anillo, antes: true, pone: anillo, guardia: .igual, musica: true)?.contains("iOS la pausa") == true,
       "alguien tomó el audio que no se mezcla con música sonando: queda anotado quién (así se sabe quién la cortó)")
revisa(R.texto(.anillo, antes: true, pone: anillo, guardia: .igual, musica: false)?.contains("ya no se mezcla") == true,
       "el anillo toma su audio sin música: se anota el cambio")
revisa(R.texto(.escucha, antes: false, pone: escucha, guardia: .igual, musica: false)?.contains("se mezcla") == true,
       "vuelve a mezclarse: se anota")
revisa(R.texto(.calle, antes: true, pone: bajando, guardia: .igual, musica: true) == nil,
       "el Modo calle pasa de escuchar a bajar la música: nada que anotar (sigue mezclando)")
revisa(R.texto(.escucha, antes: nil, pone: escucha, guardia: .igual, musica: true) == nil, "al arrancar (sin audio antes): nada")
revisa(R.Quien.allCases.allSatisfy { !$0.texto.isEmpty }, "cada uno tiene su nombre para el registro")
// El registro puede llegar al Hub: que alguien entrena o cuida su salud no se dice ahí.
let delSalud = ["health", "salud", "coach", "entren", "ejercicio", "flexib", "cuerpo", "gimnas"]
let lineasCoach = [R.Quien.coach.texto] + [nil, true, false].flatMap { antes in [Set<OpcionAudio>(), [.mezclar], [.bajarOtras]].flatMap { o in
    [R.Guardia.igual, .bajar, .pausarSpotify].flatMap { g in [true, false].compactMap { R.texto(.coach, antes: antes, pone: o, guardia: g, musica: $0) } } } }
revisa(lineasCoach.count > 1 && lineasCoach.allSatisfy { l in !delSalud.contains { l.lowercased().contains($0) } }, "el coach se anota con un nombre neutro: ninguna línea del registro dice nada de salud")

// MARK: - El sonido del Moment (Moments v3, T3): encima de la música, nunca la corta

revisa(R.guardia(.moment, pide: [.mezclar], musica: true, eligioPausar: true, spotifyConectado: true) == .igual,
       "el sonido del Moment no pasa por la guardia: no baja ni pausa la música")
revisa(R.mezcla(R.aplicar(.igual, [.mezclar])), "el sonido del Moment se mezcla: la música sigue")
revisa(R.texto(.moment, antes: nil, pone: [.mezclar], guardia: .igual, musica: true) == nil,
       "el sonido del Moment con música sonando no deja «iOS la pausa» en el registro")
revisa(R.texto(.moment, antes: false, pone: [.mezclar], guardia: .igual, musica: true)?.contains("el sonido del Moment: el audio se mezcla") == true,
       "si antes no se mezclaba, queda anotado que el Moment lo dejó mezclándose")

// Nadie suelta el audio a media llamada (guardia 16-dic-2026, Hub #1526 parte 4)
for q in [R.Quien.guia, .camara, .navegador, .escucha, .moment, .clubs, .transporte, .prueba] {
    revisa(!R.puedeSoltar(q, llamadaAlma: true), q.texto + " no suelta el audio a media llamada")
}
revisa(R.puedeSoltar(.llamada, llamadaAlma: true), "la llamada sí suelta su audio (al colgar o al reintentar el micrófono)")
revisa(R.Quien.allCases.allSatisfy { R.puedeSoltar($0, llamadaAlma: false) }, "sin llamada, cualquiera suelta como antes")

if fallos > 0 { print("\(fallos) fallaron"); exit(1) }
print("Todo bien")
