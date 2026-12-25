// Pruebas de la Cámara de Alma, rebanada 2 «cámara en vivo con Moments» (Moments/MomentsReglas.swift; Juan, 13-dic-2026): el
// acomodo que eligió en el banco, el zoom con el dedo y sus marcas, el mejor formato para un Moment, el tramo lento (el de más
// movimiento o el del centro) y el plan del Moment armado: solo el tramo en lento (Moments v3, T1; Juan, 16-dic-2026).
//   swiftc Moments/MomentsReglas.swift Pruebas/Moments/main.swift -o /tmp/moments && /tmp/moments
// Las corre el robot en cada PR (testflight.yml, «Probar la cámara en vivo y Moments»).
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
func cerca(_ a: Double, _ b: Double, _ e: Double = 0.0001) -> Bool { abs(a - b) < e }
typealias M = MomentsReglas

// MARK: - Tipos y acomodo

revisa(M.Tipo.allCases.map(\.nombre) == ["Foto", "Video", "Moments"], "los tipos en palabras: Foto · Video · Moments")
revisa(M.acomodo(ancho: 390, alto: 844) == .perillasAlPulgar, "en vertical, B · Perillas al pulgar")
revisa(M.acomodo(ancho: 844, alto: 390) == .placaClasica, "en horizontal, A · Placa clásica")

// MARK: - Zoom

revisa(cerca(M.visible(2, base: 2), 1) && cerca(M.visible(1, base: 2), 0.5) && cerca(M.visible(3, base: 1), 3), "el zoom que se ve: ×1 es la cámara normal")
revisa(cerca(M.dispositivo(0.5, base: 2), 1) && cerca(M.dispositivo(2, base: 2), 4), "y de vuelta al factor del dispositivo")
revisa(cerca(M.zoomArrastre(inicial: 2, dy: -M.puntosPorDoble, minimo: 1, maximo: 20), 4), "deslizar hacia arriba acerca (dobla)")
revisa(cerca(M.zoomArrastre(inicial: 2, dy: M.puntosPorDoble, minimo: 1, maximo: 20), 1), "deslizar hacia abajo aleja (a la mitad)")
revisa(M.zoomArrastre(inicial: 2, dy: 5000, minimo: 1, maximo: 20) == 1 && M.zoomArrastre(inicial: 2, dy: -5000, minimo: 1, maximo: 20) == 20, "el zoom no sale de lo que da la cámara")
revisa(cerca(M.zoomArrastre(inicial: 3, dy: 0, minimo: 1, maximo: 20), 3), "sin mover el dedo, el zoom no cambia")
revisa(M.maximoDispositivo(maximo: 123, base: 2) == 20 && M.maximoDispositivo(maximo: 6, base: 1) == 6, "hasta ×10 visible, o lo que dé la cámara")
revisa(M.marcas(base: 2, maximoVisible: 10) == [0.5, 1, 2], "con gran angular: ×0,5 · ×1 · ×2")
revisa(M.marcas(base: 1, maximoVisible: 10) == [1, 2], "sin gran angular: ×1 · ×2")
revisa(M.marcas(base: 1, maximoVisible: 1.5) == [1], "×2 no sale si la cámara no llega")
revisa(M.etiqueta(0.5) == "×0,5" && M.etiqueta(1) == "×1" && M.etiqueta(2) == "×2" && M.etiqueta(3.44) == "×3,4", "las marcas en español: ×0,5")
revisa(M.marcaCruzada(antes: 0.8, despues: 1.1, marcas: [0.5, 1, 2]) == 1, "al pasar por ×1 se nota en la mano (subiendo)")
revisa(M.marcaCruzada(antes: 2.4, despues: 1.9, marcas: [0.5, 1, 2]) == 2, "y bajando")
revisa(M.marcaCruzada(antes: 1.1, despues: 1.5, marcas: [0.5, 1, 2]) == nil, "entre marcas, nada")
revisa(M.marcaCruzada(antes: 0.6, despues: 2.2, marcas: [0.5, 1, 2]) == 2, "un salto grande: la última marca que pasó")
revisa(M.marcaCercana(1.02, marcas: [0.5, 1, 2]) == 1 && M.marcaCercana(1.5, marcas: [0.5, 1, 2]) == nil, "la marca de ahora se pinta solo si el zoom está en ella")

