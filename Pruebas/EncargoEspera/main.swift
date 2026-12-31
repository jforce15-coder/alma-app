// Pruebas del encargo en espera (Alma/EncargoEsperaReglas.swift; Hub, guardia 13-dic-2026, Decisión 054).
//   swiftc Alma/ComandoInterno.swift Alma/FiltroVoz.swift Alma/EncargoEsperaReglas.swift Pruebas/EncargoEspera/main.swift -o /tmp/encargo-espera && /tmp/encargo-espera
// Las corre el robot en cada PR (testflight.yml, «Probar el encargo en espera»).
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
let relleno = "Sigo en eso, ya casi tengo la respuesta completa."
revisa(EncargoEsperaReglas.callar(relleno, enEspera: true, trasSilencio: true), "en espera y tras un silencio, «Sigo en eso, ya casi…» no suena (la 1.ª vez)")
revisa(!EncargoEsperaReglas.callar(relleno, enEspera: true, trasSilencio: false), "si Juan habló, sí suena")
revisa(!EncargoEsperaReglas.callar(relleno, enEspera: false, trasSilencio: true), "fuera de espera, sí suena")
revisa(!EncargoEsperaReglas.callar("Listo: el huésped llega mañana a las 3 y ya pagó el depósito, así que solo falta mandarle el código de la puerta.", enEspera: true, trasSilencio: true), "una respuesta con el resultado sí suena")
revisa(!EncargoEsperaReglas.callar("¿Quieres que le escriba al equipo de limpieza?", enEspera: true, trasSilencio: true), "una pregunta normal sí suena")
revisa(EncargoEsperaReglas.esRelleno("Todavía no me responde, Juan."), "«todavía no me responde» es relleno")
revisa(!EncargoEsperaReglas.esRelleno("Ya casi " + String(repeating: "algo nuevo ", count: 10)), "largo (18 palabras o más) no es relleno")
let t0 = Date()
revisa(EncargoEsperaReglas.activa(desde: t0, ahora: t0.addingTimeInterval(599)), "activa a los 599 s")
revisa(!EncargoEsperaReglas.activa(desde: t0, ahora: t0.addingTimeInterval(600)), "vence a los 600 s")
revisa(!EncargoEsperaReglas.activa(desde: nil, ahora: t0), "sin encargo no está activa")
revisa(EncargoEsperaReglas.puedeDecirResultado(enEspera: true, resultado: true, llamadaConAlma: true), "el resultado entra a la llamada")
revisa(!EncargoEsperaReglas.puedeDecirResultado(enEspera: true, resultado: false, llamadaConAlma: true), "un aviso que no es resultado no entra")
revisa(!EncargoEsperaReglas.puedeDecirResultado(enEspera: false, resultado: true, llamadaConAlma: true), "sin espera no entra por aquí")
revisa(EncargoEsperaReglas.sostieneLlamada(desde: t0, ahora: t0.addingTimeInterval(76)), "a los 76 s de espera la llamada sigue abierta")
revisa(EncargoEsperaReglas.sostieneLlamada(desde: t0, ahora: t0.addingTimeInterval(299)), "se sostiene hasta los 299 s")
revisa(!EncargoEsperaReglas.sostieneLlamada(desde: t0, ahora: t0.addingTimeInterval(300)), "a los 5 min vuelve la regla normal")
revisa(!EncargoEsperaReglas.sostieneLlamada(desde: nil, ahora: t0), "sin encargo no sostiene nada")
revisa(EncargoEsperaReglas.sostiene < EncargoEsperaReglas.dura, "se sostiene menos que lo que dura la espera (créditos)")

// Guardia 18-dic-2026 (Hub #1951): la nota no deja ofrecer «¿quieres que te avise?» y dice qué hacer si Juan asiente.
revisa(EncargoEsperaReglas.nota.contains("«¿quieres que te avise?»") && EncargoEsperaReglas.nota.contains("solo asiente"), "la nota del encargo en espera dice qué hacer si Juan asiente y prohíbe ofrecer el aviso")

// Guardia 16-dic-2026 (Hub #1526, parte 4): con el encargo en espera, Alma no dice que el resultado ya llegó.
let adelanto = "Perfecto, ya lo tienes en tu WhatsApp. ¿Necesitas algo más?"
revisa(EncargoEsperaReglas.callarAdelanto(adelanto, enEspera: true), "en espera, «ya lo tienes en tu WhatsApp» no suena")
revisa(!EncargoEsperaReglas.callarAdelanto(adelanto, enEspera: false), "sin encargo en espera, sí suena")
revisa(!EncargoEsperaReglas.callarAdelanto("Lo estoy preparando y te llega al terminar", enEspera: true), "«lo estoy preparando» sí suena")
revisa(EncargoEsperaReglas.callarAdelanto("Ya quedó, Juan.", enEspera: true), "«ya quedó» tampoco suena en espera")
revisa(EncargoEsperaReglas.notaAdelanto.contains("aunque él diga"), "la nota avisa que no está aunque Juan diga que ya lo tiene")

// Guardia 31-dic-2026 (Hub #2452): Juan reclamó el silencio y Alma dijo un resultado que nunca le llegó.
revisa(EncargoEsperaReglas.nota.contains("ya no me dijiste nada") && EncargoEsperaReglas.nota.contains("todavía no llega") && EncargoEsperaReglas.nota.contains("AVISO DE LA APP"),
       "la nota dice qué hacer si Juan reclama el silencio: todavía no llega, el resultado solo con un AVISO DE LA APP")
let inventado = "Ya me llegó: el comprobante sí aparece en las fotos, el pago está confirmado y podemos responderles que ya está hecho."
revisa(EncargoEsperaReglas.callarAdelanto(inventado, enEspera: true), "en espera, «Ya me llegó: el comprobante sí aparece…» no suena")
revisa(!EncargoEsperaReglas.callarAdelanto(inventado, enEspera: false), "con el resultado ya entregado (sin espera), sí suena")
revisa(EncargoEsperaReglas.callarAdelanto("Ya tengo el resultado: no aparece nada.", enEspera: true), "«ya tengo el resultado» tampoco suena en espera")
revisa(!EncargoEsperaReglas.callarAdelanto("Todavía no llega; te lo digo apenas entre.", enEspera: true), "«todavía no llega» sí suena")
revisa(EncargoEsperaReglas.notaAdelanto.contains("todavía no llega") && EncargoEsperaReglas.notaAdelanto.contains("adivines"), "la nota del adelanto pide decir que todavía no llega, sin adivinar")

print(fallos == 0 ? "\nTodo bien." : "\n\(fallos) fallaron.")
exit(fallos == 0 ? 0 : 1)
