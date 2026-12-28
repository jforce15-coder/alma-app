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
vale(A.neblina > 0.2 && A.neblina < 0.5 && A.alto >= 360, "la neblina cubre la parte de abajo del cubo, no el cuerpo entero")
print(fallas == 0 ? "Escaneo: todo bien" : "Escaneo: \(fallas) fallas")
exit(fallas == 0 ? 0 : 1)
