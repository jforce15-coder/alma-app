// Pruebas de la lógica pura de las Sesiones de los 4 (Alma/SesionesReglas.swift; Hub specs/2026-12-12-sesiones-de-los-4).
// Corren solas, sin iOS, desde la raíz del repo:
//   swiftc Alma/SesionesReglas.swift Pruebas/Sesiones/main.swift -o /tmp/sesiones && /tmp/sesiones
// Las corre el robot en cada PR (testflight.yml, «Probar sesiones»).
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
typealias S = SesionesReglas

// Los 4: un solo almacén para las cuatro pestañas (el login se hace una vez; Juan, 13-dic-2026), el que era del Navegador
do {
    revisa(S.almacen == UUID(uuidString: "5E510A04-0003-4C4F-9A11-0000000000A0"), "un solo almacén, el que era del Navegador (los logins de ahí siguen)")
    revisa(S.almacenesViejos.count == 3 && !S.almacenesViejos.contains(S.almacen), "los almacenes viejos de los otros tres se unen al único (nunca el único mismo)")
    revisa(S.Rol.coordinador.colorHex == 0xFF9A62 && S.Rol.buscador.colorHex == 0x22DD77 && S.Rol.navegador.colorHex == 0x3D8BFF && S.Rol.revisor.colorHex == 0xFFC800, "peach orange, verde, azul y amarillo en neón (los de js/alma-cuatro-colores.js del Hub)")
    revisa(S.Rol.coordinador.pasos.isEmpty && !S.Rol.revisor.pasos.contains("tocar") && S.Rol.navegador.pasos.contains("adjuntar"), "el Coordinador no navega, el Revisor solo mira, el Navegador hace todo")
}

// Los pasos: lista cerrada, el Hub nunca manda código
do {
    revisa(S.validar(rol: .navegador, accion: "abrir", datos: ["url": "https://www.example.com/x?y=1"]) == nil, "abrir una url https")
    for u in ["javascript:alert(1)", "http://example.com", "file:///etc/hosts", "data:text/html,hola", "https://usuario:clave@example.com/", "https://ejemplo", "https://exa mple.com"] {
        revisa(S.validar(rol: .navegador, accion: "abrir", datos: ["url": u]) != nil, "se niega a abrir «\(u)»")
    }
    revisa(S.validar(rol: .navegador, accion: "correr_js", datos: ["codigo": "alert(1)"]) != nil && S.validar(rol: .navegador, accion: "eval", datos: [:]) != nil, "un paso que no está en la lista se niega")
    revisa(S.validar(rol: .revisor, accion: "tocar", datos: ["numero": "2"]) != nil && S.validar(rol: .revisor, accion: "leer", datos: [:]) == nil, "el Revisor no toca")
    revisa(S.validar(rol: .coordinador, accion: "leer", datos: [:]) != nil, "el Coordinador no tiene pestaña")
    revisa(S.validar(rol: .navegador, accion: "tocar", datos: ["numero": NSNumber(value: 7)]) == nil && S.validar(rol: .navegador, accion: "tocar", datos: ["numero": "x7"]) != nil, "tocar lleva un número")
    revisa(S.validar(rol: .navegador, accion: "escribir", datos: ["numero": "3", "texto": "4111 1111 1111 1111"]) != nil, "nunca escribe una tarjeta")
    revisa(S.validar(rol: .navegador, accion: "adjuntar", datos: ["archivos": ["b1-foto", "b2-foto"]]) == nil && S.validar(rol: .navegador, accion: "adjuntar", datos: ["archivos": ["../../etc"]]) != nil, "adjuntar solo con ids de la bandeja")
}

