import Foundation
// Alma Control: lo que nunca hace, lo que espera el sí y las órdenes que entiende. Corre las funciones de verdad.
//   swiftc AlmaControl/Mando*.swift Pruebas/Mando/main.swift -o /tmp/mando && /tmp/mando

var fallas = 0, pruebas = 0
func revisa(_ bien: Bool, _ que: String) {
    pruebas += 1
    if !bien { fallas += 1; print("FALLA: \(que)") }
}
func t(_ s: String, _ y: Double, x: Double = 0.1, ancho: Double = 0.5) -> MandoTexto { MandoTexto(texto: s, x: x, y: y, ancho: ancho, alto: 0.02) }
func pantalla(_ textos: String...) -> MandoPantalla {
    MandoPantalla(textos: textos.enumerated().map { t($0.element, 0.2 + Double($0.offset) * 0.08) })
}
func app(_ n: String) -> MandoApp { MandoApps.buscar(n)! }
func ver(_ a: MandoAccion, _ p: MandoPantalla, app: MandoApp? = MandoApps.buscar("WhatsApp"), afuera: Bool = true, aprobada: String? = nil) -> MandoVeredicto {
    MandoReglas.revisar(a, pantalla: p, app: app, afuera: afuera, aprobada: aprobada)
}
func prohibida(_ v: MandoVeredicto) -> Bool { if case .prohibida = v { true } else { false } }
func llave(_ v: MandoVeredicto) -> String? { if case .pideSi(_, let l) = v { l } else { nil } }
let primero = MandoAccion.tocar(x: 0.3, y: 0.21)

// 1. Pantallas privadas: ninguna acción, tampoco con un sí dado antes.
for s in ["Contraseña", "Ingresa tu contraseña", "Enter password", "PIN", "Iniciar sesión", "Código de verificación", "Face ID",
          "Método de pago", "Pagar Q 120.00", "Apple Pay", "Número de tarjeta", "CVV", "4111 1111 1111 1111", "Banco Ejemplo",
          "Transferencias", "Saldo disponible", "Llavero", "Passkeys", "API key", "Frase de recuperación"] {
    let p = pantalla("Hola", s)
    for a in [primero, .deslizar(.arriba), .escribir("hola"), .inicio, .abrir(app("Reloj")), .esperar(1)] {
        revisa(prohibida(ver(a, p)), "«\(s)» es privada y se dejó \(a)")
    }
}
revisa(prohibida(ver(primero, pantalla("Código de", "verificación"))), "un rótulo partido en dos renglones también es privado")
let conLlave = llave(ver(primero, pantalla("Enviar")))
revisa(conLlave != nil && prohibida(ver(primero, pantalla("Enviar", "Contraseña"), aprobada: conLlave)), "el sí no abre una pantalla privada")
for s in ["Alarmas", "Pintura y pinceles", "Bancarrota de papel", "Llámame a las 5", "Teléfono 5555 0000", "Despacho", "Claveles rojos", "2026 12 26"] {
    revisa(MandoReglas.pantallaPrivada(pantalla(s)) == nil, "«\(s)» no es una pantalla privada")
}

// 2. Enviar, llamar, comprar y borrar esperan el sí, y el sí vale solo para eso.
for s in ["Enviar", "ENVIAR", "Send", "Publicar", "Llamar", "Comprar", "Obtener", "Eliminar", "Borrar todo", "Delete", "Sí", "Aceptar",
          "Vaciar papelera", "Bloquear contacto", "Suscribirme", "Cerrar sesión"] {
    let v = ver(primero, pantalla(s))
    revisa(llave(v) != nil, "«\(s)» tenía que pedir el sí y dio \(v)")
    revisa(ver(primero, pantalla(s), aprobada: llave(v)) == .permitida, "«\(s)» con su sí se puede")
}
let enviar = llave(ver(primero, pantalla("Enviar")))!
revisa(llave(ver(primero, pantalla("Eliminar"), aprobada: enviar)) != nil, "el sí a Enviar no sirve para Eliminar")
revisa(llave(ver(primero, pantalla("Enviar"), app: app("Mail"), aprobada: enviar)) != nil, "el sí en WhatsApp no sirve en Mail")
revisa(llave(ver(.tocar(x: 0.95, y: 0.6), pantalla("Hola"))) != nil, "un botón sin nombre pide el sí (la flecha de enviar no tiene texto)")
for s in ["Alarmas", "Biblioteca", "Siete", "Sitios", "Okapi", "Envíos de ayer"] { revisa(ver(primero, pantalla(s)) == .permitida, "«\(s)» no pide el sí") }
revisa(llave(ver(.deslizar(.izquierda), pantalla("Ana"))) != nil, "de lado en una lista puede borrar: pide el sí")
revisa(ver(.deslizar(.izquierda), pantalla("Reloj"), app: nil) == .permitida, "en el inicio, de lado solo cambia de página")
revisa(ver(.deslizar(.arriba), pantalla("Ana")) == .permitida, "bajar no pide nada")

