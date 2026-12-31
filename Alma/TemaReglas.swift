import Foundation

/// El tema insignia del Hub en la app nativa (ds/tokens/colors.css y ds/tokens/typography.css de Hub-Spacioam): los
/// colores por lo que hacen, la escala de letra y la tinta legible sobre cualquier fondo. Lógica pura, sin iOS: la usan la
/// app y la extensión de la isla (IslaAlma) por Tema.swift, y se prueba sola (Pruebas/Tema, paso «Probar Tema»).
///
/// Por qué existe (Juan, 15-dic-2026): los avisos de Los 4 se veían negros con letra negra. La letra tenía un color fijo
/// (la tinta, el blanco o el negro) y el fondo cambiaba (el vidrio sigue al modo oscuro del iPhone, el acento cambia con
/// el agente). Desde aquí, una letra sobre un fondo que cambia sale siempre de tintaSobre(fondo), nunca de un color fijo;
/// lo revisa .github/revisar-local.py --avisos (también en el paso «Probar Tema»).
enum TemaReglas {

    // MARK: - Colores (los del Hub, con el nombre de lo que hacen)

    /// --color-ink: la letra sobre claro (Color.almaTinta).
    static let tinta: UInt32 = 0x3E3F3F
    /// --color-graphite: la letra secundaria sobre claro (5,2:1 sobre alabastro).
    static let tintaSuave: UInt32 = 0x6F6867
    /// --color-beige: el fondo de Alma (Color.almaFondo).
    static let fondo: UInt32 = 0xF5F3F0
    /// --color-alabaster.
    static let alabastro: UInt32 = 0xFAFAFA
    static let blanco: UInt32 = 0xFFFFFF
    static let negro: UInt32 = 0x000000
    /// --color-peach (Color.almaCoral): acento gráfico. Sobre claro nunca es letra ni relleno con letra (2,56:1).
    static let coral: UInt32 = 0xE9826A
    /// --color-attention-text: el mismo coral cuando lleva letra o es letra pequeña (4,93:1 sobre alabastro).
    static let coralLetra: UInt32 = 0xB54D36
    /// --color-warm-grey: divisores y bordes, nunca letra (Color.almaBorde).
    static let borde: UInt32 = 0xD8D4CE
    /// La letra suave sobre oscuro: el blanco al 62 % sobre negro de la isla (Isla.tenue).
    static let tintaSuaveOscura: UInt32 = 0x9E9E9E

    /// La isla del iPhone es negra; en la pantalla bloqueada, la tarjeta es negra al 86 % sobre el fondo de pantalla.
    static let isla: UInt32 = 0x000000
    static let islaVelo = 0.86

    /// Los avisos de vidrio dentro de la app (AvisoTema): el material del sistema y encima un velo de este color, claro u
    /// oscuro según el iPhone, para que la letra no dependa de lo que pasa por detrás.
    static let avisoClaro: UInt32 = fondo
    static let avisoOscuro: UInt32 = 0x1F1E1D
    static let velo = 0.85
    static func fondoAviso(oscuro: Bool) -> UInt32 { oscuro ? avisoOscuro : avisoClaro }
    static func bordeAviso(oscuro: Bool) -> UInt32 { oscuro ? 0x3A3836 : borde }

    // MARK: - Contraste (WCAG 2.1)

    /// Letra normal (AA).
    static let minimoTexto = 4.5
    /// Títulos (letra grande o seminegrita de 18 pt o más) y lo gráfico.
    static let minimoTitulo = 3.0

    static func canales(_ c: UInt32) -> (r: Double, g: Double, b: Double) {
        (Double((c >> 16) & 0xFF) / 255, Double((c >> 8) & 0xFF) / 255, Double(c & 0xFF) / 255)
    }

