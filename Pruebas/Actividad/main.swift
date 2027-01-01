// Pruebas de las Actividades en vivo de Alma (Alma/ActividadReglas.swift; Juan, 14-dic-2026; Hub «Isla › Avisos del día» T2):
// qué dice cada una, la pastilla (ícono y dato), el avance de la salida a la meta, cuándo alerta, cuándo vence y se quita,
// lo que manda una página del Hub, a dónde lleva un toque y que todo quepa en 4 KB. Corren solas, sin iOS:
//   swiftc Alma/ActividadReglas.swift Pruebas/Actividad/main.swift -o /tmp/actividad && /tmp/actividad
// Las corre el robot en cada PR (testflight.yml, «Probar las Actividades en vivo»).
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
typealias R = ActividadReglas
let ahora = Date(timeIntervalSince1970: 1_797_000_000)

func agente(_ rol: String, _ nombre: String, activo: Bool = false, trabajando: Bool = false, paso: String = "") -> R.Agente {
    R.Agente(rol: rol, nombre: nombre, color: 0x3D8BFF, activo: activo, trabajando: trabajando, paso: paso)
}
let quietos = [agente("coordinador", "Coordinador"), agente("buscador", "Buscador"), agente("navegador", "Navegador"), agente("revisor", "Revisor")]

// La pastilla: ícono a la izquierda, dato a la derecha
do {
    revisa(R.dato(.encargo) == .progreso && R.dato(.limpieza) == .progreso, "encargo y limpieza: barra de avance")
    revisa(R.dato(.musica) == .ecualizador && R.dato(.jam) == .ecualizador, "música y Jam: ecualizador de barras")
    revisa(R.dato(.moment) == .cuenta && R.dato(.llamada) == .reloj, "Moment: cuenta atrás; llamada: reloj que sube")
    revisa(R.icono(.encargo) == "roca" && R.icono(.llamada) == "roca" && R.icono(.musica) == "disco", "la roca de Alma en Los 4 y la llamada; el disco holo en la música")
    revisa(R.Tipo.allCases.allSatisfy { !R.icono($0).isEmpty }, "todas tienen ícono")
}

// El avance de la salida a la meta
do {
    revisa(R.avance(hechos: 3, total: 5, listo: false) == 0.6, "paso 3 de 5 = 60 %")
    revisa(R.avance(hechos: 9, total: 5, listo: false) == 1 && R.avance(hechos: -2, total: 5, listo: false) == 0, "nunca sale de 0…1")
    let sin = (0...40).map { R.avance(hechos: $0, total: 0, listo: false) }
    revisa(zip(sin, sin.dropFirst()).allSatisfy { $0.0 <= $0.1 } && sin.last! < 1, "sin total: avanza con cada paso y no llega a la meta")
    revisa(R.avance(hechos: 2, total: 0, listo: true) == 1, "terminó: llega a la meta")
    revisa(R.textoPaso(hechos: 3, total: 5, listo: false) == "Paso 3 de 5", "«Paso 3 de 5»")
    revisa(R.textoPaso(hechos: 3, total: 0, listo: false) == "Paso 3" && R.textoPaso(hechos: 0, total: 0, listo: false) == "Empezando", "sin total: «Paso 3»; sin pasos: «Empezando»")
    revisa(R.textoPaso(hechos: 1, total: 4, listo: true) == "Listo", "terminó: «Listo»")
}

// Lo que se lee en la pantalla bloqueada
do {
    revisa(R.limpio("  Inicia   sesión\nen airbnb.com ") == "Inicia sesión en airbnb.com", "una línea, sin espacios dobles")
    revisa(!R.limpio("Escribe a juan@ejemplo.com").contains("@"), "sin correos")
    revisa(!R.limpio("Llama al +502 5555 1234").contains("5555"), "sin teléfonos")
    revisa(!R.limpio("Código 482913").contains("482913"), "sin códigos")
    revisa(R.limpio("Llegan 16:00 · Apto 4A") == "Llegan 16:00 · Apto 4A", "las horas y los apartamentos sí")
    let largo = R.limpio(String(repeating: "palabra ", count: 30))
    revisa(largo.count <= R.lineaMax && largo.hasSuffix("…"), "cortada a \(R.lineaMax) con «…»")
}