// MARK: - El formato de Moments

let fs = [
    M.Formato(ancho: 4032, alto: 3024, fps: 30),
    M.Formato(ancho: 1920, alto: 1080, fps: 60),
    M.Formato(ancho: 1280, alto: 720, fps: 240),
    M.Formato(ancho: 1920, alto: 1080, fps: 240),
    M.Formato(ancho: 3840, alto: 2160, fps: 240),
]
revisa(M.mejorFormato(fs) == 3, "Moments: el más rápido y, entre iguales, 1080p")
revisa(M.mejorFormato([M.Formato(ancho: 1920, alto: 1080, fps: 60), M.Formato(ancho: 1280, alto: 720, fps: 120)]) == 1, "si no hay 240, el de 120")
revisa(M.mejorFormato([M.Formato(ancho: 3840, alto: 2160, fps: 120), M.Formato(ancho: 4032, alto: 3024, fps: 120)]) == 0, "si todos pasan de 1080p, el más chico")
revisa(M.mejorFormato([M.Formato(ancho: 1280, alto: 720, fps: 480), M.Formato(ancho: 1920, alto: 1080, fps: 240)]) == 1, "más de 240 no cuenta: gana el más grande")
revisa(M.mejorFormato([]) == nil, "sin formatos, nada")
// Zoom con calidad (Juan, 18-dic-2026: «mejorar la calidad cuando hacemos zoom»).
let fz = [M.Formato(ancho: 1920, alto: 1080, fps: 240), M.Formato(ancho: 3840, alto: 2160, fps: 120), M.Formato(ancho: 3840, alto: 2160, fps: 60)]
revisa(M.mejorFormato(fz) == 0 && M.mejorFormato(fz, zoom: 1) == 0 && M.mejorFormato(fz, zoom: 1.3) == 0, "sin zoom (o hasta ×1,3), igual que antes: 1080p a 240")
revisa(M.mejorFormato(fz, zoom: 2) == 1 && M.mejorFormato(fz, zoom: 3) == 1, "con zoom ×2 o ×3, 4K a 120 (más detalle; nunca el de 60)")
revisa(M.mejorFormato(fs, zoom: 1) == M.mejorFormato(fs), "con zoom 1 da lo mismo que antes")
revisa(M.mejorFormato([M.Formato(ancho: 3840, alto: 2160, fps: 60), M.Formato(ancho: 1920, alto: 1080, fps: 60)], zoom: 2) == 0, "si ninguno llega a 120, el de más detalle")
revisa(M.fpsMoment(M.Formato(ancho: 1280, alto: 720, fps: 480)) == 240 && M.fpsMoment(fs[2]) == 240, "un Moment graba hasta 240 por segundo")

// MARK: - El tramo lento

revisa(M.factorLento(fps: 240) == 8 && M.factorLento(fps: 120) == 4 && M.factorLento(fps: 60) == 2 && M.factorLento(fps: 30) == 1, "240 → 8 veces más lento; 120 → 4")
revisa(M.factorLento(fps: 24) == 1 && M.factorLento(fps: 1000) == 8, "nunca más rápido que normal ni más de 8 veces")
revisa(M.factorLento(fps: 239.9) == 8 && M.factorLento(fps: 119.8) == 4, "una toma que dice 239,9 sigue siendo ×8 (un cuadro grabado por cuadro del Moment)")
let c = M.tramoCentral(duracion: 5, largo: 1.2)
revisa(cerca(c.inicio, 1.9) && cerca(c.fin, 3.1), "el tramo del centro de 1,2 s en una toma de 5 s: 1,9 a 3,1")
revisa(cerca(M.tramoLento, 0.625), "el tramo de fábrica a 240: 0,625 s (×8 = 5 s)")
revisa(cerca(M.tramoCentral(duracion: 0.8, largo: 1.2).largo, 0.8), "una toma más corta que el tramo: entera")
let mv = M.moverTramo(inicio: 4.5, largo: 1.2, duracion: 5)
revisa(cerca(mv.inicio, 3.8) && cerca(mv.fin, 5), "arrastrar el tramo al final: se queda dentro")
revisa(M.moverTramo(inicio: -1, duracion: 5).inicio == 0, "arrastrar al inicio: desde 0")

