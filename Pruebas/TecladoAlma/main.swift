// Pruebas del Teclado de Alma (Alma/TecladoAlmaReglas.swift; Hub specs/2026-12-17-alma-teclado, T1): qué se manda al tocar
// Mejora, cómo se cambia el texto, cuándo se deshace, dónde no corre y la medida de la barrita.
//   swiftc Alma/TecladoAlmaReglas.swift Pruebas/TecladoAlma/main.swift -o /tmp/teclado-alma && /tmp/teclado-alma
// Las corre el robot en cada PR (testflight.yml, «Probar el Teclado de Alma»).
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
typealias T = TecladoAlmaReglas

// Qué se manda
revisa(T.plan(antes: "hola", despues: "", seleccion: "una parte", yaMovi: false) == .seleccion("una parte"), "con algo seleccionado, se manda solo lo seleccionado")
revisa(T.plan(antes: "hola como estas", despues: nil, seleccion: nil, yaMovi: false) == .antes("hola como estas"), "sin selección y con el cursor al final, lo escrito antes del cursor")
revisa(T.plan(antes: "hola ", despues: "mundo", seleccion: "", yaMovi: false) == .alFinal(5), "con texto después del cursor, primero se lleva el cursor al final")
revisa(T.plan(antes: "hola ", despues: "mundo", seleccion: "", yaMovi: true) == .antes("hola "), "si el cursor no llegó al final, se mejora solo lo de antes (nunca lo que no se leyó)")
revisa(T.plan(antes: "hola", despues: "   \n", seleccion: nil, yaMovi: false) == .antes("hola"), "espacios después del cursor no cuentan como texto")
if case .nada(let a) = T.plan(antes: "  \n", despues: nil, seleccion: "  ", yaMovi: false) { revisa(a == T.avisoVacio, "sin nada escrito, el aviso de escribir algo") } else { revisa(false, "sin nada escrito, no se manda") }
let largo = String(repeating: "a", count: T.tope + 1)
if case .nada(let a) = T.plan(antes: largo, despues: nil, seleccion: nil, yaMovi: false) { revisa(a == T.avisoLargo, "más del tope: no se manda y se pide un pedazo") } else { revisa(false, "más del tope no se manda") }
if case .nada = T.plan(antes: "x", despues: nil, seleccion: largo, yaMovi: false) { revisa(true, "una selección de más del tope tampoco") } else { revisa(false, "una selección de más del tope tampoco") }
revisa(T.textoDe(.seleccion("a")) == "a" && T.textoDe(.antes("b")) == "b" && T.textoDe(.alFinal(3)) == nil && T.textoDe(.nada("x")) == nil, "solo selección y antes llevan texto")

// Lo único que sale
let ficha = "tk_" + String(repeating: "a1", count: 24)
revisa(T.fichaValida(ficha) && !T.fichaValida("tk_123") && !T.fichaValida(nil) && !T.fichaValida("eyJhbGciOi.x.y"), "la ficha: tk_ y 48 hexadecimales; una sesión no es ficha")
let p = T.pedido(ficha: ficha, comando: .mejora, texto: "hola", fisico: true, ipad: true, alto: 52)
revisa(p != nil && Set(p!.keys) == ["tecladoAlma", "ficha", "comando", "texto", "ipad", "alto", "fisico"], "el pedido lleva solo comando, texto, ficha y cómo se veía la barrita")
revisa(p?["hub"] == nil && p?["session"] == nil && p?["token"] == nil, "el pedido nunca lleva la sesión ni la llave del Hub")
revisa(T.pedido(ficha: ficha, comando: .mejora, texto: "hola", fisico: nil, ipad: false, alto: -3).map { $0["fisico"] == nil && ($0["alto"] as? Int) == 0 } == true, "sin saber si hay teclado físico, no se inventa")
revisa(T.pedido(ficha: nil, comando: .mejora, texto: "hola", fisico: nil, ipad: true, alto: 0) == nil, "sin ficha no se manda nada")
revisa(T.pedido(ficha: ficha, comando: .mejora, texto: "  ", fisico: nil, ipad: true, alto: 0) == nil, "sin texto no se manda nada")
revisa(T.pedido(ficha: ficha, comando: .mejora, texto: largo, fisico: nil, ipad: true, alto: 0) == nil, "más del tope no se manda")
revisa(T.urlValida("https://script.google.com/macros/s/abc/exec") != nil, "el Hub (Apps Script) sí")
revisa(T.urlValida("http://script.google.com/macros/s/abc/exec") == nil && T.urlValida("https://otro.com/exec") == nil && T.urlValida(nil) == nil, "a ningún otro lado ni sin https")