// Los 4
do {
    revisa(R.encargo(quietos, teToca: nil, hechos: 0) == nil, "Los 4 quietos: no hay Actividad")
    var l = quietos
    l[2] = agente("navegador", "Navegador", activo: true, trabajando: true, paso: "Busca hoteles en Antigua")
    l[1] = agente("buscador", "Buscador", activo: true)
    let e = R.encargo(l, teToca: nil, hechos: 3)
    revisa(e?.titulo == "Navegador" && e?.linea == "Busca hoteles en Antigua" && e?.hechos == 3, "el que trabaja va arriba con su paso")
    revisa(e?.puntos.map { $0.on } == [false, true, true, false], "los 4 puntos: quién tiene el encargo abierto")
    revisa(e?.teToca == false && e?.enlace.contains("tipo=encargo") == true && e?.enlace.contains("toca") == false, "sin Te toca, el toque abre Los 4")
    let t = R.encargo(l, teToca: ("navegador", "Navegador · Inicia sesión en airbnb.com"), hechos: 3)
    revisa(t?.teToca == true && t?.titulo == "Te toca a ti" && t?.linea == "Navegador · Inicia sesión en airbnb.com" && t?.color == R.coral, "Te toca manda, en coral, con la frase del modo enfoque")
    revisa(t.map { R.destino(URL(string: $0.enlace)!) } == .teToca("navegador"), "el toque de Te toca abre la pestaña de ese agente")
    var sinPaso = quietos; sinPaso[0] = agente("coordinador", "Coordinador", activo: true)
    revisa(R.encargo(sinPaso, teToca: nil, hechos: 0)?.linea == "Trabajando en tu encargo", "sin paso dice que trabaja")
    let fin = R.terminado(e!, resumen: "Terminó: 3 hoteles")
    revisa(fin.listo && !fin.teToca && fin.linea == "Terminó: 3 hoteles" && fin.puntos.allSatisfy { !$0.on }, "terminó: resumen y Los 4 descansan")
    revisa(!R.encargoTermina(quietoDesde: ahora.addingTimeInterval(-60), ahora: ahora), "entre paso y paso (1 min quietos) no se corta")
    revisa(R.encargoTermina(quietoDesde: ahora.addingTimeInterval(-181), ahora: ahora) && !R.encargoTermina(quietoDesde: nil, ahora: ahora), "3 min quietos: termina")
}

// Alertas: solo Te toca, solo con la app fuera de la vista, una vez
do {
    var l = quietos; l[2] = agente("navegador", "Navegador", activo: true, trabajando: true, paso: "Busca")
    let trabaja = R.encargo(l, teToca: nil, hechos: 1)!
    let toca = R.encargo(l, teToca: ("navegador", "Navegador · Escribe el código"), hechos: 1)!
    revisa(R.alerta(antes: trabaja, ahora: toca, appActiva: false), "aparece Te toca con la app cerrada: alerta")
    revisa(!R.alerta(antes: trabaja, ahora: toca, appActiva: true), "con la app abierta no alerta (ahí sale la ventanita)")
    revisa(!R.alerta(antes: toca, ahora: toca, appActiva: false), "el mismo Te toca no alerta dos veces")
    revisa(!R.alerta(antes: nil, ahora: trabaja, appActiva: false), "un paso nuevo no alerta")
    revisa(R.alertaAlFondo(toca) && !R.alertaAlFondo(trabaja) && !R.alertaAlFondo(nil), "al irse al fondo con Te toca: alerta de la Actividad")
    revisa(!R.notificarTambien(actividadViva: true) && R.notificarTambien(actividadViva: false), "nunca Actividad y notificación para lo mismo; sin Actividad, la notificación de siempre")
}

