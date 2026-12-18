import Foundation
#if canImport(UIKit)
import SwiftUI
import UIKit
#endif

/// El estilo del mapa de navegación (Juan, 7-dic-2026, a partir de un video de referencia; banco aprobado «Calle clay»):
/// la ciudad de un solo color, negro mate con un brillo suave, como plastilina. Suelo, calles, aceras, ciclovías,
/// edificios, carros grises, camiones, personas y postes son el mismo color (la base); la calle va un pelo más honda, las
/// líneas apenas más claras y el vidrio de tu carro toma el color de la ciudad. Tu medio sigue blanco con el coral de Alma,
/// tu ruta sigue azul y los semáforos verde, ámbar y rojo.
///
/// Es la ÚNICA fuente de colores y brillo de la Guía 3D, el minimapa, el mapa de Google, el de Apple y las piezas que van
/// encima (Guia*.swift, Mapa*.swift). Una revisión de testflight.yml («Probar estilo del mapa») falla si esos archivos traen
/// un color suelto: así ninguna pantalla de mapa puede volver a otros colores. Para cambiar el tono o el brillo, cambia
/// `tema` o `brillo` aquí (los otros temas del banco están abajo).
///
/// Versión E (Juan, 14-dic-2026, galería «¿Cuál es el bueno?») y la fase del día (Decisión 113 del Hub): la ciudad sigue
/// siendo clay de un solo color con brillo suave; lo que cambia con la Fase del día (FaseDiaReglas, igual que la Barra de
/// arriba del inicio) es el cielo, la niebla del horizonte, un tinte leve de la ciudad y la luz. De noche, todo oscuro.
/// Los tokens de la ciudad son `static var`: salen del tema de la fase vigente (`refrescar`).
struct ColorMapa: Equatable {
    let r: Double, g: Double, b: Double

    init(r: Double, g: Double, b: Double) { self.r = r; self.g = g; self.b = b }
    init(_ h: UInt32) {
        r = Double((h >> 16) & 0xFF) / 255; g = Double((h >> 8) & 0xFF) / 255; b = Double(h & 0xFF) / 255
    }

    static let negro = ColorMapa(0x000000)
    static let blanco = ColorMapa(0xFFFFFF)

    /// De este color hacia `o`, una fracción `t` (0 = este, 1 = o). Igual que mezcla() del banco.
    func mezcla(_ o: ColorMapa, _ t: Double) -> ColorMapa {
        ColorMapa(r: r + (o.r - r) * t, g: g + (o.g - g) * t, b: b + (o.b - b) * t)
    }

    /// El color en 0xRRGGBB (redondeado).
    var hex: UInt32 {
        func c(_ v: Double) -> UInt32 { UInt32(max(0, min(255, (v * 255).rounded()))) }
        return c(r) << 16 | c(g) << 8 | c(b)
    }

    /// «#rrggbb», para el estilo JSON del mapa de Google.
    var css: String { "#" + String(format: "%06x", hex) }

    /// La luminancia relativa (WCAG).
    var luminancia: Double {
        func l(_ c: Double) -> Double { c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
        return 0.2126 * l(r) + 0.7152 * l(g) + 0.0722 * l(b)
    }

    /// El contraste entre dos colores (WCAG, de 1 a 21).
    static func contraste(_ a: ColorMapa, _ b: ColorMapa) -> Double {
        let x = a.luminancia, y = b.luminancia
        return (max(x, y) + 0.05) / (min(x, y) + 0.05)
    }
}

enum EstiloMapa {
    /// Un tono del banco: la base de la ciudad, el fondo (cielo y niebla) y cuánto se aclaran las líneas.
    /// cielo y pct: las paradas del degradado del cielo de arriba abajo (la última es el horizonte = fondo); luz: cuánto
    /// alumbra la escena (1 de día).
    struct Tema: Equatable {
        let nombre: String; let base: UInt32; let fondo: UInt32; let linea: Double
        var cielo: [UInt32] = []; var pct: [Double] = []; var luz: Double = 1
    }
    /// Cuánto brilla: el reflejo (spec) y la luz de la orilla (rim).
    struct Brillo: Equatable { let nombre: String; let spec: Double; let rim: Double }

    // MARK: - Los temas y brillos del banco (Juan eligió negro y suave)

    static let negro = Tema(nombre: "negro", base: 0x2E2D2C, fondo: 0xF2F1EF, linea: 0.16)
    static let grafito = Tema(nombre: "grafito", base: 0x6B6764, fondo: 0xF3F2F0, linea: 0.22)
    static let arena = Tema(nombre: "arena", base: 0xD6CCC2, fondo: 0xF7F4F0, linea: 0.45)
    static let mate = Brillo(nombre: "mate", spec: 0.05, rim: 0.05)
    static let suave = Brillo(nombre: "suave", spec: 0.16, rim: 0.12)
    static let satinado = Brillo(nombre: "satinado", spec: 0.32, rim: 0.2)

    // MARK: - Los temas por fase del día (los cielos son CIELO de js/alma-fondo.js del Hub; la base, el clay de la versión E)