// La ficha al día
revisa(T.renovarFicha(tiene: false, vence: nil, ahora: 0), "sin ficha, se pide")
revisa(T.renovarFicha(tiene: true, vence: 1_000 + 6 * 86_400, ahora: 1_000), "si vence en menos de 7 días, se renueva")
revisa(!T.renovarFicha(tiene: true, vence: 1_000 + 20 * 86_400, ahora: 1_000), "si le quedan 20 días, no se pide otra")
revisa(T.renovarFicha(tiene: true, vence: nil, ahora: 1_000), "sin fecha de vencimiento, se pide")

// Lo que vuelve
revisa(T.respuesta(["ok": true, "texto": "Hola, ¿cómo estás?"]) == .texto("Hola, ¿cómo estás?"), "la respuesta buena trae el texto")
revisa(T.respuesta(["ok": false, "error": "Abre Alma una vez para activar el teclado."]) == .aviso("Abre Alma una vez para activar el teclado."), "el aviso del Hub se dice tal cual")
revisa(T.respuesta(nil) == .aviso(T.avisoRed) && T.respuesta(["ok": true, "texto": " "]) == .aviso(T.avisoRed), "sin respuesta o vacía: el aviso de la red")

// Cómo se cambia el texto
revisa(T.armar(original: "\n\nhola como estas ", mejorado: " Hola, ¿cómo estás?\n") == "\n\nHola, ¿cómo estás? ", "se conservan los espacios y saltos del principio y del final")
revisa(T.armar(original: "   ", mejorado: "algo") == "   ", "solo espacios: no se toca")
let e = T.edicion(de: "hola como estas", a: "hola, ¿cómo estás?")
revisa(e == T.Edicion(borrar: 11, poner: ", ¿cómo estás?"), "lo que empieza igual no se borra (menos borrar y escribir)")
revisa(T.edicion(de: "abc", a: "abc") == T.Edicion(borrar: 0, poner: ""), "igual: nada que borrar ni escribir")
revisa(T.edicion(de: "ola 😀", a: "Hola 😀") == T.Edicion(borrar: 5, poner: "Hola 😀"), "cuenta caracteres de verdad (un emoji es uno: deleteBackward borra uno)")
revisa(T.sigueIgual(.antes("hola"), antesAhora: "hola", seleccionAhora: nil), "si nada cambió, se cambia el texto")
revisa(!T.sigueIgual(.antes("hola"), antesAhora: "hola y algo", seleccionAhora: nil), "si Juan siguió escribiendo, no se toca nada")
revisa(!T.sigueIgual(.antes("hola"), antesAhora: "hola", seleccionAhora: "ho"), "si ahora hay algo seleccionado, no se toca nada")
revisa(T.sigueIgual(.seleccion("ho"), antesAhora: "x", seleccionAhora: "ho") && !T.sigueIgual(.seleccion("ho"), antesAhora: "x", seleccionAhora: nil), "una selección: solo si sigue seleccionada")
revisa(!T.sigueIgual(.alFinal(2), antesAhora: "", seleccionAhora: nil) && !T.sigueIgual(.nada("x"), antesAhora: "", seleccionAhora: nil), "sin texto mandado, nunca se cambia")