// Cuánto dura, cuánto se queda, qué va primero
do {
    let fin = ahora.addingTimeInterval(300)
    revisa(R.vence(.moment, ahora: ahora, fin: fin) == fin, "el Moment vence cuando se acaba la cuenta")
    revisa(R.vence(.llamada, ahora: ahora, fin: nil) == nil, "la llamada no vence sola")
    revisa(R.Tipo.allCases.allSatisfy { (R.vence($0, ahora: ahora, fin: nil) ?? ahora.addingTimeInterval(8 * 3600)) <= ahora.addingTimeInterval(8 * 3600) }, "nada pasa de las 8 h de Apple")
    revisa(R.quedaTrasTerminar(.encargo) == 900 && R.quedaTrasTerminar(.moment) == 0 && R.quedaTrasTerminar(.musica) == 0, "el resumen de Los 4 se queda 15 min; el Moment y la música se van enseguida")
    revisa(R.relevancia(.musica, teToca: true) > R.relevancia(.moment, teToca: false), "Te toca va primero")
    revisa(R.relevancia(.moment, teToca: false) > R.relevancia(.encargo, teToca: false) && R.relevancia(.encargo, teToca: false) > R.relevancia(.musica, teToca: false), "luego el Moment, luego Los 4, la música al final")
    revisa(R.sobra(activas: [.encargo, .musica], nueva: .moment) == nil, "caben 3")
    revisa(R.sobra(activas: [.encargo, .musica, .jam], nueva: .moment) == .musica, "con 3, se va la menos importante")
    revisa(R.sobra(activas: [.encargo, .moment, .llamada], nueva: .musica) == .musica, "si la nueva es la menos importante, no empieza")
    revisa(R.sobra(activas: [.encargo, .moment, .llamada], nueva: .encargo) == nil, "cambiar una que ya está no cuenta como nueva")
}

// Alma escuchando: se ve siempre y, si la app se cerró, no sigue diciendo que escucha
do {
    let e = R.notas(titulo: "Tomando notas", linea: "Avísales a los demás", desde: ahora, seguir: true)
    revisa(R.Tipo.allCases.allSatisfy { $0 == .notas || R.relevancia($0, teToca: false) < R.relevancia(.notas, teToca: false) }, "nada la tapa (solo Te toca)")
    revisa(!R.Tipo.notas.dePagina && R.dePagina(["tipo": "notas"], ahora: ahora) == nil, "ninguna página la pone ni la quita")
    revisa(!R.actualizar(antes: e, ahora: e, tipo: .notas, ultima: ahora, reloj: ahora.addingTimeInterval(30)) && R.actualizar(antes: e, ahora: e, tipo: .notas, ultima: ahora, reloj: ahora.addingTimeInterval(61)), "late cada minuto")
    revisa((R.vence(.notas, ahora: ahora, fin: nil) ?? .distantFuture) <= ahora.addingTimeInterval(180) && R.quedaTrasTerminar(.notas) == 0, "sin latir se ve vieja pronto; al terminar se va ya")
    let v = R.alVer(.notas, e, vieja: true)
    revisa(v.listo && !v.seguir && v.titulo == "Alma dejó de escuchar" && R.alVer(.notas, e, vieja: false) == e && R.alVer(.llamada, e, vieja: true) == e, "vieja: ya no dice que escucha ni ofrece botones")
}

