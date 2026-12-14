// Pruebas de Ordenar el teléfono (Alma/OrdenarReglas.swift; Juan, 14-dic-2026). Datos inventados: nada de Juan.
//   swiftc Alma/OrdenarReglas.swift Pruebas/Ordenar/main.swift -o /tmp/ordenar && /tmp/ordenar
// Las corre el robot en cada PR (testflight.yml, «Probar Ordenar el teléfono»).
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
typealias R = OrdenarReglas
R.calendario.timeZone = TimeZone(identifier: "UTC")!
func dia(_ a: Int, _ m: Int, _ d: Int, _ s: Double = 0) -> Date {
    var c = DateComponents(); c.year = a; c.month = m; c.day = d; c.hour = 12
    return R.calendario.date(from: c)!.addingTimeInterval(s)
}
let hoy = dia(2026, 12, 14)
func foto(_ id: String, _ f: Date?, _ b: Int64 = 3_000_000, an: Int = 4032, al: Int = 3024) -> R.Foto {
    R.Foto(id: id, fecha: f, bytes: b, ancho: an, alto: al)
}
func et(_ id: String, _ c: Double) -> R.EtiquetaVision { R.EtiquetaVision(id, c) }

// Tipo de foto
var cap = foto("c1", dia(2026, 1, 2)); cap.esCaptura = true
revisa(R.tipo(cap) == .capturas, "una captura de pantalla es Capturas")
var vid = foto("v1", dia(2026, 1, 2)); vid.esVideo = true; vid.etiquetas = [et("food", 0.9)]
revisa(R.tipo(vid) == .videos, "un video es Videos aunque Vision vea comida")
var sel = foto("s1", dia(2026, 1, 2)); sel.esSelfie = true
revisa(R.tipo(sel) == .personas, "una selfie es Personas")
var doc = foto("d1", dia(2026, 1, 2)); doc.etiquetas = [et("document", 0.8), et("table", 0.4)]
revisa(R.tipo(doc) == .documentos, "un documento es Documentos")
revisa(R.tipo(etiquetas: [et("receipt", 0.6)]) == .documentos, "un recibo es Documentos")
revisa(R.tipo(etiquetas: [et("dessert", 0.7)]) == .comida, "un postre es Comida")
revisa(R.tipo(etiquetas: [et("interior_room", 0.7), et("sofa", 0.5)]) == .casa, "una sala es Casa y apartamentos")
revisa(R.tipo(etiquetas: [et("sunset_sunrise", 0.8)]) == .paisajes, "un atardecer es Paisajes")
revisa(R.tipo(etiquetas: [et("adult", 0.9)]) == .personas, "una persona es Personas")
revisa(R.tipo(etiquetas: [et("food", 0.2)]) == .otros, "con poca confianza es Otros")
revisa(R.tipo(etiquetas: []) == .otros, "sin etiquetas es Otros")
revisa(R.tipo(etiquetas: [et("kitchen", 0.4), et("food", 0.5), et("dish", 0.4)]) == .comida, "gana el tipo con más confianza sumada")
revisa(R.tipo(etiquetas: [et("cardboard", 0.9)]) == .otros, "«cardboard» no es Casa por contener «card»")
revisa(R.TipoFoto.casa.album == "Casa y apartamentos" && R.TipoFoto.capturas.album == "Capturas", "los álbumes por tipo se llaman como pidió Juan")
var guardada = foto("tg", dia(2026, 1, 2)); guardada.tipoGuardado = .comida
revisa(R.tipo(guardada) == .comida, "sin etiquetas nuevas vale el tipo guardado de antes")
guardada.esCaptura = true
revisa(R.tipo(guardada) == .capturas, "una captura sigue siendo captura aunque haya tipo guardado")
revisa(R.album(anio: dia(2025, 6, 1)) == "2025", "el álbum de año es el año")
revisa(R.album(anio: nil) == "Sin fecha", "sin fecha va a «Sin fecha»")

// Sugerencias para eliminar
var capVieja = foto("cv", dia(2026, 10, 1)); capVieja.esCaptura = true
var capNueva = foto("cn", dia(2026, 12, 1)); capNueva.esCaptura = true
var capFav = foto("cf", dia(2025, 1, 1)); capFav.esCaptura = true; capFav.esFavorita = true
var capSinFecha = foto("cs", nil); capSinFecha.esCaptura = true
let s1 = R.sugerencias([capVieja, capNueva, capFav, capSinFecha], hoy: hoy)
revisa(s1.map { $0.id } == ["cv"], "solo la captura de más de 30 días; ni la nueva, ni la favorita, ni la sin fecha")
revisa(s1.first?.motivo == .capturaVieja, "con su motivo")

