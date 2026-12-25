// Pruebas de lo que se le pide a la cámara (Alma/CapturaReglas.swift; Juan, 24-dic-2026: «igual o mejor que las fotos tomadas
// con un iPhone normal»): el tamaño de la foto, el formato de video y la estabilización, en iPhones de distintos años.
// Las listas son de ejemplo, con la forma de las que da iOS; la de verdad la da cada teléfono.
//   swiftc Alma/CapturaReglas.swift Moments/MomentsReglas.swift Pruebas/Captura/main.swift -o /tmp/captura && /tmp/captura
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
typealias K = CapturaReglas
typealias M = MomentsReglas

// MARK: - Foto

let m12 = K.Medida(ancho: 4032, alto: 3024), m24 = K.Medida(ancho: 5712, alto: 4284), m48 = K.Medida(ancho: 8064, alto: 6048)
revisa(K.medidaFoto([m12, m24, m48], iso: 60) == m48, "con luz: la más grande (48 millones)")
revisa(K.medidaFoto([m12, m48], iso: 1600) == m12, "de noche: 12 millones, que juntan puntos y salen con menos grano")
revisa(K.medidaFoto([m12], iso: 60) == m12 && K.medidaFoto([m12], iso: 6400) == m12, "un iPhone de 12 millones: siempre 12")
revisa(K.medidaFoto([m48], iso: 6400) == m48 && K.medidaFoto([], iso: 60) == nil, "si solo hay una, esa; sin lista, la de fábrica del teléfono")

// MARK: - Video

func f(_ w: Int, _ h: Int, _ fps: Double, diez: Bool = false, est: Bool = true, bin: Bool = false) -> K.Formato {
    K.Formato(ancho: w, alto: h, fpsMin: 1, fpsMax: fps, diezBits: diez, estabiliza: est, binado: bin)
}
let pro = [f(1920, 1080, 30), f(1920, 1080, 60), f(1920, 1080, 240, est: false, bin: true), f(3840, 2160, 30), f(3840, 2160, 30, diez: true), f(3840, 2160, 60), f(3840, 2160, 120, est: false), f(4032, 3024, 30)]
revisa(K.mejorVideo(pro) == 4, "un iPhone Pro: 4K a 30, 10 bits y estabilizado")
let sinDiez = [f(1920, 1080, 60), f(3840, 2160, 30), f(3840, 2160, 60)]
revisa(K.mejorVideo(sinDiez) == 1, "uno sin 10 bits: 4K a 30")
revisa(K.mejorVideo([f(3840, 2160, 60, est: false), f(3840, 2160, 60)]) == 1, "entre dos de 4K: el que estabiliza")
revisa(K.mejorVideo([f(1280, 720, 60), f(1920, 1080, 30), f(2592, 1944, 30)]) == 1, "un iPad sin 4K: 1080p de 16:9, no el cuadrado grande")
revisa(K.mejorVideo([f(640, 480, 24)]) == nil && K.mejorVideo([]) == nil, "si ninguno graba a 30, el de fábrica del teléfono")
revisa(K.mejorVideo([K.Formato(ancho: 3840, alto: 2160, fpsMin: 60, fpsMax: 120), f(1920, 1080, 30)]) == 1, "un formato que no baja a 30 no sirve (pedírselo cerraría la app)")

// MARK: - Moments

func m(_ w: Int, _ h: Int, _ fps: Double, est: Bool = true, bin: Bool = false) -> M.Formato { M.Formato(ancho: w, alto: h, fps: fps, estabiliza: est, binado: bin) }
let viejo = [m(1920, 1080, 30), m(1920, 1080, 60), m(1280, 720, 240, est: false, bin: true), m(1920, 1080, 120)]
let comun = [m(1920, 1080, 60), m(1920, 1080, 240, est: false, bin: true), m(1920, 1080, 240, bin: true), m(3840, 2160, 60)]
let pro120 = comun + [m(3840, 2160, 120)]
func dice(_ fs: [M.Formato], _ z: Double = 1) -> String { M.mejorFormato(fs, zoom: z).map { "\(fs[$0].alto)@\(Int(fs[$0].fps))" } ?? "nada" }
print("  viejo \(dice(viejo)) · común \(dice(comun)) · Pro \(dice(pro120)) · Pro con zoom ×3 \(dice(pro120, 3))")
revisa(dice(comun) == "1080@240" && M.mejorFormato(comun) == 2, "un iPhone común: 1080p a 240, el que estabiliza")
revisa(dice(pro120) == "1080@240", "un Pro sin zoom: 1080p a 240")

// MARK: - Estabilización y tipos

revisa(K.estabilizacion(moment: true) { _ in true } == .normal && K.estabilizacion(moment: false) { _ in true } == .cine, "Moments: la normal (no atrasa el principio); Video: la de cine")
revisa(K.estabilizacion(moment: false) { $0 == .normal } == .normal && K.estabilizacion(moment: true) { _ in false } == .optica, "lo que el formato no da no se pide")
revisa(K.letras(0x34323066) == "420f" && K.letras(0x78343230) == "x420", "las cuatro letras del tipo de imagen")
revisa(K.esDiezBits("x420") && !K.esDiezBits("420v") && K.tiposComunes.contains("420v") && !K.tiposComunes.contains("x422"), "10 bits sí; ProRes no (pesa 10 veces más)")

print(fallos == 0 ? "Todo bien" : "\(fallos) fallaron")
exit(fallos == 0 ? 0 : 1)
