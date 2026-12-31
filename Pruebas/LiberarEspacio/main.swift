// Pruebas de Liberar espacio (Alma/LiberarEspacioReglas.swift; Juan, 18-dic-2026: sugerir grupos para eliminar, nunca
// recuerdos ni fotos que la persona tomó). Datos inventados: nada de Juan.
//   swiftc Alma/OrdenarReglas.swift Alma/LiberarEspacioReglas.swift Pruebas/LiberarEspacio/main.swift -o /tmp/liberar && /tmp/liberar
// Las corre el robot en cada PR (testflight.yml, «Probar Liberar espacio»).
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
typealias O = OrdenarReglas
typealias L = LiberarEspacioReglas
O.calendario.timeZone = TimeZone(identifier: "UTC")!
func dia(_ a: Int, _ m: Int, _ d: Int, _ s: Double = 0) -> Date {
    var c = DateComponents(); c.year = a; c.month = m; c.day = d; c.hour = 12
    return O.calendario.date(from: c)!.addingTimeInterval(s)
}
let hoy = dia(2026, 12, 18)
/// Ya mirada por Vision y sin caras; medidas de pantalla (no de cámara), sin ubicación.
func foto(_ id: String, _ f: Date?, _ b: Int64 = 1_000_000, an: Int = 1170, al: Int = 2532) -> O.Foto {
    var x = O.Foto(id: id, fecha: f, bytes: b, ancho: an, alto: al); x.caras = 0; return x
}
func captura(_ id: String, _ f: Date) -> O.Foto { var x = foto(id, f); x.esCaptura = true; return x }
func meme(_ id: String, _ f: Date) -> O.Foto { var x = foto(id, f, 300_000, an: 1080, al: 1080); x.deApp = true; x.palabras = ["cuando", "lunes"]; return x }
/// Tomada con la cámara: medidas de cámara y ubicación.
func camara(_ id: String, _ f: Date, _ b: Int64 = 3_000_000) -> O.Foto { var x = foto(id, f, b, an: 4032, al: 3024); x.conUbicacion = true; return x }
let sin: (O.Foto) -> [String] = { _ in [] }

// 1) Lo que sí se busca: capturas, memes y guardadas, repetidas, borrosas.
let c24 = captura("c24", dia(2024, 3, 1)), c25 = captura("c25", dia(2025, 5, 1)), cNueva = captura("cn", dia(2026, 12, 10))
let m1 = meme("m1", dia(2025, 2, 1))
var borrosa = camara("bo", dia(2025, 7, 1)); borrosa.estetica = -0.6
var nitida = camara("ni", dia(2025, 7, 2)); nitida.estetica = 0.1
let dup1 = camara("du1", dia(2025, 8, 1), 3_000_000), dup2 = camara("du2", dia(2025, 8, 1, 1), 3_010_000)
let todas = [c24, c25, cNueva, m1, borrosa, nitida, dup1, dup2]
let sug = O.sugerencias(todas, hoy: hoy)
let ids = Set(sug.map { $0.id })
revisa(ids.contains("c24") && ids.contains("c25") && !ids.contains("cn"), "capturas de más de 30 días sí; la nueva no")
revisa(sug.first { $0.id == "m1" }?.motivo == .descargaVieja, "un meme guardado de WhatsApp (con texto) se sugiere como guardada")
revisa(sug.first { $0.id == "bo" }?.motivo == .malaCalidad, "una foto de cámara borrosa (nota −0,6, sin caras) se sugiere como mala calidad")
revisa(!ids.contains("ni"), "una foto de cámara normal NUNCA se sugiere (la tomó la persona)")
revisa(sug.filter { $0.motivo == .duplicado }.count == 1, "de dos copias de cámara se sugiere una; la mejor se queda")

