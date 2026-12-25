// Pruebas de los efectos al grabar un Moment (Moments/MomentoEfectosReglas.swift; Moments v3, T3, Juan 16-dic-2026): la onda que
// sale del obturador y cruza la pantalla, lo cálido detrás de ella, el polvo dorado que gira hacia el centro sin taparlo,
// «Reducir movimiento» y el sonido propio de tiempo detenido (encima de la música, sin chasquidos ni saturar).
//   swiftc Moments/MomentoEfectosReglas.swift Pruebas/MomentoEfectos/main.swift -o /tmp/momento-efectos && /tmp/momento-efectos
// Las corre el robot en cada PR (testflight.yml, «Probar los efectos del Moment»).
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
func cerca(_ a: Double, _ b: Double, _ e: Double = 0.0001) -> Bool { abs(a - b) < e }
typealias E = MomentoEfectosReglas

// MARK: - El tiempo

revisa(E.golpe > 0.35, "el golpe llega después del toque corto (0,35 s): un toque no dispara la onda")
revisa(E.golpe <= 0.6 && E.ondaDura <= 0.8, "la onda nace pronto y cruza la pantalla en menos de un segundo")

// MARK: - La onda

let w = 390.0, h = 844.0
let obturador = E.Punto(x: 195, y: 760)
let lejos = E.radioFinal(desde: obturador, ancho: w, alto: h)
revisa(cerca(lejos, (195.0 * 195.0 + 760.0 * 760.0).squareRoot()), "la esquina más lejana del obturador (abajo al centro) es una de arriba")
revisa(cerca(E.radioFinal(desde: E.Punto(x: 0, y: 0), ancho: 300, alto: 400), 500), "desde una esquina, la lejana es la opuesta")
revisa(E.onda(E.golpe - 0.01, desde: obturador, ancho: w, alto: h) == nil, "antes del golpe no hay onda")
if let o = E.onda(E.golpe, desde: obturador, ancho: w, alto: h) {
    revisa(o.radio < 1 && o.opacidad < 0.01, "nace en el centro del obturador, todavía invisible")
} else { revisa(false, "la onda nace con el golpe") }
if let o = E.onda(E.golpe + E.ondaDura, desde: obturador, ancho: w, alto: h) {
    revisa(o.radio - o.ancho / 2 >= lejos - 0.001, "a su tiempo el anillo entero ya pasó la esquina más lejana")
    revisa(o.opacidad < 0.01, "y se apagó al salir")
} else { revisa(false, "la onda existe hasta su último instante") }
revisa(E.onda(E.golpe + E.ondaDura + 0.01, desde: obturador, ancho: w, alto: h) == nil, "después, no hay onda")
var antes = -1.0, crece = true, frena = true, pasoAntes = Double.infinity
for k in 0 ... 20 {
    guard let o = E.onda(E.golpe + E.ondaDura * Double(k) / 20, desde: obturador, ancho: w, alto: h) else { crece = false; break }
    if o.radio < antes { crece = false }
    if antes >= 0 { let paso = o.radio - antes; if paso > pasoAntes + 1e-9 { frena = false }; pasoAntes = paso }
    antes = o.radio
}
revisa(crece, "la onda siempre crece")
revisa(frena, "sale rápido y frena, como una onda de choque")
if let a = E.onda(E.golpe + 0.1, desde: obturador, ancho: w, alto: h), let b = E.onda(E.golpe + 0.6, desde: obturador, ancho: w, alto: h) {
    revisa(b.ancho > a.ancho && a.separacion > b.separacion, "el anillo se ensancha y su color separado se junta al viajar")
    revisa(a.opacidad > 0.5, "recién nacida se ve")
}
revisa(E.onda(E.golpe + 0.2, desde: obturador, ancho: w, alto: h, reducir: true) == nil, "con «Reducir movimiento» no hay onda")

// MARK: - Lo cálido y tenue detrás de la onda

