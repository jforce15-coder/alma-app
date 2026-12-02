// Pruebas del karaoke de la llamada (Alma/KaraokeReglas.swift). Corren solas, sin iOS, desde la raíz del repo:
//   swiftc Alma/KaraokeReglas.swift Pruebas/Karaoke/main.swift -o /tmp/karaoke && /tmp/karaoke
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
typealias K = KaraokeReglas

/// Letras de mentira: cada letra dura 60 ms y el espacio 40 ms, empezando en `desde` ms.
func letras(_ s: String, desde: Int = 0) -> [K.Letra] {
    var t = desde, out: [K.Letra] = []
    for ch in s { let d = ch == " " ? 40 : 60; out.append(K.Letra(c: String(ch), inicio: t, dura: d)); t += d }
    return out
}

do {
    let ps = K.palabras(K.enReloj(letras("Hola Juan."), base: 100))
    revisa(ps.map { $0.texto } == ["Hola", "Juan."], "las palabras salen de las letras")
    revisa(abs(ps[0].ini - 100) < 0.001 && abs(ps[1].ini - 100.28) < 0.001, "cada palabra tiene su momento en el reloj (base + su tiempo)")
    revisa(K.vista(ps, ahora: 99.9) == nil, "antes de que suene la primera palabra no se ve nada (nada prematuro)")
    let v = K.vista(ps, ahora: 100.1)
    revisa(v == K.Vista(antes: "", dicho: "", ahora: "Hola", falta: " Juan."), "la palabra que suena va aparte (coral) y lo que falta después")
    let v2 = K.vista(ps, ahora: 100.35)
    revisa(v2 == K.Vista(antes: "", dicho: "Hola ", ahora: "Juan.", falta: ""), "lo dicho queda antes de la palabra de ahora")
    revisa(K.vista(ps, ahora: ps[1].fin + 1.0)?.ahora == "", "pasada la última palabra, ya no hay palabra en coral")
    revisa(K.vista(ps, ahora: ps[1].fin + K.quedaTrasFin + 0.1) == nil, "un momento después de la última palabra, se va")
}

do {
    let f = "Listo, Juan. Mañana entran dos huéspedes en Mónaco a las tres de la tarde. ¿Quieres que le avise a recepción?"
    let ps = K.palabras(K.enReloj(letras(f), base: 0))
    let rs = K.renglones(ps)
    revisa(rs.allSatisfy { r in r.map { ps[$0].texto }.joined(separator: " ").count <= K.letrasPorRenglon }, "ningún renglón pasa de \(K.letrasPorRenglon) letras")
    revisa(rs.first.map { $0.map { ps[$0].texto } } == ["Listo,", "Juan."], "una frase termina su renglón")
    let k = ps.firstIndex { $0.texto == "tres" }!
    let v = K.vista(ps, ahora: ps[k].ini + 0.01)!
    revisa(v.ahora == "tres" && !v.antes.isEmpty && !v.antes.contains("tres"), "en medio: el renglón de antes tenue y el de ahora con «tres» en coral")
    revisa((v.dicho + v.ahora + v.falta).count <= K.letrasPorRenglon, "el renglón de ahora cabe")
}

do {
    let ls = letras("Hola /pausa Juan", desde: 0)
    let corte = 240..<680   // « /pausa » (de 240 a 680 ms)
    let ps = K.palabras(K.enReloj(ls, base: 10, quitar: [corte]))
    revisa(ps.map { $0.texto } == ["Hola", "Juan"], "lo que el filtro de la voz recortó no se ve")
    revisa(abs(ps[1].ini - (10 + Double(680 - corte.count) / 1000)) < 0.001, "lo de después del recorte se corre lo que se quitó")
    revisa(K.palabras(K.enReloj(letras("[risa] Claro"), base: 0)).map { $0.texto } == ["Claro"], "las etiquetas de la voz («[risa]») no se ven")
    revisa(K.vista([], ahora: 0) == nil, "sin palabras no hay nada")
}

print(fallos == 0 ? "OK: karaoke" : "FALLARON \(fallos)")
exit(fallos == 0 ? 0 : 1)