// Deshacer
let c = T.Cambio(antes: "hola como estas", despues: "Hola, ¿cómo estás?")
revisa(T.puedeDeshacer(c, antesAhora: "Te digo: Hola, ¿cómo estás?"), "se deshace si lo de Alma está justo antes del cursor")
revisa(!T.puedeDeshacer(c, antesAhora: "Hola, ¿cómo estás? y más"), "si Juan escribió después, ya no")
revisa(!T.puedeDeshacer(nil, antesAhora: "x") && !T.puedeDeshacer(T.Cambio(antes: "a", despues: ""), antesAhora: "a"), "sin cambio no hay Deshacer")
let vuelta = T.edicion(de: c.despues, a: c.antes)
revisa(String("Hola, ¿cómo estás?".dropLast(vuelta.borrar)) + vuelta.poner == "hola como estas", "Deshacer deja el texto como estaba")

// Dónde corre y qué dice
revisa(!T.campoPermitido(seguro: true, sensible: false) && !T.campoPermitido(seguro: false, sensible: true) && T.campoPermitido(seguro: false, sensible: false), "en claves y códigos no corre")
revisa(T.estado(acceso: true, ficha: true, permitido: false) == (T.avisoCampo, false), "campo de clave: Mejora apagado")
revisa(T.estado(acceso: false, ficha: true, permitido: true) == (T.avisoAcceso, false), "sin acceso total: dice cómo activarlo")
revisa(T.estado(acceso: true, ficha: false, permitido: true) == (T.avisoSinFicha, false), "sin ficha: abre Alma una vez")
revisa(T.estado(acceso: true, ficha: true, permitido: true) == (T.avisoInicio, true), "todo listo: Mejora encendido")

// Alto y letras
revisa(T.mostrarLetras(fisico: false, eleccion: nil) && !T.mostrarLetras(fisico: true, eleccion: nil), "sin teclado físico se ven las letras; con él, solo la barrita")
revisa(T.mostrarLetras(fisico: true, eleccion: true) && !T.mostrarLetras(fisico: false, eleccion: false), "lo que eligió Juan manda")
revisa(T.alto(letras: false) == T.altoBarrita && T.alto(letras: true) == T.altoBarrita + 4 * T.altoFila, "el alto: barrita sola o con cuatro filas")
revisa(T.filasLetras.flatMap { $0 }.count == T.filasNumeros.flatMap { $0 }.count, "letras y números tienen las mismas teclas (se cambian en su lugar)")
revisa(T.filasLetras[1].contains("ñ") && T.tecla("ñ", mayus: true) == "Ñ" && T.tecla("a", mayus: false) == "a", "con ñ y mayúsculas")

// La medida
var m = T.Medida()
m = T.anotar(m, fisico: true, alto: 52, ahora: 100)
m = T.anotar(m, fisico: false, alto: 252, ahora: 200)
revisa(m.veces == 2 && m.conFisico == 1 && m.sinFisico == 1 && m.alto == 252 && m.ultima == 200, "cuenta cada vez que sale, con o sin teclado físico, y su alto")
revisa(T.anotarMejora(m).mejoras == 1, "cuenta las mejoras")
revisa(T.hayQueEnviar(m), "con veces nuevas, la app la lleva al Hub")
m.enviadas = m.veces
revisa(!T.hayQueEnviar(m), "ya enviada, no se repite")
let datos = try! JSONEncoder().encode(m)
let json = String(data: datos, encoding: .utf8) ?? ""
revisa(!json.contains("texto") && (try? JSONDecoder().decode(T.Medida.self, from: datos)) == m, "la medida es solo números (nunca texto) y se lee igual")
revisa(T.grupoLlavero == "P873UDT96V.com.spacioam.alma.compartido", "el grupo del llavero compartido es el del equipo")

if fallos > 0 { print("\(fallos) fallo(s)"); exit(1) }
print("Todo bien")
