// Pruebas del Mapa de la foto y la Foto que habla (Alma/FotoHablaReglas.swift, Hub specs/2026-12-17-foto-que-habla T2).
//   swiftc Alma/FotoHablaReglas.swift Pruebas/FotoHabla/main.swift -o /tmp/foto-habla && /tmp/foto-habla
// Las corre el robot en cada PR (testflight.yml, «Probar Foto que habla»). Los mapas son dibujados a mano: ninguna foto real.
import Foundation

typealias R = FotoHablaReglas
var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}

// MARK: - Mapas de ejemplo (los estereotipos)

func ojo(_ cx: Double, _ cy: Double) -> [R.Punto] {
    [R.Punto(cx - 0.04, cy), R.Punto(cx, cy - 0.012), R.Punto(cx + 0.04, cy), R.Punto(cx, cy + 0.012)]
}
func labios(_ cx: Double, _ cy: Double) -> [R.Punto] {
    (0..<10).map { i in
        let a = Double(i) / 10 * 2 * Double.pi
        return R.Punto(cx + 0.06 * cos(a), cy + 0.02 * sin(a))
    }
}
func cara(x: Double = 0.3, y: Double = 0.2, lado: Double = 0.4, giro: Double = 0, calidad: Double? = 0.8,
          ojos: Bool = true, boca: Bool = true) -> R.Cara {
    let cx = x + lado / 2
    var c = R.Cara(caja: R.Caja(x: x, y: y, ancho: lado, alto: lado), giro: giro, calidad: calidad)
    c.ojoIzquierdo = ojo(cx - 0.08, y + lado * 0.4)
    c.ojoDerecho = ojo(cx + 0.08, y + lado * 0.4)
    c.ojosVisibles = ojos
    if boca { c.labiosFuera = labios(cx, y + lado * 0.75); c.labiosDentro = labios(cx, y + lado * 0.75) }
    return c
}
func mapa(_ caras: [R.Cara], px: Int = 1024) -> R.Mapa { R.Mapa(anchoPx: px, altoPx: px, caras: caras) }

// MARK: - Clasificar

revisa(R.clasificar(mapa([cara()])) == .habla, "1 · selfie de frente: habla")
revisa(R.clasificar(mapa([cara(giro: 0.5)])) == .habla, "3 · tres cuartos (giro < 45°): habla")
revisa(R.clasificar(mapa([cara(giro: 0.9)])) == .parcial, "4 · de lado (giro ≥ 45°): parcial")
revisa(R.clasificar(mapa([cara(ojos: false)])) == .hablaSinParpadeo, "5 · lentes de sol: habla sin parpadeo")
revisa(R.clasificar(mapa([cara(boca: false)])) == .parcial, "6 · boca tapada: parcial")
revisa(R.clasificar(mapa([cara(lado: 0.04)])) == .porDefecto, "8 · cara de lejos (menos de 64 px): por defecto")
revisa(R.clasificar(mapa([cara(lado: 0.08)])) == .habla, "8 · de lejos pero con 82 px: habla")
var grupo = mapa([cara(x: 0.05), cara(x: 0.55)])
revisa(R.clasificar(grupo) == .porDefecto, "10 · en grupo sin «soy yo»: por defecto (Alma no elige sola)")
grupo.soyYo = 1
revisa(R.clasificar(grupo) == .habla && R.caraQueHabla(grupo) == grupo.caras[1], "10 · en grupo con «soy yo»: habla la marcada")
grupo.soyYo = 7
revisa(R.limpiar(grupo).soyYo == nil, "«soy yo» de una cara que no existe se borra")
revisa(R.clasificar(mapa([cara(calidad: 0.1)])) == .parcial, "14 · foto artística de mala calidad: parcial")
revisa(R.clasificar(mapa([cara(calidad: nil)])) == .habla, "sin dato de calidad: no castiga")
var paisaje = mapa([]); paisaje.hayTexto = true
revisa(R.clasificar(paisaje) == .porDefecto, "18/19/20 · logo, paisaje o sin cara: por defecto")
var mascota = mapa([]); mascota.hayMascota = true
revisa(R.clasificar(mascota) == .porDefecto, "13 · solo la mascota: por defecto")
revisa(R.Resultado.porDefecto.linea == "Hablarán los ojos de Alma" && R.Resultado.habla.linea == "Tu foto va a hablar",
       "la línea que ve la persona (H3)")

// MARK: - Esqueleto y guardar

var cuerpo = mapa([cara()])
cuerpo.cuerpo = [.cuello: R.Punto(0.5, 0.62), .hombroIzquierdo: R.Punto(0.3, 0.7), .hombroDerecho: R.Punto(0.7, 0.7),
                 .codoIzquierdo: R.Punto(0.25, 1.4)]
