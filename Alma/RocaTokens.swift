// GENERADO por tools/roca-generar.js (Hub) desde ds/tokens/roca.json: no lo edites a mano.
// Una sola roca (Hub #1067): los mismos números que la roca de la web (bloque ROCA de js/sa-nav.js).
// Lo revisa el robot (testflight.yml): si cambias un número aquí y no en roca.json, falla.
import CoreGraphics

enum RocaTokens {
    /// Un color y dónde va en su degradado (0…1).
    typealias Parada = (color: UInt32, en: Double)

    // Material: el alabastro con su centro, el borde y la luz de adentro
    static let alabastro: [Parada] = [(0xF7F5F2, 0.0), (0xEFECE8, 0.42), (0xE3DFDA, 0.78), (0xD3CEC8, 1.0)]
    static let alabastroCentro = CGPoint(x: 0.4, y: 0.34)
    static let bordeCentro = CGPoint(x: 0.36, y: 0.3)
    static let bordeBrillo: [(alfa: Double, en: Double)] = [(0.28, 0.0), (0.0, 0.4)]
    static let bordeSombra: [(alfa: Double, en: Double)] = [(0.0, 0.46), (0.045, 0.74), (0.1, 1.0)]
    static let luzNucleo: [UInt32] = [0xFFF8EC, 0xFFF6E8, 0xFFF4E4]
    static let luzTinte: [UInt32] = [0xF6BE9A, 0xF9CDB0, 0xFBDCC6]
    static let luzReposo = 0.06, luzLlamada = 0.32, luzPortal = 0.55
    /// El brillo interno (uno solo): su fuerza (multiplica toda su luz), cuánto toma el núcleo el color de una expresión y su fundido (s).
    static let luzFuerza = 0.62, luzTineNucleo = 0.55, luzFundido = 0.45

    // Halo: el degradado por estado (Alma, Claudio, cada esfera), proporcional al diámetro
    static let haloAlma: [Parada] = [(0x8FA5C8, 0.0), (0xB8B6C8, 0.3), (0xE9826A, 0.56), (0xE3A47F, 0.74), (0xA98C93, 1.0)]
    static let haloClaudio: [Parada] = [(0xFFB25E, 0.0), (0xFF9A3C, 0.34), (0xF5821F, 0.66), (0xE66A0E, 1.0)]
    static let haloEsferas: [String: [Parada]] = [
        "proposito": [(0xF2B08F, 0.0), (0xE9826A, 0.55), (0xC9705E, 1.0)],
        "relaciones": [(0xF0C4C3, 0.0), (0xD99AA0, 0.55), (0xB06F7A, 1.0)],
        "finanzas": [(0xC3D9B8, 0.0), (0x8FB38C, 0.55), (0x5F8A5E, 1.0)],
        "health": [(0xF3CDA6, 0.0), (0xE3A47F, 0.55), (0xC47E52, 1.0)],
        "comunidad": [(0xC2D0E6, 0.0), (0x8FA5C8, 0.55), (0x5F7BA8, 1.0)],
        "espiritualidad": [(0xD5D1EA, 0.0), (0xA9A4CC, 0.55), (0x7C76A8, 1.0)]
    ]
    /// Anillo: cuánto sale de la piedra y su banda, como fracción del diámetro (con un mínimo en px).
    static let anilloAfuera = 0.047, anilloBanda = 0.029, anilloBandaMin: CGFloat = 1.2
    /// Brillo del halo: cuánto sale (fracción de d) y su máscara (alfa, distancia al borde de afuera en fracción de d).
    static let brilloAfuera = 0.505
    static let brilloParadas: [(alfa: Double, desdeBorde: Double)] = [(0.0, 0.547), (0.9, 0.463), (0.55, 0.316), (0.2, 0.158), (0.0, 0.0)]
    static let haloReposo = 0.5, haloSuelta = 0.42, haloPortal = 0.9, haloReducir = 0.5
    static let haloRespira: (min: Double, max: Double) = (0.64, 1.36)