let cerquita = E.Punto(x: 195, y: 700), arriba = E.Punto(x: 10, y: 10)
revisa(!E.pasoLaOnda(E.golpe - 0.1, por: cerquita, desde: obturador, ancho: w, alto: h), "antes del golpe la imagen está igual")
revisa(E.pasoLaOnda(E.golpe + 0.2, por: cerquita, desde: obturador, ancho: w, alto: h), "cerca del obturador la onda pasa primero")
revisa(!E.pasoLaOnda(E.golpe + 0.2, por: arriba, desde: obturador, ancho: w, alto: h), "arriba todavía no llega")
revisa(E.pasoLaOnda(E.golpe + E.ondaDura + 0.5, por: arriba, desde: obturador, ancho: w, alto: h), "tras la onda, toda la imagen queda tibia")
revisa(E.tinte(E.golpe - 0.01) == 0 && E.tinte(E.golpe + 0.01) == 1, "el tinte llega con la onda (la capa lo recorta a su radio)")
revisa(E.tinte(3, soltadoHace: E.sale) == 0 && E.tinte(3, soltadoHace: E.sale / 2) > 0, "al soltar el tinte se va en su tiempo")
revisa(E.tinte(E.golpe + 0.01, reducir: true) < 0.1 && E.tinte(E.golpe + E.fundidoQuieto, reducir: true) == 1, "con «Reducir movimiento» el tinte es un fundido")
revisa(E.tinteCalido <= 0.15 && E.tinteTenue <= 0.15, "cálido y tenue, sin tapar la imagen")

// MARK: - El polvo dorado

let ps = E.particulas()
revisa(ps.count == E.cuantas && E.cuantas >= 80 && E.cuantas <= 160, "unas 120 partículas")
revisa(ps == E.particulas(), "con semilla fija: las mismas en cada Moment")
revisa(ps != E.particulas(semilla: 7), "otra semilla, otro polvo")
revisa(ps.allSatisfy { $0.brillo >= 0.3 && $0.brillo <= 1 }, "el brillo va de 0,3 a 1")
let brillantes = ps.filter { $0.brillo > 0.75 }.count, tenues = ps.filter { $0.brillo < 0.5 }.count
revisa(brillantes > 0 && tenues > brillantes, "unas más brillantes, la mayoría tenues")
revisa(ps.allSatisfy { $0.giro > 0 }, "todas giran al mismo lado")
revisa(ps.allSatisfy { $0.giro < 0.3 && $0.caida < 0.06 }, "despacio, en cámara lenta")
revisa(ps.allSatisfy { $0.titileo > 2 }, "titilan despacio: nada de destellos (menos de 3 por segundo)")

var tapa = 0.0, maximo = 0.0, orilla = 0.0, sale = true
for p in ps {
    var r0 = E.poner(p, t: 0, intensidad: .visible).radio
    for k in 0 ... 1200 {
        let t = Double(k) * 0.05
        let q = E.poner(p, t: t, intensidad: .visible)
        if q.radio < 0.12 { tapa = max(tapa, q.alfa) }
        if q.radio > E.radioMax - 0.02 { orilla = max(orilla, q.alfa) }
        maximo = max(maximo, q.alfa)
        if q.radio < E.radioMin - 1e-9 || q.radio > E.radioMax + 1e-9 { sale = false }
        if k > 0, q.radio > r0 + 0.5 { if q.alfa > 0.05 { sale = false } }   // el salto al renacer va apagado
        r0 = q.radio
    }
}
revisa(tapa <= 0.1, "ninguna partícula tapa el centro: a menos de 0,12 del centro no pasan de 0,1")
revisa(orilla <= 0.05, "en la orilla nacen apagadas")
revisa(maximo > 0.6, "las más brillantes sí se ven (intensidad C)")
revisa(sale, "viven entre el centro claro y la orilla, y renacen sin verse")
if let p = ps.first {
    let a = E.poner(p, t: 0), b = E.poner(p, t: 1)
    revisa(b.radio < a.radio || b.radio > a.radio + 0.5, "caen hacia el centro")
    let ga = atan2(a.y, a.x), gb = atan2(b.y, b.x)
    var giro = gb - ga
    if giro < -Double.pi { giro += 2 * Double.pi }
    revisa(giro > 0 && giro < 0.5, "y giran despacio")
    revisa(E.poner(p, t: 5, reducir: true) == E.poner(p, t: 0, reducir: true), "con «Reducir movimiento» el polvo se queda quieto")
}
revisa(E.alfaRadial(0.5) > E.alfaRadial(0.15) && E.alfaRadial(0.5) > E.alfaRadial(1.1), "se ve más entre el centro y la orilla")
let s = E.poner(ps[3], t: 2, intensidad: .sutil).alfa, m = E.poner(ps[3], t: 2, intensidad: .medio).alfa, v = E.poner(ps[3], t: 2, intensidad: .visible).alfa
revisa(s <= m && m <= v, "A sutil · B medio · C más visible")
revisa(E.intensidad == .sutil, "el polvo va sutil: Juan eligió A · Sutil (16-dic-2026)")
revisa(E.vineta(0) == 0 && E.vineta(1) > E.vineta(0.6) && E.vineta(1, intensidad: .visible) <= 0.4, "la viñeta deja el centro claro y oscurece poco la orilla")
revisa(E.polvo(E.golpe) == 0 && E.polvo(E.golpe + E.polvoEntra) == 1, "el polvo entra tras el golpe")
revisa(E.polvo(4, soltadoHace: E.sale) == 0, "y se va al soltar")
revisa(E.vivo(1, soltadoHace: nil) && E.vivo(1, soltadoHace: 0.1) && !E.vivo(1, soltadoHace: E.sale), "la capa vive solo mientras hay efecto (sin bucle quieta)")