// Duplicados
let d1 = foto("a", dia(2026, 3, 1), 3_000_000)
let d2 = foto("b", dia(2026, 3, 1, 1), 3_010_000)              // 1 s y 0,3 % más: casi igual
let d3 = foto("c", dia(2026, 3, 1, 1.5), 2_000_000)            // tamaño muy distinto: no
let d4 = foto("d", dia(2026, 3, 1, 1), 3_000_000, an: 1080, al: 1920)  // otra forma: no
let d5 = foto("e", dia(2026, 3, 1, 30), 3_000_000)             // 30 s después: no
let g = R.duplicados([d1, d2, d3, d4, d5])
revisa(g.count == 1 && Set(g[0].map { $0.id }) == ["a", "b"], "duplicados: misma forma, a 2 s y a 2 % de tamaño")
revisa(g.first?.first?.id == "b", "se queda la que más pesa")
var df = d1; df.esFavorita = true
revisa(R.duplicados([df, d2]).first?.first?.id == "a", "la favorita siempre se queda")
let s2 = R.sugerencias([df, d2], hoy: hoy)
revisa(s2.map { $0.id } == ["b"] && s2[0].motivo == .duplicado, "se sugiere la repetida, no la que se queda")
let grande = foto("g", dia(2026, 3, 1), 3_000_000, an: 8000, al: 6000)
let chica = foto("h", dia(2026, 3, 1, 1), 3_000_000, an: 8000, al: 6000)
revisa(R.duplicados([chica, grande]).first?.first?.id == "g", "en empate gana la primera por fecha")
var vd1 = foto("v1", dia(2026, 3, 1), 3_000_000); vd1.esVideo = true
revisa(R.duplicados([vd1, d1]).isEmpty, "una foto y un video no son duplicados")

// Ráfagas
var r1 = foto("r1", dia(2026, 4, 1)); r1.rafaga = "R"
var r2 = foto("r2", dia(2026, 4, 1, 0.1)); r2.rafaga = "R"; r2.elegidaRafaga = true
var r3 = foto("r3", dia(2026, 4, 1, 0.2)); r3.rafaga = "R"
var q1 = foto("q1", dia(2026, 4, 2)); q1.rafaga = "Q"
var q2 = foto("q2", dia(2026, 4, 2, 0.1)); q2.rafaga = "Q"
let sob = Set(R.rafagasSobrantes([r1, r2, r3, q1, q2]).map { $0.id })
revisa(sob == ["r1", "r3", "q2"], "de cada ráfaga se queda la elegida, o la primera si no hay elegida")
revisa(R.duplicados([r1, r2, r3]).isEmpty, "las ráfagas no cuentan como duplicados")
var rf = r3; rf.esFavorita = true
revisa(!R.sugerencias([r1, r2, rf], hoy: hoy).contains { $0.id == "r3" }, "una favorita de ráfaga no se sugiere")
var dobleMotivo = capVieja; dobleMotivo.rafaga = "Z"
var dobleOtra = foto("z2", dia(2026, 10, 1, 0.1)); dobleOtra.rafaga = "Z"; dobleOtra.elegidaRafaga = true
let s3 = R.sugerencias([dobleMotivo, dobleOtra], hoy: hoy)
revisa(s3.filter { $0.id == "cv" }.count == 1, "una foto sale una sola vez aunque tenga dos motivos")

