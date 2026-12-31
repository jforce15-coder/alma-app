import CoreGraphics
import CoreText
import Foundation

// La letra de los rótulos, dibujada como la dibuja el iPhone (CoreText): la A sale sin su puente (Λ) solo en los rótulos en
// mayúsculas, también con las letras separadas (.tracking), y el texto sigue siendo «A» (el dibujo cambia, la letra no: así
// VoiceOver, copiar y buscar leen «ALMA»).
var fallos = 0
func revisa(_ ok: Bool, _ que: String) { print((ok ? "✓ " : "✗ ") + que); if !ok { fallos += 1 } }

for peso in ["Regular", "Medium"] {
    let ruta = URL(fileURLWithPath: "Alma/Recursos/Fuentes/AlmaRotulos-\(peso).ttf")
    guard let datos = CGDataProvider(url: ruta as CFURL), let cg = CGFont(datos) else { revisa(false, "abre \(ruta.path)"); continue }
    let letra = CTFontCreateWithGraphicsFont(cg, 40, nil, nil)

    func dibujo(_ s: String, separadas: Double) -> [CGGlyph] {
        let a = NSAttributedString(string: s, attributes: [NSAttributedString.Key(kCTFontAttributeName as String): letra,
                                                           NSAttributedString.Key(kCTTrackingAttributeName as String): separadas])
        let linea = CTLineCreateWithAttributedString(a)
        return (CTLineGetGlyphRuns(linea) as! [CTRun]).flatMap { r -> [CGGlyph] in
            var g = [CGGlyph](repeating: 0, count: CTRunGetGlyphCount(r))
            CTRunGetGlyphs(r, CFRange(location: 0, length: 0), &g)
            return g
        }
    }
    func normal(_ c: Character) -> CGGlyph {
        var u = Array(String(c).utf16), g = [CGGlyph](repeating: 0, count: u.count)
        CTFontGetGlyphsForCharacters(letra, &u, &g, u.count)
        return g[0]
    }
    for separadas in [0, 3.5] {
        let cuando = "\(peso), separadas \(separadas)"
        for (s, i) in [("ALMA", 0), ("ALMA", 3), ("HEALTH", 2), ("CAPÍTULO", 1), ("MI ALMA", 3)] {
            let d = dibujo(s, separadas: separadas)
            revisa(d.count == s.count && d[i] != normal("A") && d[i] != 0, "«\(s)»: la A \(i + 1) va sin su puente (\(cuando))")
        }
        for s in ["Alma", "Agregar un wearable", "Abriendo tu 3D"] {
            revisa(dibujo(s, separadas: separadas).first == normal("A"), "«\(s)» lleva su A (\(cuando))")
        }
        // Un rótulo entero lleva la Λ en todas sus A; una sigla junto a minúsculas («Spacio AM») lleva la A de siempre.
        for s in ["TOCA A ALMA", "SPACIO AM · AJUSTES", "CAPÍTULO · PARA LOS NIÑOS"] {
            revisa(!dibujo(s, separadas: separadas).contains(normal("A")), "«\(s)»: ninguna A lleva puente (\(cuando))")
        }
        for s in ["Spacio AM", "La IA de Alma", "IA para todos", "Factura SAT"] {
            let deben = s.filter { $0 == "A" }.count, hay = dibujo(s, separadas: separadas).filter { $0 == normal("A") }.count
            revisa(hay == deben, "«\(s)» lleva su A en la sigla (\(cuando))")
        }
    }
}
print(fallos == 0 ? "OK: la A del logo solo en los rótulos" : "FALLAN \(fallos)")
exit(fallos == 0 ? 0 : 1)
