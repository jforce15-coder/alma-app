import Foundation

var fallas = 0
func vale(_ c: Bool, _ q: String) { print((c ? "✓ " : "✗ ") + q); if !c { fallas += 1 } }

vale(EscaneoReglas.aviso([]) == nil, "sin avisos, no se dice nada")
vale(EscaneoReglas.aviso([.pocaLuz, .muyRapido, .muyLejos]) == .muyRapido, "uno a la vez: primero el que detiene la captura")
vale(EscaneoReglas.aviso([.sinCaja, .muyOscuro]) == .muyOscuro, "sin luz manda sobre la caja")
vale(EscaneoReglas.freno(conLidar: false, camaraNegada: true, libre: 0)?.contains("LiDAR") == true, "sin LiDAR se dice primero y se ofrecen las fotos")
vale(EscaneoReglas.freno(conLidar: true, camaraNegada: true, libre: nil)?.contains("Ajustes") == true, "sin permiso manda a Ajustes")
vale(EscaneoReglas.freno(conLidar: true, camaraNegada: false, libre: 1_000)?.contains("espacio") == true, "sin espacio no empieza")
vale(EscaneoReglas.freno(conLidar: true, camaraNegada: false, libre: nil) == nil, "si no se sabe el espacio, no se frena")
vale(EscaneoReglas.freno(conLidar: true, camaraNegada: false, libre: EscaneoReglas.espacioMinimo) == nil, "con todo listo, adelante")
vale(!EscaneoReglas.camaraSePego(lista: false, segundos: EscaneoReglas.esperaCamara - EscaneoReglas.pasoVigia), "la camara que tarda todavia se espera")
vale(EscaneoReglas.camaraSePego(lista: false, segundos: EscaneoReglas.esperaCamara), "la camara que no arranca se dice: nunca una espera sin fin")
vale(!EscaneoReglas.camaraSePego(lista: true, segundos: 600), "con la camara lista no se corta el escaneo por el reloj")
vale(EscaneoReglas.esperaCamara >= 8 && EscaneoReglas.esperaCamara <= 20 && EscaneoReglas.camaraPegada.contains("prueba otra vez"), "la espera de la camara es corta y dice que hacer")
vale(!EscaneoReglas.puedeTerminar(vueltas: 1, fotos: 5), "una vuelta con pocas fotos no alcanza")
vale(EscaneoReglas.puedeTerminar(vueltas: 1, fotos: 20), "una vuelta completa alcanza")
vale(!EscaneoReglas.puedeTerminar(vueltas: 0, fotos: 40), "media vuelta no alcanza")
vale(EscaneoReglas.puedeTerminar(vueltas: 0, fotos: 60), "muchas fotos alcanzan aunque la vuelta no cierre")
vale(EscaneoReglas.progreso(0.999) == "99 %" && EscaneoReglas.progreso(.nan) == "0 %" && EscaneoReglas.progreso(2) == "100 %", "el avance nunca dice 100 antes de tiempo ni se rompe")
let carpetas = EscaneoParte.allCases.flatMap { p in [true, false].map { EscaneoReglas.carpeta(p, enCurso: $0) } }
vale(Set(carpetas).count == carpetas.count, "cara y cuerpo, viejo y nuevo, nunca comparten carpeta")
vale(EscaneoParte.allCases.allSatisfy { $0.antes.count == 4 && $0.vueltas > 1 }, "cada parte dice cómo prepararse")
vale(EscaneoReglas.repasos.count >= 2 && EscaneoReglas.repasos.allSatisfy { $0 >= 2 && $0 <= 30 } && EscaneoReglas.repasos == EscaneoReglas.repasos.sorted(), "la limpieza se repasa más de una vez, unos segundos después de salir")
vale(EscaneoEntrada.inicio.parte == nil && EscaneoEntrada.repetir(.cara).parte == .cara, "repetir entra con la parte ya elegida; el inicio deja elegir")
vale(Set([EscaneoEntrada.inicio.id, EscaneoEntrada.repetir(.cara).id, EscaneoEntrada.repetir(.cuerpo).id]).count == 3, "cada entrada es distinta")
let R = EscaneoReglas.self
vale(R.carpetasQueBorra(.cuerpo, soloEnCurso: false, soloGuardado: false) == [R.carpeta(.cuerpo, enCurso: false), R.carpeta(.cuerpo, enCurso: true)], "borrar desde la pantalla del escaneo se lleva lo guardado y lo que quedó a medias")
vale(R.carpetasQueBorra(.cara, soloEnCurso: true, soloGuardado: false) == [R.carpeta(.cara, enCurso: true)], "al salir o fallar solo se borra lo que quedó a medias: el modelo guardado se queda")
vale(EscaneoParte.allCases.allSatisfy { R.carpetasQueBorra($0, soloEnCurso: false, soloGuardado: true) == [R.carpeta($0, enCurso: false)] }, "borrar desde el cubo de Health borra el modelo guardado y no toca un escaneo a medias")
vale(R.carpetasQueBorra(.cuerpo, soloEnCurso: true, soloGuardado: true) == [R.carpeta(.cuerpo, enCurso: true)], "si piden las dos cosas, gana lo más chico: nunca se borra el modelo de más")
vale(R.preguntaBorrar(.cuerpo).contains("cuerpo") && R.preguntaBorrar(.cara).contains("cara") && !R.preguntaBorrar(.cara).contains("cuerpo"), "la pregunta de borrar dice qué parte se borra")
vale(!R.tapada(ventanaAlFrente: true, appAlFrente: true, ventanas: 1, grabando: false), "con la ventana al frente y sin grabar, el cuerpo se ve")
vale(R.tapada(ventanaAlFrente: true, appAlFrente: true, ventanas: 1, grabando: true) && R.tapada(ventanaAlFrente: true, appAlFrente: true, ventanas: 3, grabando: true), "si la pantalla se graba o se duplica, se tapa siempre")
vale(R.tapada(ventanaAlFrente: false, appAlFrente: true, ventanas: 2, grabando: false), "en el iPad, la ventana que quedó atrás sigue tapada aunque Alma esté al frente en otra")
vale(!R.tapada(ventanaAlFrente: true, appAlFrente: true, ventanas: 2, grabando: false), "con dos ventanas, la que está al frente se ve")
vale(R.tapada(ventanaAlFrente: false, appAlFrente: false, ventanas: 1, grabando: false) && R.tapada(ventanaAlFrente: false, appAlFrente: false, ventanas: 2, grabando: false), "con Alma atrás, se tapa")
vale(!R.tapada(ventanaAlFrente: false, appAlFrente: true, ventanas: 1, grabando: false), "con una sola ventana, Alma al frente es esa ventana al frente")

