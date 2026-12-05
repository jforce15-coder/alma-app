// Pruebas del Modo instrucción (Alma/ModoVozReglas.swift; Juan, 5-dic-2026).
//   swiftc Alma/ModoVozReglas.swift Pruebas/ModoVoz/main.swift -o /tmp/modo-voz && /tmp/modo-voz
// Las corre el robot en cada PR (testflight.yml, «Probar el Modo instrucción»).
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}

// El ajuste: de fábrica conversación
revisa(ModoVozReglas.desde("instruccion") == .instruccion && ModoVozReglas.desde("Instrucción") == .instruccion && ModoVozReglas.desde(" INSTRUCCION ") == .instruccion, "«instruccion», con acento o en mayúsculas, es instrucción")
revisa(ModoVozReglas.desde(nil) == .conversacion && ModoVozReglas.desde("") == .conversacion && ModoVozReglas.desde("cualquier cosa") == .conversacion && ModoVozReglas.desde(3) == .conversacion, "lo que no es instrucción (o nada) es conversación")

// El cuadrado: al oír voz o a los 0,8 s
revisa(!ModoVozReglas.cuadro(lleva: 0.3, oyoVoz: false), "al empezar, el micrófono")
revisa(ModoVozReglas.cuadro(lleva: 0.3, oyoVoz: true), "al oír tu voz, el cuadrado")
revisa(ModoVozReglas.cuadro(lleva: 0.8, oyoVoz: false) && ModoVozReglas.cuadroSeg == 0.8, "a los 0,8 s, el cuadrado aunque no hables")

// El nivel para la roca (las unidades de la llamada)
revisa(ModoVozReglas.nivel(rms: 0) == 0 && ModoVozReglas.nivel(rms: .nan) == 0, "sin voz (o un dato raro), la roca quieta")
revisa(abs(ModoVozReglas.nivel(rms: 0.05) - 0.3) < 1e-6 && ModoVozReglas.nivel(rms: 1) == 1, "rms × 6, hasta 1")
revisa(ModoVozReglas.oyoVoz(ModoVozReglas.nivel(rms: 0.05)) && !ModoVozReglas.oyoVoz(ModoVozReglas.nivel(rms: 0.01)), "una voz normal cuenta; el ruido de fondo no")

// La cara de la roca
revisa(ModoVozReglas.cara(modo: .instruccion, fase: "oyendo", cuadro: false) == "microfono", "instrucción, oyendo: el micrófono")
revisa(ModoVozReglas.cara(modo: .instruccion, fase: "oyendo", cuadro: true) == "cuadrado", "instrucción, oyendo: luego el cuadrado")
revisa(ModoVozReglas.cara(modo: .instruccion, fase: "pensando", cuadro: true) == "" && ModoVozReglas.cara(modo: .instruccion, fase: "esperando", cuadro: false) == "", "al terminar de oír vuelve su cara")
revisa(ModoVozReglas.cara(modo: .conversacion, fase: "oyendo", cuadro: true) == "", "en conversación, la roca de siempre")

// Lo que va al Hub: sin audio de ElevenLabs
let b = ModoVozReglas.cuerpo(["texto": "anota pan", "canal": "calle"], modo: .instruccion)
revisa((b["instruccion"] as? Bool) == true && (b["sin_audio"] as? Bool) == true && (b["texto"] as? String) == "anota pan", "instrucción: «calle» con instruccion y sin audio")
let c = ModoVozReglas.cuerpo(["texto": "anota pan", "canal": "calle"], modo: .conversacion)
revisa(c["instruccion"] == nil && c["sin_audio"] == nil, "conversación: el mismo pedido de siempre")

// La respuesta: en instrucción, nunca voz ni llamada
revisa(ModoVozReglas.respuesta(modo: .conversacion, hablar: "Listo", conversar: false) == .decir && ModoVozReglas.respuesta(modo: .conversacion, hablar: "", conversar: true) == .llamada, "conversación: se dice o se abre la llamada, como hoy")
revisa(ModoVozReglas.respuesta(modo: .instruccion, hablar: "Listo, anotado.", conversar: false) == .avisar("Listo, anotado."), "instrucción: lo que contestó llega como notificación")
revisa(ModoVozReglas.respuesta(modo: .instruccion, hablar: "¿A quién se lo mando?", conversar: true) == .avisar("¿A quién se lo mando?"), "instrucción: si hace falta preguntar, la pregunta llega como notificación (no abre la llamada)")
revisa(ModoVozReglas.textoAviso(hablar: "  ", conversar: false) == "Listo." && ModoVozReglas.textoAviso(hablar: "", conversar: true).contains("chat"), "sin texto: «Listo.» o que la busques en el chat")

// La conferencia y el Modo Inicio
revisa(ModoVozReglas.despertar(modo: .conversacion, pide: "anota pan") == .conversar, "conversación: «Alma, …» abre la llamada como hoy")
revisa(ModoVozReglas.despertar(modo: .instruccion, pide: " anota pan ") == .mandar("anota pan"), "instrucción: «Alma, anota pan» va directo, sin llamada")
revisa(ModoVozReglas.despertar(modo: .instruccion, pide: "") == .escuchar, "instrucción: solo «Alma» escucha lo que sigue")
revisa(ModoVozReglas.esperaFrase > 0 && ModoVozReglas.esperaFrase <= 10, "la frase que sigue se espera unos segundos")

print(fallos == 0 ? "Todo bien: en Modo instrucción Alma escucha, ejecuta y avisa sin hablar." : "\(fallos) fallo(s)")
exit(fallos == 0 ? 0 : 1)