    /// Luminancia relativa (0 negro, 1 blanco).
    static func luminancia(_ c: UInt32) -> Double {
        func lineal(_ v: Double) -> Double { v <= 0.03928 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
        let k = canales(c)
        return 0.2126 * lineal(k.r) + 0.7152 * lineal(k.g) + 0.0722 * lineal(k.b)
    }

    /// De 1 (igual) a 21 (negro sobre blanco); el orden no importa.
    static func contraste(_ a: UInt32, _ b: UInt32) -> Double {
        let la = luminancia(a), lb = luminancia(b)
        return (max(la, lb) + 0.05) / (min(la, lb) + 0.05)
    }

    /// Un color con transparencia `alfa` encima de otro: el color que se ve.
    static func mezcla(_ arriba: UInt32, sobre abajo: UInt32, alfa: Double) -> UInt32 {
        let a = min(1, max(0, alfa)), x = canales(arriba), y = canales(abajo)
        func c(_ p: Double, _ q: Double) -> UInt32 { UInt32((p * a + q * (1 - a)) * 255 + 0.5) }
        return (c(x.r, y.r) << 16) | (c(x.g, y.g) << 8) | c(x.b, y.b)
    }

    // MARK: - La tinta legible

    /// Lo que la tinta o el blanco deben pasar de 4,5 para elegirse sin más (un naranja vivo da 4,51 con la tinta: justo).
    static let holgura = 0.5

    /// La letra que se lee sobre `fondo`: la tinta de Alma sobre claro, el blanco sobre oscuro y, si ninguna pasa 4,5 con
    /// holgura (el coral, un naranja o un azul medio), la que más contraste de las tres (el negro o el blanco siempre pasan).
    static func tintaSobre(_ fondo: UInt32) -> UInt32 {
        let ct = contraste(tinta, fondo), cb = contraste(blanco, fondo), cn = contraste(negro, fondo)
        if ct >= minimoTexto + holgura && ct >= cb { return tinta }
        if cb >= minimoTexto + holgura && cb >= ct { return blanco }
        if cn >= cb && cn >= ct { return negro }
        return cb >= ct ? blanco : tinta
    }

    /// La letra secundaria (detalle, hora, sitio): el grafito sobre claro, el gris de la isla sobre oscuro; si no llega a
    /// 4,5, la misma de tintaSobre.
    static func suaveSobre(_ fondo: UInt32) -> UInt32 {
        let p = tintaSobre(fondo)
        let s = p == tinta ? tintaSuave : (p == blanco ? tintaSuaveOscura : p)
        return contraste(s, fondo) >= minimoTexto ? s : p
    }

    /// El color de letra de cada acento cuando el acento no se lee (el mismo carácter, legible).
    static let letraDe: [UInt32: UInt32] = [coral: coralLetra]

    /// Un acento como letra («Te toca a ti», el paso, la cuenta): el acento si se lee sobre `fondo`; si no, su color de
    /// letra (el coral pasa a coralLetra); si tampoco, tintaSobre. Nunca una letra oscura sobre la isla negra.
    static func acentoSobre(_ acento: UInt32, _ fondo: UInt32) -> UInt32 {
        if contraste(acento, fondo) >= minimoTexto { return acento }
        if let l = letraDe[acento], contraste(l, fondo) >= minimoTexto { return l }
        return tintaSobre(fondo)
    }

    /// Un relleno que lleva letra (un botón, un aviso lleno): el coral nunca lleva letra, pasa a coralLetra (Hub: «no hay
    /// peach sólido con texto»). La letra encima sale de tintaSobre.
    static func rellenoConLetra(_ c: UInt32) -> UInt32 { c == coral ? coralLetra : c }

    // MARK: - Escala de letra (ds/tokens/typography.css)

    enum Familia: Equatable { case titulos, texto, rotulos }
    enum Peso: Equatable { case regular, medio, seminegrita, negrita }
    struct Estilo: Equatable {
        let nombre: String
        /// Puntos (px del Hub = puntos del iPhone).
        let tam: Double
        let familia: Familia
        let peso: Peso
    }

    /// --t-h3, con la letra del logo.
    static let titulo = Estilo(nombre: "título", tam: 22, familia: .titulos, peso: .medio)
    /// --t-h4.
    static let subtitulo = Estilo(nombre: "subtítulo", tam: 18, familia: .texto, peso: .medio)
    /// --t-body: Montserrat.
    static let cuerpo = Estilo(nombre: "cuerpo", tam: 15, familia: .texto, peso: .regular)
    /// --t-small.
    static let nota = Estilo(nombre: "nota", tam: 12, familia: .texto, peso: .regular)
    /// Un rótulo: palabras en mayúsculas, chicas y separadas («HEALTH», «EN PROCESO»), con la letra del logo.
    static let rotulo = Estilo(nombre: "rótulo", tam: 11, familia: .rotulos, peso: .medio)
    /// --t-eyebrow.
    static let etiqueta = Estilo(nombre: "etiqueta", tam: 11, familia: .texto, peso: .medio)
    /// De mayor a menor.
    static let escala: [Estilo] = [titulo, subtitulo, cuerpo, nota, etiqueta]

    // MARK: - La letra (Juan, 31-dic-2026: «la misma que utilizamos para el logo de Alma»)

    /// La A del logo, sin su puente (Λ), solo en los rótulos: las palabras todas en mayúsculas («ALMA», «HEALTH»). Un título
    /// lleva su A, también en una sigla junto a minúsculas («Spacio AM»; Juan, 31-dic-2026: «Deja la Λ solo en los rótulos»). Lo hace el archivo de la letra al dibujar: el
    /// texto sigue diciendo «ALMA» para VoiceOver, copiar y buscar; nunca se escribe el signo Λ. Se cambia SOLO `aDeTitulos`.
    enum A: String, CaseIterable { case normal = "Montserrat", enMayusculas = "Alma Rotulos" }
    static let aDeTitulos = A.enMayusculas

    /// La letra de los títulos, los números grandes y los rótulos, y la del texto. Nadie más nombra una letra
    /// (revisar-local.py --letra).
    static var letraTitulos: String { aDeTitulos.rawValue }
    static let letraTexto = "Montserrat"
    static func fuente(_ f: Familia) -> String { f == .texto ? letraTexto : letraTitulos }

    /// Un título va en 500 y un número grande en 400; nunca en cursiva (la letra del logo no tiene).
    static let pesoTitulo = Peso.medio, pesoNumero = Peso.regular

    /// Los tamaños de las pantallas se eligieron con Cormorant Garamond, que es angosta: Montserrat mide 1,34 veces su ancho.
    /// Un título grande ocupa el mismo ancho de siempre (0,76) y uno chico queda un poco mayor (0,88), para que no baje del
    /// subtítulo. Entre 22 y 40 puntos pasa de uno al otro.
    static func tamTitulo(_ t: Double) -> Double {
        let k = min(1, max(0, (t - 22) / 18))
        return t * (0.88 - 0.12 * k)
    }
    static func tam(_ e: Estilo) -> Double { e.familia == .titulos ? tamTitulo(e.tam) : e.tam }

    // MARK: - Píldora de título (PildoraTitulo)

    /// Una píldora de título se encoge hasta el 75 % antes de cortar con «…»; siempre una línea y al centro.
    static let pildoraReduce = 0.75
    static let pildoraLineas = 1

    /// El texto de una píldora: una sola línea (sin saltos ni espacios dobles).
    static func pildoraTexto(_ s: String) -> String {
        s.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression).trimmingCharacters(in: .whitespaces)
    }