// MARK: - El sonido

revisa(E.puedeSonar(enLlamada: false, escuchando: false), "sin llamada suena")
revisa(!E.puedeSonar(enLlamada: true, escuchando: false) && !E.puedeSonar(enLlamada: false, escuchando: true),
       "en una llamada o con el Modo calle escuchando, calla (no toca la sesión de audio)")

// MARK: - El polvo quieto (escoger el Moment, T4)

let qQuieto = E.polvoQuieto(soltadoHace: nil)
revisa(qQuieto == E.Quieto(t: 0, cuanto: 1), "mientras el dedo tiene el tiempo, el polvo está quieto y entero")
let particulasQ = E.particulas()
revisa(particulasQ.allSatisfy { E.poner($0, t: E.polvoQuieto(soltadoHace: nil).t) == E.poner($0, t: 0) }, "quieto: cada partícula en su lugar")
let qA = E.polvoQuieto(soltadoHace: 0.3), qB = E.polvoQuieto(soltadoHace: 0.6)
revisa(qA.t > 0 && qB.t > qA.t && (qB.t - qA.t) > qA.t, "al soltar, el polvo gira y cada vez más rápido (el tiempo vuelve)")
revisa(qB.t / 0.6 > 1.5, "y más rápido que al grabar")
revisa(E.polvoQuieto(soltadoHace: 0).cuanto == 1 && qB.cuanto < qA.cuanto && qA.cuanto < 1, "se va de a poco")
revisa(E.polvoQuieto(soltadoHace: E.quietoSale).cuanto == 0 && E.polvoQuieto(soltadoHace: 9).cuanto == 0, "y a su tiempo ya no queda nada")
let giroQ = particulasQ.filter { let a = E.poner($0, t: 0), b = E.poner($0, t: qB.t); return a.alfa > 0.05 && b.alfa > 0.05 && (a.x != b.x || a.y != b.y) }
revisa(giroQ.count > 20, "las partículas que se ven se mueven al soltar")
let qR = E.polvoQuieto(soltadoHace: 0.2, reducir: true)
revisa(qR.t == 0 && qR.cuanto < 1 && E.polvoQuieto(soltadoHace: E.fundidoQuieto, reducir: true).cuanto == 0, "con «Reducir movimiento» no gira: solo se va")
revisa(E.quietoDura(reducir: false) == E.quietoSale && E.quietoDura(reducir: true) == E.fundidoQuieto && E.quietoSale <= 1, "la capa vive menos de un segundo después de soltar")
let qRoto = E.polvoQuieto(soltadoHace: Double.nan), qAntes = E.polvoQuieto(soltadoHace: -1)
revisa(qRoto == E.Quieto(t: 0, cuanto: 1) && qAntes.cuanto == 1 && qAntes.t == 0, "un reloj raro no lo rompe")