// 5 s muestreados cada 0,1 s: el movimiento fuerte entre 0,5 y 1,5 s.
var mov = [Double](repeating: 0.001, count: 49)
for k in 5 ..< 15 { mov[k] = 0.08 }
let t = M.tramoPorDefecto(movimiento: mov, paso: 0.1, duracion: 5, largo: 1.2)
revisa(cerca(t.inicio, 0.4) && cerca(t.fin, 1.6), "el tramo por defecto: donde más se mueve, con el movimiento al centro")
var fin = [Double](repeating: 0.001, count: 50)
for k in 46 ..< 50 { fin[k] = 0.2 }
let tf = M.tramoPorDefecto(movimiento: fin, paso: 0.1, duracion: 5, largo: 1.2)
revisa(cerca(tf.fin, 5), "movimiento al final: el tramo llega al final y no se sale")
revisa(cerca(tf.fin, 5) && cerca(tf.largo, 1.2), "(con el largo que se le pida)")
let quieto = M.tramoPorDefecto(movimiento: [Double](repeating: 0.001, count: 49), paso: 0.1, duracion: 5, largo: 1.2)
revisa(quieto == c, "si nada se mueve: el tramo del centro")
revisa(M.tramoPorDefecto(movimiento: [], paso: 0.1, duracion: 5, largo: 1.2) == c, "sin muestras: el tramo del centro")
let t240 = M.tramoPorDefecto(movimiento: mov, paso: 0.1, duracion: 5, largo: M.largoTramo(duracion: 5, fps: 240))
revisa(cerca(t240.largo, 0.625) && t240.inicio >= 0.4 && t240.fin <= 1.6 + 1e-9, "a 240 el tramo mide 0,625 s y cae donde más se mueve")
revisa(cerca(M.diferencia([0, 0, 255, 255], [0, 0, 0, 0]), 0.5) && M.diferencia([9, 9], [9, 9]) == 0 && M.diferencia([], []) == 0, "la diferencia entre dos cuadros, de 0 a 1")

// MARK: - El Moment armado