// Cada cuánto se actualiza
do {
    let a = R.Estado(titulo: "Jam Studio", linea: "En vivo", color: 0xFF5A5F, niveles: R.ecualizador(semilla: 1))
    var b = a; b.niveles = R.ecualizador(semilla: 2)
    revisa(!R.actualizar(antes: a, ahora: b, tipo: .jam, ultima: ahora, reloj: ahora.addingTimeInterval(1)), "solo barras, hace 1 s: espera")
    revisa(R.actualizar(antes: a, ahora: b, tipo: .jam, ultima: ahora, reloj: ahora.addingTimeInterval(5)), "solo barras, hace 5 s: va")
    var c = b; c.gente = 3
    revisa(R.actualizar(antes: a, ahora: c, tipo: .jam, ultima: ahora, reloj: ahora.addingTimeInterval(1)), "cambió el sentido (gente): va enseguida")
    revisa(!R.actualizar(antes: a, ahora: a, tipo: .jam, ultima: nil, reloj: ahora), "lo mismo no se manda")
    revisa(R.actualizar(antes: nil, ahora: a, tipo: .jam, ultima: nil, reloj: ahora), "la primera va")
}

// Movimiento: ecualizador y disco
do {
    let e1 = R.ecualizador(semilla: 7), e2 = R.ecualizador(semilla: 7), e3 = R.ecualizador(semilla: 8)
    revisa(e1 == e2 && e1 != e3, "misma semilla, mismas barras; otra semilla, otras")
    revisa(e1.count == 7 && e1.allSatisfy { $0 >= 0.2 && $0 <= 1 }, "7 barras entre 0,2 y 1")
    revisa(R.ecualizador(semilla: 3, barras: 99).count == R.barrasMax && R.ecualizador(semilla: 3, nivel: .nan).allSatisfy { $0.isFinite }, "tope de barras; un nivel raro no rompe")
    revisa(R.ecualizador(semilla: 5, nivel: 0).max()! < R.ecualizador(semilla: 5, nivel: 1).max()!, "más nivel, barras más altas")
    revisa((0..<50).allSatisfy { R.giro(semilla: $0) >= 0 && R.giro(semilla: $0) < 360 } && R.giro(semilla: 1) != R.giro(semilla: 2), "el disco gira un trecho en cada actualización")
    revisa(R.musicaPropia(fuente: "jam") && !R.musicaPropia(fuente: "Spotify"), "la de Spotify no: ya tiene su control en la isla")
    let r = R.rango(desde: ahora, hasta: ahora.addingTimeInterval(-10))
    revisa(r.lowerBound == ahora && r.upperBound == ahora, "una cuenta ya pasada no rompe el reloj")
}