// Resumen y espacio
var vg = foto("vg", dia(2024, 5, 5), 300_000_000); vg.esVideo = true
var lv = foto("lv", dia(2024, 5, 5)); lv.esLive = true
let res = R.resumen([capVieja, vg, lv, sel, foto("sf", nil)])
revisa(res.total.cantidad == 5, "el resumen cuenta todas")
revisa(res.porTipo[.capturas]?.cantidad == 1 && res.porTipo[.videos]?.bytes == 300_000_000, "por tipo, con su peso")
revisa(res.porAnio["2024"]?.cantidad == 2 && res.porAnio["Sin fecha"]?.cantidad == 1, "por año")
revisa(res.anios == ["2026", "2024", "Sin fecha"], "los años de más nuevo a más viejo, «Sin fecha» al final")
revisa(res.videosGrandes.cantidad == 1 && res.live.cantidad == 1 && res.selfies.cantidad == 1, "videos grandes, Live Photos y selfies")
let sug = [R.Sugerencia(id: "x", motivo: .duplicado, bytes: 1_500_000_000), R.Sugerencia(id: "y", motivo: .rafaga, bytes: 500_000_000)]
revisa(R.bytes(sug) == 2_000_000_000, "lo que se libera suma las sugerencias")
revisa(R.bytes(sug, sin: ["x"]) == 500_000_000, "menos las que Juan quiere guardar")
revisa(R.texto(bytes: 1_234_000_000) == "1,2 GB", "1,2 GB con coma")
revisa(R.texto(bytes: 2_000_000_000) == "2 GB", "2 GB sin decimales de más")
revisa(R.texto(bytes: 350_400_000) == "350 MB", "350 MB")
revisa(R.texto(bytes: 12_300) == "12 KB", "12 KB")
revisa(R.texto(bytes: -5) == "0 B", "nunca negativo")
let aviso = R.avisoEliminado(cantidad: 12, bytes: 2_500_000_000)
revisa(aviso.contains("Eliminado") && aviso.contains("Fotos › Álbumes › Eliminado") && aviso.contains("2,5 GB") && aviso.contains("30 días"),
       "el aviso dice que hay que vaciar Eliminado para liberar el espacio")

// Archivos: categoría
func arch(_ r: String, _ f: Date? = dia(2026, 2, 3), _ b: Int64 = 1000, h: String? = nil) -> R.Archivo { R.Archivo(ruta: r, bytes: b, fecha: f, huella: h) }
revisa(R.categoria(arch("Contrato_Arrendamiento_Depa.pdf")) == .contratos, "un contrato va a Contratos")
revisa(R.categoria(arch("FACTURA 1234.pdf")) == .facturas, "una factura va a Facturas")
revisa(R.categoria(arch("recibos-luz.jpg")) == .facturas, "«recibos» también es factura")
revisa(R.categoria(arch("Screenshot 2026-01-02 at 10.00.png")) == .capturas, "una captura va a Capturas")
revisa(R.categoria(arch("Captura de pantalla.PNG")) == .capturas, "«Captura de pantalla» en mayúsculas también")
revisa(R.categoria(arch("feliz cumpleaños.pdf")) == .documentos, "«feliz» no es factura (FEL va solo como palabra)")
revisa(R.categoria(arch("notas.docx")) == .documentos, "un Word es Documentos")
revisa(R.categoria(arch("gastos.xlsx")) == .hojas, "un Excel es Hojas de cálculo")
revisa(R.categoria(arch("viaje.HEIC")) == .fotos, "una foto es Fotos")
revisa(R.categoria(arch("clip.MOV")) == .videos, "un video es Videos")
revisa(R.categoria(arch("nota de voz.m4a")) == .audio, "un audio es Audio")
revisa(R.categoria(arch("respaldo.zip")) == .comprimidos, "un zip es Comprimidos")
revisa(R.categoria(arch("algo.xyz")) == .otros, "lo desconocido es Otros")
revisa(R.categoria(arch("contrato.zip")) == .comprimidos, "un zip con «contrato» sigue siendo Comprimidos")
revisa(R.carpeta(arch("notas.pdf")) == "Documentos/2026", "la carpeta es Categoría/Año")
revisa(R.carpeta(arch("notas.pdf", nil)) == "Documentos/Sin fecha", "sin fecha: Categoría/Sin fecha")

// Nombre claro
revisa(R.nombreClaro(arch("mi__archivo   final.PDF")) == "2026-02-03 · mi archivo final.pdf", "nombre claro con fecha, sin guiones bajos ni espacios de más")
revisa(R.nombreClaro(arch("2025-11-30 reporte.pdf")) == "2025-11-30 reporte.pdf", "si ya empieza con fecha, no se le pone otra")
revisa(R.nombreClaro(arch("2025_11_30_reporte.pdf")) == "2025 11 30 reporte.pdf", "una fecha con guion bajo tampoco se duplica")
revisa(R.nombreClaro(arch("sinextension")) == "2026-02-03 · sinextension", "sin extensión")
revisa(R.nombreClaro(arch("___.pdf")) == "2026-02-03 · documentos.pdf", "si el nombre queda vacío, el de su categoría")
revisa(!R.nombreClaro(arch("a:b.pdf")).contains(":"), "nunca deja «:»")
revisa(R.nombreClaro(arch("x.pdf", nil)) == "x.pdf", "sin fecha no se inventa una")
revisa(R.empiezaConFecha("2026-01-05 algo") && !R.empiezaConFecha("2026-1-05") && !R.empiezaConFecha("abcd-ef-gh"), "reconoce una fecha al inicio")