// Juan, 16-dic-2026: «solo se deben ver los momentos en slow motion… Solo se reproduce y se guarda lo que se guarde como moment».
// Y (arreglo, 16-dic-2026): «siempre la reproducción tiene que ser de 5 segundos. Si no, tenemos que alargar el video».
let p = M.plan(duracion: 5, tramo: M.Tramo(inicio: 1.9, fin: 3.1), fps: 240)
revisa(p.factor == 8 && cerca(p.lentoFinal, 5) && cerca(p.duracionFinal, 5), "a 240: el tramo de 0,625 s ×8 → 5 s en lento, nada en tiempo real")
revisa(cerca(p.tramo.inicio, 2.1875) && cerca(p.tramo.fin, 2.8125), "el tramo toma su largo de 5 s con el mismo centro que traía (2,5)")
let p120 = M.plan(duracion: 5, tramo: M.Tramo(inicio: 0, fin: 1.2), fps: 120)
revisa(cerca(p120.duracionFinal, 5) && p120.factor == 4 && cerca(p120.tramo.largo, 1.25), "a 120: 1,25 s ×4 → 5 s")
revisa(cerca(p.duracion, 5), "el plan recuerda lo que dura la toma (para la barrita)")
let fuera = M.plan(duracion: 5, tramo: M.Tramo(inicio: 4.5, fin: 5.7), fps: 240).tramo
revisa(cerca(fuera.fin, 5) && cerca(fuera.largo, 0.625), "el plan corrige un tramo que se sale")
revisa(cerca(M.tiempoGrabado(enFinal: 0, p), 2.1875), "el Moment empieza donde empieza el tramo")
revisa(cerca(M.tiempoGrabado(enFinal: 2.5, p), 2.5), "a mitad del Moment, a mitad del tramo grabado")
revisa(cerca(M.tiempoGrabado(enFinal: 5, p), 2.8125), "al final del Moment, el final del tramo")
revisa(cerca(M.tiempoGrabado(enFinal: 50, p), 2.8125) && cerca(M.tiempoGrabado(enFinal: -1, p), 2.1875), "nunca se sale del tramo")
revisa(cerca(M.tiempoGrabado(enFinal: 1.0 / 30, p) - M.tiempoGrabado(enFinal: 0, p), 1.0 / 240), "cada cuadro del Moment (1/30 s) es un cuadro grabado (1/240 s)")
// Lo que Juan vio: una toma corta (o con pocos cuadros) se veía como un pedacito rápido. Ahora: toda duración grabada y todos
// los cuadros por segundo dan 5 s en pantalla, y nunca más rápido que la realidad.
var siempre5 = true, nuncaRapido = true
for fps in [24.0, 30, 60, 119.8, 120, 239.9, 240] {
    for dur in [0.4, 0.6, 1.0, 1.3, 2.0, 2.6, 3.7, 4.99, 5.0] {
        let q = M.plan(duracion: dur, tramo: M.tramoCentral(duracion: dur), fps: fps)
        if !cerca(q.duracionFinal, 5, 1e-6) { siempre5 = false; print("  no da 5 s: \(dur) s a \(fps) → \(q.duracionFinal)") }
        if q.factor < 1 || q.tramo.largo > dur + 1e-9 || q.tramo.inicio < -1e-9 { nuncaRapido = false }
    }
}
revisa(siempre5, "cualquier toma (0,4 a 5 s, de 24 a 240 cuadros): el Moment dura siempre 5 s")
revisa(nuncaRapido, "y nunca se acelera ni se sale de la toma")
let corta = M.plan(duracion: 0.6, tramo: M.tramoCentral(duracion: 0.6), fps: 240)
revisa(cerca(corta.tramo.largo, 0.6) && cerca(corta.factor, 5 / 0.6), "0,6 s grabados a 240: la toma entera, estirada ×8,3 hasta 5 s")
let pocos = M.plan(duracion: 1.0, tramo: M.tramoCentral(duracion: 1.0), fps: 30)
revisa(cerca(pocos.factor, 5) && cerca(pocos.duracionFinal, 5), "1 s grabado a 30 cuadros: ×5 hasta 5 s (antes salía 1 s en tiempo real)")
revisa(cerca(M.largoTramo(duracion: 5, fps: 240), 0.625) && cerca(M.largoTramo(duracion: 5, fps: 60), 2.5) && cerca(M.largoTramo(duracion: 0.3, fps: 240), 0.3), "el largo del tramo: 0,625 s a 240, 2,5 s a 60; la toma entera si es más corta")

// MARK: - Grabando

revisa(M.reloj(3.7) == "00:03" && M.reloj(72) == "01:12" && M.reloj(-1) == "00:00", "el reloj de la grabación: 00:03")
revisa(M.avance(2.5) == 0.5 && M.avance(9) == 1 && M.avance(-1) == 0, "el anillo del Moment: de 0 a 1 en 5 s")
revisa(M.segundos == 5, "un Moment dura 5 s")
revisa(M.etiquetaBoton(.foto, grabando: false) == "Tomar foto" && M.etiquetaBoton(.video, grabando: true) == "Parar y guardar el video", "el botón dice qué hace (VoiceOver)")