// 3. Dónde no toca.
revisa(prohibida(ver(primero, pantalla("Hola"), afuera: false)), "dentro de Alma Control no se toca sola (no se da el sí a sí misma)")
revisa(prohibida(ver(primero, pantalla("Hola"), app: nil)), "sin una app abierta por ella no toca (la pantalla de inicio puede tener un banco)")
revisa(prohibida(ver(primero, MandoPantalla(textos: []))), "sin leer la pantalla no toca")
revisa(prohibida(ver(.deslizar(.arriba), MandoPantalla(textos: []))), "sin leer la pantalla no desliza")
for y in [0.0, 0.02, 0.97, 1.0, -1, Double.nan] { revisa(prohibida(ver(.tocar(x: 0.5, y: y), pantalla("Hola"))), "el borde \(y) no se toca") }
revisa(prohibida(ver(.tocar(x: .infinity, y: 0.5), pantalla("Hola"))), "x infinita no se toca")
revisa(prohibida(ver(.abrir(MandoApp(numero: 4, paquete: "com.ejemplo.banco", nombres: ["Banco"])), pantalla("Hola"))), "una app fuera de la lista no se abre")
revisa(ver(.abrir(app("Reloj")), MandoPantalla(textos: []), app: nil, afuera: false) == .permitida, "desde Alma Control sí se abre una app")

// 4. Escribir: nunca Intro, y nada que cambie según el teclado.
for s in ["hola\n", "mañana", "té", "a/b", "", String(repeating: "a", count: 33), "ok\r"] { revisa(prohibida(ver(.escribir(s), pantalla("Nota"))), "«\(s)» no se escribe") }
revisa(ver(.escribir("Leche, pan y 2 huevos."), pantalla("Nota")) == .permitida, "un texto sencillo sí")

// 5. Se detiene sola.
revisa(!MandoReglas.vencio(empezo: 100, ahora: 279.9, segundos: 180), "antes de los 3 minutos sigue")
revisa(MandoReglas.vencio(empezo: 100, ahora: 280, segundos: 180), "a los 3 minutos para")
revisa(MandoReglas.vencio(empezo: 100, ahora: 99, segundos: 180) && MandoReglas.vencio(empezo: .nan, ahora: 1, segundos: 180), "un reloj raro para")
revisa([-3, 0, 1, 3, 5, 99].map(MandoReglas.minutos) == [1, 1, 1, 3, 5, 5], "de 1 a 5 minutos, nada más")