// 2) Grupos: Clase › carpeta › año, con conteo, espacio y muestra.
let gs = L.grupos(sug, fotos: todas, carpetas: sin)
revisa(gs.map { $0.titulo } == ["Capturas de pantalla", "Memes y guardadas", "Repetidas", "Borrosas o de mala calidad"], "las clases en su orden")
let gc = gs[0]
revisa(gc.cantidad == 2 && gc.bytes == 2_000_000, "el grupo dice cuántas fotos y cuánto ocupan")
revisa(gc.hijos.map { $0.titulo } == ["2025", "2024"], "adentro, por año: del más nuevo al más viejo")
revisa(gc.hijos[1].ids == ["c24"] && gc.hijos[1].ruta == ["Capturas de pantalla", "2024"], "el año es el nivel más fino, con su ruta")
revisa(L.resumen(gc) == "2 fotos · " + O.texto(bytes: 2_000_000), "«2 fotos · 2 MB»")
revisa(L.pregunta(gc.hijos[1]) == "¿Mover 1 foto de «Capturas de pantalla › 2024» a Eliminado?", "la pregunta dice qué grupo y cuántas")
revisa(L.detallePregunta.contains("Eliminado 30 días") && L.detallePregunta.contains("iOS te va a preguntar otra vez"), "y que quedan 30 días en Eliminado y que iOS pregunta")
var muchas: [O.Foto] = []
for i in 0..<9 { muchas.append(captura("x\(i)", dia(2025, 1, 1 + i))) }
let gMuchas = L.grupos(O.sugerencias(muchas, hoy: hoy), fotos: muchas, carpetas: sin)
revisa(gMuchas[0].muestra.count == L.muestraCantidad && gMuchas[0].cantidad == 9, "la muestra son 4 fotos aunque el grupo tenga 9")

// Con el sistema del usuario: su categoría y subcategoría.
let cats: [String: [String]] = ["m1": ["Familia", "Abuelos"], "c24": ["Bancos"]]
let gsc = L.grupos(sug, fotos: todas) { L.carpetas($0, forma: .categorias, categoriaDe: cats) }
let memes = gsc.first { $0.titulo == "Memes y guardadas" }!
revisa(memes.hijos.first?.titulo == "Familia" && memes.hijos.first?.hijos.first?.titulo == "Abuelos"
       && memes.hijos.first?.hijos.first?.hijos.first?.titulo == "2025", "categoría › subcategoría › año (lo que el usuario eligió)")
let caps = gsc.first { $0.titulo == "Capturas de pantalla" }!
revisa(caps.hijos.contains { $0.titulo == "Bancos" }, "una captura que el usuario puso en Bancos va en su carpeta")
revisa(caps.hijos.contains { $0.titulo == "2025" }, "una captura en «Capturas» no repite el nombre: va directo a su año")
revisa(L.carpetas(c24, forma: .anio).isEmpty && L.carpetas(c24, forma: .tipo) == ["Capturas"], "por año no hay carpeta; por tipo, su tipo")
var g1 = L.grupos(sug, fotos: todas, sin: ["c24"], carpetas: sin)
revisa(g1[0].cantidad == 1 && !g1[0].ids.contains("c24"), "lo que el usuario guardó (corazón) sale del grupo")
g1 = L.grupos(sug, fotos: todas.filter { $0.id != "c25" }, carpetas: sin)
revisa(!g1[0].ids.contains("c25"), "una sugerencia cuya foto ya no está no entra")

// 2b) El mosaico de carpetas (Juan eligió C el 31-dic-2026): mismas fotos, otra forma de verlas.
let celdas = L.celdas(gsc)
revisa(celdas.flatMap { $0.ids }.sorted() == gsc.flatMap { $0.ids }.sorted(), "el mosaico tiene exactamente las mismas fotos que los grupos: ni una más, ni una menos")
revisa(L.total(celdas).bytes == L.total(gsc).bytes, "y suma lo mismo")
revisa(L.celdas(gs).map(L.corto).prefix(3) == ["Capturas › 2025", "Capturas › 2024", "Memes › 2025"], "cada celda es una carpeta: «Capturas › 2025»")
revisa(L.corto(memes.hijos[0]) == "Memes › Familia", "la celda de una carpeta dice la clase y su carpeta")
revisa(L.adentro(memes.hijos[0]).isEmpty, "una carpeta con un solo año adentro abre sus fotos de una vez")
let dosAnios = L.grupos([O.Sugerencia(id: "x0", motivo: .capturaVieja, bytes: 1), O.Sugerencia(id: "c24", motivo: .capturaVieja, bytes: 1)],
                        fotos: muchas + [c24]) { _ in ["Bancos"] }
revisa(L.adentro(L.celdas(dosAnios)[0]).map { $0.titulo } == ["2025", "2024"], "con dos años adentro, se abren para elegir cuál se va")
revisa(L.buscar("Capturas de pantalla › Bancos › 2024", en: dosAnios)?.ids == ["c24"], "un grupo se encuentra por su ruta")
revisa(L.buscar("Capturas de pantalla › Bancos › 2019", en: dosAnios) == nil, "uno que ya se movió no está")
revisa(L.pregunta(L.celdas(dosAnios)[0]) == "¿Mover 2 fotos de «Capturas de pantalla › Bancos» a Eliminado?", "la pregunta de Alma no cambió")

