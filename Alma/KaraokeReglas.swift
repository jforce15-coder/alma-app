import Foundation

/// El karaoke de la llamada (Juan, 2-dic-2026, eligió B: «dos renglones, la palabra de ahora en coral»). Juan: «a veces el
/// texto aparece muy prematuro a lo que se está diciendo… a veces es muy largo o no cabe en las líneas… como karaoke me
/// gustaría que estuvieran haciendo highlights los textos que se van diciendo».
///  · A tiempo: ElevenLabs manda con cada trozo de audio el tiempo de cada letra (alignment). La app sabe cuándo suena cada
///    trozo (VozNativa.sonar), así cada palabra tiene su momento en el reloj. Nada se ve antes de que Alma lo diga.
///  · Cabe: solo dos renglones de hasta `letrasPorRenglon` letras (el de antes, tenue, y el de ahora); una frase nueva empieza
///    renglón. La respuesta completa queda en el chat.
///  · Karaoke: en el renglón de ahora, lo dicho en blanco, la palabra que suena en coral y lo que falta tenue.
/// Lógica pura (sin iOS): Pruebas/Karaoke. La usan VozNativa (arma las palabras y se las pasa a la página) y LlamadaVista.
/// La página del inicio (js/sa-nav.js del Hub, «karaoke») reparte los renglones con la misma regla.
enum KaraokeReglas {
    /// Una letra del alignment de ElevenLabs: su texto y su tiempo dentro del trozo de audio, en ms.
    struct Letra: Equatable { let c: String; let inicio: Int; let dura: Int }
    /// Una letra ya en el reloj (segundos desde la referencia de Date).
    struct LetraEnReloj: Equatable { let c: String; let a: Double; let b: Double }
    /// Una palabra con el momento en que empieza y termina de sonar.
    struct Palabra: Equatable { var texto: String; var ini: Double; var fin: Double }
    /// Lo que se ve: el renglón de antes (tenue) y el de ahora partido en lo dicho, la palabra que suena y lo que falta.
    struct Vista: Equatable { var antes: String; var dicho: String; var ahora: String; var falta: String }

    /// ~30 letras por renglón: lo que cabe a 22 pt en la caja del teléfono (342 px).
    static let letrasPorRenglon = 30
    /// Lo dicho se queda en pantalla un momento después de la última palabra y luego se va.
    static let quedaTrasFin = 1.6
    /// La palabra se ve en coral mientras suena y un poquito después (entre palabras no parpadea).
    static let colaPalabra = 0.25

    /// Las letras de un trozo en el reloj. `base`: cuándo empieza a sonar el trozo. `quitar`: los tramos en ms que el filtro de
    /// la voz recortó (un comando, una frase repetida): esas letras no se ven y las de después se corren.
    static func enReloj(_ ls: [Letra], base: Double, quitar: [Range<Int>] = []) -> [LetraEnReloj] {
        var out: [LetraEnReloj] = [], salto = false
        for l in ls {
            if quitar.contains(where: { $0.contains(l.inicio) }) { salto = true; continue }
            let corrido = quitar.filter { $0.upperBound <= l.inicio }.reduce(0) { $0 + $1.count }
            let a = base + Double(l.inicio - corrido) / 1000
            if salto, let u = out.last { out.append(LetraEnReloj(c: " ", a: u.b, b: u.b)) }   // lo quitado separa palabras
            salto = false
            out.append(LetraEnReloj(c: l.c, a: a, b: a + Double(max(0, l.dura)) / 1000))
        }
        return out
    }

    /// Las palabras (separadas por espacios), sin etiquetas de la voz como «[risa]».
    static func palabras(_ ls: [LetraEnReloj]) -> [Palabra] {
        var out: [Palabra] = [], cur = "", ini = 0.0, fin = 0.0
        func cerrar() {
            let t = cur.trimmingCharacters(in: .whitespacesAndNewlines); cur = ""
            if t.isEmpty || (t.hasPrefix("[") && t.hasSuffix("]")) { return }
            out.append(Palabra(texto: t, ini: ini, fin: fin))
        }
        for l in ls {
            if l.c.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { cerrar(); continue }
            if cur.isEmpty { ini = l.a }
            cur += l.c; fin = max(fin, l.b)
        }
        cerrar()
        return out
    }

