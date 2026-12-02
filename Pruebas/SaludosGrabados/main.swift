// Pruebas de los Saludos grabados (Alma/SaludosGrabadosReglas.swift; Hub #724).
//   swiftc Alma/SaludosGrabadosReglas.swift Pruebas/SaludosGrabados/main.swift -o /tmp/saludos-grabados && /tmp/saludos-grabados
// Las corre el robot en cada PR (testflight.yml, «Probar los saludos grabados»).
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
typealias S = SaludosGrabadosReglas
typealias L = SaludosGrabadosReglas.Llamada

// Cuándo suena
revisa(S.toca(L()), "una llamada normal con Alma saluda con uno grabado")
revisa(S.toca(L(conferencia: true)), "en conferencia, si solo dijeron «Alma», también")
revisa(!S.toca(L(conferencia: true, conPedido: true)), "si dijeron el pedido con «Alma», no saluda")
revisa(!S.toca(L(alma: false)), "Claudio no lleva saludo grabado")
revisa(!S.toca(L(reabierta: true)) && !S.toca(L(porAviso: true)) && !S.toca(L(pantalla: true)), "reabierta, por aviso o en pantalla tienen su frase")
revisa(!S.toca(L(juanHabla: true)), "si Juan ya habla, no se le saluda encima")
revisa(!S.toca(L(sinRed: true)), "con la voz de respaldo no suena")

// Cuál suena
let ids = ["aviso", "s01", "s02", "s03"]
revisa(S.elegir(ids, ultimo: nil, azar: { _ in 0 }) == "s01", "el aviso nunca sale como saludo")
revisa(S.elegir(ids, ultimo: "s01", azar: { _ in 0 }) == "s02", "nunca el mismo dos veces seguidas")
revisa(S.elegir(["aviso"], ultimo: nil) == nil, "sin saludos guardados, ninguno (Alma saluda como antes)")
revisa(S.elegir(["s07"], ultimo: "s07") == "s07", "con uno solo, ese")
var vistos = Set<String>(); for _ in 0..<200 { if let s = S.elegir(ids, ultimo: nil) { vistos.insert(s) } }
revisa(vistos == ["s01", "s02", "s03"], "al azar salen todos")
revisa(S.primerMensaje(retomar: nil) == "", "tras el saludo grabado, ElevenLabs no saluda otra vez")
revisa(S.primerMensaje(retomar: "Por cierto, ya quedó lo del pago.") == "Por cierto, ya quedó lo del pago.", "un tema por retomar sí se dice")

// Un solo saludo (Juan, 25-nov-2026: «estamos haciendo 2 saludos»): la voz que entra después del grabado no saluda
revisa(S.yaSaludo(sono: true, dichas: 0), "sonó el grabado y nadie ha hablado: ya saludó")
revisa(!S.yaSaludo(sono: true, dichas: 2), "si ya hablaron, la frase de la voz que entra sí va (un corte a media plática)")
revisa(!S.yaSaludo(sono: false, dichas: 0), "sin grabado, la voz que entra saluda (es la única)")
let saludoLocal = "Hola, aquí estoy. ¿En qué te ayudo?"   // RespaldoReglas.saludo: el que se oyó dos veces (registro del 25-nov 11:21 UTC)
revisa(S.fraseAlEntrar(saludoLocal, yaSaludo: true, retomar: nil) == "", "sin créditos, tras el grabado la voz local no dice «Hola, aquí estoy»: escucha")
revisa(S.fraseAlEntrar("¡Hola, Juan! Aquí estoy. ¿Qué hacemos?", yaSaludo: true, retomar: nil) == "", "la voz híbrida tampoco saluda otra vez")
revisa(S.fraseAlEntrar(saludoLocal, yaSaludo: true, retomar: "Por cierto, ya quedó lo del pago.") == "Por cierto, ya quedó lo del pago.", "con un tema por retomar, lo dice sin volver a saludar")
revisa(S.fraseAlEntrar(saludoLocal, yaSaludo: false, retomar: nil) == saludoLocal, "sin grabado, la voz local saluda una vez")
revisa(S.fraseAlEntrar("Perdón, se me fue el audio un momento. ¿Qué me decías?", yaSaludo: false, retomar: nil).hasPrefix("Perdón"), "a media plática, su frase de corte sigue igual")

// Cuándo se piden
let t0 = Date(timeIntervalSince1970: 10_000)
revisa(S.pedir(version: nil, local: "", completo: false, ultimo: nil, ahora: t0), "la primera vez se piden")
revisa(!S.pedir(version: "abc", local: "abc", completo: true, ultimo: nil, ahora: t0), "con todos y la misma versión, no")
revisa(S.pedir(version: "abd", local: "abc", completo: true, ultimo: nil, ahora: t0), "si cambió la versión, otra vez")
revisa(S.pedir(version: "abc", local: "abc", completo: false, ultimo: t0.addingTimeInterval(-100), ahora: t0), "si faltan, se siguen pidiendo")
revisa(!S.pedir(version: "abd", local: "abc", completo: false, ultimo: t0.addingTimeInterval(-30), ahora: t0), "como mucho cada 90 s")
// Sigo conectando (guardia 2-dic-2026): no cambia la versión, así que se pide aunque estén todos los saludos.
revisa(S.pedir(version: "abc", local: "abc", completo: true, ultimo: nil, ahora: t0, faltaConecta: true), "si falta Sigo conectando, se pide")
revisa(!S.pedir(version: "abc", local: "abc", completo: true, ultimo: t0.addingTimeInterval(-30), ahora: t0, faltaConecta: true), "Sigo conectando también como mucho cada 90 s")
revisa(S.elegir(["conecta", "aviso", "s03"], ultimo: nil, azar: { _ in 0 }) == "s03" && S.elegir(["conecta"], ultimo: nil) == nil, "Sigo conectando nunca sale como saludo")

