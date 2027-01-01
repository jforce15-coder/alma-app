// Pruebas de la Cámara de Alma, rebanada 1 «del carrete al video» (Moments/CamaraReglas.swift; Juan, 13-dic-2026): orden de la
// tira, recortes, duración total, lo que pone cada Mood, el gancho de 6 s (rechaza A/B/C y «comenta»), los subtítulos palabra
// por palabra, el título por plantilla y el encuadre vertical.
//   swiftc Moments/CamaraReglas.swift Pruebas/Camara/main.swift -o /tmp/camara && /tmp/camara
// Las corre el robot en cada PR (testflight.yml, «Probar la Cámara de Alma»).
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
func cerca(_ a: Double, _ b: Double, _ e: Double = 0.0001) -> Bool { abs(a - b) < e }
typealias C = CamaraReglas

// MARK: - Nombres

revisa(C.nombre(1) == "Rollo 01" && C.nombre(12) == "Rollo 12", "el rollo se llama «Rollo 01»")
revisa(C.siguienteNumero([]) == 1 && C.siguienteNumero([1, 3, 2]) == 4, "el rollo nuevo lleva el número que sigue")
var cal = Calendar(identifier: .gregorian)
cal.timeZone = TimeZone(identifier: "America/Guatemala")!
let dia = cal.date(from: DateComponents(year: 2026, month: 12, day: 13, hour: 10))!
revisa(C.sello(numero: 1, fecha: dia, calendario: cal) == "ROLLO 01 · 13 12 26", "el sello de la plantilla Fecha: ROLLO 01 · 13 12 26")
revisa(C.lineaChica(numero: 3, fecha: dia, calendario: cal) == "ROLLO 03 · DICIEMBRE", "la línea chica sola: ROLLO 03 · DICIEMBRE")
revisa(C.cuantas(0) == "Vacío" && C.cuantas(1) == "1 toma" && C.cuantas(5) == "5 tomas", "cuántas tomas, en palabras")
revisa(C.segundos(2.5) == "2,5 s" && C.segundos(3) == "3 s" && C.segundos(12.4) == "12 s" && C.segundos(65) == "1:05", "los segundos, en español")

// MARK: - Tomas: alta, recorte, Mood

let foto = C.nuevaToma(tipo: .foto, archivo: "f.jpg", duracion: 0, mood: .nostalgia)
revisa(C.duracionUtil(foto) == 2.5 && foto.fin == 2.5, "una foto dura 2,5 s")
let largo = C.nuevaToma(tipo: .video, archivo: "v.mov", duracion: 20, mood: .nostalgia)
revisa(cerca(largo.inicio, 7.5) && cerca(largo.fin, 12.5), "Nostalgia: un video de 20 s queda en 5 s, al centro")
let corto = C.nuevaToma(tipo: .video, archivo: "c.mov", duracion: 3, mood: .nostalgia)
revisa(corto.inicio == 0 && corto.fin == 3, "un video más corto que el corte queda entero")
revisa(C.ventana(duracion: 20, mood: .fiesta).fin - C.ventana(duracion: 20, mood: .fiesta).inicio == 2.5, "Fiesta: cortes de 2,5 s")
revisa(C.ventana(duracion: 20, mood: .calma).fin - C.ventana(duracion: 20, mood: .calma).inicio == 7, "Calma: cortes de 7 s")
revisa(C.Mood.calma.look == .suave && C.Mood.nostalgia.look == .calida && C.Mood.fiesta.look == .viva, "cada Mood pone su look")
revisa(C.Mood.allCases.map(\.nombre) == ["Calma", "Nostalgia", "Fiesta"], "tres moods de un toque: Calma · Nostalgia · Fiesta")
revisa(C.Look.allCases.map(\.nombre) == ["Cine", "Editorial", "Cálida", "Suave", "Viva", "Blanco y negro"], "seis looks: Cine · Editorial · Cálida · Suave · Viva · Blanco y negro")
revisa(C.Look.allCases.allSatisfy { $0.ajuste.grano > 0 && $0.ajuste.grano <= 0.1 }, "todos los looks llevan grano suave")
revisa(C.Look.byn.ajuste.byn && C.Look.byn.ajuste.saturacion == 0 && !C.Look.calida.ajuste.byn, "Blanco y negro sin color; los demás con color")
revisa(C.Look.calida.ajuste.calidez > C.Look.viva.ajuste.calidez && C.Look.byn.ajuste.calidez == 0, "Cálida calienta; Blanco y negro no")

