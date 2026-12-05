// Pruebas de la voz híbrida (Alma/VozHibridaReglas.swift; Hub #1012, Juan eligió «Híbrida B», 24-nov-2026).
//   swiftc Alma/VozHibridaReglas.swift Pruebas/VozHibrida/main.swift -o /tmp/voz-hibrida && /tmp/voz-hibrida
// Las corre el robot en cada PR (testflight.yml, «Probar la voz híbrida»).
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
typealias H = VozHibridaReglas

// El interruptor
revisa(H.ajuste(nil) == .auto && H.ajuste("on") == .on && H.ajuste("raro") == .auto, "de fábrica, automática (lo que diga el Hub)")
revisa(H.ficha(["ok": true]) == nil, "un Hub viejo sin voz_hibrida: nada de híbrida")
let apagada = H.ficha(["voz_hibrida": ["on": false, "permitida": true, "hz": 24000, "por": "apagada (VOZ_HIBRIDA_ON)"]])
let encendida = H.ficha(["voz_hibrida": ["on": true, "permitida": true, "hz": 24000]])
let prohibida = H.ficha(["voz_hibrida": ["on": false, "permitida": false, "hz": 24000]])
revisa(!H.usar(apagada, ajuste: .auto, eleven: true) && H.usar(encendida, ajuste: .auto, eleven: true), "automática: sigue al Hub (VOZ_HIBRIDA_ON)")
revisa(H.usar(apagada, ajuste: .on, eleven: true), "Juan la enciende a mano aunque el Hub la tenga apagada")
revisa(!H.usar(encendida, ajuste: .off, eleven: true), "apagada en Ajustes: nunca")
revisa(!H.usar(prohibida, ajuste: .on, eleven: true), "si el Hub no la permite («nunca», sin créditos), ni a mano")
revisa(!H.usar(encendida, ajuste: .on, eleven: false), "sin créditos de ElevenLabs: voz local, nunca híbrida")
revisa(!H.usar(H.ficha(["voz_hibrida": ["on": true, "permitida": true, "hz": 16000]]), ajuste: .on, eleven: true), "otro formato de voz: no (sonaría mal)")
revisa(H.aviso(apagada, ajuste: .on).hasPrefix("híbrida · ") && !H.aviso(apagada, ajuste: .on).lowercased().contains("crédito"), "la marca chica del diagnóstico")

// Los pedidos
let base: [String: Any] = ["action": "calleRapida", "texto": "hola"]
revisa((H.conVoz(base)["voz_hibrida"] as? Bool) == true && H.conVoz(base, especulativo: true)["voz_hibrida"] == nil, "pide la voz de Alma, pero no al pensar antes (no gasta)")
let pf = H.pedidoFrases(token: "t", sesion: "s", frases: ["Un momento.", "", String(repeating: "a", count: 500)])
revisa(pf["action"] as? String == "vozHibrida" && (pf["frases"] as? [String])?.count == 2 && ((pf["frases"] as? [String])?.last?.count ?? 0) == 400, "las frases fijas: acción vozHibrida, sin vacías y cortas")
let fijas = H.fijas(espera: ["Un momento.", "Déjame revisar.", "un momento"])
revisa(fijas.count == H.puentes.count + 1 && fijas.contains("Un momento."), "las fijas: las de espera y los puentes, sin repetir (" + String(fijas.count) + ")")
revisa(H.puentes.allSatisfy { $0.split(separator: " ").count <= 6 }, "los puentes son cortos (los mismos del Hub)")

revisa(H.otraRonda(ronda: 1, faltan: 5, sigue: true) && H.otraRonda(ronda: 2, faltan: 1, sigue: true), "las frases que faltan se piden en otra ronda")
revisa(!H.otraRonda(ronda: H.rondasFijas, faltan: 5, sigue: true) && !H.otraRonda(ronda: 1, faltan: 0, sigue: true) && !H.otraRonda(ronda: 1, faltan: 5, sigue: false), "hasta 3 rondas, sin pedir si no falta nada ni si el Hub dijo que pare")

// Lo que contesta el Hub
let pcm = Data([1, 0, 2, 0, 3, 0]).base64EncodedString()
revisa(H.audio(["audio": pcm, "hz": 24000]) == Data([1, 0, 2, 0, 3, 0]), "el audio de la respuesta (24 kHz)")
revisa(H.audio(["audio": pcm, "hz": 16000]) == nil && H.audio(["audio": "", "hz": 24000]) == nil && H.audio(nil) == nil, "otro formato o vacío: la frase va en voz local")
revisa(H.audio(["audio": Data([1, 0, 2]).base64EncodedString(), "hz": 24000])?.count == 2, "un byte suelto se quita (PCM de 16 bits)")
revisa(H.sigue(["ok": true]) && !H.sigue(["vozPausa": true]) && !H.sigue(["pausa": true]), "si el Hub dice que pare, el resto de la llamada en voz local")
let fr = H.frases(["hz": 24000, "frases": [["texto": "Un momento.", "audio": pcm], ["texto": "Ya casi.", "audio": ""]]])
revisa(fr.count == 1 && fr[H.clave("un momento")] != nil, "las frases fijas que llegaron con su audio, por clave")
revisa(H.frases(["hz": 16000, "frases": [["texto": "x", "audio": pcm]]]).isEmpty, "en otro formato, ninguna")

// Guardadas en el teléfono
revisa(H.clave("¡Un momento!") == H.clave("un  momento") && H.clave("Déjame revisar.") == "dejame revisar", "la clave: sin mayúsculas, acentos ni signos")
revisa(H.archivo("Un momento.") == H.archivo("un momento") && H.archivo("Un momento.") != H.archivo("Ya casi.") && H.archivo("Un momento.").hasSuffix(".pcm"), "el archivo de una frase es estable y distinto por frase")
revisa(H.archivo("Un momento.") == "e9a01a123c3cae2c.pcm", "el nombre no depende de la ejecución (FNV-1a)")
revisa(H.esConv(H.prefijoConv + "abc") && !H.esConv("conv_respaldo_x") && !H.esConv(nil), "la conversación híbrida se reconoce por su id")

// Medir
let rl = H.registroLlamada(token: "t", sesion: "s", segundos: 125.4, despedidas: 1)
revisa(rl["evento"] as? String == "llamada" && (rl["hibrida"] as? Bool) == true && rl["seg"] as? Int == 125 && rl["despedidas"] as? Int == 1 && rl["texto"] == nil, "el fin de la llamada: minutos y despedidas, sin la plática")
revisa(H.registroLlamada(token: "t", sesion: "s", segundos: -3, despedidas: 99)["despedidas"] as? Int == 20, "números fuera de rango se acotan")
revisa((H.marcarTurno(["evento": "turno"])["hibrida"] as? Bool) == true, "cada turno va marcado como híbrido")

revisa(H.esperaFrase(conNeural: true) == 2.5 && H.esperaFrase(conNeural: false) == 6, "sin voz neural se espera más la voz de Alma (la del iPhone, último recurso)")

print(fallos == 0 ? "OK" : "\(fallos) fallo(s)")
exit(fallos == 0 ? 0 : 1)