// Pausa de privacidad: nada de la página sale
do {
    let r: [String: Any] = ["ok": true, "texto": "Hola", "elementos": ["1 · campo · Usuario = «juan»"], "valor": "secreto", "cookie": "sid=1", "password": "x", "te_toca": true, "motivo": "codigo"]
    let s = S.salida(r, pausa: nil, sitio: "example.com")
    let t = s["te_toca"] as? [String: Any]
    revisa(s.count == 1 && t?["motivo"] as? String == "codigo" && t?["sitio"] as? String == "example.com", "con te_toca solo sale el motivo y el sitio")
    let b: [String: Any] = ["te_toca": true, "motivo": "boton", "que": String(repeating: "a", count: 300), "texto": "Hola"]
    let sb = S.salida(b, pausa: nil, sitio: "example.com"), tb = sb["te_toca"] as? [String: Any]
    revisa(sb.count == 1 && tb?["motivo"] as? String == "boton" && (tb?["que"] as? String)?.count == 120, "un botón que toca Juan: sale cuál es, corto, y nada más")
    let sc = S.salida(b, pausa: "clave", sitio: "example.com")["te_toca"] as? [String: Any]
    revisa(sc?["motivo"] as? String == "clave" && sc?["que"] == nil, "con algo privado a la vista, ni eso")
    revisa((S.salida(["te_toca": true, "motivo": "codigo", "que": "x"], pausa: nil, sitio: "")["te_toca"] as? [String: Any])?["que"] == nil, "los demás motivos no llevan texto de la página")
    let s2 = S.salida(["ok": true, "texto": "Hola"], pausa: "clave", sitio: "example.com")
    revisa(s2["texto"] == nil && s2["te_toca"] != nil, "con la pausa puesta no sale el texto aunque la página contestara")
    let s3 = S.salida(["ok": true, "texto": String(repeating: "a", count: 3000), "cookie": "sid", "valor": "x", "password": "y"], pausa: nil, sitio: "")
    revisa(s3["cookie"] == nil && s3["valor"] == nil && s3["password"] == nil && (s3["texto"] as? String)?.count == 1800, "nunca cookies, valores ni contraseñas; el texto con tope")
    let mal = S.salida(["ok": true, "que": "Escribí en «Teléfono»", "confirmado": false, "valor": "teléfono tapado, termina en 88"], pausa: nil, sitio: "")
    let bien = S.salida(["ok": true, "que": "Escribí en «Teléfono»", "confirmado": true], pausa: nil, sitio: "")
    revisa((mal["que"] as? String)?.contains("no quedó igual") == true && mal["valor"] == nil && bien["que"] as? String == "Escribí en «Teléfono»", "si no quedó bien escrito, lo dice sin el valor")
    revisa(S.sitio("https://www.Example.com/a?b=c") == "example.com", "el sitio, sin la ruta")
}

// Turno de trabajo
do {
    revisa(S.pasoSeguro(enfocado: false, pausa: false, corriendo: false, lista: true), "sin foco, sin pausa, sin paso y lista: paso seguro")
    revisa(!S.pasoSeguro(enfocado: true, pausa: false, corriendo: false, lista: true) && !S.pasoSeguro(enfocado: false, pausa: true, corriendo: false, lista: true) && !S.pasoSeguro(enfocado: false, pausa: false, corriendo: true, lista: true), "un campo enfocado, una pausa o un paso corriendo no es seguro")
    revisa(S.aparato(esPad: true) == .ipad && S.aparato(esPad: false) == .iphone, "iPad o iPhone")
    revisa(S.cada(3) == 3 && S.cada(nil) == 20 && S.cada(0.1) == 2 && S.cada(900) == 20, "el latido: lo que dice el Hub, entre 2 y 20 s (el Hub da por inactivo a los 45 s)")
    revisa(S.despierta(tuyo: true, activos: true, corriendo: false, cada: 20) && S.despierta(tuyo: false, activos: false, corriendo: true, cada: 20) && S.despierta(tuyo: true, activos: false, corriendo: false, cada: 3), "la pantalla no se duerme con un pedido abierto, con un paso corriendo o con el latido rápido")
    revisa(!S.despierta(tuyo: true, activos: false, corriendo: false, cada: 20) && !S.despierta(tuyo: true, activos: false, corriendo: false, cada: 60), "en reposo vuelve el bloqueo automático")
    revisa(!S.despierta(tuyo: false, activos: true, corriendo: false, cada: 3), "si trabaja el otro aparato, este se puede dormir")
    let tapa = S.salida(["ok": false, "tapado": true, "tapado_por": "botón · Cerrar aviso", "id_tapa": 14, "instruccion": "x"], pausa: nil, sitio: "example.com")
    revisa((tapa["ok"] as? Bool) == false && (tapa["error"] as? String ?? "").contains("Cerrar aviso") && (tapa["error"] as? String ?? "").contains("14") && tapa["tapado_por"] == nil, "algo tapa el elemento: sale qué lo tapa y su número, como error")
    let mudo = S.salida(["ok": false], pausa: nil, sitio: "example.com")
    revisa(!(mudo["error"] as? String ?? "").isEmpty, "un «no» sin motivo dice al menos que no hubo motivo")
    let permiso = S.salida(["necesita_permiso": true, "que": "Tocar «Eliminar»"], pausa: nil, sitio: "example.com")
    revisa(permiso["error"] == nil && (permiso["necesita_permiso"] as? Bool) == true, "pedir permiso no es un error")
    revisa(S.salida(["ok": true, "texto": "Hola"], pausa: nil, sitio: "example.com")["error"] == nil, "un paso que salió bien no lleva error")
}

// Bandeja del aparato
do {
    revisa(S.nombreSeguro("../../etc/passwd") == "passwd" && S.nombreSeguro("Foto 01.jpg") == "Foto 01.jpg" && S.nombreSeguro("") == "archivo", "nombres seguros, sin carpetas")
    let id = S.idArchivo(n: 3, nombre: "Foto 01.JPG")
    revisa(id == "b3-foto01jpg" && S.idValido(id), "id de la bandeja: corto y válido para adjuntar")
    revisa(S.tipo("a.JPG") == "image/jpeg" && S.tipo("b.heic") == "image/heic" && S.tipo("c.xyz") == "application/octet-stream", "el tipo por la extensión")
}