let r1 = C.recortar(largo, inicio: 2, fin: 9)
revisa(r1.inicio == 2 && r1.fin == 9 && r1.recorteManual, "las manijas recortan y quedan como recorte de Juan")
let r2 = C.recortar(largo, inicio: -3, fin: 50)
revisa(r2.inicio == 0 && r2.fin == 20, "el recorte no sale de la toma")
let r3 = C.recortar(largo, inicio: 10, fin: 10.1)
revisa(cerca(r3.fin - r3.inicio, C.recorteMinimo), "una toma nunca queda más corta que medio segundo")
let r4 = C.recortar(largo, inicio: 19.9, fin: 20)
revisa(cerca(r4.fin, 20) && cerca(r4.inicio, 19.5), "contra el final, la manija de inicio se corre")
let r5 = C.recortar(largo, inicio: 9, fin: 4)
revisa(r5.inicio == 4 && r5.fin == 9, "manijas cruzadas se ordenan")
revisa(C.recortar(foto, inicio: 1, fin: 2) == foto, "una foto no se recorta")
let mini = C.nuevaToma(tipo: .video, archivo: "m.mov", duracion: 0.3, mood: .nostalgia)
let rm = C.recortar(mini, inicio: 0.1, fin: 0.2)
revisa(rm.inicio == 0 && cerca(rm.fin, 0.3), "una toma de menos de medio segundo queda entera")

// Rebanada 2: un Moment de la cámara en vivo entra entero y el Mood no lo corta.
let mom = C.tomaMoment(archivo: "m.mov", duracion: 13.4)
revisa(mom.tipo == .video && mom.inicio == 0 && mom.fin == 13.4 && mom.recorteManual && mom.momento == true, "un Moment entra entero, marcado como Moment")
var conMoment = C.Rollo(numero: 9, creado: dia)
conMoment.tomas = [mom]
revisa(C.aplicarMood(conMoment, .fiesta).tomas[0] == mom, "cambiar el Mood no corta un Moment")
revisa(largo.momento == nil, "una toma importada no es Moment")

var rollo = C.Rollo(numero: 1, creado: dia)
rollo.tomas = [largo, r1, foto]
let fiesta = C.aplicarMood(rollo, .fiesta)
revisa(fiesta.mood == .fiesta && fiesta.look == .viva, "cambiar el Mood pone su look")
revisa(cerca(fiesta.tomas[0].fin - fiesta.tomas[0].inicio, 2.5), "cambiar el Mood rehace la ventana de un video sin recortar")
revisa(fiesta.tomas[1] == r1, "el Mood no toca un recorte de Juan")
revisa(fiesta.tomas[2] == foto, "el Mood no cambia una foto")

// MARK: - La tira: orden y duración total

let abc = ["a", "b", "c", "d"]
revisa(C.mover(abc, desde: 0, hacia: 2) == ["b", "c", "a", "d"], "arrastrar la primera sobre la tercera")
revisa(C.mover(abc, desde: 3, hacia: 0) == ["d", "a", "b", "c"], "arrastrar la última al principio")
revisa(C.mover(abc, desde: 1, hacia: 1) == abc && C.mover(abc, desde: 9, hacia: 0) == abc, "soltar en el mismo lugar o fuera no cambia nada")
revisa(C.mover(abc, desde: 0, hacia: 99) == ["b", "c", "d", "a"], "soltar más allá del final la deja al final")

let tomas = [foto, r1, corto]
let l = C.linea(tomas)
revisa(l.count == 3 && l[0].desde == 0 && l[0].hasta == 2.5, "la foto abre el video con sus 2,5 s")
revisa(l[1].desde == 2.5 && l[1].hasta == 9.5 && l[1].fuenteInicio == 2 && l[1].fuenteFin == 9, "el video sigue con su recorte")
revisa(l[2].desde == 9.5 && l[2].hasta == 12.5, "una toma tras otra, sin huecos")
revisa(C.duracionTotal(tomas) == 12.5, "la duración total suma las tomas recortadas")
revisa(C.linea([]).isEmpty && C.duracionTotal([]) == 0, "rollo vacío: video de 0 s")
var vacio = corto; vacio.inicio = 1; vacio.fin = 1
revisa(C.linea([vacio, foto]).count == 1 && C.linea([vacio, foto])[0].indice == 1, "una toma de 0 s no entra al video")

