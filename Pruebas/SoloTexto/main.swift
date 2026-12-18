// Pruebas de Solo texto en la llamada (Alma/SoloTextoReglas.swift; Juan, 2-dic-2026).
//   swiftc Alma/SoloTextoReglas.swift Pruebas/SoloTexto/main.swift -o /tmp/solo-texto && /tmp/solo-texto
// Las corre el robot en cada PR (testflight.yml, «Probar solo texto en la llamada»).
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
typealias T = SoloTextoReglas

revisa(T.alEmpezar == .conVoz, "cada llamada empieza con voz")
revisa(T.alternar(.conVoz) == .soloTexto && T.alternar(.soloTexto) == .conVoz, "el botón va de voz a texto y de vuelta")
revisa(T.boton(.conVoz) == "Solo texto" && T.boton(.soloTexto) == "Con voz", "el botón dice lo que hace al tocarlo")
revisa(T.icono(.conVoz) != T.icono(.soloTexto) && !T.accesible(.conVoz).isEmpty && !T.accesible(.soloTexto).isEmpty, "ícono y VoiceOver de cada modo")

// Cuándo se ve
revisa(T.disponible(estado: "hablando") && T.disponible(estado: "conectando"), "con la llamada en curso se ve")
revisa(!T.disponible(estado: "lista") && !T.disponible(estado: "apagada"), "sin llamada no se ve")

// Qué hace
revisa(T.suena(.conVoz) && !T.suena(.soloTexto), "en solo texto la voz de Alma no suena")
revisa(T.mandaMicrofono(.conVoz, mudo: false, pausada: false), "con voz, Alma te oye")
revisa(!T.mandaMicrofono(.soloTexto, mudo: false, pausada: false), "en solo texto Alma no escucha (le escribes)")
revisa(!T.mandaMicrofono(.conVoz, mudo: true, pausada: false) && !T.mandaMicrofono(.conVoz, mudo: false, pausada: true), "el micrófono en pausa y la pausa siguen igual")
revisa(T.cuelgaPorSilencio(.conVoz, enChat: false, mudo: false), "con voz, la app cuelga sola tras el silencio como siempre")
revisa(!T.cuelgaPorSilencio(.soloTexto, enChat: false, mudo: false), "mientras escribes en solo texto no cuelga sola")
revisa(!T.cuelgaPorSilencio(.conVoz, enChat: true, mudo: false) && !T.cuelgaPorSilencio(.conVoz, enChat: false, mudo: true), "el modo chat de la roca y el mudo, como antes")

// El vigía no reabre el micrófono cuando calla a propósito (guardia 7-dic-2026: en solo texto se reabría cada 4 s)
revisa(T.vigilaMicrofono(.conVoz, mudo: false, pausada: false), "con voz, si el micrófono calla 3 s se vuelve a abrir como siempre")
revisa(!T.vigilaMicrofono(.soloTexto, mudo: false, pausada: false), "en solo texto el vigía no reabre el micrófono ni anota «Voz enviada»")
revisa(!T.vigilaMicrofono(.conVoz, mudo: true, pausada: false) && !T.vigilaMicrofono(.conVoz, mudo: false, pausada: true), "con el micrófono en pausa o la llamada en pausa, tampoco")
for m in [T.Modo.conVoz, .soloTexto] { for mu in [false, true] { for p in [false, true] {
    revisa(T.vigilaMicrofono(m, mudo: mu, pausada: p) == T.mandaMicrofono(m, mudo: mu, pausada: p), "el vigía espera voz solo cuando el micrófono la manda (\(m.rawValue), mudo \(mu), pausa \(p))")
} } }

// Lo que sabe Alma
let a = T.aviso(.soloTexto), v = T.aviso(.conVoz)
revisa(a.contains("SOLO TEXTO") && a.contains("No preguntes si sigue ahí") && a.contains("escribiendo"), "al pasar a texto, Alma sabe que Juan escribe y que no cuelgue por silencio")
revisa(v.contains("CON VOZ"), "al volver, Alma sabe que ya la oye")
revisa(!(a + v).lowercased().contains("elevenlabs") && !(a + v).contains("skip_turn"), "sin nombres internos")
revisa(T.paso(.soloTexto) != T.paso(.conVoz), "el diagnóstico dice cada cambio")

// La página
revisa(T.evento(.soloTexto)["tipo"] as? String == "soloTexto" && T.evento(.soloTexto)["on"] as? Bool == true && T.evento(.conVoz)["on"] as? Bool == false, "la página sabe si va solo texto")
revisa(T.pedido(["on": true], ahora: .conVoz) == .soloTexto && T.pedido(["on": false], ahora: .soloTexto) == .conVoz, "la página puede pedir uno u otro")
revisa(T.pedido([:], ahora: .conVoz) == .soloTexto && T.pedido(["on": "x"], ahora: .soloTexto) == .conVoz, "sin «on», alterna")

// En silencio (Juan, 18-dic-2026: como Skydive): Alma te oye y ejecuta, su voz no suena
revisa(T.empezar(enSilencio: true) == .silencio && T.empezar(enSilencio: false) == .conVoz, "la llamada pedida en silencio empieza en silencio; las demás con voz")
revisa(!T.suena(.silencio), "en silencio la voz de Alma no suena")
revisa(T.mandaMicrofono(.silencio, mudo: false, pausada: false) && T.vigilaMicrofono(.silencio, mudo: false, pausada: false), "en silencio Alma sí te oye")
revisa(!T.mandaMicrofono(.silencio, mudo: true, pausada: false), "el micrófono en pausa también calla en silencio")
revisa(T.alternarSilencio(.silencio) == .conVoz && T.alternarSilencio(.conVoz) == .silencio && T.alternarSilencio(.soloTexto) == .conVoz, "dentro de la llamada se pasa de silencio a voz y al revés")
revisa(T.pedidoSilencio(["on": true], ahora: .conVoz) == .silencio && T.pedidoSilencio(["on": false], ahora: .silencio) == .conVoz && T.pedidoSilencio([:], ahora: .silencio) == .conVoz, "la página pide silencio o voz; sin «on», alterna")
let si = T.aviso(.silencio)
revisa(si.contains("EN SILENCIO") && si.contains("No preguntes si sigue ahí") && !si.lowercased().contains("elevenlabs"), "Alma sabe que va en silencio y que responde corto")
revisa(T.evento(.silencio)["silencio"] as? Bool == true && T.evento(.silencio)["on"] as? Bool == false, "la página sabe si va en silencio")
revisa(T.cuelgaPorSilencio(.silencio, enChat: false, mudo: false), "en silencio le hablas: una pausa larga la cuelga como con voz")

print(fallos == 0 ? "\nTodo bien." : "\n\(fallos) fallo(s).")
exit(fallos == 0 ? 0 : 1)