// La vista (Juan, 12-dic-2026)
do {
    revisa(S.disposicion(esPad: true) == .mosaico && S.disposicion(esPad: false) == .tarjetas, "iPad mosaico 2 × 2, iPhone tarjetas")
    revisa(S.historial(["1", "2", "3", "4", "5", "6", "7"]).count == 5, "el historial muestra las últimas 5 cosas")
    revisa(S.minimiza(arrastre: -150, velocidad: 0) && S.minimiza(arrastre: -20, velocidad: -1000) && !S.minimiza(arrastre: -40, velocidad: -100), "deslizar hacia arriba minimiza")
    revisa(S.estado("durmiendo", espera: "aprobacion", pausa: false) == "Espera tu sí" && S.estado("trabajando", espera: "", pausa: true) == "Te toca a ti", "la pastilla de estado")
revisa(S.estado("apagado", espera: "", pausa: false) == "Se apagó", "apagado a medias no dice Libre")
}

// La historia de cada agente (Juan, 13-dic-2026: «no queda claro cuál es el primero y cuál es el último»)
do {
    let gt = TimeZone(identifier: "America/Guatemala")!
    let nb = { (s: String) in s.replacingOccurrences(of: "\u{00A0}", with: " ") }
    let t0 = 1_797_093_120_000.0   // 12 dic 2026, 10:32 a. m. en Guatemala (16:32 UTC)
    revisa(nb(S.hora12(t0, zona: gt)) == "10:32 a. m.", "la hora en 12 h, como SAHora.texto: 10:32 a. m.")
    revisa(nb(S.hora12(t0 + 3 * 3600_000, zona: gt)) == "1:32 p. m." && nb(S.hora12(t0 - 10 * 3600_000 - 27 * 60_000, zona: gt)) == "12:05 a. m.", "sin cero adelante; la medianoche es 12:05 a. m.")
    revisa(nb(S.hora12(t0, zona: TimeZone(identifier: "Europe/Madrid")!)) == "5:32 p. m.", "la hora es la del aparato (su zona)")

    // Ahora: una sola fila; lo que necesita a Juan va primero
    let p = S.ahora(pide: "Borrar 12 fotos viejas", pausa: "Inicia sesión en airbnb.com.", paso: "Subiendo fotos", trabajando: true, ultimo: t0, zona: gt)
    revisa(p.tipo == .permiso && p.texto == "Necesita tu sí: Borrar 12 fotos viejas", "pide permiso: «Necesita tu sí: …», antes que todo lo demás")
    let tt = S.ahora(pide: nil, pausa: "Inicia sesión en airbnb.com.", paso: "Subiendo fotos", trabajando: true, ultimo: t0, zona: gt)
    revisa(tt.tipo == .teToca && tt.texto == "Te toca a ti: Inicia sesión en airbnb.com", "te toca: «Te toca a ti: …», sin el punto final")
    let tr = S.ahora(pide: nil, pausa: nil, paso: "Subiendo la foto 3 de 12", trabajando: true, ultimo: t0, zona: gt)
    revisa(tr.tipo == .trabaja && tr.texto == "Ahora: Subiendo la foto 3 de 12", "trabaja: «Ahora: <paso>»")
    revisa(S.ahora(pide: nil, pausa: nil, paso: "  ", trabajando: true, ultimo: nil).texto == "Ahora: trabajando", "trabaja sin paso dicho: «Ahora: trabajando»")
    let li = S.ahora(pide: nil, pausa: nil, paso: "Viejo", trabajando: false, ultimo: t0, zona: gt)
    revisa(li.tipo == .libre && nb(li.texto) == "Libre · no necesita nada de ti · último paso a las 10:32 a. m.", "libre: dice que no necesita nada de Juan y la hora del último paso")
    let re = S.ahora(pide: nil, pausa: nil, paso: "", trabajando: false, ultimo: t0, zona: gt, ahoraMs: t0 + 60_000)
    revisa(re.tipo == .trabaja && nb(re.texto) == "Trabajando paso a paso · no necesita nada de ti · último paso a las 10:32 a. m.", "un paso hace 1 min: sigue trabajando paso a paso, no «Libre» (Juan, 13-dic-2026: «¿qué espera de mí?»)")
    revisa(S.ahora(pide: nil, pausa: nil, paso: "", trabajando: false, ultimo: t0, zona: gt, ahoraMs: t0 + 4 * 60_000).tipo == .libre, "un paso hace 4 min: libre")
    revisa(S.ahora(pide: "Borrar 1 foto", pausa: nil, paso: "", trabajando: false, ultimo: t0, zona: gt, ahoraMs: t0 + 60_000).tipo == .permiso, "lo que necesita a Juan sigue primero")
    revisa(S.ahora(pide: nil, pausa: nil, paso: "", trabajando: false, ultimo: nil).texto == "Libre · todavía sin pasos", "libre y sin pasos todavía")
    revisa(S.ahora(pide: "", pausa: nil, paso: "", trabajando: false, ultimo: nil).texto == "Necesita tu sí", "un permiso sin texto igual se ve")

    // Lo que hizo: del más nuevo al más viejo, con hora; el primero es «Último»
    let m = 60_000.0
    let desordenado: [(ts: Double, que: String)] = [(t0 - 9 * m, "abrir airbnb.com"), (t0, "tocar #14"), (t0 - 2 * m, "leer"), (t0 - 30 * m, "Empezó la tarea"), (t0 - 4 * m, "escribir #3 (12 letras)"), (t0 - 20 * m, "bajar"), (t0 - 1 * m, "  ")]
    let l = S.lineaDeTiempo(desordenado, zona: gt)
    revisa(l.map { $0.texto } == ["tocar #14", "leer", "escribir #3 (12 letras)", "abrir airbnb.com", "bajar"], "del más nuevo (arriba) al más viejo (abajo), aunque lleguen desordenados; sin filas vacías; hasta 5")
    revisa(l.count == S.historialMax && l.first?.esUltimo == true && l.dropFirst().allSatisfy { !$0.esUltimo }, "solo el de arriba lleva la marca «Último»")
    revisa(nb(l[0].hora) == "10:32 a. m." && nb(l[1].hora) == "10:30 a. m." && nb(l[4].hora) == "10:12 a. m.", "cada paso con su hora de reloj")
    let empate = S.lineaDeTiempo([(t0, "primero en llegar"), (t0, "segundo en llegar"), (0, "sin hora")], zona: gt)
    revisa(empate.map { $0.texto } == ["primero en llegar", "segundo en llegar", "sin hora"] && empate[2].hora == "", "a la misma hora, el orden del Hub; sin hora, abajo y sin inventar una")
    revisa(S.lineaDeTiempo([]).isEmpty && !S.sinHistoria.isEmpty, "sin pasos: la frase «Todavía no hizo nada.»")
    let delHub = S.hist([["ts": NSNumber(value: t0), "que": "leer", "tipo": "paso"], ["ts": "1797093000000", "que": "abrir"], ["que": "sin hora"]])
    revisa(delHub.count == 3 && delHub[0].ts == t0 && delHub[1].ts == 1_797_093_000_000 && delHub[2].ts == 0, "lo que manda el Hub (ts en ms, número o texto) se lee bien")
    revisa(S.marcaUltimo == "Último" && S.tituloHistoria == "Lo que hizo", "las mismas palabras que Los 4 del Hub")
}