// MARK: - El gancho de 6 s

let bici = "Primera vez sin rueditas. La bici empieza a temblar."
revisa(C.FormaGancho.inferida.sugerencia == bici, "la inferida propone el gancho de la bici")
revisa(C.FormaGancho.allCases.first == .inferida && C.Gancho().forma == .inferida, "la inferida va primero y elegida por defecto")
revisa(C.FormaGancho.allCases.map(\.nombre) == ["Inferida", "Reflexión", "Pregunta abierta"], "tres formas: inferida, reflexión, pregunta abierta")
revisa(C.FormaGancho.allCases.allSatisfy { C.validarGancho($0.sugerencia) == nil }, "las tres sugerencias pasan su propia revisión")
revisa(C.textoGancho(C.Gancho()) == bici, "rollo sin gancho: queda sugerido el de la bici")
revisa(C.textoGancho(C.Gancho(forma: .reflexion, texto: nil)) == C.FormaGancho.reflexion.sugerencia, "otra forma sin texto: su sugerencia")
revisa(C.textoGancho(C.Gancho(forma: .inferida, texto: "")) == "", "«Sin gancho» queda vacío")
revisa(C.textoGancho(C.Gancho(forma: .inferida, texto: "  Mi texto ")) == "Mi texto", "el texto de Juan manda")
revisa(C.validarGancho("") == nil, "vacío sirve (sin gancho)")
revisa(C.validarGancho("¿Qué harías tú? A) soltarla B) sostenerla") == .opciones, "rechaza opciones A) B)")
revisa(C.validarGancho("¿A o B?") == .opciones, "rechaza «¿A o B?»")
revisa(C.validarGancho("Elige: A, B o C") == .opciones, "rechaza «A, B o C»")
revisa(C.validarGancho("La opción B es la buena") == .opciones, "rechaza «la opción B»")
revisa(C.validarGancho("a: correr, b: caer") == .opciones, "rechaza «a: … b: …» en minúscula")
revisa(C.validarGancho("Coméntame qué harías") == .comentar, "rechaza «coméntame»")
revisa(C.validarGancho("Déjalo en los comentarios") == .comentar, "rechaza «en los comentarios»")
revisa(C.validarGancho("COMENTA abajo") == .comentar, "rechaza «COMENTA» en mayúsculas")
revisa(C.validarGancho("A mí me pasó lo mismo con mi papá") == nil, "«A mí…» no es una opción")
revisa(C.validarGancho("Va a caer. O no.") == nil, "«va a caer» no es una opción")
revisa(C.validarGancho("uno dos tres cuatro cinco seis siete ocho nueve diez once doce") == nil, "12 palabras caben")
revisa(C.validarGancho("uno dos tres cuatro cinco seis siete ocho nueve diez once doce trece") == .largo(13), "13 palabras: muy largo")
revisa(C.ProblemaGancho.largo(13).texto.contains("13") && !C.ProblemaGancho.opciones.texto.isEmpty, "cada rechazo dice qué hacer")
if let g = C.tramoGancho(total: 20, texto: bici) { revisa(g.inicio == 0 && g.fin == 6, "el gancho va de 0 a 6 s") } else { revisa(false, "el gancho va de 0 a 6 s") }
if let g = C.tramoGancho(total: 4, texto: bici) { revisa(g.fin == 4, "en un video de 4 s, el gancho dura 4 s") } else { revisa(false, "en un video de 4 s, el gancho dura 4 s") }
revisa(C.tramoGancho(total: 20, texto: "  ") == nil && C.tramoGancho(total: 0, texto: bici) == nil, "sin texto o sin video, no hay gancho")

// MARK: - El título por plantilla