revisa(R.tieneHombros(cuerpo), "con cuello y dos hombros: se pueden mover los hombros")
revisa(!R.tieneHombros(mapa([cara()])), "sin cuerpo: los hombros no se mueven")
revisa(R.palitos.count == 14 && Set(R.palitos.flatMap { [$0.0, $0.1] }).count == R.Union.allCases.count,
       "14 palitos y todas las uniones están en alguno")
cuerpo.silueta = (0..<200).map { R.Punto(Double($0) / 200, 0.5) }
cuerpo.caras[0].labiosFuera[0] = R.Punto(-3, .nan)
let limpio = R.limpiar(cuerpo)
revisa(limpio.silueta.count == R.maxPuntosSilueta, "la silueta se guarda con tope de \(R.maxPuntosSilueta) puntos")
revisa(limpio.cuerpo[.codoIzquierdo] == R.Punto(0.25, 1), "una unión fuera de la foto queda en el borde")
revisa(limpio.caras[0].labiosFuera[0] == R.Punto(0, 0), "un punto roto (NaN, negativo) queda dentro de la foto")
if let d = R.json(cuerpo), let vuelta = R.mapa(d) {
    revisa(vuelta == limpio, "el mapa va a JSON y vuelve igual (lo que se guarda junto a la foto)")
    let texto = String(decoding: d, as: UTF8.self)
    revisa(!texto.contains("jpeg") && !texto.contains("base64") && d.count < 20_000, "el mapa son solo números, chico (\(d.count) bytes)")
} else { revisa(false, "el mapa va a JSON y vuelve") }
revisa(R.mapa(Data("{roto".utf8)) == nil, "un JSON roto = sin mapa (se vuelve a leer la foto)")
var viejo = cuerpo; viejo.version = 0
revisa(R.json(viejo).flatMap(R.mapa) == nil, "un mapa de otra versión no se usa")

// MARK: - Movimiento

let curva = stride(from: 0.0, to: 60, by: 0.01).map { R.parpado(t: $0, semilla: 3) }
let cerrados = zip(curva, curva.dropFirst()).filter { $0.0 < 0.5 && $0.1 >= 0.5 }.count
revisa(cerrados >= 10 && cerrados <= 25, "parpadea de 10 a 25 veces por minuto (\(cerrados))")
let max3 = stride(from: 0.0, to: 60, by: 0.01).map { R.parpado(t: $0) }.max() ?? 0
revisa(max3 <= 1 && R.parpado(t: -1) == 0 && R.parpado(t: .nan) == 0, "el párpado va de 0 a 1 y nunca se rompe")
revisa(R.parpado(t: 7.3, semilla: 5) == R.parpado(t: 7.3, semilla: 5), "el mismo instante da el mismo parpadeo (sin azar)")

var b = 0.0
for _ in 0..<3 { b = R.boca(nivel: 0.8, antes: b, dt: 0.05) }
revisa(b > 0.6, "la boca abre rápido con la voz (\(b))")
var b2 = b
for _ in 0..<3 { b2 = R.boca(nivel: 0, antes: b2, dt: 0.05) }
revisa(b2 < b && b2 > 0.1, "y cierra más despacio (\(b2))")
revisa(R.boca(nivel: 0.03, antes: 0, dt: 1) == 0, "un ruido bajito no abre la boca")
revisa(R.boca(nivel: 5, antes: 0, dt: 10) <= 1 && R.boca(nivel: 0.5, antes: 0.2, dt: 0) == 0.2, "la boca no pasa de 1 ni salta sin tiempo")

let env = [0.0, 0.5, 1.0]
revisa(abs(R.nivel(envolvente: env, porSegundo: 20, t: 0.075) - 0.75) < 1e-9, "el nivel se interpola entre muestras (20 por segundo)")
revisa(R.nivel(envolvente: env, porSegundo: 20, t: 1) == 0 && R.nivel(envolvente: [], porSegundo: 20, t: 0) == 0,
       "fuera de la nota, la boca no se mueve")