// Dónde vive la pestaña viva (Juan, 13-dic-2026: «la abro y sale en blanco»)
do {
    revisa(S.dondeVive(pedido: .completa, hay: [.tarjeta, .completa]) == .completa, "abierta a pantalla completa: la pestaña va a la pantalla completa aunque la tarjeta siga en pantalla")
    revisa(S.dondeVive(pedido: .tarjeta, hay: [.tarjeta, .completa]) == .tarjeta, "al minimizar vuelve a la tarjeta aunque la pantalla completa todavía se esté yendo")
    revisa(S.dondeVive(pedido: .completa, hay: [.tarjeta]) == .tarjeta, "mientras la pantalla completa no llega, se queda en la tarjeta (nunca en un lugar que no está)")
    revisa(S.dondeVive(pedido: .aviso, hay: [.completa]) == nil && S.dondeVive(pedido: .tarjeta, hay: []) == nil, "sin su lugar ni la tarjeta: al garaje")
}

// La pantalla de trabajo de la pestaña (13-dic-2026: en la tarjeta chica la barra de abajo tapaba los botones de arriba)
do {
    let t = S.marco(ancho: 500, alto: 160, lugar: .tarjeta)
    revisa(t.escala == 0.25 && t.alto == 640 && t.ancho == 2000, "en la tarjeta chica del mosaico la página conserva el alto de un teléfono y se ve en miniatura")
    revisa(abs(t.ancho * t.escala - 500) < 1 && abs(t.alto * t.escala - 160) < 1, "la miniatura llena justo su tarjeta")
    revisa(S.marco(ancho: 1000, alto: 700, lugar: .tarjeta) == S.Marco(ancho: 1000, alto: 700, escala: 1), "una tarjeta grande: su tamaño, sin escala")
    revisa(S.marco(ancho: 844, alto: 180, lugar: .aviso) == S.Marco(ancho: 844, alto: 180, escala: 1), "en «Te toca a ti» Juan escribe: nunca en miniatura, tampoco acostado")
    revisa(S.salida(["ok": true, "sin_lo_suyo": true], pausa: nil, sitio: "")["sin_lo_suyo"] == nil, "la marca de una lectura vaciada no sale al Hub")
    let f = S.marco(ancho: 300, alto: 700, lugar: .tarjeta)
    revisa(f.ancho == 390 && f.escala < 1 && f.alto > 700, "una miniatura angosta: el ancho de un teléfono")
    revisa(S.marco(ancho: 350, alto: 200, lugar: .completa) == S.Marco(ancho: 350, alto: 200, escala: 1), "a pantalla completa la toca Juan: nunca en miniatura")
    revisa(S.marco(ancho: 800, alto: 300, lugar: nil).escala == 1, "en el garaje ocupa la ventana, sin escala")
    revisa(S.marco(ancho: 0, alto: 0, lugar: .tarjeta) == S.Marco(ancho: 390, alto: 640, escala: 1), "un contenedor sin tamaño todavía: el mínimo, sin dividir entre cero")
    revisa(S.version("1.4", compilacion: "812") == "1.4 (812)" && S.version("1.4", compilacion: nil) == "1.4" && S.version(nil, compilacion: nil) == "", "la versión del latido lleva la compilación")
    revisa(S.version("1.4.10", compilacion: "20261213045959").count <= 20, "la versión del latido cabe en lo que guarda el Hub")
}