// 3) Una foto protegida NUNCA entra a un grupo de borrado, aunque llegue como sugerencia (segundo candado).
var pCara = captura("pc", dia(2025, 1, 1)); pCara.caras = 2
var pFav = captura("pf", dia(2025, 1, 2)); pFav.esFavorita = true
var pLive = camara("pl", dia(2025, 1, 3)); pLive.esLive = true; pLive.estetica = -0.9
var pAlbum = captura("pa", dia(2025, 1, 4)); pAlbum.enAlbumUsuario = true
var pSinMirar = captura("pn", dia(2025, 1, 5)); pSinMirar.caras = nil
var pBonita = meme("pb", dia(2025, 1, 6)); pBonita.estetica = 0.8
var pPaisaje = meme("pp", dia(2025, 1, 7)); pPaisaje.etiquetas = [O.EtiquetaVision("beach", 0.9)]
let pCamara = camara("pcam", dia(2025, 1, 8))
var pBorrosaConCara = camara("pbc", dia(2025, 1, 9)); pBorrosaConCara.estetica = -0.8; pBorrosaConCara.caras = 1
let protegidas = [pCara, pFav, pLive, pAlbum, pSinMirar, pBonita, pPaisaje, pCamara, pBorrosaConCara]
revisa(O.sugerencias(protegidas, hoy: hoy).isEmpty, "ninguna protegida sale en sugerencias")
// Sugerencias armadas a mano, como si algo se hubiera colado (las pruebas sí pueden; en Alma/ hay una sola puerta).
let coladas = protegidas.map { O.Sugerencia(id: $0.id, motivo: .capturaVieja, bytes: $0.bytes) }
    + [O.Sugerencia(id: "pcam", motivo: .descargaVieja, bytes: 1), O.Sugerencia(id: "pl", motivo: .malaCalidad, bytes: 1)]
revisa(L.grupos(coladas, fotos: protegidas, carpetas: sin).isEmpty, "una foto protegida nunca entra a un grupo de borrado")
let grupoFalso = L.Grupo(ruta: ["Capturas de pantalla"], ids: protegidas.map { $0.id } + ["c24"], bytes: 0)
revisa(L.aBorrar(grupoFalso, sugerencias: coladas + sug, fotos: protegidas + todas) == ["c24"],
       "al confirmar, solo se mueve lo no protegido, aunque el grupo traiga protegidas")
revisa(L.aBorrar(grupoFalso, sugerencias: sug, fotos: todas, sin: ["c24"]).isEmpty, "ni lo que el usuario guardó")
for f in protegidas where f.id != "pcam" { revisa(O.Motivo.allCases.allSatisfy { O.protegida(f, $0) }, "protegida por cualquier motivo: \(f.id)") }
revisa(O.Motivo.allCases.filter { !O.protegida(pCamara, $0) } == [.duplicado, .rafaga], "una foto de cámara nítida solo podría salir como copia que sobra")
revisa(!O.protegida(dup2, .duplicado) && O.protegida(dup2, .capturaVieja), "una copia de cámara solo puede salir como repetida (la mejor se queda)")
revisa(O.tomadaPorLaPersona(pCamara) && !O.tomadaPorLaPersona(c24) && !O.tomadaPorLaPersona(m1), "tomada por la persona: la de cámara, no la captura ni el meme")
revisa(!O.bajaCalidad(nitida) && O.bajaCalidad(borrosa) && !O.bajaCalidad(pBorrosaConCara), "mala calidad: nota baja y sin caras")

// 4) Álbumes de apps.
revisa(L.esAlbumDeApp("WhatsApp") && L.esAlbumDeApp("WhatsApp Images") && L.esAlbumDeApp("Descargas") && L.esAlbumDeApp("Instagram"),
       "WhatsApp, Descargas e Instagram son álbumes de apps")
revisa(!L.esAlbumDeApp("Viaje a Lisboa") && !L.esAlbumDeApp("Lineas de casa") && !L.esAlbumDeApp("Familia"), "los álbumes de la persona no")

print(fallos == 0 ? "Todo bien." : "Fallaron \(fallos).")
exit(fallos == 0 ? 0 : 1)