// Plan de movimientos
let viejaCap = arch("Screenshot uno.png", dia(2026, 9, 1))
let nuevaCap = arch("Screenshot dos.png", dia(2026, 12, 10))
let orig = arch("Descargas/contrato.pdf", dia(2024, 1, 1), 5000, h: "H1")
let copia = arch("contrato copia.pdf", dia(2025, 1, 1), 5000, h: "H1")
let zipViejo = arch("app.zip", dia(2024, 6, 1))
let docViejo = arch("escritura.pdf", dia(2010, 1, 1))
let ya = arch("Documentos/2026/2026-02-03 · listo.pdf")
let enRevisar = arch("Para revisar · eliminar/Capturas/x.png", dia(2020, 1, 1))
let p = R.plan([viejaCap, nuevaCap, orig, copia, zipViejo, docViejo, ya, enRevisar], hoy: hoy)
func destino(_ r: String) -> R.Movimiento? { p.first { $0.desde == r } }
revisa(destino("Screenshot uno.png")?.hasta == "Para revisar · eliminar/Capturas/2026-09-01 · Screenshot uno.png" && destino("Screenshot uno.png")?.motivo == .capturaVieja,
       "la captura vieja va a revisar")
revisa(destino("Screenshot dos.png")?.hasta == "Capturas/2026/2026-12-10 · Screenshot dos.png" && destino("Screenshot dos.png")?.motivo == nil, "la captura nueva solo se ordena")
revisa(destino("Descargas/contrato.pdf")?.hasta == "Contratos/2024/2024-01-01 · contrato.pdf" && destino("Descargas/contrato.pdf")?.motivo == nil, "el original se ordena")
revisa(destino("contrato copia.pdf")?.motivo == .repetido && destino("contrato copia.pdf")!.hasta.hasPrefix("Para revisar · eliminar/Contratos/"), "la copia repetida va a revisar")
revisa(destino("app.zip")?.motivo == .comprimidoViejo, "el zip de más de un año va a revisar")
revisa(destino("escritura.pdf")?.motivo == nil && destino("escritura.pdf")?.hasta.hasPrefix("Contratos/2010/") == true, "un documento viejo nunca va a revisar por viejo")
revisa(destino("Documentos/2026/2026-02-03 · listo.pdf") == nil, "lo que ya está en su lugar no se mueve")
revisa(destino("Para revisar · eliminar/Capturas/x.png") == nil, "lo que ya está en revisar no se toca")
let choque = R.plan([arch("a/notas.pdf"), arch("b/notas.pdf")], hoy: hoy)
revisa(Set(choque.map { $0.hasta }) == ["Documentos/2026/2026-02-03 · notas.pdf", "Documentos/2026/2026-02-03 · notas (2).pdf"], "dos con el mismo destino no se pisan")
let conExistente = R.plan([arch("notas.pdf")], hoy: hoy, existentes: ["Documentos/2026/2026-02-03 · notas.pdf"])
revisa(conExistente.first?.hasta == "Documentos/2026/2026-02-03 · notas (2).pdf", "no pisa un archivo que ya existe")
revisa(Set(p.map { $0.hasta }).count == p.count, "ningún destino se repite")
revisa(R.libre("x/a.pdf", ocupadas: ["x/a.pdf", "x/a (2).pdf"]) == "x/a (3).pdf", "busca el siguiente número libre")
revisa(R.libre("a.pdf", existe: { $0 == "a.pdf" }) == "a (2).pdf" && R.libre("b", existe: { $0 == "b" }) == "b (2)", "también preguntando al disco, con o sin extensión")
let cand = R.candidatosRepetidos([arch("a.pdf", nil, 10), arch("b.pdf", nil, 10), arch("c.jpg", nil, 10), arch("d.pdf", nil, 11)])
revisa(cand == ["a.pdf", "b.pdf"], "candidatos a repetidos: mismo tamaño y extensión")

// Entrada
revisa(R.esPantalla(URL(string: "alma://ordenar")!), "alma://ordenar abre la pantalla")
revisa(!R.esPantalla(URL(string: "alma://camara")!) && !R.esPantalla(URL(string: "https://ordenar.com")!), "otros enlaces no")

if fallos > 0 { print("\(fallos) fallo(s)"); exit(1) }
print("Todo bien.")