// La página que se recuerda al volver a abrir la app
do {
    revisa(S.paraRecordar("https://www.airbnb.com/hosting/listings?code=123#x") == "https://www.airbnb.com/hosting/listings", "se recuerda la página sin lo de después de ? ni #")
    revisa(S.paraRecordar("http://www.airbnb.com/") == nil && S.paraRecordar("about:blank") == nil && S.paraRecordar(nil) == nil && S.paraRecordar("") == nil, "solo https")
}

// Todo paso tiene tope y siempre contesta (13-dic-2026: un «tocar» nunca contestó y la pestaña quedó ocupada para siempre)
do {
    for a in S.pasos.sorted() where a != "descargar" {
        let tope = S.topePaso(a)
        revisa(tope > 0 && tope <= S.entregaHub - 10, "«\(a)» contesta antes de que el Hub lo vuelva a entregar (\(Int(tope)) s)")
    }
    revisa(S.topePaso("descargar") > 180 && S.topePaso("un paso nuevo") <= S.entregaHub - 10, "descargar lleva su tope de 3 minutos; un paso nuevo, el tope de fábrica")
    revisa(S.topeJS >= 5 && S.topeJS * 2 < S.topePaso("tocar") && S.fraseJSMudo.contains("\(Int(S.topeJS)) s"), "la página tiene \(Int(S.topeJS)) s para contestar: caben dos esperas en un paso y la frase dice el mismo número")
    let cinco: [String: Any] = ["numero": "5"], siete: [String: Any] = ["numero": NSNumber(value: 7)]
    revisa(S.pasoCorto("tocar", datos: cinco) == "tocar 5" && S.pasoCorto("tocar", datos: siete) == "tocar 7", "un paso se nombra corto: «tocar 5»")
    let c = S.pasoCorto("abrir", datos: ["url": "https://www.example.com/anuncio/123?clave=secreta"])
    revisa(c == "abrir example.com", "de una dirección solo sale el sitio, nunca la ruta ni lo de después de «?»")
    revisa(!S.pasoCorto("escribir", datos: ["numero": "3", "texto": "hola mundo"]).contains("hola"), "el texto escrito no sale en el nombre del paso")
    let t = S.salida(["ok": false, "error": S.fraseTope("tocar 5", segundos: 45)], pausa: nil, sitio: "example.com")
    let te = (t["error"] as? String) ?? ""
    revisa((t["ok"] as? Bool) == false && te.contains("tocar 5") && te.contains("45 s"), "el tope sale como un «no» con el paso y los segundos")
    revisa(S.fraseTrabada("tocar 5", segundos: 12).contains("12 s") && S.fraseSalio("tocar 5").contains("salió de la pantalla") && S.fraseCerrada("tocar 5").contains("se cerró"), "trabada, fuera de la pantalla o cerrada: cada una dice lo suyo")
    for f in [S.fraseTope("tocar 5", segundos: 45), S.fraseTrabada("tocar 5", segundos: 12), S.fraseSalio("tocar 5"), S.fraseCerrada("tocar 5")] {
        revisa(f.count <= 300 && f.contains("tocar 5"), "el motivo cabe en lo que guarda el Hub (300) y nombra el paso")
    }
}