func pose(_ r: R.Resultado = .habla, _ e: R.Estilo = .cuerpo, reducir: Bool = false, calma: Bool = false, hombros: Bool = true,
          t: Double = 1.05, boca: Double = 0.7) -> R.Pose {
    R.pose(t: t, boca: boca, resultado: r, estilo: e, hombrosPosibles: hombros, reducirMovimiento: reducir, calma: calma)
}
revisa(pose(reducir: true) == .quieta, "con «Reducir movimiento», la foto queda quieta")
revisa(pose(.porDefecto) == .quieta, "por defecto la foto no se mueve (hablan los ojos de Alma)")
let calma = pose(calma: true)
revisa(calma.boca == 0.7 && calma.respira == 1 && calma.cabeza == 0 && calma.hombros == 0, "Modo calma: solo boca y parpadeo")
revisa(pose(.parcial).boca == 0 && pose(.parcial).respira > 1, "parcial: sin labios, pero respira")
revisa(stride(from: 0.0, to: 30, by: 0.05).allSatisfy { pose(.hablaSinParpadeo, t: $0).parpado == 0 }, "con lentes de sol nunca parpadea")
revisa(pose(.habla, .sutil).cabeza == 0 && pose(.habla, .sutil).hombros == 0, "Sutil: la cabeza y los hombros quietos")
revisa(pose(.habla, .vivo).hombros == 0, "Vivo: sin hombros")
revisa(pose(.habla, .cuerpo, hombros: false).hombros == 0, "Cuerpo sin esqueleto: los hombros no se inventan")
let todas = stride(from: 0.0, to: 30, by: 0.05).map { pose(t: $0, boca: 1) }
revisa(todas.allSatisfy { $0.respira <= 1 + R.Ritmo.respiraVivo + 1e-9 && $0.respira >= 1 }, "la respiración no pasa de 1,2 %")
revisa(todas.allSatisfy { abs($0.cabeza) <= R.Ritmo.cabezaGrados * .pi / 180 + 1e-9 }, "la cabeza no pasa de 1,6°")
revisa(todas.allSatisfy { $0.hombros <= R.Ritmo.hombros + 1e-9 }, "los hombros no pasan de 0,6 %")

// MARK: - Lo que Juan eligió y la Hoja «Tu foto»

revisa(R.estiloElegido == .sutil, "el estilo de la app es A · Sutil (Juan, banco «Foto viva», 1-ene-2027)")
let elegidas = stride(from: 0.0, to: 30, by: 0.02).map { pose(.habla, R.estiloElegido, t: $0, boca: 1) }
revisa(elegidas.allSatisfy { $0.boca == 1 } && (elegidas.map(\.parpado).max() ?? 0) > 0.8, "con el elegido, la boca sigue la voz y parpadea")
revisa(elegidas.allSatisfy { $0.cabeza == 0 && $0.hombros == 0 }, "con el elegido, la cabeza y los hombros nunca se mueven")
revisa(elegidas.allSatisfy { $0.respira >= 1 && $0.respira <= 1 + R.Ritmo.respiraSutil + 1e-9 } && R.Ritmo.respiraSutil <= 0.004,
       "con el elegido, la respiración casi no se nota (0,4 % a lo mucho)")
revisa(R.seMueve(mapa([cara()]), encendida: true), "con «Mi foto habla» encendida, una selfie se mueve")
revisa(!R.seMueve(mapa([cara()]), encendida: false), "apagada (H8), la foto se queda quieta")
revisa(!R.seMueve(paisaje, encendida: true), "un paisaje no se mueve aunque esté encendida")
var dos = mapa([cara(x: 0.05), cara(x: 0.55)])
revisa(R.faltaSoyYo(dos) && !R.faltaSoyYo(mapa([cara()])), "con dos caras sin marca, pregunta «¿cuál eres tú?»; con una, no")
revisa(R.caraTocada(dos, en: R.Punto(0.7, 0.4)) == 1 && R.caraTocada(dos, en: R.Punto(0.2, 0.4)) == 0, "tocar una cara la encuentra")
revisa(R.caraTocada(dos, en: R.Punto(0.5, 0.95)) == nil, "tocar fuera de las caras no marca ninguna")
let grande = cara(x: 0.1, y: 0.1, lado: 0.8), chica = cara(x: 0.4, y: 0.4, lado: 0.15)
revisa(R.caraTocada(mapa([grande, chica]), en: R.Punto(0.45, 0.45)) == 1, "con caras encimadas gana la más chica (la de adelante)")
dos = R.marcarSoyYo(dos, 1)
revisa(dos.soyYo == 1 && R.clasificar(dos) == .habla && !R.faltaSoyYo(dos), "al marcar «soy yo», habla esa cara")
revisa(R.marcarSoyYo(dos, 9).soyYo == nil && R.marcarSoyYo(dos, nil).soyYo == nil, "un índice que no existe la desmarca")

print(fallos == 0 ? "Foto que habla: todo bien" : "Foto que habla: \(fallos) fallo(s)")
exit(fallos == 0 ? 0 : 1)