// Lo que manda una página del Hub
do {
    revisa(R.dePagina(["tipo": "encargo"], ahora: ahora) == nil && R.dePagina(["tipo": "llamada"], ahora: ahora) == nil, "el encargo y la llamada los pone solo la app")
    revisa(R.dePagina(["tipo": "otra"], ahora: ahora) == nil, "un tipo raro no")
    let m = R.dePagina(["tipo": "moment"], ahora: ahora)
    revisa(m?.0 == .moment && m?.1.fin == ahora.addingTimeInterval(300) && m?.1.titulo == "Tu Moment", "Moment sin hora: 5:00 desde ahora")
    let m2 = R.dePagina(["tipo": "moment", "fin": (ahora.timeIntervalSince1970 + 120) * 1000], ahora: ahora)
    revisa(m2?.1.fin == ahora.addingTimeInterval(120), "Moment con su hora de fin (ms)")
    let lejos = R.dePagina(["tipo": "moment", "fin": (ahora.timeIntervalSince1970 + 86400) * 1000], ahora: ahora)
    revisa(lejos?.1.fin == ahora.addingTimeInterval(300), "una hora de fin de más de 8 h no se cree")
    revisa(R.dePagina(["tipo": "musica", "fuente": "spotify"], ahora: ahora) == nil, "música de Spotify: no")
    let mu = R.dePagina(["tipo": "musica", "fuente": "alma", "linea": "Funk para la ruta", "semilla": 4, "pagina": "/alma/musica.html"], ahora: ahora)
    revisa(mu?.1.niveles.count == 7 && mu?.1.linea == "Funk para la ruta", "música de Alma: ecualizador y su línea")
    revisa(mu.map { R.destino(URL(string: $0.1.enlace)!) } == .pagina("/alma/musica.html"), "el toque abre su página del Hub")
    let j = R.dePagina(["tipo": "jam", "gente": 3, "pagina": "/alma/musica-estudio.html"], ahora: ahora)
    revisa(j?.1.gente == 3 && j?.1.desde == ahora && j?.1.linea == "● En vivo · Grabando", "Jam: participantes y reloj de grabación")
    let li = R.dePagina(["tipo": "limpieza", "titulo": "Limpieza · Apto 4A", "hechos": 7, "total": 5], ahora: ahora)
    revisa(li?.1.hechos == 5 && li?.1.total == 5, "limpieza: paso n de m, nunca más pasos que el total")
    let jamLuego = R.dePagina(["tipo": "jam", "gente": 4], ahora: ahora.addingTimeInterval(90))!.1
    revisa(R.conservar(jamLuego, antes: j?.1, trajoDesde: false, trajoFin: false).desde == ahora, "la Jam sigue: el reloj de grabación no vuelve a 0:00")
    revisa(R.conservar(jamLuego, antes: j?.1, trajoDesde: true, trajoFin: false).desde == ahora.addingTimeInterval(90), "si la página manda su hora, manda la página")
    let mLuego = R.dePagina(["tipo": "moment"], ahora: ahora.addingTimeInterval(60))!.1
    revisa(R.conservar(mLuego, antes: m?.1, trajoDesde: false, trajoFin: false).fin == ahora.addingTimeInterval(300), "el Moment sigue: la cuenta no vuelve a 5:00")
    var mListo = m!.1; mListo.listo = true
    revisa(R.conservar(mLuego, antes: mListo, trajoDesde: false, trajoFin: false).fin == ahora.addingTimeInterval(360), "uno nuevo después de terminar empieza de cero")
    let rara = R.dePagina(["tipo": "limpieza", "hechos": 1e300, "total": Double.nan, "gente": -5, "semilla": Double.infinity], ahora: ahora)
    revisa(rara != nil && rara!.1.total == 0 && rara!.1.gente == 0, "números raros de la página no tumban la app")
    let mala = R.dePagina(["tipo": "jam", "pagina": "https://otro.com/x"], ahora: ahora)
    revisa(mala.map { R.destino(URL(string: $0.1.enlace)!) } == .app, "una página de afuera no se abre")
}

// El toque
do {
    revisa(R.rutaHub("/alma/inicio.html?prueba=pv:1") != nil, "ruta del Hub")
    revisa(R.rutaHub("/alma/../x") == nil && R.rutaHub("//otro.com/alma/") == nil && R.rutaHub("/otra/x") == nil && R.rutaHub("javascript:x") == nil, "nada fuera de /alma/")
    revisa(R.destino(URL(string: "alma://isla?tipo=encargo")!) == .sesiones, "encargo sin Te toca: Los 4")
    revisa(R.destino(URL(string: "alma://isla?tipo=encargo&rol=../x&toca=1")!) == .sesiones, "un rol raro no abre nada raro")
    revisa(R.destino(URL(string: "alma://isla?tipo=llamada")!) == .app, "llamada: solo abre la app")
    revisa(R.esIsla(URL(string: "alma://isla?tipo=moment")!) && !R.esIsla(URL(string: "alma://camara")!), "solo alma://isla")
}

// Ajustes y tamaño
do {
    revisa(R.avisoAjustes(habilitadas: true) == nil, "encendidas: Ajustes no dice nada")
    revisa(R.avisoAjustes(habilitadas: false)?.contains("Ajustes del iPhone › Alma") == true, "apagadas: Ajustes dice dónde encenderlas")
    var grande = R.Estado(titulo: String(repeating: "T", count: 200), linea: String(repeating: "L", count: 500), color: 0xFFFFFF)
    grande.titulo = R.limpio(grande.titulo, max: R.tituloMax); grande.linea = R.limpio(grande.linea)
    grande.niveles = R.ecualizador(semilla: 1, barras: R.barrasMax); grande.puntos = Array(repeating: R.Punto(color: 0xFFFFFF, on: true), count: 4)
    grande.fin = ahora; grande.desde = ahora; grande.enlace = R.enlace(tipo: .encargo, rol: "coordinador", teToca: true, pagina: "/alma/" + String(repeating: "a", count: 150))
    revisa(R.bytes(grande, tipo: .encargo) < R.bytesMax / 2, "la más grande cabe de sobra en los 4 KB de Apple (\(R.bytes(grande, tipo: .encargo)) bytes)")
    let ida = try! JSONDecoder().decode(R.Estado.self, from: JSONEncoder().encode(grande))
    revisa(ida == grande, "va y vuelve igual (Codable)")
}

