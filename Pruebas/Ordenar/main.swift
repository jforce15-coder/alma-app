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
/// De fábrica, ya mirada por Vision y sin caras (caras: 0); `caras: nil` = Vision aún no la miró (protegida).
func foto(_ id: String, _ f: Date?, _ b: Int64 = 3_000_000, an: Int = 4032, al: Int = 3024, caras: Int? = 0) -> R.Foto {
    var x = R.Foto(id: id, fecha: f, bytes: b, ancho: an, alto: al); x.caras = caras; return x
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

// Limpieza segura (Juan, 15-dic-2026: «NUNCA se borran arte, fotos bonitas, paisajes, fotografías ni fotos de personas. Sí
// desechar capturas y descargas que se acumulan y ya no sirven.»): una foto protegida nunca sale en sugerencias.
func capturaVieja(_ id: String) -> R.Foto { var f = foto(id, dia(2026, 10, 1)); f.esCaptura = true; return f }
var pCara = capturaVieja("pc"); pCara.caras = 2
var pPaisaje = capturaVieja("pp"); pPaisaje.etiquetas = [et("sunset_sunrise", 0.8)]
var pArte = capturaVieja("pa"); pArte.etiquetas = [et("painting", 0.7)]
var pEscultura = capturaVieja("pe"); pEscultura.etiquetas = [et("sculpture", 0.5)]
var pFlores = capturaVieja("pfl"); pFlores.etiquetas = [et("flower", 0.6)]
var pPersona = capturaVieja("ppe"); pPersona.etiquetas = [et("adult", 0.9)]
var pFavorita = capturaVieja("pf"); pFavorita.esFavorita = true
var pBonita = capturaVieja("pb"); pBonita.estetica = 0.62
var pSinMirar = capturaVieja("pn"); pSinMirar.caras = nil
var pTipoPersonas = capturaVieja("pg"); pTipoPersonas.tipoGuardado = .personas
var pTipoPaisaje = capturaVieja("pgp"); pTipoPaisaje.tipoGuardado = .paisajes
var pSelfie = foto("psf", dia(2026, 10, 1)); pSelfie.esSelfie = true
let protegidas = [pCara, pPaisaje, pArte, pEscultura, pFlores, pPersona, pFavorita, pBonita, pSinMirar, pTipoPersonas, pTipoPaisaje, pSelfie]
for f in protegidas { revisa(R.protegida(f), "protegida: \(f.id)") }
revisa(R.sugerencias(protegidas, hoy: hoy).isEmpty, "ninguna protegida (cara, paisaje, arte, flores, persona, favorita, bonita, sin mirar) sale en sugerencias, aunque sea captura vieja")
revisa(R.sugerencias([capturaVieja("ok")], hoy: hoy).map { $0.id } == ["ok"], "una captura vieja sin nada que la proteja sí sale")
var pDocBaja = capturaVieja("pd"); pDocBaja.etiquetas = [et("document", 0.9), et("painting", 0.1)]
revisa(!R.protegida(pDocBaja), "una etiqueta de arte con poca confianza no protege")
var pFea = capturaVieja("pfe"); pFea.estetica = 0.2
revisa(!R.protegida(pFea), "nota de estética baja no protege")
var conLugar = foto("cl", dia(2026, 10, 1)); conLugar.conUbicacion = true
revisa(R.protegida(conLugar, .descargaVieja) && R.protegida(conLugar, .capturaVieja), "una foto de cámara con ubicación está protegida (la tomó la persona)")
revisa(!R.protegida(conLugar, .duplicado), "salvo como copia repetida: la mejor se queda (Juan, 18-dic-2026)")
conLugar.utilitaria = true
revisa(R.protegida(conLugar, .descargaVieja), "aunque sea utilitaria: lo que la persona tomó no se sugiere como guardada")
// Repetidas y ráfagas también pasan por protegida
var dc1 = foto("dc1", dia(2026, 3, 1), 3_000_000, caras: 1)
var dc2 = foto("dc2", dia(2026, 3, 1, 1), 3_010_000, caras: 1)
revisa(R.duplicados([dc1, dc2]).count == 1 && R.sugerencias([dc1, dc2], hoy: hoy).isEmpty, "una repetida con personas no se sugiere")
var rp1 = foto("rp1", dia(2026, 4, 1)); rp1.rafaga = "P"; rp1.etiquetas = [et("beach", 0.8)]
var rp2 = foto("rp2", dia(2026, 4, 1, 0.1)); rp2.rafaga = "P"; rp2.etiquetas = [et("beach", 0.8)]
revisa(R.rafagasSobrantes([rp1, rp2]).count == 1 && R.sugerencias([rp1, rp2], hoy: hoy).isEmpty, "una ráfaga de paisaje no se sugiere")
var rs = foto("rs", dia(2026, 4, 1, 0.3), caras: nil); rs.rafaga = "S"
var rs2 = foto("rs2", dia(2026, 4, 1, 0.2)); rs2.rafaga = "S"
revisa(R.sugerencias([rs2, rs], hoy: hoy).isEmpty, "una ráfaga que Vision no miró no se sugiere")

// Descargas probables de más de 30 días
func descarga(_ id: String, _ f: Date?) -> R.Foto { var x = foto(id, f, 400_000, an: 1080, al: 1350); x.etiquetas = [et("document", 0.8)]; return x }
let d31 = descarga("d31", dia(2026, 11, 13)), d29 = descarga("d29", dia(2026, 11, 15))
revisa(R.descargaProbable(d31) && R.descargaProbable(d29), "una imagen de documento sin ubicación ni medidas de cámara es descarga probable")
let sd = R.sugerencias([d31, d29], hoy: hoy)
revisa(sd.map { $0.id } == ["d31"] && sd.first?.motivo == .descargaVieja, "la descarga de 31 días se sugiere; la de 29 no")
revisa(R.Motivo.descargaVieja.texto == "Meme o imagen guardada de más de 30 días", "con su motivo")
// (cada una otro día: si no, serían repetidas entre sí)
var dLugar = descarga("dl", dia(2026, 1, 1)); dLugar.conUbicacion = true
var dCamara = descarga("dc", dia(2026, 1, 2)); dCamara.ancho = 4032; dCamara.alto = 3024
var dComida = descarga("dco", dia(2026, 1, 3)); dComida.etiquetas = [et("food", 0.8)]
var dUtil = descarga("du", dia(2026, 1, 4)); dUtil.etiquetas = [et("food", 0.8)]; dUtil.utilitaria = true; dUtil.estetica = 0.1
var dCara = descarga("dca", dia(2026, 1, 5)); dCara.caras = 1
var dBonita = descarga("db", dia(2026, 1, 6)); dBonita.utilitaria = true; dBonita.estetica = 0.7
var dSinMirar = descarga("dn", dia(2026, 1, 7)); dSinMirar.caras = nil
var dCuadro = descarga("dq", dia(2026, 1, 8)); dCuadro.etiquetas = [et("document", 0.6), et("illustrations", 0.5)]
revisa(!R.descargaProbable(dLugar) && !R.descargaProbable(dCamara) && !R.descargaProbable(dComida), "con ubicación, medidas de cámara o sin ser documento no es descarga")
revisa(R.descargaProbable(dUtil), "utilitaria (iOS 18) también es descarga")
revisa(R.sugerencias([dLugar, dCamara, dComida, dUtil, dCara, dBonita, dSinMirar, dCuadro], hoy: hoy).map { $0.id } == ["du"],
       "de las descargas viejas solo la utilitaria sin nada que la proteja; ni con cara, ni bonita, ni sin mirar, ni con arte")
var capCara = capturaVieja("cc"); capCara.caras = 1
revisa(R.sugerencias([capCara, d31], hoy: hoy).map { $0.id } == ["d31"], "una captura protegida (con cara) no sale aunque sea vieja")
revisa(R.medidasDeCamara(ancho: 4032, alto: 3024) && R.medidasDeCamara(ancho: 3024, alto: 4032) && R.medidasDeCamara(ancho: 3840, alto: 2160)
       && R.medidasDeCamara(ancho: 3024, alto: 3024) && R.medidasDeCamara(ancho: 16000, alto: 3000), "medidas de cámara: 4:3, 16:9, cuadrada y panorámica")
revisa(!R.medidasDeCamara(ancho: 1080, alto: 1920) && !R.medidasDeCamara(ancho: 1600, alto: 1200) && !R.medidasDeCamara(ancho: 1080, alto: 1080)
       && !R.medidasDeCamara(ancho: 1170, alto: 2532) && !R.medidasDeCamara(ancho: 0, alto: 0) && !R.medidasDeCamara(ancho: 2500, alto: 1700),
       "no son de cámara: chicas, de pantalla o de otra forma")
var dvPesar = descarga("dvp", dia(2026, 1, 1)); dvPesar.pesoExacto = false
revisa(R.porPesar([dvPesar], hoy: hoy) == ["dvp"], "una descarga posible vieja se pesa de verdad")

// A cuáles mira Vision para protegerlas (con cualquier forma)
let mCap = foto("mc", dia(2026, 9, 1), caras: nil)
var mCapV = mCap; mCapV.esCaptura = true
var mCapNueva = foto("mcn", dia(2026, 12, 10), caras: nil); mCapNueva.esCaptura = true
var mCapVista = capturaVieja("mcv")
var mFav = foto("mf", dia(2026, 9, 1), caras: nil); mFav.esCaptura = true; mFav.esFavorita = true
var mSelfie = foto("ms", dia(2026, 9, 1), an: 1080, al: 1350, caras: nil); mSelfie.esSelfie = true
let mDesc = foto("md", dia(2026, 8, 1), an: 1080, al: 1350, caras: nil)
let mCamara = foto("mca", dia(2026, 8, 1), caras: nil)
revisa(R.porMirarLimpieza([mCapV, mCapNueva, mCapVista, mFav, mSelfie, mDesc, mCamara], hoy: hoy) == ["mc", "md"],
       "Vision mira la captura y la descarga posible viejas sin mirar; no la nueva, la ya mirada, la favorita, la selfie ni una de cámara sola")
let mNueva = foto("mn", dia(2026, 12, 12), caras: nil)
revisa(R.porMirar([mCapV, mDesc, mNueva, mCamara], forma: .anio, hoy: hoy) == ["mc", "md"], "con una forma sin tipo, solo lo que podría sugerirse")
revisa(R.porMirar([mCapV, mDesc, mNueva, mCamara], forma: .tipo, hoy: hoy) == ["mn", "mc", "md", "mca"], "con una forma por tipo, también lo de la forma, sin repetir y de lo más nuevo a lo más viejo")

// El índice de fotos
let v = R.vista(etiquetas: [et("document", 0.912), et("text", 0.8), et("paper", 0.7), et("table", 0.6), et("wood", 0.5),
                            et("desk", 0.45), et("painting", 0.31), et("cup", 0.2)], caras: 0, estetica: 0.4567, utilitaria: true,
                lugar: R.lugar(lat: 14.60123, lng: -90.51367))
revisa(v.tipo == .documentos && v.etiquetas.map { $0.id } == ["document", "text", "paper", "table", "wood", "painting"],
       "guarda las 5 principales y además la que protege (arte), sin las de poca confianza")
revisa(v.etiquetas.first?.confianza == 0.91 && v.estetica == 0.46, "con 2 decimales")
revisa(v.lugar == R.Lugar(lat: 14.601, lng: -90.514), "el lugar redondeado a 3 decimales")
let json = String(data: try! JSONEncoder().encode(v), encoding: .utf8)!
revisa(json.contains("\"t\"") && json.contains("\"i\"") && !json.contains("confianza"), "el índice usa nombres cortos")
revisa(try! JSONDecoder().decode(R.Vista.self, from: json.data(using: .utf8)!) == v, "lo guardado vuelve igual")
var conVista = foto("cv2", dia(2026, 1, 1), caras: nil)
R.aplicar(v, a: &conVista)
revisa(conVista.caras == 0 && conVista.utilitaria == true && conVista.tipoGuardado == .documentos && R.protegida(conVista), "el índice se pone en la foto (y el arte la protege)")
let migrado = R.indice(deTipos: ["x": .comida])
var vieja2 = foto("x", dia(2026, 1, 1), caras: nil); vieja2.esCaptura = true
R.aplicar(migrado["x"]!, a: &vieja2)
revisa(vieja2.tipoGuardado == .comida && vieja2.caras == nil && R.protegida(vieja2), "lo de antes (solo el tipo) pasa al índice y queda protegido hasta que Vision la mire")
var tg = foto("tg2", dia(2026, 1, 1)); tg.tipoGuardado = .casa; tg.etiquetas = [et("food", 0.9)]
revisa(R.tipo(tg) == .casa, "el tipo guardado manda sobre las etiquetas principales")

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
revisa(R.carpeta(arch("notas.pdf")) == "Documentos", "la carpeta es solo la categoría, sin año (Juan, 16-dic-2026)")
revisa(R.carpeta(arch("notas.pdf", nil)) == "Documentos", "sin fecha también: Documentos, no Documentos/Sin fecha")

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
let ya = arch("Documentos/2026-02-03 · listo.pdf")
let enAnio = arch("Documentos/2026/2026-02-03 · viejo.pdf")
let enRevisar = arch("Para revisar · eliminar/Capturas/x.png", dia(2020, 1, 1))
let p = R.plan([viejaCap, nuevaCap, orig, copia, zipViejo, docViejo, ya, enAnio, enRevisar], hoy: hoy)
func destino(_ r: String) -> R.Movimiento? { p.first { $0.desde == r } }
revisa(destino("Screenshot uno.png")?.hasta == "Para revisar · eliminar/Capturas/2026-09-01 · Screenshot uno.png" && destino("Screenshot uno.png")?.motivo == .capturaVieja,
       "la captura vieja va a revisar")
revisa(destino("Screenshot dos.png")?.hasta == "Capturas/2026-12-10 · Screenshot dos.png" && destino("Screenshot dos.png")?.motivo == nil, "la captura nueva solo se ordena")
revisa(destino("Descargas/contrato.pdf")?.hasta == "Contratos/2024-01-01 · contrato.pdf" && destino("Descargas/contrato.pdf")?.motivo == nil, "el original se ordena")
revisa(destino("contrato copia.pdf")?.motivo == .repetido && destino("contrato copia.pdf")!.hasta.hasPrefix("Para revisar · eliminar/Contratos/"), "la copia repetida va a revisar")
revisa(destino("app.zip")?.motivo == .comprimidoViejo, "el zip de más de un año va a revisar")
revisa(destino("escritura.pdf")?.motivo == nil && destino("escritura.pdf")?.hasta == "Contratos/2010-01-01 · escritura.pdf", "un documento viejo nunca va a revisar por viejo")
revisa(destino("Documentos/2026-02-03 · listo.pdf") == nil, "lo que ya está en su lugar no se mueve")
revisa(destino("Documentos/2026/2026-02-03 · viejo.pdf")?.hasta == "Documentos/2026-02-03 · viejo.pdf", "lo que quedó en una carpeta de año se propone sacar a su categoría")
revisa(destino("Para revisar · eliminar/Capturas/x.png") == nil, "lo que ya está en revisar no se toca")
let choque = R.plan([arch("a/notas.pdf"), arch("b/notas.pdf")], hoy: hoy)
revisa(Set(choque.map { $0.hasta }) == ["Documentos/2026-02-03 · notas.pdf", "Documentos/2026-02-03 · notas (2).pdf"], "dos con el mismo destino no se pisan")
let conExistente = R.plan([arch("notas.pdf")], hoy: hoy, existentes: ["Documentos/2026-02-03 · notas.pdf"])
revisa(conExistente.first?.hasta == "Documentos/2026-02-03 · notas (2).pdf", "no pisa un archivo que ya existe")
revisa(Set(p.map { $0.hasta }).count == p.count, "ningún destino se repite")
revisa(R.libre("x/a.pdf", ocupadas: ["x/a.pdf", "x/a (2).pdf"]) == "x/a (3).pdf", "busca el siguiente número libre")
revisa(R.libre("a.pdf", existe: { $0 == "a.pdf" }) == "a (2).pdf" && R.libre("b", existe: { $0 == "b" }) == "b (2)", "también preguntando al disco, con o sin extensión")
let cand = R.candidatosRepetidos([arch("a.pdf", nil, 10), arch("b.pdf", nil, 10), arch("c.jpg", nil, 10), arch("d.pdf", nil, 11)])
revisa(cand == ["a.pdf", "b.pdf"], "candidatos a repetidos: mismo tamaño y extensión")

// Forma de ordenar (Juan, 15-dic-2026): la que el usuario eligió, guardada; cada vez que se ordena se usa esa.
revisa(R.formaDeFabrica == .categorias, "de fábrica: Por categorías (Juan, 16-dic-2026: no por año)")
revisa(R.forma(nil) == .categorias && R.forma("raro") == .categorias, "sin nada guardado (o con algo raro): Por categorías")
revisa(R.forma("anio") == .anio && R.forma("anioYTipo") == .anioYTipo, "una forma vieja guardada se sigue leyendo: quien la eligió la conserva")
revisa(R.Forma.allCases.allSatisfy { R.forma($0.rawValue) == $0 }, "lo guardado vuelve igual al abrir la app otra vez")
revisa(R.Forma.anio.frase == "por año" && R.Forma.tipoEnAnio.frase == "por tipo dentro de cada año", "la frase va en minúscula")
revisa(!R.Forma.anio.necesitaMirar && !R.Forma.anioMes.necesitaMirar, "por año y por año y mes no esperan a Vision")
revisa(R.Forma.anioYTipo.necesitaMirar && R.Forma.tipo.necesitaMirar && R.Forma.tipoEnAnio.necesitaMirar, "las que van por tipo sí miran")
revisa(R.Forma.categorias.necesitaMirar, "Por categorías mira (la categoría sale de lo que ve Vision)")
revisa(R.Forma.categorias.carpetas == ["Alma · Categorías"] && R.Forma.categorias.nombre == "Por categorías", "Por categorías: la carpeta «Alma · Categorías»")
revisa(R.Forma.anioYTipo.carpetas == [R.carpetaPorAnio, R.carpetaPorTipo], "por año y por tipo: las dos carpetas de antes")
revisa(Set(R.Forma.allCases.flatMap { $0.carpetas }).count == 5, "cada forma tiene su carpeta y no pisa otra")
var comida = foto("co", dia(2025, 12, 24)); comida.tipoGuardado = .comida
revisa(R.rutas(comida, forma: .anio) == [[R.carpetaPorAnio, "2025"]], "por año: Alma · Por año › 2025")
revisa(R.rutas(comida, forma: .anioMes) == [[R.carpetaPorAnioMes, "2025", "12 · Diciembre"]], "por año y mes: › 2025 › 12 · Diciembre")
revisa(R.rutas(comida, forma: .tipo) == [[R.carpetaPorTipo, "Comida"]], "por tipo: › Comida")
revisa(R.rutas(comida, forma: .tipoEnAnio) == [[R.carpetaTipoEnAnio, "2025", "Comida"]], "por tipo dentro de cada año: › 2025 › Comida")
revisa(R.rutas(comida, forma: .anioYTipo) == [[R.carpetaPorAnio, "2025"], [R.carpetaPorTipo, "Comida"]], "por año y por tipo: en los dos")
revisa(R.rutas(comida, forma: .categorias) == [[R.carpetaCategorias, "Comida"]], "por categorías: Alma · Categorías › Comida")
var casa = foto("ca", dia(2024, 3, 16)); casa.tipoGuardado = .casa
var gente = foto("ge", nil); gente.tipoGuardado = .personas
let todasCat = [comida, casa, gente, cap, vid, foto("ot", dia(2026, 1, 1))]
revisa(todasCat.allSatisfy { f in R.rutas(f, forma: .categorias).allSatisfy { $0.count == 2 } }, "por categorías: toda ruta tiene 2 partes (carpeta › álbum)")
revisa(todasCat.allSatisfy { f in R.rutas(f, forma: .categorias).allSatisfy { r in !r.contains { Int($0) != nil || $0 == "Sin fecha" } } }, "por categorías: ninguna parte es un año ni «Sin fecha»")
revisa(R.rutas(casa, forma: .categorias)[0][1] == "Casa y diseño" && R.rutas(gente, forma: .categorias)[0][1] == "Personas y familia", "los nombres de fábrica de las categorías")
revisa(R.albumes(todasCat, forma: .categorias).map { $0.ruta[1] } == ["Capturas", "Videos", "Casa y diseño", "Comida", "Personas y familia", "Otros"], "las categorías en su orden de siempre")
revisa(R.rutas(foto("sf", nil), forma: .anioMes) == [[R.carpetaPorAnioMes, "Sin fecha"]], "sin fecha no inventa un mes")
revisa(R.album(mes: dia(2026, 3, 9)) == "03 · Marzo", "el mes lleva su número para ordenarse solo")
let porMes = R.albumes([foto("e1", dia(2025, 1, 5)), foto("d1", dia(2026, 12, 1)), foto("d2", dia(2026, 12, 2)), foto("m1", dia(2026, 3, 1)), foto("sn", nil)], forma: .anioMes)
revisa(porMes.map { $0.ruta.dropFirst().joined(separator: "/") } == ["2026/12 · Diciembre", "2026/03 · Marzo", "2025/01 · Enero", "Sin fecha"],
       "los álbumes se arman de lo más nuevo a lo más viejo, «Sin fecha» al final")
revisa(porMes.first?.ids == ["d1", "d2"], "cada álbum con sus fotos")
var p1 = foto("p1", dia(2026, 1, 1)); p1.tipoGuardado = .personas
let porTipo = R.albumes([p1, comida, cap], forma: .tipo)
revisa(porTipo.map { $0.ruta.last! } == ["Capturas", "Comida", "Personas"], "los tipos en su orden de siempre")
revisa(R.albumes([comida, p1], forma: .anioYTipo).reduce(0) { $0 + $1.ids.count } == 4, "por año y por tipo: cada foto en dos álbumes")
revisa(R.preguntar(antes: .anio, ahora: .tipo, trabajando: false), "al cambiar la forma, se pregunta «¿Lo ordeno así ahora?»")
revisa(!R.preguntar(antes: .anio, ahora: .anio, trabajando: false) && !R.preguntar(antes: .anio, ahora: .tipo, trabajando: true),
       "sin cambio, o mientras ordena, no se pregunta")
revisa(R.preguntaForma == "¿Lo ordeno así ahora?" && R.siForma == "Sí, ordénalo" && R.despuesForma == "Después", "la pregunta y sus dos respuestas")
revisa(R.mensajeForma(.anioMes).contains("por año y mes") && R.mensajeForma(.anioMes).contains("no se mueven ni se borran"), "el mensaje dice cómo y que nada se borra")
revisa(R.avisoOrdenado(.anioYTipo).contains("las carpetas «Alma · Por año» y «Alma · Por tipo»"), "el aviso final nombra las dos carpetas")
revisa(R.avisoOrdenado(.categorias, antes: .anioYTipo).contains("la carpeta «Alma · Categorías»") && R.avisoOrdenado(.categorias, antes: .anioYTipo).contains("«Alma · Por año» y «Alma · Por tipo» ya no se llenan; tus fotos siguen ahí"),
       "al pasar a Por categorías, una vez: los álbumes viejos ya no se llenan y las fotos siguen ahí")
revisa(!R.avisoOrdenado(.categorias, antes: .categorias).contains("ya no se llenan") && !R.avisoOrdenado(.categorias).contains("ya no se llenan"), "con la misma forma de antes no se repite")
revisa(R.formaAntes(guardada: "anio", yaOrdeno: true) == .anio && R.formaAntes(guardada: nil, yaOrdeno: true) == .anioYTipo && R.formaAntes(guardada: nil, yaOrdeno: false) == nil,
       "la forma de antes: la guardada; si ya ordenó sin guardarla, la de fábrica de entonces; si nunca ordenó, ninguna")
revisa(R.avisoOrdenado(.anioMes).contains("la carpeta «Alma · Por año y mes»") && R.avisoOrdenado(.anioMes).contains(R.albumParaRevisar), "o la de su forma, y Para revisar")

// Leer rápido (Juan, 15-dic-2026): pesar de verdad solo lo que se puede sugerir; Vision de lo más nuevo a lo más viejo
revisa(R.pesoEstimado(esVideo: false, ancho: 4032, alto: 3024, duracion: 0) == 3_048_192, "una foto de 12 MP pesa ~3 MB por cálculo")
revisa(R.pesoEstimado(esVideo: true, ancho: 1920, alto: 1080, duracion: 10) == 11_404_800, "un video 1080p de 10 s ~11 MB")
revisa(R.pesoEstimado(esVideo: false, ancho: 0, alto: 0, duracion: 0) > 0, "nunca 0")
let c1 = foto("c1", dia(2026, 5, 1)), c2 = foto("c2", dia(2026, 5, 1, 1)), c3 = foto("c3", dia(2026, 5, 1, 9))
let c4 = foto("c4", dia(2026, 5, 1, 0.5), an: 1080, al: 1920)
revisa(R.candidatosDuplicado([c1, c2, c3, c4]) == ["c1", "c2"], "candidatas a repetidas: misma forma y a 2 s, sin mirar el peso")
var e1 = foto("e1", dia(2026, 5, 1), 3_000_000); e1.pesoExacto = false
var e2 = foto("e2", dia(2026, 5, 1, 1), 3_000_000); e2.pesoExacto = false
revisa(R.duplicados([e1, e2]).isEmpty, "con peso por cálculo nunca se llaman repetidas")
var e3 = foto("e3", dia(2026, 5, 1, 30)); e3.pesoExacto = false
var ev = foto("ev", dia(2026, 10, 1)); ev.esCaptura = true; ev.pesoExacto = false
var ef = foto("ef", dia(2026, 5, 1, 1.5)); ef.esFavorita = true; ef.pesoExacto = false
var er1 = foto("er1", dia(2026, 6, 1)); er1.rafaga = "E"; er1.pesoExacto = false
var er2 = foto("er2", dia(2026, 6, 1, 0.1)); er2.rafaga = "E"; er2.elegidaRafaga = true; er2.pesoExacto = false
revisa(R.porPesar([e1, e2, e3, ev, ef, er1, er2], hoy: hoy) == ["e1", "e2", "ev", "er1"],
       "se pesan de verdad las candidatas, la captura vieja y la ráfaga que sobra; no la favorita, ni la sola, ni la elegida")
revisa(R.porPesar([c1, c2], hoy: hoy).isEmpty, "lo que ya tiene su peso de verdad no se vuelve a pesar")
let vieja = foto("vj", dia(2019, 1, 1)), nueva = foto("nv", dia(2026, 12, 1)), sinF = foto("sinf", nil)
var yaVista = foto("yv", dia(2026, 11, 1)); yaVista.tipoGuardado = .casa
revisa(R.ordenMirar([vieja, sinF, cap, vid, sel, yaVista, nueva]) == ["nv", "vj", "sinf"],
       "Vision mira de la más nueva a la más vieja, y no capturas, videos, selfies ni lo ya visto")
revisa(R.tareasMirar(nucleos: 6) == 4 && R.tareasMirar(nucleos: 2) == 1 && R.tareasMirar(nucleos: 1) == 1 && R.tareasMirar(nucleos: 3) == 2,
       "Vision mira varias a la vez según los núcleos (entre 1 y 4)")

// Entrada
revisa(R.esPantalla(URL(string: "alma://ordenar")!), "alma://ordenar abre la pantalla")
revisa(!R.esPantalla(URL(string: "alma://camara")!) && !R.esPantalla(URL(string: "https://ordenar.com")!), "otros enlaces no")

// Buscar con palabras (T4 de «Ordenar por categorías»): lo leído de capturas y documentos, en el índice y solo en el teléfono
revisa(R.palabrasLeidas(["Recibo de LUZ", "Energía Eléctrica · Total Q 345.00", "recibo", "Cuenta 1234567890", "NIT 12345-6"])
       == ["recibo", "luz", "energia", "electrica", "total", "cuenta", "nit"],
       "lo leído queda sin acentos ni mayúsculas, sin repetir, sin palabras de 1 o 2 letras y sin números largos (ni cuentas)")
revisa(R.palabrasLeidas([String](repeating: "", count: 1) + (1...60).map { "palabra\($0)" }).count == R.maxPalabras && R.maxPalabras == 40,
       "como mucho 40 palabras por foto")
var capT = foto("ct", dia(2026, 12, 1)); capT.esCaptura = true
var docT = foto("dt", dia(2026, 11, 1)); docT.tipoGuardado = .documentos
var docLeido = docT; docLeido.id = "dl"; docLeido.palabras = ["recibo"]
var playaT = foto("pt", dia(2026, 10, 1)); playaT.tipoGuardado = .paisajes
var vidT = foto("vt", dia(2026, 10, 1)); vidT.esVideo = true; vidT.esCaptura = true
revisa(R.leerTexto(capT) && R.leerTexto(docT) && !R.leerTexto(playaT) && !R.leerTexto(vidT), "se lee el texto solo de capturas y documentos (nunca de videos ni paisajes)")
revisa(R.leerTexto(esCaptura: false, tipo: .documentos) && !R.leerTexto(esCaptura: false, tipo: .comida), "en la misma pasada: documento sí, comida no")
revisa(R.porLeer([capT, docT, docLeido, playaT, vidT]) == ["ct", "dt"], "por leer: lo que aún no se leyó (lo ya leído no se repite)")
revisa(R.porMirar([capT, docT, playaT], forma: .categorias, hoy: hoy) == ["ct", "dt"], "Por categorías, Vision también mira las capturas y documentos sin leer")
revisa(R.porMirar([capT, docT, playaT], forma: .anio, hoy: hoy) == [], "con otra forma no se leen de más")
let vT = R.vista(etiquetas: [et("document", 0.9)], caras: 0, palabras: (1...50).map { "p\($0)x" })
revisa(vT.palabras?.count == 40, "el índice guarda como mucho 40 palabras")
let jsonT = try! JSONEncoder().encode(vT)
revisa(String(data: jsonT, encoding: .utf8)!.contains("\"w\"") && (try? JSONDecoder().decode(R.Vista.self, from: jsonT)) == vT, "las palabras van con clave corta y vuelven igual")
let viejoT = try? JSONDecoder().decode(R.Vista.self, from: "{\"t\":\"documentos\",\"e\":[]}".data(using: .utf8)!)
revisa(viejoT != nil && viejoT?.palabras == nil, "el índice de antes (sin palabras) se sigue leyendo y queda por leer")
var aplT = foto("ap", dia(2026, 1, 1)); R.aplicar(vT, a: &aplT)
revisa(aplT.palabras?.count == 40, "las palabras del índice se ponen en la foto")

// Una sola vez, la forma vieja pasa a Por categorías (Juan, 18-dic-2026); después se respeta lo que elija
revisa(R.formaAlAbrir("anioYTipo", yaPaso: false) == .categorias && R.formaAlAbrir(nil, yaPaso: false) == .categorias, "al abrir por primera vez: Por categorías")
revisa(R.formaAlAbrir("anio", yaPaso: true) == .anio && R.formaAlAbrir(nil, yaPaso: true) == .categorias, "después, la que eligió")

revisa(R.avisoQuitados(albumes: 12, carpetas: 3) == "Listo: quité 12 álbumes y 3 carpetas de Alma en Fotos. Tus fotos siguen todas en tu fototeca.", "quitar los álbumes de Alma dice que las fotos siguen")
revisa(R.avisoQuitados(albumes: 1, carpetas: 0).hasPrefix("Listo: quité 1 álbum de Alma"), "un solo álbum, sin carpetas")

// Archivos con el mismo sistema que eligió el usuario (Juan, 18-dic-2026: «igual con los archivos»).
revisa(R.carpeta(arch("notas.pdf"), forma: .categorias) == "Documentos" && R.carpeta(arch("notas.pdf"), forma: .tipo) == "Documentos",
       "por categorías o por tipo: la categoría")
revisa(R.carpeta(arch("notas.pdf"), forma: .anio) == "2026" && R.carpeta(arch("notas.pdf"), forma: .anioMes) == "2026/02 · Febrero"
       && R.carpeta(arch("notas.pdf"), forma: .tipoEnAnio) == "2026/Documentos", "por año, por año y mes y por tipo en cada año")
revisa(R.carpeta(arch("notas.pdf", nil), forma: .anioMes) == "Sin fecha", "sin fecha: «Sin fecha»")
revisa(R.esRutaDeAlma("Documentos") && R.esRutaDeAlma("2026/02 · Febrero") && R.esRutaDeAlma("2026/Documentos") && R.esRutaDeAlma(""),
       "las carpetas que arma Alma se reconocen")
revisa(!R.esRutaDeAlma("Viaje a Lisboa") && !R.esRutaDeAlma("Documentos/Proyecto X") && !R.esRutaDeAlma(R.paraRevisar),
       "las de la persona (y Para revisar) no")
let yaOrd = [arch("Documentos/2026-02-03 · listo.pdf"), arch("Fotos/2026-02-03 · playa.jpg"), arch("suelto.pdf")]
let porAnio = R.plan(yaOrd, hoy: hoy, forma: .anio)
revisa(porAnio.first { $0.desde == "Documentos/2026-02-03 · listo.pdf" }?.hasta == "2026/2026-02-03 · listo.pdf",
       "al cambiar a Por año, lo que ya estaba ordenado pasa a su año con el mismo nombre")
revisa(porAnio.first { $0.desde == "suelto.pdf" }?.hasta == "2026/2026-02-03 · suelto.pdf", "lo suelto también, con su nombre claro")
revisa(R.plan(yaOrd, hoy: hoy, forma: .categorias).allSatisfy { $0.desde == "suelto.pdf" }, "con el mismo sistema, lo ya ordenado no se mueve (idempotente)")
let deVuelta = R.plan(porAnio.map { arch($0.hasta) }, hoy: hoy, forma: .categorias)
revisa(Set(deVuelta.map { $0.hasta }) == ["Documentos/2026-02-03 · listo.pdf", "Fotos/2026-02-03 · playa.jpg", "Documentos/2026-02-03 · suelto.pdf"],
       "y si vuelve a Por categorías, todo regresa a su categoría sin otra fecha en el nombre")

if fallos > 0 { print("\(fallos) fallo(s)"); exit(1) }
print("Todo bien.")