    // Pulso: un ciclo con la curva (1 − cos) / 2; quieta se encoge, en llamada respira hacia afuera
    static let ciclo = 3.6, quieta = -0.03, llamada = 0.02

    // Gelatina de la voz (la de la web): resorte con rebote y bamboleo en cada golpe de voz
    enum Gelatina {
        static let resorte = 0.34, amortiguacion = 0.36, tope = 0.2, piso = -0.025
        static let reboteTope = -0.3, rebotePiso = -0.4
        static let bamboleo = 0.24, bamboleoAmortiguacion = 0.22, bamboleoMax = 0.09, aplasta = 0.85
        static let pico = 0.16, picoMs = 150.0, golpe = 1.7, golpeBamboleo = 3.2, estira = 9.0
        static let sube = 0.55, baja = 0.1, lenta = 0.04, envolvente = 0.15, nivel = 2.6
        static let haloVoz = 2.2, luzVoz = 1.6
    }

    // Resortes con nombre: [respuesta (s), amortiguación, …]
    enum Resortes {
        static let seguir: [Double] = [0.5, 0.8]
        static let pegarse: [Double] = [0.25, 1.0]
        static let abrir: [Double] = [0.74, 0.72, 0.66]
        static let minimizar: [Double] = [0.62, 0.82, 0.8]
        static let chat: [Double] = [0.6, 0.78, 0.76, 0.7]
        static let inicio: [Double] = [0.7, 0.8, 0.72]
        static let levantar: [Double] = [0.4, 0.85]
        static let soltar: [Double] = [0.55, 0.8]
        static let comio: [Double] = [0.7, 0.72, 0.07]
        static let apretar = 0.93, alzar = 1.07
    }

    // Sombras proporcionales al diámetro
    static let sombraColor: UInt32 = 0x463228
    static let sombraLejos = (y: 0.158, blur: 0.232, alfa: 0.45)
    static let sombraCerca = (y: 0.042, blur: 0.074, alfa: 0.18)

    // Tamaños con nombre (px de la web = puntos del iPhone)
    enum Tam {
        static let llamada: CGFloat = 180.0
        static let tarjeta: CGFloat = 96.0
        static let portal: CGFloat = 140.0
        static let salud: CGFloat = 150.0
        static let lista: CGFloat = 84.0
        static let boton: CGFloat = 74.0
        static let bandeja: CGFloat = 46.0
        static let alice: CGFloat = 230.0
        static let encajada: CGFloat = 38.0
        static let chat: CGFloat = 38.0
        static let mapa: CGFloat = 34.0
        static let minimapa: CGFloat = 18.0
        static let inicioMin: CGFloat = 190.0, inicioMax: CGFloat = 270.0
    }