// Juan, 15-dic-2026: Moments primero, zoom de ×0,5 a ×3, el volumen como obturador y el tiempo que se detiene bajo el dedo.
revisa(M.tipoDeFabrica == .moments, "la Cámara abre en Moments")
revisa(M.topeVisible(.moments) == 3 && M.topeVisible(.foto) == 10, "en Moments el zoom llega a ×3; en Foto y Video, a ×10")
revisa(M.maximoDispositivo(maximo: 123, base: 2, tope: M.topeVisible(.moments)) == 6, "×3 visible con gran angular es el factor 6")
revisa(M.marcas(base: 2, maximoVisible: 3, tipo: .moments) == [0.5, 1, 2, 3], "Moments: ×0,5 · ×1 · ×2 · ×3")
revisa(M.marcas(base: 1, maximoVisible: 2.5, tipo: .moments) == [1, 2], "×3 no sale si la cámara no llega")
revisa(M.comoSeUsa(.moments, grabando: false) == "Toca: 5 s · o mantén y suelta · luego escoge tu Moment", "la línea chiquita de cómo se usa (los dos modos: toque y dejar presionado)")
revisa(M.comoSeUsa(.moments, grabando: true) == nil && M.comoSeUsa(.foto, grabando: false) == nil, "solo en Moments y sin grabar")
// Moments v3, T2: el Marcador del Moment manda el tramo (centrado en la marca, dentro de la toma). El volumen está en Pruebas/Obturador.
let tmk = M.tramoPorMarcador(marca: 2.5, duracion: 5, largo: 1.2)
revisa(cerca(tmk.inicio, 1.9) && cerca(tmk.fin, 3.1), "con marcador, el tramo queda centrado en él")
let tm0 = M.tramoPorMarcador(marca: 0.2, duracion: 5, largo: 1.2)
revisa(cerca(tm0.inicio, 0) && cerca(tm0.fin, 1.2), "una marca al principio no saca el tramo de la toma")
revisa(cerca(M.tramoPorMarcador(marca: 4.9, duracion: 5, largo: 1.2).fin, 5) && cerca(M.tramoPorMarcador(marca: 4.9, duracion: 5, largo: 1.2).largo, 1.2), "ni una marca al final")
revisa(cerca(M.tramoPorMarcador(marca: 0.5, duracion: 0.8, largo: 1.2).largo, 0.8), "en una toma más corta que el tramo, toda la toma")
revisa(cerca(M.tramoPorMarcador(marca: 2.5, duracion: 5).largo, 0.625), "de fábrica, el tramo del marcador es el de 5 s a 240")
let tq = M.Tramo(inicio: 1.7, fin: 2.9)
revisa(M.cuadroQuieto(tq) == 1.7, "mientras arrastra, la toma queda quieta donde empieza el tramo")
revisa(M.arranqueAlSoltar(M.plan(duracion: 5, tramo: tq, fps: 240)) == 0, "al soltar, arranca desde el principio del Moment, que es el principio del lento")
let tira = M.tiemposTira(duracion: 5)
revisa(tira.count == 100 && tira.first == 0 && cerca(tira[20], 1), "la tira del tiempo detenido: 20 cuadros chicos por segundo")
revisa(M.tiemposTira(duracion: 0).isEmpty && M.tiemposTira(duracion: 0.01).count == 1, "sin toma no hay tira; una toma cortísima, un cuadro")
revisa(M.cuadroDeTira(1.7, cuantos: 100) == 34 && M.cuadroDeTira(9, cuantos: 100) == 99 && M.cuadroDeTira(-1, cuantos: 100) == 0, "el cuadro quieto sale de la tira (el más cercano)")
revisa(M.cuadroDeTira(1, cuantos: 0) == nil, "sin tira, ninguno")

// Elegir el tramo (Juan, 16-dic-2026: «seleccionar entre diferentes fragmentos del video para el slow motion»): la tira de
// cuadros bajo la vista previa.
revisa(M.cuantasMiniaturas(ancho: 340) == 10 && M.cuantasMiniaturas(ancho: 100) == 5 && M.cuantasMiniaturas(ancho: 2000) == 14 && M.cuantasMiniaturas(ancho: 0) == 0, "la tira: un cuadro cada ~34 puntos, entre 5 y 14")
let mins = M.tiemposMiniaturas(cuantas: 10, duracion: 5)
revisa(mins.count == 10 && cerca(mins[0], 0.25) && cerca(mins[9], 4.75), "cada cuadro sale del centro de su casilla")
revisa(M.tiemposMiniaturas(cuantas: 10, duracion: 0).isEmpty && M.tiemposMiniaturas(cuantas: 0, duracion: 5).isEmpty, "sin toma o sin espacio, sin cuadros")
revisa(mins.allSatisfy { M.cuadroDeTira($0, cuantos: 100) != nil }, "y todos salen de la tira chica del tiempo detenido")