// Un paso entregado siempre recibe respuesta
do {
    revisa(S.entrega(id: "ps1", enCurso: nil) == .correr, "con la pestaña libre, el paso se corre")
    revisa(S.entrega(id: "ps1", enCurso: "ps1") == .repetida, "el mismo paso entregado otra vez mientras corre se deja seguir (no se contesta dos veces)")
    revisa(S.entrega(id: "ps2", enCurso: "ps1") == .ocupada && S.entrega(id: "ps2", enCurso: "") == .ocupada, "otro paso con la pestaña ocupada se contesta en el acto (antes se tiraba en silencio)")
}

// El latido no depende del paso ni de un aviso del sistema
do {
    revisa(S.late(.activa) && S.late(.inactiva) && !S.late(.fondo), "late con la app en la pantalla, también con un aviso del sistema encima; en segundo plano no")
    revisa(S.alFrente(.activa) && !S.alFrente(.inactiva) && !S.alFrente(.fondo) && (S.noDisponible["no_disponible"] as? Bool) == true, "un paso solo corre con la app al frente; si no, vuelve con no_disponible")
    revisa(S.trabada(sinSenal: 10, vigiaTarde: 0, enPantalla: true) && S.trabada(sinSenal: 40, vigiaTarde: 0.3, enPantalla: true), "10 s sin señal del hilo de la pantalla: trabada")
    revisa(!S.trabada(sinSenal: 4, vigiaTarde: 0, enPantalla: true), "una pausa corta no es una trabada")
    revisa(!S.trabada(sinSenal: 300, vigiaTarde: 300, enPantalla: true), "si el propio vigía llegó tarde (iOS congeló la app entera), no es una trabada")
    revisa(!S.trabada(sinSenal: 300, vigiaTarde: 0, enPantalla: false), "en segundo plano no se mira")
    revisa(S.trabadaTras > S.vigiaCada * 2 && S.trabadaTras < S.topePaso("tocar"), "la trabada se avisa antes de que venza el paso")
}

// Lo que la página pide sola: se resuelve solo, de la forma segura, y el resultado lo dice
do {
    func texto(_ r: [String: Any], _ k: String) -> String { (r[k] as? String) ?? "" }
    func bien(_ r: [String: Any]) -> Bool? { r["ok"] as? Bool }
    revisa(S.aceptaConfirmacion == false, "un confirm() nunca se acepta solo")
    let ok: [String: Any] = ["ok": true, "cambio": "Toqué «Quitar foto»."]
    let c = S.conPedidos(ok, [S.Pide.confirmacion("¿Quitar esta foto del anuncio?")], actua: true)
    let ce = texto(c, "error"), cc = texto(c, "cambio")
    revisa(bien(c) == false && ce.contains("pidió confirmación") && ce.contains("¿Quitar esta foto del anuncio?") && ce.contains("Se canceló"), "tocar algo que pide confirmación: sale «no», con lo que pidió la página y que se canceló")
    revisa(cc.hasPrefix("Toqué «Quitar foto».") && cc.contains("pidió confirmación"), "y queda dicho en «cambio», después de lo que ya decía")
    let a = S.conPedidos(ok, [S.Pide.alerta("Guardado")], actua: true)
    revisa(bien(a) == true && a["error"] == nil && texto(a, "cambio").contains("«Guardado»"), "un aviso (alert) no hace fallar el paso: se dice y sigue")
    let l = S.conPedidos(["ok": true, "texto": "Hola"], [S.Pide.confirmacion("¿Salir?")], actua: false)
    revisa(bien(l) == true && l["error"] == nil && texto(l, "cambio").contains("¿Salir?"), "al leer o abrir, la confirmación cancelada se dice pero la lectura sigue siendo buena")
    let p = S.conPedidos(["necesita_permiso": true, "que": "Tocar «Eliminar»"], [S.Pide.confirmacion("x")], actua: true)
    revisa(p["error"] == nil && (p["necesita_permiso"] as? Bool) == true, "pedir permiso sigue siendo pedir permiso")
    let e = S.conPedidos(["ok": false, "error": "Algo tapa ese elemento"], [S.Pide.pregunta("Nombre")], actua: true)
    revisa(texto(e, "error") == "Algo tapa ese elemento", "un error que ya venía no se pisa")
    revisa(texto(S.conPedidos(ok, [], actua: true), "cambio") == "Toqué «Quitar foto».", "sin pedidos, el resultado sale igual")
    let v = S.conPedidos(ok, [S.Pide.ventana("example.com"), S.Pide.app("otraapp"), S.Pide.camara, S.Pide.archivos], actua: true)
    let vc = texto(v, "cambio")
    revisa(bien(v) == true && vc.contains("otra ventana (example.com)") && vc.contains("otra app (otraapp): no se abrió"), "otra ventana y otra app: se dice qué pasó y el paso sigue")
    revisa((1...6).reduce([S.Pide]()) { l, _ in S.sumar(.llaveAcceso, a: l) } == [.llaveAcceso], "seis mensajes de la llave de acceso cuentan uno")
    revisa((1...8).reduce([S.Pide]()) { l, _ in S.sumar(.camara, a: l) }.count == 6 && S.sumar(.llaveAcceso, a: [.camara]) == [.camara, .llaveAcceso], "lo demás sigue igual, seis como mucho")
    revisa(!S.cancela(.llaveAcceso) && S.frase(.llaveAcceso).contains("la escribe Juan"), "la llave de acceso no corta el paso: el agente busca la contraseña, que escribe Juan")
    revisa(S.frase(.camara).contains("se negó") && S.frase(.archivos).contains("adjuntar"), "la cámara se niega; los archivos van con adjuntar")
    let largo = S.frase(.confirmacion(String(repeating: "a ", count: 400) + "\n\tfin"))
    revisa(largo.count < S.pideMax + 140 && !largo.contains("\n"), "el texto de la página sale corto y en una línea")
    var varias: [S.Pide] = Array(repeating: S.Pide.alerta("Uno"), count: 5)
    varias.append(S.Pide.alerta(String(repeating: "b", count: 300))); varias.append(S.Pide.alerta("Tres")); varias.append(S.Pide.alerta("Cuatro"))
    let mc = texto(S.conPedidos(ok, varias, actua: false), "cambio")
    revisa(mc.count <= 400 && mc.components(separatedBy: "«Uno»").count == 2, "muchos avisos: sin repetir y con tope")
    let s = S.salida(S.conPedidos(ok, [S.Pide.confirmacion("¿Quitar?")], actua: true), pausa: "clave", sitio: "example.com")
    revisa(s.count == 1 && s["te_toca"] != nil, "con la pausa de privacidad, lo que pidió la página tampoco sale")
    revisa(S.preguntaCamara(aLaVista: true, corriendo: false) && !S.preguntaCamara(aLaVista: false, corriendo: false) && !S.preguntaCamara(aLaVista: true, corriendo: true), "la cámara solo se pregunta con la pestaña delante de Juan y sin un paso corriendo")
}