// Tu avatar en Health
func cerca(_ a: Double, _ b: Double, _ e: Double = 1e-9) -> Bool { abs(a - b) <= e }
let A = AvatarReglas.self
vale(A.parte(hayCuerpo: false, hayCara: false) == nil, "sin escaneo, la portada invita como antes")
vale(A.parte(hayCuerpo: true, hayCara: true) == .cuerpo && A.parte(hayCuerpo: false, hayCara: true) == .cara, "el cuerpo manda; si solo hay cara, la cara")
vale(A.aLaVista(arriba: 300, abajo: 740, pantalla: 800) && A.aLaVista(arriba: -400, abajo: 40, pantalla: 800) && !A.aLaVista(arriba: -900, abajo: -460, pantalla: 800) && !A.aLaVista(arriba: 800, abajo: 1240, pantalla: 800), "el cubo está a la vista si algo de él cae en la pantalla")
vale(A.corre(tapada: false, aLaVista: true) && !A.corre(tapada: true, aLaVista: true) && !A.corre(tapada: false, aLaVista: false), "solo se dibuja y respira cuando de verdad se ve")
for p in EscaneoParte.allCases {
    let l = A.lejos(p), c = A.cerca(p), medio = tan(A.lente / 2 * Double.pi / 180)
    vale(c > 0.3 && c < l, "\(p.rawValue): de cerca queda más cerca que de lejos, y nunca dentro del modelo")
    vale(A.distancia(p, desde: l, pellizco: 0.2) == l && A.distancia(p, desde: l, pellizco: 50) == c, "\(p.rawValue): el pellizco nunca pasa de entero ni de cerca")
    vale(A.distancia(p, desde: l, pellizco: .nan) == l && A.distancia(p, desde: .infinity, pellizco: 1) == l && A.distancia(p, desde: l, pellizco: 0) == l, "\(p.rawValue): un pellizco roto deja el cuadro entero")
    vale(cerca(A.distancia(p, desde: l, pellizco: 1.5), max(c, l / 1.5)), "\(p.rawValue): abrir los dedos acerca lo mismo que crece el pellizco")
    vale(cerca(A.altura(p, distancia: l), 0.5) && cerca(A.altura(p, distancia: c), A.miraCerca(p)) && A.altura(p, distancia: .nan) == 0.5, "\(p.rawValue): de lejos mira al centro; de cerca, a donde toca")
    let pies: Double = A.altura(p, distancia: l) - l * medio, coronilla: Double = A.altura(p, distancia: l) + l * medio
    vale(pies <= 0 && coronilla >= 1, "\(p.rawValue): de lejos entra completo, de los pies a la coronilla")
}
let lejosC = A.lejos(.cuerpo), cercaC = A.cerca(.cuerpo), medioC = tan(A.lente / 2 * Double.pi / 180)
let cabezaDentro = stride(from: 0.0, through: 1.0, by: 0.05).allSatisfy { (f: Double) -> Bool in
    let d: Double = lejosC + (cercaC - lejosC) * f
    let arriba: Double = A.altura(.cuerpo, distancia: d) + d * medioC
    return arriba >= 1
}
vale(cabezaDentro, "al acercarse, la cabeza nunca se sale del cuadro")
let pecho: Double = A.altura(.cuerpo, distancia: cercaC) - cercaC * medioC
vale(pecho > 0.55 && pecho < 0.8, "de cerca llega hasta el pecho, no más abajo")
vale(A.esGiro(dx: 30, dy: 8) && A.esGiro(dx: -30, dy: 8) && !A.esGiro(dx: 8, dy: 30) && !A.esGiro(dx: 0, dy: 0) && !A.esGiro(dx: .nan, dy: 0), "de lado gira; de arriba abajo la página sigue bajando")
vale(cerca(A.giro(desde: 1, arrastre: 300, ancho: 300), 1 + Double.pi) && cerca(A.giro(desde: 1, arrastre: -150, ancho: 300), 1 - Double.pi / 2), "arrastrar el ancho del cubo es media vuelta, para los dos lados")
vale(A.giro(desde: 1, arrastre: 40, ancho: 0) == 1 && A.giro(desde: 1, arrastre: .nan, ancho: 300) == 1 && A.giro(desde: .nan, arrastre: 40, ancho: 300) == 0, "un arrastre roto no mueve el giro")
vale(A.velocidad(600, ancho: 300, quieto: true) == 0 && cerca(A.velocidad(150, ancho: 300, quieto: false), Double.pi / 2), "con Reducir movimiento no hay inercia")
vale(A.velocidad(1e9, ancho: 300, quieto: false) == A.velocidadMaxima && A.velocidad(-1e9, ancho: 300, quieto: false) == -A.velocidadMaxima && A.velocidad(.nan, ancho: 300, quieto: false) == 0, "la inercia tiene tope")
vale(A.giro(desde: 2, velocidad: 4, t: 0) == 2 && A.giro(desde: 2, velocidad: 4, t: -1) == 2, "al soltar, el giro sigue desde donde estaba")
let arranque: Double = (A.giro(desde: 2, velocidad: 4, t: 0.001) - 2) / 0.001
vale(cerca(arranque, 4, 0.02), "arranca a la velocidad del dedo")
let alFinal: Double = A.giro(desde: 2, velocidad: 4, t: A.inercia), casiAlFinal: Double = A.giro(desde: 2, velocidad: 4, t: A.inercia - 0.001)
vale(alFinal == A.giro(desde: 2, velocidad: 4, t: 60) && cerca(alFinal, 2 + 4 * A.inercia / 3), "se frena solo y ahí se queda")
vale(cerca(alFinal - casiAlFinal, 0, 1e-5), "llega a cero sin salto")
let sinDevolverse = stride(from: 0.0, to: A.inercia, by: 0.05).allSatisfy { (t: Double) -> Bool in
    A.giro(desde: 0, velocidad: -3, t: t + 0.05) <= A.giro(desde: 0, velocidad: -3, t: t)
}
vale(sinDevolverse, "la inercia nunca se devuelve")
vale(A.giro(desde: 2, velocidad: .nan, t: 1) == 2 && A.giro(desde: 2, velocidad: 4, t: .nan) == 2, "una inercia rota deja el giro quieto")
vale(A.ciclo == 3.6 && A.ciclo == RocaPulso.periodo, "respira con el mismo ritmo que la roca de Alma: 3,6 s")
vale(A.respira(0, quieto: false) == 1 && cerca(A.respira(A.ciclo / 2, quieto: false), 1.012) && cerca(A.respira(A.ciclo, quieto: false), 1, 1e-9), "el pulso va de 1 a 1,012 y vuelve")
let conLaRoca: Double = 1 + 0.012 * RocaPulso.fase(123.4)
vale(cerca(A.respira(A.ciclo / 4, quieto: false), 1.006) && cerca(A.respira(123.4, quieto: false), conLaRoca), "con la curva (1 − cos) / 2 de la roca")
let pulsoDentro = stride(from: -10.0, through: 10.0, by: 0.1).allSatisfy { (t: Double) -> Bool in
    let r: Double = A.respira(t, quieto: false)
    return r >= 1 && r <= 1.012 + 1e-12
}
vale(pulsoDentro, "el pulso nunca se sale de 1 a 1,012")
vale(A.respira(1.8, quieto: true) == 1 && A.respira(.nan, quieto: false) == 1, "con Reducir movimiento, quieto")