typealias S = E.Sonido
let sr = 8_000.0   // más chico para la prueba: la forma es la misma
let entrada = S.entrada(tasa: sr), bucle = S.bucle(tasa: sr), salida = S.salida(tasa: sr)
func pico(_ a: [Float]) -> Float { a.reduce(0) { max($0, abs($1)) } }
func fuerza(_ a: [Float], _ desde: Double, _ hasta: Double) -> Double {
    let i = max(0, Int(desde * sr)), j = min(a.count, Int(hasta * sr))
    guard j > i else { return 0 }
    return (a[i ..< j].reduce(0.0) { $0 + Double($1 * $1) } / Double(j - i)).squareRoot()
}
revisa(entrada.count == Int(S.entradaDura * sr) && bucle.count == Int(S.bucleDura * sr) && salida.count == Int(S.salidaDura * sr), "cada parte dura lo suyo")
revisa(pico(entrada) <= S.tope + 1e-6 && pico(bucle) <= S.tope + 1e-6 && pico(salida) <= S.tope + 1e-6, "nunca pasa del tope: encima de la música, sin saturar")
revisa(entrada.allSatisfy { $0.isFinite } && bucle.allSatisfy { $0.isFinite } && salida.allSatisfy { $0.isFinite }, "sin números rotos")
revisa(fuerza(entrada, 0, 0.1) < fuerza(entrada, 0.3, 0.45), "la subida en reversa crece")
revisa(abs(S.picoEn(entrada, tasa: sr) - E.golpe) < 0.06, "lo más fuerte es el golpe, cuando cae el golpe en la mano")
revisa(fuerza(entrada, E.golpe, E.golpe + 0.1) > 2 * fuerza(entrada, E.golpe - 0.1, E.golpe), "el golpe se siente sobre la subida")
revisa(fuerza(entrada, S.entradaDura - 0.2, S.entradaDura) < 0.05, "la cinta se frena hasta casi callar")
revisa(abs(entrada.first ?? 1) < 0.001 && abs(entrada.last ?? 1) < 0.001, "la entrada empieza y termina en silencio (sin chasquido)")
revisa(abs((bucle.first ?? 1) - (bucle.last ?? 1)) < 0.05, "el bucle se repite sin costura")
revisa(abs(fuerza(bucle, 0, S.latido) - fuerza(bucle, S.latido, 2 * S.latido)) < 0.01, "el latido es parejo: lento, cada 1,2 s")
revisa(fuerza(bucle, 0, S.bucleDura) < fuerza(entrada, E.golpe, E.golpe + 0.2), "mientras graba suena más bajo que el golpe")
revisa(abs(salida.last ?? 1) < 0.001 && fuerza(salida, 0, 0.15) > fuerza(salida, 0.4, 0.55), "el barrido de vuelta se apaga sin chasquido")


// MARK: - La campanita del Momento mágico

let campana = S.campana(tasa: 16_000)
func fuerza16(_ a: [Float], _ desde: Double, _ hasta: Double) -> Double {
    let i = max(0, Int(desde * 16_000)), j = min(a.count, Int(hasta * 16_000))
    guard j > i else { return 0 }
    return (a[i ..< j].reduce(0.0) { $0 + Double($1 * $1) } / Double(j - i)).squareRoot()
}
revisa(campana.count == Int(S.campanaDura * 16_000) && campana.allSatisfy { $0.isFinite }, "la campanita dura lo suyo, sin números rotos")
revisa(pico(campana) <= S.tope + 1e-6, "la campanita no pasa del tope")
revisa(abs(campana.first ?? 1) < 0.001 && abs(campana.last ?? 1) < 0.001, "empieza y termina sin chasquido")
revisa(S.campanaNotas.count == 2 && S.campanaSegunda > 0.05 && S.campanaSegunda < 0.3, "son dos notas, la segunda casi enseguida")
revisa(fuerza16(campana, 0.9, 1.3) < 0.3 * fuerza16(campana, 0, 0.3), "es corta: se apaga sola")

// MARK: - La ola de partículas (A + H, Juan 16-dic-2026)