revisa(C.Plantilla.allCases.map(\.nombre) == ["Postal", "Cartel", "Diario", "Fecha", "Editorial", "Sin título"], "seis plantillas: Postal · Cartel · Diario · Fecha · Editorial · Sin título")
revisa(C.campos(.postal) == [.grande, .cursiva, .chica] && C.campos(.cartel) == [.cursiva, .grande, .chica], "Postal y Cartel: grande, cursiva y línea chica")
revisa(C.campos(.diario) == [.cursiva] && C.campos(.fecha).isEmpty && C.campos(.sinTitulo).isEmpty, "Diario: una línea; Fecha y Sin título: nada que escribir")
revisa(!C.tituloVisible(C.Titulo(plantilla: .postal)), "una Postal sin texto no se pinta")
revisa(C.tituloVisible(C.Titulo(plantilla: .postal, grande: "Domingo")), "una Postal con su palabra se pinta")
revisa(C.tituloVisible(C.Titulo(plantilla: .fecha)) && !C.tituloVisible(C.Titulo(plantilla: .sinTitulo, grande: "x")), "Fecha siempre; Sin título nunca")
if let t = C.tramoTitulo(total: 20, finGancho: 6) { revisa(t.inicio == 17 && t.fin == 20, "el título va en los últimos 3 s") } else { revisa(false, "el título va en los últimos 3 s") }
if let t = C.tramoTitulo(total: 8, finGancho: 6) { revisa(t.inicio == 6 && t.fin == 8, "el título nunca va encima del gancho") } else { revisa(false, "el título nunca va encima del gancho") }
revisa(C.tramoTitulo(total: 6.5, finGancho: 6) == nil, "si no queda ni 1 s después del gancho, no hay título")
if let t = C.tramoTitulo(total: 2, finGancho: nil) { revisa(t.inicio == 0, "sin gancho, un video corto es todo título") } else { revisa(false, "sin gancho, un video corto es todo título") }

// MARK: - Subtítulos palabra por palabra

func p(_ t: String, _ i: Double, _ d: Double = 0.3) -> C.Palabra { C.Palabra(texto: t, inicio: i, duracion: d) }
let dichas = [p("Lo", 0.0), p("que", 0.35), p("no", 0.7), p("depende", 1.05), p("de", 1.4), p("ti,", 1.75),
              p("suéltalo.", 2.1), p("Y", 4.0), p("sigue", 4.35)]
let ls = C.lineas(dichas)
revisa(ls.count == 4, "las palabras van en líneas cortas")
revisa(C.texto(ls[0], dichas) == "Lo que no depende" && ls[0].cuenta == 4, "hasta 4 palabras por línea")
revisa(C.texto(ls[1], dichas) == "de ti,", "la coma corta la línea")
revisa(C.texto(ls[2], dichas) == "suéltalo.", "el punto corta la línea")
revisa(C.texto(ls[3], dichas) == "Y sigue", "una pausa larga empieza otra línea")
revisa(ls.indices.dropLast().allSatisfy { ls[$0].fin <= ls[$0 + 1].inicio }, "una línea nunca se queda encima de la siguiente")
revisa(cerca(ls[3].fin, 4.35 + 0.3 + C.subQueda), "la última línea queda medio segundo")
let largas = [p("Anticonstitucionalmente", 0), p("extraordinariamente", 0.4)]
revisa(C.lineas(largas).count == 2, "palabras largas: una por línea (máximo 26 letras)")
if let s = C.subtitulo(en: 0.4, ls, dichas) { revisa(s.indice == 0 && s.visibles == 2, "a los 0,4 s se ven «Lo que»") } else { revisa(false, "a los 0,4 s se ven «Lo que»") }
if let s = C.subtitulo(en: 1.1, ls, dichas) { revisa(s.indice == 0 && s.visibles == 4, "a los 1,1 s se ve la línea entera") } else { revisa(false, "a los 1,1 s se ve la línea entera") }
revisa(C.subtitulo(en: 3.5, ls, dichas) == nil, "en el silencio no hay subtítulo")
revisa(C.subtitulo(en: 0, C.lineas([]), []) == nil && C.lineas([]).isEmpty, "sin voz, sin subtítulos")