// Variedad (Juan, 2-dic-2026): Sigo conectando en variantes, nunca la misma de la vez anterior
revisa(S.esConecta("conecta") && S.esConecta("conecta2") && S.esConecta("conecta9") && !S.esConecta("conecta10") && !S.esConecta("s01"), "Sigo conectando y sus variantes conecta2…conecta9")
revisa(S.esSaludo("s01") && S.esSaludo("s50") && !S.esSaludo("aviso") && !S.esSaludo("conecta3") && !S.esSaludo("sigue1"), "solo s01…s50 son saludos")
let conIds = ["aviso", "s01", "conecta", "conecta2", "conecta3"]
revisa(S.elegir(conIds, ultimo: nil, azar: { _ in 0 }) == "s01", "una variante de Sigo conectando nunca sale como saludo")
revisa(S.elegirConecta(conIds, ultimo: nil, azar: { _ in 0 }) == "conecta", "de las Sigo conectando, una")
revisa(S.elegirConecta(conIds, ultimo: "conecta", azar: { _ in 0 }) == "conecta2", "nunca la de la vez anterior")
revisa(S.elegirConecta(["conecta", "s01"], ultimo: "conecta") == "conecta", "con una sola (un Hub de antes), esa")
revisa(S.elegirConecta(["aviso", "s01"], ultimo: nil) == nil, "sin ninguna guardada, no suena")
var vc = Set<String>(); for _ in 0..<200 { if let c = S.elegirConecta(conIds, ultimo: "conecta2") { vc.insert(c) } }
revisa(vc == ["conecta", "conecta3"], "al azar salen las otras")
revisa(S.otra([Int](), ultimo: nil) == nil && S.otra([4], ultimo: 4) == 4 && S.otra([1, 2], ultimo: 1, azar: { _ in 9 }) == 2, "otra: vacía, una sola y un azar fuera de rango")

// «Sigo en eso, ya casi» en la conferencia: varias frases del Hub, solo las del formato de la llamada
let b64 = Data([1, 0, 2, 0]).base64EncodedString()
let crudas: [[String: Any]] = [["audio": b64, "hz": 48000, "texto": "Sigo en eso, ya casi.", "tras": 15],
                               ["audio": b64, "hz": 48000, "texto": "Ya casi lo tengo."],
                               ["audio": b64, "hz": 16000, "texto": "otro formato"],
                               ["audio": "", "hz": 48000, "texto": "sin audio"]]
let ve = S.esperas(["esperas": crudas], hz: 48000)
revisa(ve.lista.map { $0.texto } == ["Sigo en eso, ya casi.", "Ya casi lo tengo."] && ve.tras == 15, "solo las de 48 kHz y con audio")
let vieja: [String: Any] = ["audio": b64, "hz": 16000, "texto": "Sigo en eso, ya casi.", "tras": 2]
let v1 = S.esperas(["espera": vieja], hz: 16000)
revisa(v1.lista.count == 1 && v1.tras == 5, "un Hub de antes (una sola espera) sigue sirviendo; nunca antes de 5 s")
let otroFormato: [String: Any] = ["audio": b64, "hz": 44100]
revisa(S.esperas(["espera": otroFormato], hz: 48000).lista.isEmpty && S.esperas(nil, hz: 48000).lista.isEmpty, "otro formato o nada: no suena")
let impar: [[String: Any]] = [["audio": Data([1, 0, 2]).base64EncodedString(), "hz": 48000]]
revisa(S.esperas(["esperas": impar], hz: 48000).lista.first?.pcm.count == 2, "un byte suelto se quita")

// Lo que va y viene del Hub
let p = S.pedido(token: "t", sesion: "s", version: "v1", tiene: ["s02", "aviso"])
revisa(p["action"] as? String == "vozSaludosGrabados" && p["session"] as? String == "s" && (p["tiene"] as? [String]) == ["aviso", "s02"], "manda la sesión y los que ya tiene")
revisa(p["conecta"] as? Bool == true, "pide Sigo conectando (el Hub no se la da a una app que no la conoce)")
revisa(p["variantes"] as? Bool == true, "dice que sabe tocar variantes (conecta2…): un Hub nuevo se las da")
let r = S.respuesta(["ok": true, "version": "v1", "completo": false, "clips": [["id": "s01", "mp3": "AAA"], ["id": "../x", "mp3": "BBB"], ["id": "s02", "mp3": ""]]])
revisa(r == S.Respuesta(version: "v1", completo: false, clips: ["s01": "AAA"]), "solo clips con id limpio y audio")
revisa(S.respuesta(["ok": false, "error": "usuario"]) == nil && S.respuesta(nil) == nil, "un error del Hub no cambia nada")

print(fallos == 0 ? "\nTodo bien." : "\n\(fallos) fallo(s).")
exit(fallos == 0 ? 0 : 1)