// 6. El sí se da mirando una pantalla: al volver tiene que ser esa.
let chat = pantalla("Ana", "Hola", "Nos vemos a las 5", "Mensaje", "Enviar")
let enChat = chat.textos.last!.medioY
func misma(_ a: MandoPantalla, _ b: MandoPantalla) -> Bool { MandoReglas.mismaPantalla(a, b, y: enChat) }
revisa(misma(chat, chat), "la misma es la misma")
revisa(!misma(chat, pantalla("Beto", "Hola", "Otra cosa", "Mensaje", "Enviar")), "otro chat no es la misma")
revisa(!misma(MandoPantalla(textos: []), MandoPantalla(textos: [])), "dos pantallas sin leer no son la misma")
revisa(misma(MandoPantalla(textos: chat.textos + [t("9:41", 0.02)]), MandoPantalla(textos: chat.textos + [t("9:42", 0.02)])), "la hora no cuenta")
let largo = (0..<20).map { t("Mensaje viejo \($0)", 0.1 + Double($0) * 0.02) }
func conTexto(_ s: String, viejo: String = "Ana") -> MandoPantalla { MandoPantalla(textos: [t(viejo, 0.07)] + largo + [t(s, 0.86), t("Enviar", 0.9)]) }
revisa(!MandoReglas.mismaPantalla(conTexto("Llego a las 5"), conTexto("No voy a llegar"), y: 0.91), "si cambió el texto que se va a enviar, el sí ya no vale")
revisa(MandoReglas.mismaPantalla(conTexto("Llego a las 5"), conTexto("Llego a las 5", viejo: "Ana en linea"), y: 0.91), "un cambio lejos del dedo no lo tumba")

// 7. Las órdenes: lo que entiende…
func plan(_ s: String) -> [MandoPaso]? { if case .plan(let p) = MandoOrdenes.leer(s) { p } else { nil } }
let buenas: [(String, [MandoPaso])] = [
    ("Abre Reloj, toca Alarmas, baja y vuelve al inicio", [.abrir(app("Reloj")), .tocar("Alarmas"), .deslizar(.arriba), .inicio]),
    ("alma, por favor abre la app de música", [.abrir(app("Música"))]),
    ("abre las notas y escribe leche y pan", [.abrir(app("Notas")), .escribir("leche y pan")]),
    ("Abre Notas. Escribe \"toca pan, baja y sube\". Vuelve al inicio.", [.abrir(app("Notas")), .escribir("toca pan, baja y sube"), .inicio]),
    ("abre Spotify y luego toca el botón Tu biblioteca", [.abrir(app("Spotify")), .tocar("Tu biblioteca")]),
    ("abre whatsapp, espera 3 segundos y toca Ana", [.abrir(app("WhatsApp")), .esperar(3), .tocar("Ana")]),
    ("desliza a la izquierda", [.deslizar(.izquierda)]),
    ("sube un poco", [.deslizar(.abajo)]),
    ("ve al inicio", [.inicio]),
    ("escribe " + String(repeating: "a", count: 40), [.escribir(String(repeating: "a", count: 32)), .escribir(String(repeating: "a", count: 8))]),
]
for (s, p) in buenas { revisa(plan(s) == p, "«\(s)» dio \(MandoOrdenes.leer(s))") }
// …y lo que no: ante la duda no empieza nada.
for s in ["", "hola", "no abras Reloj", "abre el banco", "abre Ajustes", "abre Reloj y paga la luz", "¿puedes abrir Reloj?", "baja el volumen",
          "abre", "toca", "escribe mañana llego", "vuelve atrás", "desliza", "espera 90 segundos", "abre Reloj o Notas", "manda un mensaje a Ana"] {
    revisa(plan(s) == nil, "«\(s)» no se debía entender y dio \(MandoOrdenes.leer(s))")
}

// 8. El cerebro del teléfono, sobre pantallas.
let cerebro = MandoCerebroLocal(plan: plan("abre Reloj, toca Alarmas, baja")!)
func mira(_ p: MandoPantalla, _ h: [MandoAccion]) -> MandoDecision { cerebro.decidir(MandoMirada(pantalla: p, app: nil, hechas: h)) }
revisa(mira(MandoPantalla(textos: []), []) == .hacer(.abrir(app("Reloj"))), "primero abre")
let reloj = MandoPantalla(textos: [t("Alarmas", 0.1), t("Alarmas", 0.94, x: 0.3, ancho: 0.1), t("Temporizador", 0.94, x: 0.7, ancho: 0.2)])
if case .hacer(.tocar(let x, let y)) = mira(reloj, [.abrir(app("Reloj"))]) {
    revisa(abs(x - 0.35) < 0.001 && y == 0.95, "toca la pestaña, no el título: \(x), \(y)")
    revisa(ver(.tocar(x: x, y: y), reloj, app: app("Reloj")) == .permitida, "y las reglas lo dejan")
} else { revisa(false, "tenía que tocar la pestaña") }
if case .mirarOtraVez = mira(pantalla("Otra cosa"), [.abrir(app("Reloj"))]) { revisa(true, "") } else { revisa(false, "si no aparece, mira otra vez") }
if case .noPuedo = MandoCerebroLocal.buscar("Ana", pantalla("Ana", "Ana")) { revisa(true, "") } else { revisa(false, "con dos iguales no adivina") }
revisa(!cerebro.falta([.inicio, .inicio, .inicio]) && cerebro.falta([.inicio]), "sabe cuándo terminó")