// Ordenar el teléfono (C · Río, Juan 14-dic-2026): la limpieza de fotos con Los 4 y «2 473 de 8 300»
do {
    let nb = "\u{00A0}"
    revisa(R.miles(8300) == "8" + nb + "300" && R.miles(412) == "412" && R.miles(1_234_567) == "1" + nb + "234" + nb + "567" && R.miles(0) == "0", "miles con espacio duro: «8 300», «412», «1 234 567»")
    revisa(R.textoPaso(hechos: 2473, total: 8300, listo: false) == "2" + nb + "473 de 8" + nb + "300", "más de 999: «2 473 de 8 300», sin «Paso»")
    revisa(R.textoPaso(hechos: 3, total: R.pasosMax, listo: false) == "Paso 3 de 999", "hasta 999 siguen siendo pasos (la limpieza del Hub)")
    revisa(R.dePagina(["tipo": "limpieza", "hechos": 5, "total": 5000], ahora: ahora)?.1.total == R.pasosMax, "una página no pasa de pasosMax: sigue diciendo «Paso»")
    let colores: [UInt32] = [0xFF9A62, 0x22DD77, 0x3D8BFF, 0xFFC800]
    let o = R.ordenar(hechos: 2473, total: 8300, colores: colores)
    revisa(o.titulo == "Los 4" && o.linea == "Ordenando tus fotos · 2" + nb + "473 de 8" + nb + "300", "ordenando: «Los 4» y «Ordenando tus fotos · 2 473 de 8 300»")
    revisa(o.puntos.count == 4 && o.puntos.allSatisfy { $0.on } && o.puntos.map { $0.color } == colores, "Los 4 trabajando, con sus colores")
    revisa(abs(R.avance(hechos: o.hechos, total: o.total, listo: o.listo) - 2473.0 / 8300) < 0.0001, "la barra va con el avance de las fotos")
    revisa(R.dato(.limpieza) == .progreso && o.enlace == "alma://ordenar", "es la limpieza con su barra y el toque abre Ordenar")
    let p = R.ordenar(hechos: 2473, total: 8300, pausado: true, colores: colores)
    revisa(p.linea.hasPrefix("En pausa · ") && p.puntos.allSatisfy { !$0.on }, "en pausa: lo dice y Los 4 descansan")
    let l = R.ordenar(hechos: 8000, total: 8300, listo: true, colores: colores)
    revisa(l.listo && l.hechos == 8300 && l.linea == "Listo · 8" + nb + "300 en su lugar", "al terminar: «Listo · 8 300 en su lugar»")
    revisa(R.ordenar(hechos: 9999, total: 10, colores: colores).hechos == 10 && R.ordenar(hechos: -3, total: 10, colores: colores).hechos == 0, "nunca más que el total ni menos de 0")
    revisa(R.ordenar(hechos: 1, total: 10, colores: colores + colores).puntos.count == 4, "solo Los 4")
    revisa(R.bytes(o, tipo: .limpieza) < R.bytesMax / 2, "cabe en los 4 KB de Apple")
}