// En Health solo la silueta: el cuerpo en sombra, la neblina más arriba, y abre de perfil y hasta el pecho
vale(A.alto >= 360 && A.neblina > 0.5 && A.neblina < 0.7, "la neblina sube más de la mitad del cubo, sin taparlo entero")
let cintura: Double = A.neblinaLlega(.cuerpo, distancia: A.lejos(.cuerpo)), menton: Double = A.neblinaLlega(.cuerpo, distancia: A.cerca(.cuerpo))
vale(cintura > 0.5 && cintura < 0.65, "de lejos la neblina tapa de la cintura para abajo")
vale(menton > 0.75 && menton < 0.9, "de cerca aclara el pecho y deja la cabeza oscura")
let paradas = A.neblinaParadas
vale(paradas.count >= 3 && paradas.first?.en == 0 && paradas.first?.alfa == 0 && paradas.last?.en == 1 && paradas.last?.alfa == 1, "la neblina empieza en nada y termina tapando todo")
let sube = zip(paradas, paradas.dropFirst()).allSatisfy { (a, b) -> Bool in b.en > a.en && b.alfa > a.alfa }
vale(sube, "la neblina solo se espesa hacia abajo")
vale(A.silueta > 0 && A.silueta <= 0.1, "el cuerpo va en sombra, casi negro")
let conUnaLuz: Double = A.gris(A.silueta, luz: 1 + A.contra), conLasDos: Double = A.gris(A.silueta, luz: 1 + 2 * A.contra)
vale(cerca(A.gris(A.silueta, luz: 1), A.silueta, 1e-6) && A.gris(A.silueta, luz: 0) == 0, "con la luz pareja el cuerpo queda en su gris; sin luz, negro")
vale(conUnaLuz > A.silueta + 0.02 && conUnaLuz < conLasDos, "la luz de contra aclara apenas el borde")
vale(conLasDos < 0.2, "ni con las dos luces de contra deja de ser una sombra")
vale(A.gris(.nan, luz: 1) == 0 && A.gris(0.5, luz: .nan) == 0 && cerca(A.gris(2, luz: 9), 1) && A.gris(-1, luz: 1) == 0, "un gris roto no pinta de más")
let grados: Double = A.perfil * 180 / Double.pi
vale(grados >= 70 && grados <= 80, "abre de perfil, entre 70 y 80 grados")
vale(A.giroInicial(ancho: 0.6, fondo: 0.3) == A.perfil, "un modelo más ancho que hondo está de frente: se gira hasta el perfil")
vale(cerca(A.giroInicial(ancho: 0.3, fondo: 0.6), A.perfil - Double.pi / 2), "uno más hondo que ancho ya está de lado: apenas se acomoda")
vale(A.giroInicial(ancho: .nan, fondo: 0.3) == A.perfil && A.giroInicial(ancho: 0.4, fondo: 0.4) == A.perfil, "con medidas rotas o iguales, abre de perfil")
vale(EscaneoParte.allCases.allSatisfy { A.distanciaInicial($0) == A.cerca($0) }, "abre acercado, hasta el pecho")
// La portada de Health es el cubo a pantalla completa: la cámara se acomoda a la forma del cubo (ancho entre alto)
vale(cerca(A.forma(ancho: 393, alto: 852), 393.0 / 852.0) && cerca(A.forma(ancho: 852, alto: 393), 852.0 / 393.0), "la forma del cubo es su ancho entre su alto")
vale(A.forma(ancho: .nan, alto: 852) == 1 && A.forma(ancho: 393, alto: 0) == 1 && A.forma(ancho: -3, alto: 852) == 1 && A.forma(ancho: 1, alto: 1e9) == 0.25 && A.forma(ancho: 1e9, alto: 1) == 4, "con medidas rotas es cuadrado, y nunca se va a un extremo")
for p in EscaneoParte.allCases {
    let base = A.cuadro(p), medio = tan(A.lente / 2 * Double.pi / 180)
    vale([1.0, 1.44, 2.17, 4].allSatisfy { A.cuadro(p, forma: $0) == base } && A.lejos(p, forma: 2.17) == A.lejos(p) && A.cerca(p, forma: 2.17) == A.cerca(p), "\(p.rawValue): en un cubo cuadrado o más ancho se ve lo mismo que antes")
    vale([Double.nan, 0, -1, .infinity].allSatisfy { A.cuadro(p, forma: $0) == base }, "\(p.rawValue): con una forma rota, el cuadro de siempre")
    let enTodas = [0.25, 0.3, 0.46, 0.5, 0.69, 0.75, 1, 1.44, 2.17, 4].allSatisfy { (f: Double) -> Bool in
        let c = A.cuadro(p, forma: f), l: Double = A.lejos(p, forma: f), k: Double = A.cerca(p, forma: f)
        // A lo ancho entra lo que tiene que entrar; de cerca queda más cerca que de lejos.
        guard c.cerca * f >= A.anchoQueEntra(p).cerca - 1e-9, c.lejos * f >= A.anchoQueEntra(p).lejos - 1e-9, k > 0.3, k < l else { return false }
        guard c.cerca >= base.cerca, c.lejos >= base.lejos else { return false }
        // De lejos entra completo y el pellizco no se sale.
        let pies: Double = A.altura(p, distancia: l, forma: f) - l * medio
        guard pies <= 0, A.distancia(p, desde: l, pellizco: 50, forma: f) == k, A.distancia(p, desde: k, pellizco: 0.01, forma: f) == l else { return false }
        guard A.distanciaInicial(p, forma: f) == k, cerca(A.altura(p, distancia: k, forma: f), A.miraCerca(p)), cerca(A.altura(p, distancia: l, forma: f), 0.5) else { return false }
        return stride(from: 0.0, through: 1.0, by: 0.05).allSatisfy { (t: Double) -> Bool in
            let d: Double = l + (k - l) * t
            let arriba: Double = A.altura(p, distancia: d, forma: f) + d * medio
            // En un cuerpo la coronilla nunca se sale; una cara sola, de cerca, mira a su centro (como antes).
            return arriba.isFinite && (p != .cuerpo || arriba >= 1)
        }
    }
    vale(enTodas, "\(p.rawValue): de pie, acostado o en iPad, nada se corta: entra el ancho de cerca y entero de lejos, y la cabeza del cuerpo queda dentro")
    let angosto: Double = A.forma(ancho: 393, alto: 852)
    vale(A.cuadro(p, forma: angosto).cerca > base.cerca && cerca(A.cuadro(p, forma: angosto).cerca * angosto, A.anchoQueEntra(p).cerca), "\(p.rawValue): en un teléfono de pie la cámara se aleja lo justo para que entren los hombros")
    vale(A.distancia(p, desde: A.lejos(p), movida: false, forma: angosto) == A.distanciaInicial(p, forma: angosto), "\(p.rawValue): al girar el teléfono sin haberlo movido, vuelve a abrir como abre")
    let media: Double = (A.lejos(p, forma: angosto) + A.cerca(p, forma: angosto)) / 2
    vale(A.distancia(p, desde: media, movida: true, forma: angosto) == media && A.distancia(p, desde: 0.01, movida: true, forma: angosto) == A.cerca(p, forma: angosto) && A.distancia(p, desde: 99, movida: true, forma: angosto) == A.lejos(p, forma: angosto), "\(p.rawValue): si ya lo movieron, se queda donde estaba, dentro de lo que cabe")
}
let dePie: Double = A.forma(ancho: 393, alto: 852), cercaDePie: Double = A.cerca(.cuerpo, forma: dePie)
let cinturaDePie: Double = A.altura(.cuerpo, distancia: cercaDePie, forma: dePie) - cercaDePie * medioC
vale(cinturaDePie > 0.4 && cinturaDePie < 0.65, "en un teléfono de pie, de cerca se ve de la coronilla a la cintura")
let neblinaDePie: Double = A.neblinaLlega(.cuerpo, distancia: cercaDePie, forma: dePie), neblinaLejosDePie: Double = A.neblinaLlega(.cuerpo, distancia: A.lejos(.cuerpo, forma: dePie), forma: dePie)
vale(neblinaDePie > 0.75 && neblinaDePie < 0.95 && neblinaLejosDePie > 0.5 && neblinaLejosDePie < 0.65, "a pantalla completa la neblina sigue dejando la cabeza oscura de cerca y tapando de la cintura para abajo de lejos")
print(fallas == 0 ? "Escaneo: todo bien" : "Escaneo: \(fallas) fallas")
exit(fallas == 0 ? 0 : 1)