    static let p5: [Double] = [0, 0.3, 0.56, 0.8, 1]
    static let dia = Tema(nombre: "dia", base: 0x2E2D2C, fondo: 0xF2F1EF, linea: 0.16,
                          cielo: [0xC9D6F0, 0xDCE3F4, 0xECE8F2, 0xF6EEEA, 0xF2F1EF], pct: p5, luz: 1.0)
    static let amanecer = Tema(nombre: "amanecer", base: 0x302E33, fondo: 0xF8D5C0, linea: 0.16,
                               cielo: [0x6F8ED6, 0x9CABE2, 0xC7B5DE, 0xEEC2CB, 0xF8D5C0], pct: p5, luz: 0.92)
    static let atardecer = Tema(nombre: "atardecer", base: 0x312B31, fondo: 0xF8AD89, linea: 0.16,
                                cielo: [0x2C3D9E, 0x5659B5, 0xAE7EBD, 0xEC9CB0, 0xF8AD89], pct: p5, luz: 0.85)
    static let anochecer = Tema(nombre: "anochecer", base: 0x2A2B33, fondo: 0xE9DFB8, linea: 0.15,
                                cielo: [0x5C6A87, 0x6B7794, 0x828BA8, 0x9CA0BC, 0xAEAEC4, 0xC0BCCB, 0xD0C8D0, 0xDED2CF, 0xD9CAB1, 0xE9DFB8],
                                pct: [0, 0.15, 0.30, 0.45, 0.55, 0.65, 0.72, 0.80, 0.90, 1], luz: 0.72)
    static let noche = Tema(nombre: "noche", base: 0x1E2029, fondo: 0x2F3550, linea: 0.13,
                            cielo: [0x0E1430, 0x111834, 0x151D3B, 0x1E2744, 0x2F3550], pct: p5, luz: 0.5)

    static func tema(_ f: FaseDia) -> Tema {
        switch f {
        case .amanecer: return amanecer
        case .dia: return dia
        case .atardecer: return atardecer
        case .anochecer: return anochecer
        case .noche: return noche
        }
    }

    // MARK: - La fase vigente (protegida: la lee el hilo del render y la cambia el principal)

    private static let candado = NSLock()
    private static var _fase: FaseDia = .dia
    private static var _lat: Double?, _lon: Double?
    static var fase: FaseDia { candado.lock(); defer { candado.unlock() }; return _fase }
    static var tema: Tema { tema(fase) }

    /// Calcula la fase de ese momento (con el sol del lugar si llega la ubicación; si no, la última conocida) y la guarda.
    /// Devuelve true si cambió.
    @discardableResult
    static func refrescar(_ ahora: Date = Date(), lat: Double? = nil, lon: Double? = nil) -> Bool {
        candado.lock(); defer { candado.unlock() }
        if let la = lat, let lo = lon { _lat = la; _lon = lo }
        let nueva = FaseDiaReglas.fase(ahora, lat: _lat, lon: _lon)
        let cambio = nueva != _fase
        _fase = nueva
        return cambio
    }

    /// Fija la fase sin calcularla (para las pruebas).
    static func fijar(_ f: FaseDia) { candado.lock(); _fase = f; candado.unlock() }

    /// La paleta de una fase, sin tocar el estado (para probar cada fase).
    static func paleta(_ f: FaseDia) -> (base: ColorMapa, calle: ColorMapa, fondo: ColorMapa) {
        let t = tema(f), b = ColorMapa(t.base)
        return (b, b.mezcla(.negro, 0.05), ColorMapa(t.fondo))
    }

    /// Las paradas del cielo de la fase vigente (color, posición de 0 arriba a 1 en el horizonte).
    static var cielo: [(ColorMapa, Double)] { let t = tema; return zip(t.cielo.map { ColorMapa($0) }, t.pct).map { ($0, $1) } }
    /// Cuánto alumbra la escena en la fase vigente.
    static var luzEscena: Double { tema.luz }

    static let brillo = suave
    /// Qué tan concentrado es el reflejo (el exponente del banco).
    static let dureza = 22.0

    // MARK: - La ciudad (un solo color)

    static var base: ColorMapa { ColorMapa(tema.base) }
    static var fondo: ColorMapa { ColorMapa(tema.fondo) }
    static var suelo: ColorMapa { base }
    static var acera: ColorMapa { base }
    static var ciclo: ColorMapa { base }
    static var edificio: ColorMapa { base }
    static var gris: ColorMapa { base }
    static var camion: ColorMapa { base }
    static var persona: ColorMapa { base }
    static var poste: ColorMapa { base }
    /// La calle, un pelo más honda que la acera.
    static var calle: ColorMapa { base.mezcla(.negro, 0.05) }
    /// Las líneas, del mismo tono, apenas más claras.
    static var linea: ColorMapa { base.mezcla(.blanco, tema.linea) }
    /// El vidrio de tu carro toma el color de la ciudad.
    static var vidrio: ColorMapa { base.mezcla(ColorMapa(0xC3C6D0), 0.35) }
    /// Las sombras de contacto (negras y más marcadas sobre la ciudad oscura, como en el banco).
    static let sombra = ColorMapa.negro
    static let sombraCentro = 0.8
    static let sombraMedio = 0.42
    /// La luz de la escena (blanca: el color lo pone la ciudad).
    static let luz = ColorMapa.blanco