// Moments v3, T4 (Juan, 16-dic-2026: «tiene que verse mágico… Tiene que intervenir Alma y los cuatro fantásticos»): los tics
// del dedo (como una perilla), la línea de Alma en la isla y su brillo, que sube con el movimiento del dedo.
let tk1 = M.ticks(antes: 1.0, despues: 1.35)
revisa(tk1.cuantos == 3 && cerca(tk1.ancla, 1.3), "un tic por cada décima de segundo que cruza el dedo (de 1,0 a 1,35: tres)")
revisa(M.ticks(antes: tk1.ancla, despues: 1.38).cuantos == 0 && cerca(M.ticks(antes: tk1.ancla, despues: 1.38).ancla, 1.3), "entre décimas, ninguno (y el ancla no se mueve)")
let tk2 = M.ticks(antes: 1.3, despues: 1.19)
revisa(tk2.cuantos == 1 && cerca(tk2.ancla, 1.2), "hacia atrás también hace tic")
revisa(M.ticks(antes: 1.3, despues: 1.29).cuantos == 0 && M.ticks(antes: 1.3, despues: 1.31).cuantos == 0, "un dedo que tiembla en el mismo punto no zumba")
revisa(M.ticks(antes: 2, despues: 2.1).cuantos == 1 && M.ticks(antes: 0, despues: 3.8).cuantos == 38, "justo una décima es un tic; toda la barrita, uno por décima")
let ticRoto = M.ticks(antes: 1, despues: Double.nan), ticSinPaso = M.ticks(antes: 1, despues: 2, paso: 0)
revisa(ticRoto.cuantos == 0 && ticSinPaso.cuantos == 0 && ticRoto.ancla == 1, "un número roto o un paso de cero no hacen tic")
var ancla = 0.5, sentidos = 0
for k in 1 ... 100 { let r = M.ticks(antes: ancla, despues: 0.5 + Double(k) * 0.01); sentidos += r.cuantos; ancla = r.ancla }
revisa(sentidos == 10, "arrastrando despacio un segundo de la toma se sienten diez tics")
revisa(M.lineaAlma(.detenido, ancha: true) == "El tiempo se detiene…" && M.lineaAlma(.soltado, ancha: true) == "Mira…", "Alma en la isla: «El tiempo se detiene…» mientras el dedo arrastra y «Mira…» al soltar")
revisa(M.lineaAlma(.detenido, ancha: false) == "Se detiene…" && M.lineaAlma(.soltado, ancha: false) == "Mira…" && M.lineaAlma(.reposo, ancha: false) == "Tu Moment", "en la isla del iPhone, la frase corta (crece poco hacia los lados)")
for f in [M.FaseAlma.reposo, .detenido, .soltado] {
    for ancha in [false, true] {
        let l = M.lineaAlma(f, ancha: ancha)
        revisa(!l.isEmpty && !l.contains("\n") && l.count <= (ancha ? 24 : 12), "una sola línea y corta: «\(l)»")
    }
}
revisa(M.brilloAlma(.reposo) == 0 && M.brilloAlma(.reposo, velocidad: 9) == 0, "sin tocar el tramo, la roca de Alma respira como siempre")
revisa(cerca(M.brilloAlma(.detenido), M.brilloQuieto) && M.brilloQuieto > 0, "con el dedo quieto ya brilla un poco: tiene el tiempo")
revisa(M.brilloAlma(.detenido, velocidad: 1) > M.brilloAlma(.detenido, velocidad: 0.3) && M.brilloAlma(.detenido, velocidad: 0.3) > M.brilloAlma(.detenido), "su brillo sube con el movimiento del dedo")
revisa(M.brilloAlma(.detenido, velocidad: M.velocidadTope) == 1 && M.brilloAlma(.detenido, velocidad: 99) == 1, "nunca pasa de 1")
let brilloRoto = M.brilloAlma(.detenido, velocidad: Double.nan), brilloAtras = M.brilloAlma(.detenido, velocidad: -3)
revisa(brilloRoto == M.brilloQuieto && brilloAtras == M.brilloQuieto, "ni se rompe con un número raro")
revisa(M.brilloAlma(.soltado) > M.brilloQuieto && M.brilloAlma(.soltado) < 1, "al soltar, un destello corto")
revisa(cerca(M.velocidadTramo(antes: 1, despues: 1.5, segundos: 0.5), 1) && cerca(M.velocidadTramo(antes: 1.5, despues: 1, segundos: 0.5), 1), "la velocidad del tramo: segundos de la toma por segundo, hacia cualquier lado")
let pegados = M.velocidadTramo(antes: 1, despues: 1.1, segundos: 0), rota = M.velocidadTramo(antes: 1, despues: Double.nan, segundos: 0.1)
revisa(pegados <= 12.0001 && rota == 0, "dos avisos pegados no dan una velocidad enorme (ni un número roto)")
revisa(M.miraDura > 1 && M.miraDura < 4 && M.brilloCalma < 0.3, "«Mira…» se queda un momento y el brillo se calma pronto")