// Releer en el mismo paso (Mejora de navegación, 13-dic-2026): un «no encuentro» o un «esperé» vuelve con la página leída.
do {
    let no: [String: Any] = ["ok": false, "error": "No encuentro ese elemento. Vuelve a leer la página (leer_pagina)."]
    revisa(S.releer("tocar", no) && S.releer("adjuntar", ["ok": false, "error": "No encuentro ese elemento. Vuelve a leer la página."]), "un «no encuentro» en tocar o adjuntar se relee")
    revisa(!S.releer("tocar", ["ok": false, "error": "No encuentro ese elemento.", "necesita_permiso": true]) && !S.releer("tocar", ["ok": true, "error": "No encuentro ese elemento."]) && !S.releer("tocar", ["ok": false, "tapado": true, "error": "No encuentro ese elemento."]) && !S.releer("abrir", no), "no se relee con permiso, ok, tapado ni en abrir")
    revisa(S.releer("esperar", ["ok": false, "error": "Esperé 10 s y no apareció «x»."]), "un «esperé» se relee")
    let c = S.conLectura(no, ["ok": true, "elementos": ["#1 Botón"], "texto": "nuevo", "titulo": "Fotos"])
    revisa((c["ok"] as? Bool) == false && (c["elementos"] as? [String]) == ["#1 Botón"] && (c["titulo"] as? String) == "Fotos", "conLectura sigue siendo un «no» y trae la lectura")
    let e = (c["error"] as? String) ?? ""
    revisa(e.hasSuffix("elige el número de esta lectura.") && !e.contains("Vuelve a leer"), "el error dice que ya leyó y no pide leer otra vez")
    let ya = S.conLectura(["ok": false, "error": "Esperé 10 s y no apareció «x».", "texto": "viejo"], ["texto": "nuevo"])
    revisa((ya["texto"] as? String) == "viejo", "conLectura no pisa un texto que ya venía")
    revisa(NSDictionary(dictionary: S.conLectura(no, nil)).isEqual(to: no), "sin lectura, el resultado sale igual")
}