    // MARK: - La tabla que revisa la prueba

    /// Los fondos donde hoy hay letra (avisos, isla, botones y los acentos de Los 4 y de las Actividades).
    static let fondosConLetra: [(nombre: String, color: UInt32)] = [
        ("aviso claro", avisoClaro), ("aviso oscuro", avisoOscuro), ("isla", isla),
        ("pantalla bloqueada sobre fondo blanco", mezcla(isla, sobre: blanco, alfa: islaVelo)),
        ("blanco", blanco), ("alabastro", alabastro), ("coral con letra", coralLetra), ("coral", coral),
        // Los 4 en neón: los mismos puntos de SesionesReglas.Rol (la extensión IslaAlma compila este archivo sin
        // SesionesReglas; la prueba Tema revisa que sean iguales). Hub Decisión 062.
        ("Coordinador", 0xFF9A62), ("Buscador", 0x22DD77), ("Navegador", 0x3D8BFF), ("Revisor", 0xFFC800),
        ("Limpieza", 0x7FD1C7), ("Moment", 0xF5C451), ("Jam", 0xFF5A5F)
    ]

    struct Pareja: Equatable {
        let nombre: String
        let fondo: UInt32
        let tinta: UInt32
        let minimo: Double
    }

    /// Cada fondo con su letra, su letra suave y el coral como letra (4,5); y cada acento como título sobre la isla (3).
    static var parejas: [Pareja] {
        var p: [Pareja] = []
        for f in fondosConLetra {
            p.append(Pareja(nombre: f.nombre + " → letra", fondo: f.color, tinta: tintaSobre(f.color), minimo: minimoTexto))
            p.append(Pareja(nombre: f.nombre + " → suave", fondo: f.color, tinta: suaveSobre(f.color), minimo: minimoTexto))
            p.append(Pareja(nombre: f.nombre + " → coral", fondo: f.color, tinta: acentoSobre(coral, f.color), minimo: minimoTexto))
        }
        for f in fondosConLetra.dropFirst(8) {
            p.append(Pareja(nombre: f.nombre + " como título en la isla", fondo: isla, tinta: acentoSobre(f.color, isla), minimo: minimoTitulo))
        }
        return p
    }
}