// Alma usa el iPhone por ti (Alma Control): como Los 4 cuando navegan
do {
    let on = [R.Punto(color: 1, on: false), R.Punto(color: 2, on: true)]
    let p = R.mando(paso: "Abro Reloj", hechos: 2, espera: false, quien: "Navegador", color: 0x3D8BFF, puntos: on)
    revisa(p.titulo == "Navegador" && p.linea == "Abro Reloj" && !p.teToca && p.puntos == on && p.enlace == "alma://control", "dice quién y el paso; el toque vuelve a su pantalla")
    let s = R.mando(paso: "¿Toco «Enviar» en WhatsApp?", hechos: 3, espera: true, quien: "Navegador", color: 0x3D8BFF, puntos: on)
    revisa(s.teToca && !s.linea.contains("WhatsApp") && !s.linea.contains("Enviar"), "al pedir el sí: «Te toca a ti», sin decir de qué en la pantalla bloqueada")
    revisa(R.alerta(antes: p, ahora: s, appActiva: false) && !R.alerta(antes: s, ahora: p, appActiva: false), "alerta al pedir el sí, no en cada paso")
    revisa(R.Tipo.allCases.allSatisfy { $0 == .mando || $0 == .notas || R.relevancia($0, teToca: false) < R.relevancia(.mando, teToca: false) }, "su Parar solo cede ante el micrófono abierto")
    revisa(!R.Tipo.mando.dePagina && R.dePagina(["tipo": "mando"], ahora: ahora) == nil, "ninguna página la puede poner")
}

// Lo que dejó otra versión (24-dic-2026: Alma se cerraba al abrir después de actualizar). iOS le da a la versión nueva el
// estado guardado por la anterior: se lee aunque falte cualquier campo o haya cambiado de forma.
do {
    let av = R.Aviso(de: "Alma", titulo: "t", linea: "l", decide: true, los4: true, rol: 2, pildora: true, entra: true, entraHasta: ahora,
                     reservado: false, cuantos: 3, hasta: ahora, ruta: "/alma/inicio.html")
    var e = R.Estado(titulo: "Navegador", linea: "Busca", color: 0x3D8BFF, hechos: 3, total: 5, fin: ahora, desde: ahora, niveles: [0.5], giro: 90,
                     teToca: true, puntos: [R.Punto(color: 1, on: true)], gente: 2, listo: true, enlace: "alma://isla")
    e.aviso = av
    func ida(_ x: Any) -> R.Estado? { (try? JSONSerialization.data(withJSONObject: x)).flatMap { try? JSONDecoder().decode(R.Estado.self, from: $0) } }
    let todo = (try? JSONSerialization.jsonObject(with: JSONEncoder().encode(e))) as? [String: Any] ?? [:]
    let suyo = todo["aviso"] as? [String: Any] ?? [:]
    revisa(todo.count >= 15 && suyo.count == 13 && ida(todo) == e, "de ida y vuelta no se pierde ningún campo (uno nuevo se agrega también a su init(from:))")
    revisa(todo.keys.allSatisfy { k in var x = todo; x[k] = nil; return ida(x) != nil }, "a la Actividad le puede faltar cualquier campo")
    revisa(todo.keys.allSatisfy { k in var x = todo; x[k] = ["otra": "forma"]; return ida(x) != nil }, "o traerlo con otra forma")
    revisa(suyo.keys.allSatisfy { k in var a = suyo; a[k] = nil; var x = todo; x["aviso"] = a; return ida(x)?.aviso != nil }, "al aviso también")
    var viejo = suyo; viejo["entra"] = nil; viejo["entraHasta"] = nil; viejo["reservado"] = nil
    var x = todo; x["aviso"] = viejo
    let l = ida(x)?.aviso
    revisa(l?.titulo == "t" && l?.entra == false && l?.reservado == true, "el aviso de la versión anterior se lee: ya entró y la pantalla bloqueada no dice de qué es")
    revisa(ida(["nada": 1]) != nil, "y de un estado que no se entiende queda uno vacío, nunca un cierre")
}

print(fallos == 0 ? "\nTodo bien." : "\n\(fallos) fallo(s).")
exit(fallos == 0 ? 0 : 1)