// La conexión y la Base de Los 4 (Hub Decisión 083, 17-dic-2026).
do {
    revisa(S.conexion(fallos: 0) == .bien && S.conexion(fallos: 1) == .reconectando && S.conexion(fallos: 2) == .sin && S.conexion(fallos: 9) == .sin, "un latido lento dice «Reconectando…»; «Sin conexión» solo desde el segundo seguido")
    revisa(S.reintento(fallos: 0, negado: false, cada: 3) == 3 && S.reintento(fallos: 1, negado: false, cada: 3) == 3 && S.reintento(fallos: 2, negado: false, cada: 3) == 8 && S.reintento(fallos: 5, negado: false, cada: 3) == 20 && S.reintento(fallos: 0, negado: true, cada: 3) == 300, "tras un fallo reintenta pronto (3 s, 8 s, luego 20 s); si el Hub dijo que no, cada 5 min")
    revisa(S.textoConexion(.bien, trabajando: "Trabajando en el iPad", error: nil) == "Trabajando en el iPad" && S.textoConexion(.reconectando, trabajando: "x", error: nil) == "Reconectando…" && S.textoConexion(.sin, trabajando: "x", error: nil) == "Sin conexión con el Hub", "la línea de arriba dice cómo va la conexión")
    revisa(S.textoConexion(.bien, trabajando: "x", error: "Las sesiones de los 4 son solo del administrador principal.").hasPrefix("Las sesiones"), "si el Hub contesta que no, se dice lo que contestó")
    revisa(S.esBase(URL(string: "https://hub.spacioam.com/alma/base-los4.html?rol=buscador#%7B%7D")) && !S.esBase(URL(string: "http://hub.spacioam.com/alma/base-los4.html")) && !S.esBase(URL(string: "https://hub.spacioam.com.ejemplo.test/alma/base-los4.html")) && !S.esBase(URL(string: "https://www.airbnb.com/alma/base-los4.html")) && !S.esBase(nil), "solo la Base del Hub (https, su dirección exacta) le habla a la app")
    let a = S.accionBase(["que": "hecha", "rol": "buscador", "pedido": "c4pmxrkfw71-50", "parte": "pt1"])
    revisa(a == S.AccionBase(que: .hecha, pedido: "c4pmxrkfw71-50", parte: "pt1") && S.accionBase(["que": "seguir", "pedido": "", "parte": ""])?.que == .seguir, "«Darla por hecha» y «Seguir» con su pedido y su parte")
    revisa(S.accionBase(["que": "borrar", "pedido": "p", "parte": "x"]) == nil && S.accionBase(["que": "hecha", "pedido": "<script>", "parte": "x"]) == nil && S.accionBase("hecha") == nil, "nada más: otra orden o un id raro no hacen nada")
    revisa(S.puedeReiniciar(.buscador, estado: "durmiendo") && S.puedeReiniciar(.revisor, estado: "trabado") && !S.puedeReiniciar(.buscador, estado: "libre") && !S.puedeReiniciar(.coordinador, estado: "trabajando"), "«Reiniciar» solo para un agente con pestaña y algo a medias")
}

// Mejora de navegación, 20-dic-2026: el estado en el latido y el sitio con riesgo de salida (Hub sesiones.js y cuatro.js)
do {
    revisa(S.estado(.activa) == "activa" && S.estado(.inactiva) == "activa" && S.estado(.fondo) == "al_fondo", "el latido dice «activa» en la pantalla (aunque tenga algo encima) y «al_fondo» al irse")
    revisa(S.riesgoSalida("sitio_riesgo_salida") && !S.riesgoSalida(nil) && !S.riesgoSalida("otra"), "solo la nota sitio_riesgo_salida protege el paso")
    revisa(S.topePaso("abrir", riesgoSalida: true) == 60 && S.topePaso("abrir", riesgoSalida: false) == S.topePaso("abrir"), "un «abrir» con riesgo de salida tiene 60 s de tope; sin la nota, el de siempre")
    revisa(S.topePaso("leer", riesgoSalida: true) == S.topePaso("leer") && S.topePaso("descargar", riesgoSalida: true) == 190, "la nota solo cambia el «abrir»")
    revisa(S.topePaso("abrir", riesgoSalida: true) < S.entregaHub, "y contesta antes de que el Hub lo vuelva a entregar (90 s)")
}

// Mejora de navegación, 28-dic-2026: el toque tapado se intenta otra vez una sola vez, en el mismo paso
do {
    let t: [String: Any] = ["ok": false, "tapado": true, "tapado_por": "botón · New App"]
    revisa(S.otraVezTapado(t, vueltas: 0, conSi: false) && !S.otraVezTapado(t, vueltas: 1, conSi: false), "un toque tapado se intenta otra vez una sola vez")
    revisa(!S.otraVezTapado(t, vueltas: 0, conSi: true), "con un sí de Juan no: ese sí es para un toque")
    revisa(!S.otraVezTapado(["tapado": true, "aviso_cerrado": "Skip"], vueltas: 0, conSi: false) && !S.otraVezTapado(["ok": true], vueltas: 0, conSi: false) && !S.otraVezTapado(["tapado": true, "necesita_permiso": true], vueltas: 0, conSi: false), "ni con un aviso ya cerrado, ni si salió bien, ni si pide permiso")
    revisa(S.tapadoEsperaS == 0.4 && S.tapadoEsperaS < S.topePaso("tocar"), "espera 0,4 s, dentro del tope del toque")
}

print(fallos == 0 ? "OK: Sesiones de los 4" : "FALLARON \(fallos)")
exit(fallos == 0 ? 0 : 1)