if fallos > 0 { print("\(fallos) fallaron"); exit(1) }
// MARK: - La cadencia: un cuadro grabado por cuadro del Moment (Juan, 24-dic-2026: «el slow motion nativo funciona casi perfecto»)

/// Los tiempos de una toma, redondeados a las marcas del archivo (600 por segundo, como los escribe el iPhone) o exactos.
func toma(_ fps: Double, _ segundos: Double, sueltos: Set<Int> = [], marcas: Double? = nil) -> [Double] {
    (0 ..< Int((segundos * fps).rounded())).filter { !sueltos.contains($0) }.map { k in
        let t = Double(k) / fps
        return marcas.map { (t * $0).rounded() / $0 } ?? t
    }
}
/// Los cuadros grabados que se ven en los 150 del Moment, con los tiempos en marcas de `escala` (como los guarda iOS).
func vistos(_ p: M.Plan, _ ts: [Double], escala: Double) -> [Int] {
    let ini = (p.tramo.inicio * escala).rounded() / escala, largo = (p.tramo.largo * escala).rounded() / escala
    return (0 ..< 150).map { M.cuadroEn(ini + Double($0) / 30 * largo / 5, tiempos: ts) }
}
func malos(_ v: [Int]) -> Int { zip(v, v.dropFirst()).filter { $1 - $0 != 1 }.count }

for (fps, seg) in [(240.0, 5.0), (240, 0.8), (120, 5), (120, 1.4), (60, 5), (60, 2.7)] {
    for marcas in [nil, 600.0, 2400] {
        let ts = toma(fps, seg, marcas: marcas)
        var peor = 0
        for k in 0 ..< 40 {
            let largo = M.largoTramo(duracion: seg, fps: fps)
            let t = M.moverTramo(inicio: Double(k) * 0.0137, largo: largo, duracion: seg)
            peor = max(peor, malos(vistos(M.plan(duracion: seg, tramo: t, fps: fps, tiempos: ts), ts, escala: Double(M.escalaTiempo))))
        }
        revisa(peor == 0, "\(Int(fps)) cuadros, toma de \(seg) s, marcas \(marcas.map { "1/\(Int($0))" } ?? "exactas"): 150 cuadros seguidos, ninguno repetido ni saltado, empiece donde empiece")
    }
}
// Antes: el promedio del archivo (232 por unos pocos sueltos) daba ×7 y el tramo caía en el borde.
let sueltos: Set<Int> = Set((0 ..< 1200).filter { $0 % 30 == 7 && $0 > 600 })
let ts232 = toma(240, 5, sueltos: sueltos)
let promedio = Double(ts232.count) / 5
revisa(promedio < 238 && M.factorLento(fps: promedio) == 7, "con unos cuadros sueltos el archivo dice \(Int(promedio)) y el lento pasaba a ×7")
let largo7 = M.largoTramo(duracion: 5, fps: promedio)
let pViejo = M.plan(duracion: 5, tramo: M.Tramo(inicio: 0.5, fin: 0.5 + largo7), fps: promedio)
let malosAntes = malos(vistos(pViejo, ts232, escala: 600))
let fpsBien = M.fpsParejo(archivo: promedio, camara: 240)
let pNuevo = M.plan(duracion: 5, tramo: M.Tramo(inicio: 0.5, fin: 1.125), fps: fpsBien, tiempos: ts232)
let malosAhora = malos(vistos(pNuevo, ts232, escala: Double(M.escalaTiempo)))
print("  saltos en los 150 cuadros: antes \(malosAntes), ahora \(malosAhora)")
revisa(malosAntes >= 15 && malosAhora == 0, "la misma toma: antes 15 saltos o más en 5 s, ahora ninguno")
revisa(fpsBien == 240 && M.fpsParejo(archivo: 239.76, camara: 0) == 240 && M.fpsParejo(archivo: 119.2, camara: 240) == 120 && M.fpsParejo(archivo: 0, camara: 120) == 120,
       "manda la cámara; si el archivo es de otra velocidad, manda el archivo")