let corregidas = C.corregir(dichas, linea: ls[1], texto: "de ti")
revisa(corregidas.count == dichas.count && corregidas[5].texto == "ti", "corregir a mano cambia la palabra")
revisa(cerca(corregidas[4].inicio, 1.4) && cerca(corregidas[5].fin, 2.05), "lo corregido cabe en el mismo tiempo")
let mas = C.corregir(dichas, linea: ls[2], texto: "suéltalo ya")
revisa(mas.count == dichas.count + 1 && mas[6].texto == "suéltalo" && mas[7].texto == "ya" && mas[8].texto == "Y", "corregir puede agregar palabras")
revisa(mas[7].inicio > mas[6].inicio && cerca(mas[7].fin, 2.4), "las palabras nuevas se reparten en orden")
let menos = C.corregir(dichas, linea: ls[1], texto: "")
revisa(menos.count == dichas.count - 2 && menos[4].texto == "suéltalo.", "borrar una línea quita sus palabras")
revisa(C.corregir(dichas, linea: C.LineaSub(desde: 8, cuenta: 5, inicio: 0, fin: 1), texto: "x") == dichas, "una línea fuera de rango no rompe nada")
revisa(C.palabrasEnVideo(dichas, total: 4).count == 7, "la voz se corta donde termina el video")
let escritas = C.repartir("Lo que no depende de ti", desde: 0, hasta: 6)
revisa(escritas.count == 6 && escritas[0].inicio == 0 && cerca(escritas.last!.fin, 6), "sin dictado, los subtítulos escritos se reparten en la voz")
revisa(zip(escritas, escritas.dropFirst()).allSatisfy { cerca($0.0.fin, $0.1.inicio) }, "una palabra tras otra, sin huecos")
revisa(C.repartir("   ", desde: 0, hasta: 6).isEmpty, "sin texto, sin palabras")

// MARK: - Encuadre y movimiento

let e1 = C.llenar(w: 1920, h: 1080)
revisa(cerca(e1.escala, 1920.0 / 1080.0) && cerca(e1.dy, 0) && e1.dx < 0, "un video horizontal llena el cuadro vertical (se corta a los lados)")
let e2 = C.llenar(w: 1080, h: 1920)
revisa(cerca(e2.escala, 1) && cerca(e2.dx, 0) && cerca(e2.dy, 0), "un video vertical del iPhone entra justo")
let e3 = C.llenar(w: 4032, h: 3024)
revisa(cerca(3024 * e3.escala, 1920) && cerca(e3.dx * 2 + 4032 * e3.escala, 1080), "una foto horizontal queda centrada")
revisa(C.zoomFoto(t: 0) == 1 && cerca(C.zoomFoto(t: 2.5), C.zoomFotoMaximo) && C.zoomFoto(t: 1.25) > 1, "la foto se acerca suave de 1 a 1,08")
revisa(C.zoomFoto(t: 0.2) - C.zoomFoto(t: 0) < C.zoomFoto(t: 1.35) - C.zoomFoto(t: 1.15), "el acercamiento empieza lento")
revisa(C.giro(a: 1, b: 0, c: 0, d: 1) == .arriba && C.giro(a: 0, b: 1, c: -1, d: 0) == .derecha, "un video vertical del iPhone viene girado a la derecha")
revisa(C.giro(a: 0, b: -1, c: 1, d: 0) == .izquierda && C.giro(a: -1, b: 0, c: 0, d: -1) == .abajo, "y a la izquierda o de cabeza")
let g1 = C.tamanoGirado(w: 1920, h: 1080, .derecha), g2 = C.tamanoGirado(w: 1920, h: 1080, .arriba)
revisa(g1.w == 1080 && g1.h == 1920 && g2.w == 1920 && g2.h == 1080, "girado, el ancho y el alto se cambian")
revisa(C.ancho == 1080 && C.alto == 1920 && C.cuadros == 30, "el video sale de 1080 × 1920 a 30 cuadros")

// MARK: - El rollo guardado

rollo.voz = C.Voz(archivo: "voz.m4a", duracion: 3, palabras: dichas)
rollo.gancho = C.Gancho(forma: .preguntaAbierta, texto: "¿Y si se cae?")
rollo.titulo = C.Titulo(plantilla: .cartel, grande: "Bici", cursiva: "primera vez", chica: "")
let enc = JSONEncoder(); let dec = JSONDecoder()
if let d = try? enc.encode(rollo), let vuelta = try? dec.decode(C.Rollo.self, from: d) {
    revisa(vuelta == rollo, "el rollo se guarda y se lee igual")
} else { revisa(false, "el rollo se guarda y se lee igual") }
let viejo = #"{"id":"8C1D7C1E-1111-4C2B-9F55-0F9C2B0A0001","numero":2,"creado":0,"tomas":[]}"#
if let v = try? dec.decode(C.Rollo.self, from: Data(viejo.utf8)) {
    revisa(v.numero == 2 && v.mood == .nostalgia && v.look == .calida && v.gancho == C.Gancho() && v.voz == nil && v.titulo.plantilla == .postal,
           "un rollo guardado sin los campos nuevos abre con lo de fábrica")
} else { revisa(false, "un rollo guardado sin los campos nuevos abre con lo de fábrica") }
let nuevo = C.Rollo(numero: 1, creado: dia)
revisa(nuevo.mood == .nostalgia && nuevo.look == .cine && nuevo.retoque == nil && nuevo.titulo.plantilla == .postal, "un rollo nuevo empieza en Nostalgia, Cine y Postal")