typealias O = E.Ola
revisa(O.celda(ancho: 370) >= O.celdaMin && O.celda(ancho: 370) <= 3, "en el iPhone las partículas son diminutas (≤ 3 puntos)")
revisa(O.celda(ancho: 2000) == O.celdaMax && O.celda(ancho: 10) == O.celdaMin && O.celda(ancho: .nan) == O.celdaMin, "la celda tiene tope arriba y abajo")
let anchoI = 370.0, altoI = 493.0, cI = O.celda(ancho: anchoI)
let colsI = Int(anchoI / cI), filasI = Int(altoI / cI)
revisa(colsI * filasI > 15_000, "muchísimas partículas: más de 15 000 en la imagen del iPhone")
revisa(!O.tocaCuadro(ahora: 10, ultimo: nil, activo: false), "sin efecto no se toma ningún cuadro")
revisa(O.tocaCuadro(ahora: 10, ultimo: nil, activo: true) && !O.tocaCuadro(ahora: 10.01, ultimo: 10, activo: true)
       && O.tocaCuadro(ahora: 10 + 1 / O.cuadrosPorSegundo, ultimo: 10, activo: true), "con efecto, como mucho 20 cuadros por segundo")
revisa(O.cuadrosPorSegundo >= 15 && O.cuadrosPorSegundo <= 30, "los colores siguen a la imagen sin pesar")
let a1 = O.azar(3, 7), a2 = O.azar(3, 7), a3 = O.azar(4, 7)
revisa(a1 == a2 && a1 != a3 && [a1.0, a1.1, a1.2].allSatisfy { $0 >= 0 && $0 < 1 }, "el azar de cada celda es fijo y distinto entre celdas")
// Antes del golpe nada se mueve.
let antesGolpe = (0 ..< 200).map { O.particula($0 % colsI, $0 * 7 % filasI, celda: cI, ancho: anchoI, alto: altoI, t: E.golpe - 0.1) }
revisa(antesGolpe.allSatisfy { $0 == O.Estado() }, "antes del golpe ninguna partícula se mueve (se ve la imagen en vivo)")
// La ola nace abajo al centro: abajo se suelta antes que arriba.
func cuandoSuelta(_ q: Int, _ f: Int) -> Double? {
    for k in 0 ... 400 { let t = E.golpe + Double(k) * 0.005; if O.particula(q, f, celda: cI, ancho: anchoI, alto: altoI, t: t).suelta > 0.3 { return t } }
    return nil
}
if let abajo = cuandoSuelta(colsI / 2, filasI - 2), let arriba = cuandoSuelta(colsI / 2, 1), let esquina = cuandoSuelta(0, 0) {
    revisa(abajo < arriba && arriba <= esquina + 0.01, "la ola nace abajo al centro y sube")
    revisa(esquina - E.golpe <= O.cruza + 0.1, "y cruza toda la imagen en menos de un segundo")
} else { revisa(false, "la ola suelta las partículas a su paso") }
// Se mueven poco (partículas diminutas que se levantan, no vuelan fuera) y vuelven a su lugar.
var maxDesp = 0.0, vuelven = true
for k in 0 ..< 400 {
    let q = (k * 37) % colsI, f = (k * 53) % filasI
    for j in 0 ... 60 {
        let e = O.particula(q, f, celda: cI, ancho: anchoI, alto: altoI, t: E.golpe + Double(j) * 0.025)
        maxDesp = max(maxDesp, (e.dx * e.dx + e.dy * e.dy).squareRoot())
    }
    let borde = min(q, colsI - 1 - q, f, filasI - 1 - f)
    let tarde = O.particula(q, f, celda: cI, ancho: anchoI, alto: altoI, t: E.golpe + O.cruza + 2.5)
    if borde > 8, (tarde.dx * tarde.dx + tarde.dy * tarde.dy).squareRoot() > 0.05 * cI || tarde.suelta > 0.02 { vuelven = false }
}
revisa(maxDesp > 0.8 * cI, "la ola se ve: las partículas se levantan")
revisa(maxDesp < 3 * cI, "y se quedan cerca de su celda (el efecto vive dentro de la imagen)")
revisa(vuelven, "pasada la ola, cada partícula vuelve a su lugar y la imagen queda en vivo (salvo la orilla)")
// La orilla queda suelta mientras se graba; el centro no.
let orillaE = O.particula(0, filasI / 2, celda: cI, ancho: anchoI, alto: altoI, t: 4)
let centroE = O.particula(colsI / 2, filasI / 2, celda: cI, ancho: anchoI, alto: altoI, t: 4)
revisa(orillaE.suelta > 0.3 && centroE.suelta < 0.02, "mientras se graba, la orilla respira suelta y el centro queda en vivo")
// Al soltar todo se va.
let va0 = O.particula(colsI / 2, filasI - 3, celda: cI, ancho: anchoI, alto: altoI, t: E.golpe + 0.1, va: 0)
revisa(va0.suelta == 0 && va0.dx == 0 && va0.dy == 0, "al soltar (va 0) no queda nada")
revisa(O.lado(O.Estado(), celda: cI) >= cI && O.lado(O.Estado(suelta: 1), celda: cI) < 0.75 * cI, "quieta llena su celda; suelta se encoge y deja ver el hueco")
revisa(O.tokens.count == 3 && O.tokens.allSatisfy { $0.count == 4 } && O.tokens[0][0] == O.cruza && O.tokens[1][2] == E.golpe && O.tokens[1][3] == E.Magia.cruza,
       "el shader recibe los mismos números (una sola fuente)")