// Un cuadro suelto cerca del tramo: se corre un poco para esquivarlo.
let ts1 = toma(240, 5, sueltos: [482])
let p1 = M.plan(duracion: 5, tramo: M.Tramo(inicio: 2, fin: 2.625), fps: 240, tiempos: ts1)
revisa(malos(vistos(p1, ts1, escala: Double(M.escalaTiempo))) == 0 && abs(p1.tramo.inicio - 2) <= M.holguraTramo + 0.01, "un cuadro que la cámara soltó al principio del tramo: se corre menos de 0,06 s y no se nota")
revisa(abs(p1.duracionFinal - 5) < 1e-9 && M.cadencia(inicio: p1.tramo.inicio, factor: p1.factor, tiempos: ts1) == (0, 0), "y sigue durando 5 s")
// Lo mínimo que se graba.
revisa(abs(M.minimoGrabado(fps: 240) - 0.725) < 1e-9 && abs(M.minimoGrabado(fps: 120) - 1.35) < 1e-9 && abs(M.minimoGrabado(fps: 60) - 2.6) < 1e-9, "por debajo se graba al menos 0,73 s a 240, 1,35 s a 120 y 2,6 s a 60")
revisa(M.minimoGrabado(fps: 30) == 5 && M.minimoGrabado(fps: 0) == 0, "nunca más de 5 s")
revisa(M.corteUtil(1, fps: 120) == 1.35 && M.corteUtil(3, fps: 120) == 3 && M.corteUtil(nil, fps: 120) == nil, "soltar antes: sirve lo que la cámara siguió grabando; soltar después, donde se soltó")
let repite = M.cadencia(inicio: 0, factor: 5, tiempos: toma(120, 1)), larga = toma(120, 1.35)
let pLarga = M.plan(duracion: 1.35, tramo: M.Tramo(inicio: 0, fin: 1.25), fps: 120, tiempos: larga)
print("  una presión de 1 s a 120: antes \(repite.repetidos) cuadros repetidos, ahora \(malos(vistos(pLarga, larga, escala: 24000)))")
revisa(repite.repetidos >= 25 && malos(vistos(pLarga, larga, escala: 24000)) == 0, "una presión de 1 s con poca luz ya no repite cuadros")

// Los formatos: entre iguales, el que estabiliza y no junta puntos.
let iguales = [M.Formato(ancho: 1920, alto: 1080, fps: 240, estabiliza: false, binado: true), M.Formato(ancho: 1920, alto: 1080, fps: 240, estabiliza: true, binado: true),
               M.Formato(ancho: 1920, alto: 1080, fps: 240, estabiliza: true), M.Formato(ancho: 1280, alto: 720, fps: 240, estabiliza: true)]
revisa(M.mejorFormato(iguales) == 2 && M.mejorFormato(iguales, zoom: 2) == 2, "entre formatos iguales: el estabilizado y con todos sus puntos")

print("Todo bien")