// MARK: - Abrir la Cámara: directo a la cámara con un rollo nuevo (Juan, 14-dic-2026)

var conToma = C.Rollo(numero: 2, creado: dia)
conToma.tomas = [foto]
revisa(!C.seEscribe(nuevo, nuevo: true), "un rollo nuevo sin tomas no se escribe en el teléfono")
revisa(C.seEscribe(conToma, nuevo: true), "con su primera toma, sí")
revisa(C.seEscribe(nuevo, nuevo: false), "un rollo anterior se escribe siempre (aunque se le borren las tomas)")
revisa(C.vacio(nuevo) && !C.vacio(conToma), "vacío es sin tomas")
var soloVoz = C.Rollo(numero: 3, creado: dia)
soloVoz.voz = C.Voz(archivo: "voz.m4a", duracion: 3, palabras: [])
revisa(!C.vacio(soloVoz), "un rollo con voz no se da por vacío (no se pierde la voz)")
var anterior = C.Rollo(numero: 1, creado: dia)
anterior.tomas = [foto]
revisa(C.paraSeguir([anterior, nuevo, conToma]).map(\.numero) == [2, 1], "para seguir: los rollos con tomas, el más nuevo primero, sin los vacíos")
revisa(C.chip(nuevo, nuevo: true) == "Rollo nuevo" && C.chip(nil, nuevo: true) == "Rollo nuevo", "el chip dice «Rollo nuevo» mientras está vacío")
revisa(C.chip(conToma, nuevo: false) == "Rollo 02" && C.chip(anterior, nuevo: false) == "Rollo 01", "con tomas, o al seguir uno anterior, su nombre")

if fallos > 0 { print("\(fallos) fallaron"); exit(1) }
// MARK: - La base que se puede seguir editando (Juan, 24-dic-2026)

var conBase = C.tomaMoment(archivo: "moment-a.mov", duracion: 5)
revisa(conBase.neutro == nil && conBase.base == nil && conBase.medida == nil, "un Moment de antes no dice que es neutro (ya lleva su luz cálida)")
conBase.neutro = true
conBase.medida = C.MedidaLuz(luz: 0.4, tinte: 0.2)
conBase.base = C.Base(archivo: "base-a.mov", inicio: 0.75, fps: 240, zoom: 2, isoRelativo: 0.1, escala: 1)
var rolloBase = C.Rollo(numero: 9, creado: Date(timeIntervalSince1970: 0))
rolloBase.tomas = [conBase]
rolloBase.retoque = C.Retoque(color: 0.2, detalle: -0.1, luces: 0.3)
let vuelta = try! JSONDecoder().decode(C.Rollo.self, from: JSONEncoder().encode(rolloBase))
revisa(vuelta == rolloBase, "la receta (look, luz medida y retoque) y la base se guardan y se leen igual")
let t0 = C.tramoBase(inicio: 2, fin: 2.625, duracion: 5), t1 = C.tramoBase(inicio: 0.2, fin: 0.825, duracion: 1)
revisa(t0.inicio == 1.25 && t0.fin == 3.375, "de la base se guarda el tramo y 0,75 s a cada lado")
revisa(t1.inicio == 0 && t1.fin == 1, "sin salirse de la toma")
revisa(C.cabeBase(usado: 0, nueva: 17_000_000, libre: 50_000_000_000), "con espacio, la base se guarda")
revisa(!C.cabeBase(usado: 1_990_000_000, nueva: 17_000_000, libre: 50_000_000_000), "al llegar a 2 GB entre todas, no (y nunca se borra una de antes)")
revisa(!C.cabeBase(usado: 0, nueva: 17_000_000, libre: 3_000_000_000) && !C.cabeBase(usado: 0, nueva: 0, libre: 9_000_000_000), "con el teléfono casi lleno, tampoco")

print("Todo bien")
