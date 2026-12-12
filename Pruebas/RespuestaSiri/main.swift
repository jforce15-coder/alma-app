// Pruebas de «responderle a Alma por Siri» (Alma/RespuestaSiriReglas.swift; Juan, 10-dic-2026).
//   swiftc Alma/RespuestaSiriReglas.swift Pruebas/RespuestaSiri/main.swift -o /tmp/respuesta-siri && /tmp/respuesta-siri
// Las corre el robot en cada PR (testflight.yml, «Probar la respuesta por Siri»).
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
typealias R = RespuestaSiriReglas

// MARK: - Solo para Alma (nunca a terceros)

let alma = R.Persona(id: "alma", handle: "alma", nombre: "Alma")
revisa(R.esParaAlma(nil) && R.esParaAlma([]), "contestar al aviso sin destinatario: va al chat de Alma")
revisa(R.esParaAlma([alma]), "el remitente del aviso (Alma) sí")
revisa(R.esParaAlma([R.Persona(nombre: "alma")]), "solo con el nombre «Alma» (sin id), sí")
revisa(!R.esParaAlma([R.Persona(id: "c123", handle: "+50255550000", nombre: "Pedro")]), "«mándale a Pedro con Alma»: no se acepta")
revisa(!R.esParaAlma([alma, R.Persona(nombre: "Pilar")]), "Alma y otra persona: no se acepta (nada a terceros)")
revisa(!R.esParaAlma([R.Persona(id: "otro", nombre: "Alma")]), "alguien que se llama Alma pero no es el remitente: no")

// MARK: - El texto

revisa(R.limpio("  sí,   dale \n ya  ") == "sí, dale ya", "el texto llega limpio")
revisa(R.limpio(nil).isEmpty && R.limpio("   ").isEmpty, "sin texto queda vacío (Siri vuelve a preguntar)")
revisa(R.limpio(String(repeating: "a", count: 5000)).count == R.maxLetras, "con tope")

// MARK: - A qué aviso contesta

let t0 = Date(timeIntervalSince1970: 1_000)
let avisos = [R.Aviso(hilo: "alma.retomar", fecha: t0, orbita: "tmviejo", tipo: "equipo"),
              R.Aviso(hilo: "alma.urgentes", fecha: t0.addingTimeInterval(50), orbita: "esabc12", tipo: "urgentes"),
              R.Aviso(hilo: "alma.retomar", fecha: t0.addingTimeInterval(90), orbita: "mpxyz9", tipo: "huespedes")]
revisa(R.delAviso(avisos, conversacion: "alma.retomar")?.orbita == "mpxyz9", "el último aviso del mismo hilo")
revisa(R.delAviso(avisos, conversacion: "alma.urgentes")?.tipo == "urgentes", "su tipo viaja con él")
revisa(R.delAviso(avisos, conversacion: nil) == nil && R.delAviso(avisos, conversacion: " ") == nil, "sin hilo, ninguno")
revisa(R.delAviso(avisos, conversacion: "alma.sola.x") == nil, "un hilo que ya no está, ninguno")

revisa(R.pedido(orbita: "mpxyz9") == ["via": "siri_aviso", "orbita": "mpxyz9"], "al Hub: la marca de Siri y el tema del aviso")
revisa(R.pedido(orbita: nil) == ["via": "siri_aviso"] && R.pedido(orbita: "") == ["via": "siri_aviso"], "sin tema, solo la marca")

// MARK: - Qué dice Siri y qué deja Alma

revisa(R.alResponder(nil, texto: "sí, dale") == R.Decision(siri: .listo, aviso: R.fraseListo), "el Hub sigue trabajando: Siri dice listo y Alma «Listo, lo tomo.»")
revisa(R.alResponder(.listo(alma: "Va."), texto: "sí").siri == .listo && R.alResponder(.tarde, texto: "sí").siri == .listo, "el Hub lo tomó (o sigue): listo")
revisa(R.alResponder(.sinSesion, texto: "sí") == R.Decision(siri: .abrirApp, aviso: R.textoSinSesion), "sin sesión: Siri pide abrir Alma y se dice por qué")
revisa(R.alResponder(.sinRed, texto: "sí").siri == .fallo && R.alResponder(.sinRed, texto: "sí").aviso == R.textoSinRed, "sin internet: falla claro")
revisa(R.alResponder(.fallo, texto: "sí").siri == .fallo, "el Hub dijo que no: falla")

revisa(R.despues(.listo(alma: ""), pronto: nil, texto: "sí") == nil && R.despues(.tarde, pronto: nil, texto: "sí") == nil, "llegó: no se dice nada más")
revisa(R.despues(.fallo, pronto: .fallo, texto: "sí") == nil, "si Siri ya dijo que falló, no se repite")
let tardio = R.despues(.sinRed, pronto: nil, texto: "dile a recepción que mañana llego a las nueve y media")
revisa(tardio?.contains("No le llegó a Alma") == true && tardio?.contains("«dile a recepción que mañana llego a las…»") == true, "falló después del «listo»: se avisa con la respuesta corta")

// MARK: - La frase corta (estilo Modo calle)

revisa(R.frase("Sí, dale") == R.fraseListo && R.frase("No") == R.fraseListo && R.frase("Ya llegó el técnico") == R.fraseListo, "un sí, un no o un dato: «Listo, lo tomo.»")
revisa(R.frase("¿Ya pagó?") == R.fraseReviso && R.frase("qué dijo Pilar") == R.fraseReviso && R.frase("Por qué no entró") == R.fraseReviso, "una pregunta: «Ahora lo reviso.»")
revisa(R.frase("Revisa si ya hicieron la limpieza") == R.fraseReviso && R.frase("Oye, fíjate en el código") == R.fraseReviso, "«revisa…», «fíjate…»: «Ahora lo reviso.»")
revisa(R.frase("Mándale el código") == R.frasePongo && R.frase("Sí, por favor agéndalo para mañana") == R.frasePongo && R.frase("dile que sí") == R.frasePongo, "un pedido de hacer algo: «Me pongo en eso.»")
revisa(R.frase("") == R.fraseListo && R.frase("listo") == R.fraseListo, "vacío o «listo»: «Listo, lo tomo.»")
for f in [R.fraseListo, R.fraseReviso, R.frasePongo] { revisa(f.split(separator: " ").count <= 4, "«\(f)» es corta") }

// MARK: - Una sola ventana

revisa(!R.ventanaDeMas(otras: 0) && R.ventanaDeMas(otras: 1), "la primera ventana se queda; otra se cierra")
revisa(R.esperaSiri > 0 && R.esperaSiri <= 4, "Siri no espera al Hub más de unos segundos")

print(fallos == 0 ? "Todo bien: la respuesta por Siri llega a Alma y Siri contesta corto." : "\(fallos) fallo(s)")
exit(fallos == 0 ? 0 : 1)