// MARK: - El Momento mágico en pantalla

typealias Mg = E.Magia
revisa(Mg.puede(ultima: nil, ahora: 1) && !Mg.puede(ultima: 1, ahora: 1.5) && Mg.puede(ultima: 1, ahora: 1 + Mg.espera), "nunca más de un mágico por segundo")
revisa(Mg.inicio(ahora: 0.2) == E.golpe + 0.1 && Mg.inicio(ahora: 2) == 2, "se ve desde que la capa está viva, si no, al momento")
revisa(Mg.vivo(0) && Mg.vivo(Mg.cola - 0.01) && !Mg.vivo(Mg.cola) && !Mg.vivo(-0.1), "dura su cola y se va")
let centroOro = O.particula(colsI / 2, filasI / 2, celda: cI, ancho: anchoI, alto: altoI, t: 3, m: 0.06)
let esquinaOro = O.particula(0, 0, celda: cI, ancho: anchoI, alto: altoI, t: 3, m: 0.06)
revisa(centroOro.oro > 0.5 && esquinaOro.oro < 0.05, "el oro nace en el centro de la imagen")
revisa(O.particula(0, 0, celda: cI, ancho: anchoI, alto: altoI, t: 3, m: Mg.cruza + 0.06).oro > 0.5, "y llega a las esquinas")
revisa(O.particula(colsI / 2, filasI / 2, celda: cI, ancho: anchoI, alto: altoI, t: 3, m: 3).oro < 0.02, "y se suelta despacio")
if let l0 = Mg.latido(0.4, 0), let l1 = Mg.latido(0.4, 1) {
    revisa(l0.radio > l1.radio && l0.radio <= 1.1 && l0.alfa > 0, "dos anillos dorados que laten, uno tras otro")
} else { revisa(false, "los dos anillos laten") }
revisa(Mg.latido(Mg.latidoDura + 0.2, 0) == nil && Mg.latido(0.1, 5) == nil, "los anillos se van")
let motasM = Mg.motas(semilla: 1)
revisa(motasM.count == Mg.cuantasMotas && motasM == Mg.motas(semilla: 1), "el polvo que sube: siempre el mismo con la misma semilla")
let subenM = motasM.compactMap { Mg.ponerMota($0, m: $0.sale + $0.vida / 2) }
revisa(subenM.count == motasM.count && subenM.allSatisfy { $0.dy < 0 && $0.alfa > 0 }, "las motas suben")
revisa(motasM.allSatisfy { Mg.ponerMota($0, m: $0.sale + $0.vida + 0.01) == nil && Mg.ponerMota($0, m: $0.sale - 0.01) == nil }, "y nacen cuando pasa el oro y se apagan")
revisa(Mg.dorado(0.3, r: 1, reducir: true) == Mg.dorado(0.3, r: 0, reducir: true) && Mg.dorado(0.3, r: 0, reducir: true) > 0, "con «Reducir movimiento», solo el oro parejo (sin viaje)")
revisa(Mg.brillo(0) > Mg.brillo(1) && Mg.brillo(0) <= 0.2, "el brillo del centro es suave y se va")

if fallos > 0 { print("\(fallos) fallaron"); exit(1) }
print("Todo bien")