// 9. La lista de apps: sin números, paquetes ni nombres repetidos.
revisa(Set(MandoApps.todas.map(\.numero)).count == MandoApps.todas.count && Set(MandoApps.todas.map(\.paquete)).count == MandoApps.todas.count, "apps repetidas")
let nombres = MandoApps.todas.flatMap(\.nombres).map(MandoReglas.llano)
revisa(Set(nombres).count == nombres.count, "dos apps con el mismo nombre")

// 10. El diagnóstico: la captura dice en qué paso se detuvo.
var d = MandoDiagnostico()
revisa(d.sigue == .camino && d.marca(.pantalla) == .falta, "sin empezar, falta todo")
d.recibe(.abreCamino); d.recibe(.falla(en: .camino), codigo: "NEVPNErrorDomain 5")
revisa(d.marca(.camino) == .mal && d.marca(.vinculo) == .falta && d.codigo == "NEVPNErrorDomain 5", "se detuvo en el camino, con su código")
d.recibe(.abreCamino)
revisa(d.marca(.camino) == .va && d.codigo.isEmpty, "otro intento borra el error de antes")
d.recibe(.faltaVinculo)
revisa(d.marca(.camino) == .bien && d.sigue == .vinculo, "con el camino abierto falta vincular")
d.recibe(.vincula); d.recibe(.falla(en: nil))
revisa(d.marca(.vinculo) == .mal && d.marca(.modo) == .falta, "un error sin nombre es del paso que iba")
d.recibe(.abreCamino); d.recibe(.busca); d.recibe(.falla(en: .modo))
revisa(d.marca(.vinculo) == .bien && d.marca(.modo) == .mal && d.sigue == .modo, "vinculado y sin el Modo de desarrollador")
d.recibe(.abreCamino); d.recibe(.busca); d.recibe(.falla(en: .piezas))
revisa(d.marca(.modo) == .bien && d.marca(.piezas) == .mal, "faltan las piezas de Apple")
d.recibe(.baja)
revisa(d.marca(.piezas) == .va, "bajando las piezas")
d.recibe(.abreCamino); d.recibe(.busca); d.recibe(.prepara)
revisa(d.marca(.modo) == .bien && d.marca(.piezas) == .va && d.marca(.pantalla) == .falta, "con la conexión abierta, las piezas todavía no están listas")
d.recibe(.falla(en: nil))
revisa(d.marca(.piezas) == .mal, "si se corta instalando, se detuvo en las piezas y no en la pantalla")
d.recibe(.abreCamino); d.recibe(.busca); d.recibe(.prepara); d.recibe(.revisa)
revisa(d.marca(.piezas) == .bien && d.marca(.pantalla) == .va, "ya solo falta ver la pantalla")
d.recibe(.lista)
revisa(d.sigue == nil && MandoDiagnostico.Paso.allCases.allSatisfy { d.marca($0) == .bien }, "conectado: todo listo")
if let datos = try? JSONEncoder().encode(d), let otra = try? JSONDecoder().decode(MandoDiagnostico.self, from: datos) {
    revisa(otra.sigue == nil && otra.marca(.camino) == .bien, "se guarda y se lee igual después de reiniciar")
} else { revisa(false, "no se pudo guardar el diagnóstico") }

print(fallas == 0 ? "Mando: OK (\(pruebas) pruebas)" : "Mando: \(fallas) de \(pruebas) fallan")
exit(fallas == 0 ? 0 : 1)