    // MARK: - Lo tuyo y las señales (no cambian)

    static let blanco = ColorMapa(0xF8F6F3)
    static let coral = ColorMapa(0xE07A5F)
    static let lavanda = ColorMapa(0x9E99D9)
    /// Las ruedas y el manubrio de tu bici.
    static let metal = ColorMapa(0x6F6966)
    static let azul = ColorMapa(0x3D6FE0)
    /// El borde de la ruta en los mapas 2D (blanco, para que el azul se lea sobre la ciudad oscura).
    static let halo = ColorMapa.blanco
    static let haloAlfa = 0.9
    static let verde = ColorMapa(0x5CC28A)
    static let ambar = ColorMapa(0xF2B84B)
    static let rojo = ColorMapa(0xE3675B)
    /// La meta en los mapas 2D: el coral de Alma (la tinta oscura no se vería sobre la ciudad negra).
    static let meta = coral

    // MARK: - El brillo en la 3D (SceneKit)

    /// El color del reflejo (gris del tamaño de spec), para SCNMaterial.specular.
    static var especular: ColorMapa { ColorMapa(r: brillo.spec, g: brillo.spec, b: brillo.spec) }

    /// La luz de la orilla del banco (rim): pow(1 − |N·V|, 3) × rim, sumada al final. Shader modifier de fragmento (Metal).
    static var rimShader: String {
        """
        #pragma body
        float3 nRim = normalize(_surface.normal);
        float3 vRim = normalize(_surface.view);
        float kRim = pow(1.0 - saturate(abs(dot(nRim, vRim))), 3.0) * \(String(format: "%.3f", brillo.rim));
        _output.color.rgb += float3(kRim);
        """
    }

    // MARK: - Los mapas 2D (los mismos tokens)

    static var tierra: ColorMapa { base }
    static var manzana: ColorMapa { base.mezcla(.blanco, tema.linea * 0.5) }
    static var via: ColorMapa { linea }
    static var viaPrincipal: ColorMapa { base.mezcla(.blanco, tema.linea * 1.6) }
    static var viaBorde: ColorMapa { calle }
    static var agua: ColorMapa { vidrio }
    static var texto: ColorMapa { base.mezcla(.blanco, 0.55) }
    static var textoBorde: ColorMapa { base }
    /// El minimapa de la 3D.
    static var miniFondo: ColorMapa { tierra }
    static var miniCalle: ColorMapa { via }

    /// Una ciudad oscura: el mapa de Apple (sin estilo propio) va en su modo oscuro, lo más cercano sin costo.
    static var oscuro: Bool { base.luminancia < 0.18 }

    /// El estilo del mapa de Google: monocromo, del color de la ciudad (los íconos sin color).
    static var estiloGoogle: String {
        func r(_ tipo: String?, _ el: String, _ c: ColorMapa) -> String {
            (tipo.map { "{\"featureType\":\"\($0)\"," } ?? "{") + "\"elementType\":\"\(el)\",\"stylers\":[{\"color\":\"\(c.css)\"}]}"
        }
        let reglas = [
            r(nil, "geometry", tierra),
            r(nil, "labels.text.stroke", textoBorde),
            r(nil, "labels.text.fill", texto),
            "{\"elementType\":\"labels.icon\",\"stylers\":[{\"saturation\":-100},{\"lightness\":-35}]}",
            r("landscape.man_made", "geometry", manzana),
            r("poi", "geometry", tierra),
            r("poi.park", "geometry", manzana),
            r("road", "geometry", via),
            r("road", "geometry.stroke", viaBorde),
            r("road", "labels.text.fill", texto),
            r("road.highway", "geometry", viaPrincipal),
            r("road.arterial", "geometry", viaPrincipal),
            r("transit", "geometry", manzana),
            r("water", "geometry", agua),
        ]
        return "[" + reglas.joined(separator: ",\n ") + "]"
    }

    // MARK: - Las piezas encima del mapa (tarjetas, tinta; no cambian)

    enum Panel {
        static let fondo = ColorMapa(0xF4F2EF)
        static let fondo2 = ColorMapa(0xECE9E5)
        static let tarjeta = ColorMapa.blanco
        static let tinta = ColorMapa(0x3E3A37)
        static let tinta2 = ColorMapa(0x6F6862)
        static let tinta3 = ColorMapa(0x9C928A)
        static let linea = ColorMapa(0xE3DED8)
        static let gris = ColorMapa(0xB4ADA6)
        static let sombra = ColorMapa(0x3C2D23)
        /// El aro rojo del límite de velocidad.
        static let limite = ColorMapa(0xD9534F)
    }
}

#if canImport(UIKit)
extension ColorMapa {
    func conAlfa(_ a: Double) -> UIColor { UIColor(red: CGFloat(r), green: CGFloat(g), blue: CGFloat(b), alpha: CGFloat(a)) }
    var ui: UIColor { conAlfa(1) }
    var color: Color { Color(red: r, green: g, blue: b) }
}
#endif