    /// Los renglones (índices de palabras): se llena hasta `max` letras; una frase nueva (después de . ? ! …) empieza
    /// renglón salvo que el renglón lleve muy poco.
    static func renglones(_ ps: [Palabra], max: Int = letrasPorRenglon) -> [[Int]] {
        var out: [[Int]] = [], cur: [Int] = [], largo = 0
        for (i, p) in ps.enumerated() {
            let n = p.texto.count
            if !cur.isEmpty && largo + 1 + n > max { out.append(cur); cur = []; largo = 0 }
            cur.append(i); largo += (largo == 0 ? 0 : 1) + n
            if let u = p.texto.last, ".?!…".contains(u), largo >= 12 { out.append(cur); cur = []; largo = 0 }
        }
        if !cur.isEmpty { out.append(cur) }
        return out
    }

    /// Lo que se ve en el momento `t`, o nil: antes de la primera palabra (nada prematuro) y un momento después de la última.
    static func vista(_ ps: [Palabra], ahora t: Double, max: Int = letrasPorRenglon) -> Vista? {
        guard let ultima = ps.last, t <= ultima.fin + quedaTrasFin, let k = ps.lastIndex(where: { $0.ini <= t }) else { return nil }
        let rs = renglones(ps, max: max)
        guard let li = rs.firstIndex(where: { $0.contains(k) }) else { return nil }
        let txt: ([Int]) -> String = { $0.map { ps[$0].texto }.joined(separator: " ") }
        let r = rs[li], suena = t <= ps[k].fin + colaPalabra
        let dichos = r.filter { $0 < k } + (suena ? [] : [k]), faltan = r.filter { $0 > k }
        let dicho = txt(dichos), falta = txt(faltan)
        return Vista(antes: li > 0 ? txt(rs[li - 1]) : "",
                     dicho: dicho.isEmpty || !suena && falta.isEmpty ? dicho : dicho + " ",
                     ahora: suena ? ps[k].texto : "",
                     falta: falta.isEmpty ? "" : " " + falta)
    }

    // MARK: El karaoke con Alma minimizada
    /// Juan, 4-dic-2026: «cuando Alma está minimizada… el cuadro de subtítulos no se ve en la pantalla, por lo menos en la
    /// versión móvil». Al bajar la pantalla de la llamada (la flecha ↓, o la app la baja para mostrar algo), la llamada sigue
    /// en la roca y el karaoke no se veía. Ahora sale una caja chica junto a la roca, hacia el centro de la pantalla.
    /// Se ve con la llamada abierta y su pantalla abajo; no en el inicio de Spacio AM (ahí la caja la pone la página, sa-nav)
    /// ni con el chat de Alma abierto (ahí ya está todo lo dicho).
    static func minimizadaVisible(llamada: Bool, pantallaArriba: Bool, inicioSpacio: Bool, chat: Bool) -> Bool {
        llamada && !pantallaArriba && !inicioSpacio && !chat
    }
    /// Dónde va la caja chica, en puntos de la ventana: `arriba` = se mide desde el borde de arriba (la roca está en la mitad
    /// de arriba y la caja va debajo de ella); si no, desde el de abajo (la caja va encima de la roca). Nunca toca la roca:
    /// con su centro conocido (la roca de la capa), radio + hueco; con solo su posición de las 8 (la de la página),
    /// el margen fijo que deja libre el botón, la barra y la zona de la hora.
    static let minimizadaHueco = 14.0, minimizadaRadio = 40.0, minimizadaMargen = (arriba: 150.0, abajo: 170.0)
    static func minimizadaLugar(pos: String, centroY: Double?, alto: Double) -> (arriba: Bool, margen: Double) {
        if let y = centroY, alto > 0 {
            return y > alto / 2 ? (false, alto - y + minimizadaRadio + minimizadaHueco) : (true, y + minimizadaRadio + minimizadaHueco)
        }
        switch pos.first {
        case "t": return (true, minimizadaMargen.arriba)
        case "m": return (true, alto / 2 + minimizadaRadio + minimizadaHueco)
        default: return (false, minimizadaMargen.abajo)
        }
    }
}