    // Logo ΛLMΛ (piedra de 120 o más) y monograma (solo los dos ojos Λ); el destello cuando Alma hace algo
    static let logoGrandeDesde: CGFloat = 120.0
    static let logoTrazoMin: CGFloat = 1.15
    static let logoColor: UInt32 = 0xAAA198, logoColorChico: UInt32 = 0xA79E95
    static let monogramaChicoHasta: CGFloat = 50.0, monogramaAnchoChico = 1.0
    static let logoCompleto = Glifo(caja: CGRect(x: -9.0, y: -9.0, width: 560.0, height: 118.0),
                                    trazo: 9.0, recorte: CGRect(x: -29.0, y: 0.0, width: 600.0, height: 100.0), ancho: 0.6199,
                                    comandos: [.m(-1.98, 115.0), .l(51.0, 0.5), .l(103.98, 115.0), .m(156.5, -5.0), .l(156.5, 95.5), .l(223.0, 95.5), .m(283.5, 115.0), .l(283.5, 0.0), .l(333.5, 45.05), .l(383.5, 0.0), .l(383.5, 115.0), .m(438.02, 115.0), .l(491.0, 0.5), .l(543.98, 115.0)])
    static let monograma = Glifo(caja: CGRect(x: -50.0, y: -50.0, width: 100.0, height: 100.0),
                                    trazo: 3.2, recorte: CGRect(x: -50.0, y: -50.0, width: 100.0, height: 100.0), ancho: 1.0,
                                    comandos: [.m(-21.5, -11.0), .l(-13.5, -20.0), .l(-5.5, -11.0), .m(5.5, -11.0), .l(13.5, -20.0), .l(21.5, -11.0)])
    static let destello = Glifo(caja: CGRect(x: 0.0, y: 0.0, width: 24.0, height: 24.0),
                                    trazo: 0.0, recorte: nil, ancho: 0.22,
                                    comandos: [.m(12.0, 2.5), .c(12.4, 7.1, 13.6, 8.7, 19.0, 10.0), .c(13.6, 11.3, 12.4, 12.9, 12.0, 19.5), .c(11.6, 12.9, 10.4, 11.3, 5.0, 10.0), .c(10.4, 8.7, 11.6, 7.1, 12.0, 2.5), .z])
    static let destelloColor: UInt32 = 0xCBC4BC, destelloChico = 0.3

    // Una sola cara (Juan, 17-dic-2026): los dos ojos redondos de la roca oficial en reposo (rocaCaraPose de la web), en
    // fracción del radio de la piedra (y negativo = arriba), con su color y su parpadeo (cada «parpadeo» s, dura «dura» s).
    enum Ojos {
        static let x: CGFloat = 0.2701, y: CGFloat = -0.3094, r: CGFloat = 0.0886
        static let color: UInt32 = 0xAAA198
        static let parpadeo = 5.5, dura = 0.17, cierra = 0.85
    }

    // Alma expandida (Decisión 227 del Hub): el zoom de dos dedos, los ojos, el Cuadrito y el brillo del borde
    enum Expandida {
        static let umbral = 0.5, vuelve = 0.12, cojin = 80.0, goma = 0.55, paseo = 64.0, cierra = 0.72
        static let proyecta = 0.12, quietoDedo = 0.09, minimo = 0.22, lleno = 1.08, quieto = 0.2
        static let sigue: [Double] = [0.09, 1.0], abre: [Double] = [0.62, 0.82], cierraResorte: [Double] = [0.62, 0.82], rebota: [Double] = [0.46, 0.52]
        static let ojosAncho = 0.19, ojosAlto = 0.17, ojosMax = 132.0, ojosY = 0.45, ojosYCon = 0.3, ojosYBajo = 0.42, ojosYConBajo = 0.22, bajo = 500.0
        static let cuadritoAsoma = 0.42, cuadritoMin = 4.5, cuadritoPalabra = 0.42, cuadritoMax = 9.0
        static let lanzaRecorrido = 0.24, lanzaMin = 140.0, lanzaMax = 240.0, lanzaSitio = 1.4, lanzaPiso = 72.0, lanzaToma = 18.0, lanzaEje = 1.2, lanzaLibre = 60.0, lanzaGoma = 90.0
        static let suave = (luz: 0.68, voz: 0.45, ancho: 46.0), viva = (luz: 1.0, voz: 0.9, ancho: 96.0)
    }
}

/// Un glifo de la roca (logo, monograma o destello) en su caja SVG.
struct Glifo {
    enum Comando { case m(CGFloat, CGFloat), l(CGFloat, CGFloat), c(CGFloat, CGFloat, CGFloat, CGFloat, CGFloat, CGFloat), z }
    let caja: CGRect
    let trazo: CGFloat
    let recorte: CGRect?
    /// Ancho del glifo (con su margen) como fracción del diámetro de la piedra.
    let ancho: CGFloat
    let comandos: [Comando]
}
