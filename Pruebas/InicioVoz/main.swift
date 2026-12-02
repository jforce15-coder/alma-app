// Pruebas del orden al empezar una llamada con ElevenLabs (Alma/InicioVoz.swift).
//   swiftc Alma/InicioVoz.swift Pruebas/InicioVoz/main.swift -o /tmp/inicio-voz && /tmp/inicio-voz
// Las corre el robot en cada PR (testflight.yml, «Probar el inicio de la llamada»).
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}

revisa(InicioVoz.decidir(tipo: InicioVoz.ficha, inicioEnviado: false) == .mandar, "la ficha (con quien_llama) sale primero")
revisa(InicioVoz.decidir(tipo: "user_message", inicioEnviado: false) == .esperar, "lo que dijiste con «Alma» espera a la ficha (conferencia, Modo Inicio)")
revisa(InicioVoz.decidir(tipo: "contextual_update", inicioEnviado: false) == .esperar, "la captura de la pantalla también espera")
revisa(InicioVoz.decidir(tipo: "user_audio_chunk", inicioEnviado: false) == .esperar, "el audio también espera")
revisa(InicioVoz.decidir(tipo: "pong", inicioEnviado: false) == .mandar, "el pong no espera (ElevenLabs no corta la conexión)")
revisa(InicioVoz.decidir(tipo: "user_message", inicioEnviado: true) == .mandar, "después de la ficha, todo sale")
revisa(InicioVoz.tipo(["type": "user_message", "text": "Alma, …"]) == "user_message" && InicioVoz.tipo(["user_audio_chunk": "AAA"]) == "user_audio_chunk",
       "el tipo de cada mensaje")

// La conferencia del 5-nov, en orden: ElevenLabs contesta (metadata) antes de la ventana del saludo.
var salio: [String] = [], espera: [[String: Any]] = [], enviado = false
func mandar(_ o: [String: Any]) {
    if InicioVoz.decidir(tipo: InicioVoz.tipo(o), inicioEnviado: enviado) == .esperar { espera.append(o); return }
    salio.append(InicioVoz.tipo(o))
}
mandar(["type": "user_message", "text": "Alma, a la interesada…"])       // llegó la metadata: el pedido
mandar(["type": InicioVoz.ficha, "dynamic_variables": ["quien_llama": "Juan"]])  // pasó la ventana del saludo
enviado = true
let p = espera; espera = []; p.forEach(mandar)
revisa(salio == [InicioVoz.ficha, "user_message"], "la ficha sale antes que el pedido: Alma sabe que es Juan")

// Guardia 30-nov-2026: el micrófono se abre antes de pedir la ficha, mientras la app está a la vista.
revisa(InicioVoz.microAntesDeFicha(enSegundoPlano: false, motorAndando: false, permiso: true), "a la vista: el micrófono se abre antes de pedir la ficha")
revisa(!InicioVoz.microAntesDeFicha(enSegundoPlano: true, motorAndando: false, permiso: true), "en segundo plano: no (iOS no deja); lo intenta conectar como antes")
revisa(!InicioVoz.microAntesDeFicha(enSegundoPlano: false, motorAndando: true, permiso: true), "con el micrófono ya abierto: nada que hacer")
revisa(!InicioVoz.microAntesDeFicha(enSegundoPlano: false, motorAndando: false, permiso: false), "sin permiso del micrófono: lo dice conectar, como antes")

// Guardia 2-dic-2026: la ficha tardó 16 s, Juan colgó a los 5 s. A los 4 s sin ficha, Alma dice «Sigo conectando».
let I = InicioVoz.self
revisa(I.sigoConectando(segundos: 4, conectando: true, fichaLlego: false, yaSono: false, otraSuena: false, juanHabla: false), "a los 4 s sin ficha: Sigo conectando")
revisa(!I.sigoConectando(segundos: 3.5, conectando: true, fichaLlego: false, yaSono: false, otraSuena: false, juanHabla: false), "antes de 4 s, no")
revisa(!I.sigoConectando(segundos: 5, conectando: true, fichaLlego: true, yaSono: false, otraSuena: false, juanHabla: false), "con la ficha ya llegada, no")
revisa(!I.sigoConectando(segundos: 5, conectando: false, fichaLlego: false, yaSono: false, otraSuena: false, juanHabla: false), "si ya colgó o falló, no")
revisa(!I.sigoConectando(segundos: 9, conectando: true, fichaLlego: false, yaSono: true, otraSuena: false, juanHabla: false), "una sola vez por llamada")
revisa(!I.sigoConectando(segundos: 5, conectando: true, fichaLlego: false, yaSono: false, otraSuena: true, juanHabla: false), "no encima del saludo grabado (espera a que termine)")
revisa(!I.sigoConectando(segundos: 5, conectando: true, fichaLlego: false, yaSono: false, otraSuena: false, juanHabla: true), "si Juan ya habla, no se le pisa")
revisa(I.pasoFicha(segundos: 16, hubMs: 3200) == "Ficha lista en 16 s (Hub 3.2 s)", "el paso dice cuánto tardó el Hub (la diferencia es el arranque en frío o la red)")
revisa(I.pasoFicha(segundos: 2, hubMs: nil) == "Ficha lista en 2 s", "sin tiempos del Hub, como antes")

if fallos > 0 { print("\(fallos) fallaron"); exit(1) }
print("Todo bien")
