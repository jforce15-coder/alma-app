// Pruebas del coach de Alma, «Flexibilidad guiada» (Alma/Health/CoachReglas.swift y CoachMovimientoReglas.swift): los ángulos, qué corrige y
// hacia qué lado, la paciencia de las frases, la marca sostenida, seguir a la misma persona y que el palito caiga donde el video.
// Corren solas, sin iOS:
//   swiftc Alma/Health/CoachReglas.swift Alma/Health/CoachMovimientoReglas.swift Pruebas/Cuerpo/RevisaCuerpo.swift Pruebas/Coach/main.swift -o /tmp/coach && /tmp/coach
// Las corre el robot en cada PR (testflight.yml, «Probar el coach»). Las poses y los números son inventados, de nadie.
import Foundation
#if canImport(SceneKit)
import SceneKit
import ImageIO
#endif

var fallas = 0
func vale(_ c: Bool, _ q: String) { print((c ? "✓ " : "✗ ") + q); if !c { fallas += 1 } }
func cerca(_ a: Double?, _ b: Double, _ e: Double = 1.5) -> Bool { a.map { abs($0 - b) <= e } ?? false }

typealias R = CoachReglas
func tanda(_ e: CoachEjercicio, _ l: CoachLado? = nil) -> CoachTanda { .init(ejercicio: e, lado: l) }
let dePie = CoachPose.muestra(.sentadilla, t: 0), base = CoachBase(dePie)!

/// Cambia una pose: mueve uniones (en 0 a 1).
func mueve(_ p: CoachPose, _ us: [CoachUnion], _ dx: Double, _ dy: Double = 0) -> CoachPose {
    var r = p
    for u in us { if let q = r.puntos[u] { r.puntos[u] = CoachPunto(q.x + dx, q.y + dy, q.confianza) } }
    return r
}
func confia(_ p: CoachPose, _ us: [CoachUnion], _ c: Double) -> CoachPose {
    var r = p
    for u in us { r.puntos[u]?.confianza = c }
    return r
}
/// La misma escena vista al revés (imagen volteada, mismas articulaciones).
func volteada(_ p: CoachPose) -> CoachPose { var r = p; r.puntos = p.puntos.mapValues { CoachPunto(1 - $0.x, $0.y, $0.confianza) }; return r }
/// Gira el tronco (cabeza, cuello y brazos) alrededor de la cadera: + hacia la derecha de la imagen.
func inclina(_ p: CoachPose, _ grados: Double) -> CoachPose {
    let c = p.puntos[.raiz]!, g = grados * .pi / 180
    var r = p
    for u in CoachUnion.allCases where ![.raiz, .caderaDerecha, .caderaIzquierda, .rodillaDerecha, .rodillaIzquierda, .tobilloDerecho, .tobilloIzquierdo].contains(u) {
        let q = p.puntos[u]!, x = q.x - c.x, y = q.y - c.y
        r.puntos[u] = CoachPunto(c.x + x * cos(g) - y * sin(g), c.y + x * sin(g) + y * cos(g), q.confianza)
    }
    return r
}
func peores(_ t: CoachTanda, _ p: CoachPose) -> [CoachFalla] { R.fallas(t, p, base).filter { $0.value >= 1 }.keys.sorted { $0.orden < $1.orden } }

// Los ángulos
vale(cerca(R.angulo(.init(0, 0), .init(1, 0), .init(1, 1)), 90, 0.01), "un ángulo recto mide 90")
vale(R.angulo(.init(1, 1), .init(1, 1), .init(0, 0)) == nil, "dos puntos en el mismo lugar no dan un ángulo inventado")
vale(cerca(R.inclinacion(dePie), 0, 0.1) && cerca(R.rodilla(dePie, .derecha), 177, 4), "de pie: tronco derecho y rodillas rectas")
vale(cerca(R.brazo(dePie, .derecha), 10) && cerca(R.brazo(CoachPose.muestra(.sentadilla, t: 1.1), .izquierda), 172), "el brazo colgando y el brazo arriba")
vale(cerca(R.codo(dePie, .derecha), 180, 0.1), "el codo estirado mide 180")
var ancha = dePie; ancha.proporcion = 0.5; ancha.puntos = dePie.puntos.mapValues { CoachPunto(($0.x - 0.5) * 2 + 0.5, $0.y) }
vale(cerca(R.inclinacion(inclina(dePie, 20)), -20, 0.1), "inclinada 20 grados se mide 20")
vale(cerca(R.frontal(ancha), R.frontal(dePie)!, 0.01), "la forma de la imagen (de pie, acostada) no deforma las medidas")

// Lo que se enseña es lo que se pide: la demostración llega a Excelente y sin nada que corregir
for t in CoachTanda.todas {
    let p = CoachPose.muestra(t.ejercicio, lado: t.lado, t: 4.1), v = R.valor(t, p, base) ?? 0
    vale(CoachNivel.de(v, t.ejercicio) == .excelente && peores(t, p).isEmpty, "la demostración de «\(t.nombre)» llega a Excelente (\(R.texto(v, t.ejercicio))) y no se corrige \(peores(t, p))")
    vale(R.colocado(t, CoachPose.muestra(t.ejercicio, lado: t.lado, t: 0)), "y empieza bien colocada")
}
vale(CoachPose.muestra(.lateral, lado: .derecha, t: 0).puntos.count == 19 && CoachPose.muestra(.piernas, t: 4.1).puntos.count == 19, "la demostración trae las 19 uniones")
var salta = 0.0
for t in CoachTanda.todas {
    var a = CoachPose.muestra(t.ejercicio, lado: t.lado, t: 0)
    for i in 1...328 {   // dos vueltas a 20 cuadros por segundo
        let b = CoachPose.muestra(t.ejercicio, lado: t.lado, t: Double(i) / 20)
        for u in CoachUnion.allCases { salta = max(salta, hypot(a.puntos[u]!.x - b.puntos[u]!.x, a.puntos[u]!.y - b.puntos[u]!.y)) }
        a = b
    }
}
vale(salta < 0.06, "la demostración se mueve sin saltos, también al repetir")

// Los movimientos son datos: los huesos no se estiran y todo cabe en el cuadro
var estira = 0.0, cabe = true
for t in CoachTanda.todas {
    let m = CoachMovimiento.de(t.ejercicio, lado: t.lado), e0 = CoachEsqueleto(m.postura(0), giro: m.giro)
    for i in 0...82 {
        let e = CoachEsqueleto(m.postura(Double(i) / 10), giro: m.giro), p = e.pose
        for (a, b) in [(CoachUnion.cuello, CoachUnion.raiz), (.hombroDerecho, .codoDerecho), (.codoIzquierdo, .munecaIzquierda), (.caderaDerecha, .rodillaDerecha), (.rodillaIzquierda, .tobilloIzquierdo)] {
            estira = max(estira, abs((e.uniones[a]! - e.uniones[b]!).largo - (e0.uniones[a]! - e0.uniones[b]!).largo))
        }
        if !p.puntos.values.allSatisfy({ $0.x > 0.05 && $0.x < 0.95 && $0.y > 0.01 && $0.y < 0.97 }) { cabe = false }
    }
}
vale(estira < 1e-9 && cabe, "los huesos no se estiran y la figura siempre cabe en su cuadro")

// Se mueve como un cuerpo de verdad (Pruebas/Cuerpo): topes, saltos, cierre del ciclo y pies que no resbalan
let porSegundo = 60.0
func cuadro(_ p: CoachPostura, _ piernas: CoachPiernas = CoachPiernas()) -> CuerpoCuadro {
    func g(_ a: CoachAngulo) -> Double { p[a] ?? a.dePie }
    func v(_ e: CoachEspacio) -> SIMD3<Double> { .init(e.x, e.y, e.z) }
    let e = CoachEsqueleto(p, piernas: piernas), d = e.direcciones, enPelvis = CoachEsqueleto.enPelvis
    // El codo se mide entre los dos huesos; doblado al revés sale negativo.
    func codo(_ a: CoachAngulo, _ b: CoachSegmento, _ c: CoachSegmento) -> Double { g(a) < 0 ? g(a) : RevisaCuerpo.entre(v(d[b]!), v(d[c]!)) }
    return CuerpoCuadro(
        angulos: [.columnaAdelante: g(.troncoAdelante) * (1 - enPelvis), .columnaDeLado: g(.troncoASuDerecha), .cuelloAdelante: g(.cabezaAdelante),
                  .hombroDerechoAfuera: g(.brazoDerechoAfuera), .hombroIzquierdoAfuera: g(.brazoIzquierdoAfuera), .hombroDerechoAdelante: g(.brazoDerechoAdelante), .hombroIzquierdoAdelante: g(.brazoIzquierdoAdelante),
                  .codoDerecho: codo(.codoDerecho, .brazoDerecho, .antebrazoDerecho), .codoIzquierdo: codo(.codoIzquierdo, .brazoIzquierdo, .antebrazoIzquierdo),
                  .caderaAdelante: g(.troncoAdelante) * enPelvis + g(.musloAdelante), .caderaAfuera: g(.musloAfuera), .rodilla: g(.rodilla), .tobillo: g(.rodilla) - g(.musloAdelante)],
        segmentos: Dictionary(uniqueKeysWithValues: d.map { ($0.key.rawValue, v($0.value)) }), cabeza: v(d[.cabeza]!),
        apoyados: ["pie derecho": v(e.uniones[.tobilloDerecho]!), "pie izquierdo": v(e.uniones[.tobilloIzquierdo]!)])
}
func vuelta(_ t: CoachTanda, alcance: Double = 1, piernas: CoachPiernas = CoachPiernas()) -> [CuerpoCuadro] {
    let m = CoachMovimiento.de(t.ejercicio, lado: t.lado)
    return (0..<Int((m.ciclo * porSegundo).rounded())).map { cuadro(m.postura(Double($0) / porSegundo, alcance: alcance), piernas) }
}
for t in CoachTanda.todas + [tanda(.encuadre)] {
    let mal = [CoachAdapta.minimo, 0.7, 1].flatMap { RevisaCuerpo.fallas(vuelta(t, alcance: $0), porSegundo: porSegundo) }
    vale(mal.isEmpty, "«\(t.nombre)» se mueve como un cuerpo de verdad \(mal) · \(RevisaCuerpo.resumen(vuelta(t), porSegundo: porSegundo))")
}
vale(RevisaCuerpo.fallas(vuelta(tanda(.sentadilla), piernas: CoachPiernas(muslo: 0.48, pierna: 0.38)), porSegundo: porSegundo).isEmpty, "con otras piernas (las de la figura 3D) los pies tampoco resbalan")
// El ritmo: bajar y subir toman de 1 a 2 segundos, o un poco más por ir despacio (American College of Sports Medicine, 2009, doi 10.1249/mss.0b013e3181915670)
for t in CoachTanda.todas {
    let c = CoachMovimiento.de(t.ejercicio, lado: t.lado).claves, i = c.firstIndex(where: \.honda)!, j = c.lastIndex(where: \.honda)!
    let baja = c[i].t - c[i - 1].t, sube = c[j + 1].t - c[j].t
    vale((1.0...2.5).contains(baja) && (1.0...2.5).contains(sube), "«\(t.nombre)» baja en \((baja * 10).rounded() / 10) s y sube en \((sube * 10).rounded() / 10) s: despacio y parejo")
}
// La cabeza estable y el codo que sigue al hombro
let agacha = vuelta(tanda(.sentadilla))
vale(RevisaCuerpo.cabecea(agacha) <= RevisaCuerpo.cabezaQuieta, "en la sentadilla la mirada sigue al frente (la cabeza se inclina \(Int(RevisaCuerpo.cabecea(agacha).rounded()))°)")
for (t, b, a) in [(tanda(.sentadilla), CoachSegmento.brazoDerecho, CoachSegmento.antebrazoDerecho), (tanda(.lateral, .derecha), .brazoIzquierdo, .antebrazoIzquierdo), (tanda(.lateral, .izquierda), .brazoDerecho, .antebrazoDerecho)] {
    let c = Array(vuelta(t).prefix(90)), tras = RevisaCuerpo.pico(c, a.rawValue, porSegundo: porSegundo) - RevisaCuerpo.pico(c, b.rawValue, porSegundo: porSegundo)
    vale(cerca(tras, CoachMovimiento.desfase, 0.03), "en «\(t.nombre)» el antebrazo sigue al brazo \(Int((tras * 1000).rounded())) ms después")
}
let suelta = vuelta(tanda(.piernas)), dobleCuello = suelta.map { $0.angulos[.cuelloAdelante]! }, dobleTronco = suelta.map { $0.angulos[.columnaAdelante]! }
vale(dobleCuello.firstIndex { $0 > 12.5 }! > dobleTronco.firstIndex { $0 > 22.4 }! && dobleCuello.lastIndex { $0 > 12.5 }! > dobleTronco.lastIndex { $0 > 22.4 }!, "al bajar hacia los pies la cabeza se suelta después del tronco, y al subir llega de última")

// Y la revisión sí encuentra lo que está mal
func rompe(_ n: Int = 100, _ que: (inout CuerpoCuadro) -> Void) -> [String] { var c = agacha; que(&c[n]); return RevisaCuerpo.fallas(c, porSegundo: porSegundo) }
vale(rompe { $0.angulos[.codoDerecho] = -5 }.contains { $0.contains("codoDerecho") && $0.contains("tope") }, "un codo doblado al revés se encuentra")
vale(rompe { $0.angulos[.columnaDeLado] = 34 }.contains { $0.contains("columnaDeLado") && $0.contains("tope") }, "una columna más doblada de lo normal se encuentra")
vale(rompe { $0.cabeza = SIMD3(1, 0, 0) }.contains { $0.contains("cabeza") && $0.contains("salta") }, "un hueso que salta un cuadro se encuentra")
let rebota = (0..<120).map { i -> CuerpoCuadro in   // va y vuelve parejo: la velocidad no cambia, el sentido sí
    let a = Double(i < 60 ? i : 120 - i) * .pi / 180, v = SIMD3(sin(a), cos(a), 0)
    return CuerpoCuadro(angulos: [:], segmentos: ["tronco": v], cabeza: v, apoyados: [:])
}
vale(RevisaCuerpo.fallas(rebota, porSegundo: porSegundo).contains("tronco da un tirón"), "un hueso que cambia de sentido de golpe se encuentra")
vale(rompe { $0.apoyados["pie derecho"]!.x += 0.02 }.contains { $0.contains("pie derecho resbala") }, "un pie que resbala 2 cm se encuentra")
vale(RevisaCuerpo.fallas(Array(agacha.prefix(200)), porSegundo: porSegundo).contains { $0.contains("no cierra") }, "un ciclo que no cierra se encuentra")
vale(rompe { $0.angulos[.rodilla] = .nan }.contains { $0.contains("rodilla") } && !RevisaCuerpo.fallas([], porSegundo: porSegundo).isEmpty, "un número roto o un movimiento vacío no pasan")
let onda = (0..<60).map { 5 * sin(Double($0) / 60 * 2 * .pi) }
vale(RevisaCuerpo.contrarrota(pelvis: onda, torso: onda.map { -$0 }) && !RevisaCuerpo.contrarrota(pelvis: onda, torso: onda), "al caminar, el torso gira al revés que la pelvis: si giran juntos, se encuentra")

// Alma se adapta: si la persona llega menos, baja un poco menos, y la meta sube de a poco
for t in CoachTanda.todas {
    let v = [0.35, 0.5, 0.65, 0.8, 1].map { CoachAdapta.valor(t, alcance: $0) }
    vale(zip(v, v.dropFirst()).allSatisfy { $0 < $1 }, "con más alcance, «\(t.nombre)» llega más lejos \(v.map { Int($0) })")
    let medio = (v[1] + v[3]) / 2
    vale(cerca(CoachAdapta.valor(t, alcance: CoachAdapta.alcance(para: medio, t)), medio, 0.5), "y se puede pedir una marca exacta")
}
let porDebajo = CoachPose.muestra(.lateral, lado: .derecha, t: 4.1, alcance: 0.5)
vale(peores(tanda(.lateral, .derecha), porDebajo).isEmpty, "con menos alcance, la demostración sigue bien hecha")
var ad = CoachAdapta(tanda(.lateral, .derecha))
vale(ad.alcance == 1 && ad.ritmo == 1, "la primera vez se enseña completo")
ad.mide(llega: 16)
var brusco = 0.0
for _ in 0..<200 { let a = ad.alcance; ad.avanza(0.05); brusco = max(brusco, abs(ad.alcance - a)) }
let vaA = CoachAdapta.valor(ad.tanda, alcance: ad.alcance)
vale(vaA > 16 && vaA < 20 && ad.ritmo < 1 && brusco < 0.01, "si llega a 16, Alma va a \(Int(vaA.rounded())): un poco más, más despacio y sin saltos")
ad.mide(llega: 24); for _ in 0..<200 { ad.avanza(0.05) }
vale(CoachAdapta.valor(ad.tanda, alcance: ad.alcance) > 25, "si mejora, la meta sube con ella")
ad.mide(llega: 0); ad.mide(llega: .nan)
vale(ad.meta > 0.6, "sin medida no cambia nada")
vale(CoachAdapta(tanda(.lateral, .derecha), antes: 1).alcance == CoachAdapta.minimo && CoachAdapta(tanda(.lateral, .derecha), antes: 90).alcance == 1, "nunca baja tan poco que no se entienda, ni pasa del movimiento completo")

// La figura 3D: direcciones y la tabla de huesos
let bajaEsq = CoachEsqueleto(CoachMovimiento.de(.lateral, lado: .derecha).postura(4))
vale(bajaEsq.direcciones.count == CoachSegmento.allCases.count && bajaEsq.direcciones.values.allSatisfy { abs($0.largo - 1) < 1e-9 }, "cada segmento de la figura 3D sabe hacia dónde apunta")
vale(bajaEsq.direcciones[.tronco]!.x < -0.49 && bajaEsq.direcciones[.brazoIzquierdo]!.y > 0.5, "inclinada a su derecha: el tronco va hacia su derecha y el brazo izquierdo, arriba")
let unreal = ["root", "pelvis", "spine_01", "spine_02", "spine_03", "spine_04", "spine_05", "neck_01", "neck_02", "head", "ik_foot_root", "ik_foot_l", "ik_foot_r", "ik_hand_gun"]
    + ["l", "r"].flatMap { l in ["clavicle", "upperarm", "upperarm_twist_01", "lowerarm", "lowerarm_twist_01", "hand", "index_01", "thigh", "thigh_twist_01", "calf", "calf_twist_02", "foot", "ball"].map { $0 + "_" + l } }
vale(CoachHueso.alcanza(unreal) && unreal.compactMap(CoachHueso.de).count == CoachHueso.estandar.count, "el esqueleto estándar de Unreal Engine 5 entra entero, y lo demás (dedos, giros, ayudas) se queda quieto")
vale(unreal.map({ "Armature|" + $0.uppercased() }).compactMap(CoachHueso.de).count == CoachHueso.estandar.count, "también con ruta o en mayúsculas")
let fam1 = ["Hips", "Spine", "Spine1", "Spine2", "Neck", "Head"] + ["Left", "Right"].flatMap { l in ["Shoulder", "Arm", "ForeArm", "Hand", "UpLeg", "Leg", "Foot", "ToeBase"].map { l + $0 } }
let fam3 = ["hips_joint", "spine_1_joint", "spine_7_joint", "neck_1_joint", "neck_2_joint", "head_joint"] + ["left", "right"].flatMap { l in ["shoulder_1", "arm", "forearm", "hand", "upLeg", "leg", "foot"].map { l + "_" + $0 + "_joint" } }
for (i, f) in [fam1, fam1.map { "mixamorig:" + $0 }, fam1.map { "root/a/" + $0 }, fam3].enumerated() { vale(CoachHueso.alcanza(f), "por nombre parecido, la familia de huesos \(i + 1)") }
vale(CoachHueso.de("LeftForeArm") == .segmento(.antebrazoIzquierdo) && CoachHueso.de("calf_r") == .segmento(.piernaDerecha) && CoachHueso.de("right_foot_joint") == .pie(.derecha), "cada hueso va a su segmento y a su lado")
vale(["LeftHandIndex1", "Cube", "", "neck_02", "ik_foot_l", "calf_twist_01_r", "hair_l"].allSatisfy { CoachHueso.de($0) == nil }, "lo que no es un hueso conocido no se mueve")
let arribaD = CoachEsqueleto(CoachMovimiento.de(.lateral, lado: .derecha).postura(4)).direcciones
vale(CoachHueso.de("clavicle_l") == .clavicula(.izquierda) && CoachHueso.de("RightShoulder") == .clavicula(.derecha) && CoachHueso.alza(.izquierda, arribaD) > 25 && CoachHueso.alza(.izquierda, arribaD) <= 28 && CoachHueso.alza(.derecha, arribaD) == 0, "la clavícula sube con el brazo, y solo la de ese lado")
vale(cerca(arribaD[.pelvis]!.x, 0, 1e-9), "al inclinarse de lado la pelvis no se ladea: los dos pies siguen en el piso")
vale(!CoachHueso.alcanza(unreal.filter { $0 != "calf_r" }) && !CoachHueso.alcanza([]), "si falta un hueso, la figura no se usa: sale la silueta")
let dobla = CoachEsqueleto(CoachMovimiento.de(.piernas).postura(4.2)).direcciones
vale((CoachHueso.columna(2, de: 3, dobla) - dobla[.tronco]!.unidad).largo < 1e-9 && CoachHueso.columna(0, de: 3, dobla).y > CoachHueso.columna(1, de: 3, dobla).y, "la columna se dobla de a poco, de la pelvis al tronco")
vale(CoachMuestraQue.toca(hayFigura: true, hayVideo: true) == .figura && CoachMuestraQue.toca(hayFigura: false, hayVideo: true) == .video && CoachMuestraQue.toca(hayFigura: false, hayVideo: false) == .silueta, "primero la figura 3D, luego el video, y si no hay, la silueta")

// El coach chiquito nunca tapa a la persona
var esq = CoachEsquina()
let marcos: [CoachEsquina.Lugar: R.Marco] = [.derecha: R.Marco(x: 280, y: 100, ancho: 100, alto: 160), .izquierda: R.Marco(x: 10, y: 100, ancho: 100, alto: 160)]
vale(esq.mira([.init(200, 300)], marcos: marcos, t: 0) == .derecha, "con la esquina libre, se queda a la derecha")
_ = esq.mira([.init(300, 150)], marcos: marcos, t: 1)
vale(esq.mira([.init(300, 150)], marcos: marcos, t: 1.5) == .izquierda, "si un brazo llega a esa esquina, se pasa a la otra")
_ = esq.mira([.init(300, 150), .init(50, 150)], marcos: marcos, t: 2)
vale(esq.mira([.init(300, 150), .init(50, 150)], marcos: marcos, t: 2.5) == nil, "si las dos están ocupadas, se quita")
_ = esq.mira([.init(200, 300)], marcos: marcos, t: 3)
vale(esq.mira([.init(200, 300)], marcos: marcos, t: 3.5) == nil && esq.mira([.init(200, 300)], marcos: marcos, t: 4.6) == .derecha, "y vuelve sin parpadear")

// Izquierda y derecha son las del cuerpo de la persona. De frente a la cámara, su derecha queda a la izquierda de la imagen.
let s = tanda(.sentadilla), abajo = CoachPose.muestra(.sentadilla, t: 4.1)
let aSuDerecha = inclina(abajo, -16), aSuIzquierda = inclina(abajo, 16)
vale(peores(s, aSuDerecha) == [.troncoDerecha], "se va a su derecha: se dice derecha")
vale(peores(s, aSuIzquierda) == [.troncoIzquierda], "se va a su izquierda: se dice izquierda")
vale(CoachFalla.troncoDerecha.frase.contains("derecha") && CoachFalla.troncoIzquierda.frase.contains("izquierda"), "y la frase dice el mismo lado")
vale(peores(s, volteada(aSuDerecha)) == [.troncoDerecha], "si la imagen llega volteada, la frase no cambia de lado")
let m1 = R.marcas(.troncoDerecha, aSuDerecha)
vale(m1.count == 1 && m1[0].union == .cuello && m1[0].hacia.x == 1, "la flecha la devuelve al centro (hacia la derecha de la imagen, su izquierda)")
let marco = R.Marco(x: 0, y: 0, ancho: 100, alto: 200)
vale(R.aPantalla(.init(0.2, 0.5), marco, espejo: true) == CoachVector(80, 100) && R.aPantalla(.init(0.2, 0.5), marco, espejo: false) == CoachVector(20, 100), "en espejo, su derecha queda a la derecha de la pantalla")

// Rodillas, brazos, cadera y peso
let adentro = mueve(mueve(abajo, [.rodillaDerecha], 0.07), [.rodillaIzquierda], -0.07)
vale(peores(s, adentro) == [.rodillasAdentro], "rodillas hacia adentro: se corrige")
let m2 = R.marcas(.rodillasAdentro, adentro)
vale(m2.contains(CoachMarca(union: .rodillaDerecha, hacia: .init(-1, 0))) && m2.contains(CoachMarca(union: .rodillaIzquierda, hacia: .init(1, 0))), "y cada rodilla tiene su flecha hacia afuera")
vale(R.marcas(.rodillasAdentro, volteada(adentro)).contains(CoachMarca(union: .rodillaDerecha, hacia: .init(1, 0))), "con la imagen volteada, las flechas también van hacia afuera")
var sinBrazos = abajo; let colgando = CoachPose.muestra(.sentadilla, t: 0)
for u in [CoachUnion.codoDerecho, .codoIzquierdo, .munecaDerecha, .munecaIzquierda] { let d = abajo.puntos[.cuello]!.y - colgando.puntos[.cuello]!.y; sinBrazos.puntos[u] = CoachPunto(colgando.puntos[u]!.x, colgando.puntos[u]!.y + d) }
vale(peores(s, sinBrazos) == [.brazosAbajo], "brazos abajo en la sentadilla: se corrige")
let ld = tanda(.lateral, .derecha), li = tanda(.lateral, .izquierda)
let alaDer = CoachPose.muestra(.lateral, lado: .derecha, t: 4.1), alaIzq = CoachPose.muestra(.lateral, lado: .izquierda, t: 4.1)
vale(cerca(R.inclinacion(alaDer), 30, 0.5) && cerca(R.inclinacion(alaIzq), -30, 0.5), "hacia su derecha es +30 y hacia su izquierda es -30")
vale(peores(ld, alaIzq).first == .otroLado && peores(li, alaDer).first == .otroLado, "si se inclina hacia el otro lado, se le dice")
vale(R.valor(ld, alaIzq, base) == 0, "y hacia el otro lado no suma")
let cad: [CoachUnion] = CoachUnion.allCases.filter { ![.rodillaDerecha, .rodillaIzquierda, .tobilloDerecho, .tobilloIzquierdo].contains($0) }
vale(peores(ld, mueve(alaDer, cad, 0.09)) == [.caderaCorrida], "la cadera se corre: «Deja la cadera quieta»")
vale(R.marcas(.caderaCorrida, mueve(alaDer, cad, 0.09))[0].hacia.x == -1, "y la flecha la devuelve hacia los pies")
let pl = tanda(.piernas), doblada = CoachPose.muestra(.piernas, t: 4.1)
vale(peores(pl, mueve(doblada, [.rodillaDerecha, .rodillaIzquierda], 0.09)) == [.rodillasDobladas], "rodillas dobladas al bajar: se corrige")
vale(peores(pl, dePie).contains(.dePerfil) && peores(s, CoachPose.muestra(.piernas, t: 0)).contains(.deFrente), "de frente cuando va de perfil, y al revés, se le pide girar")

// Poca confianza: ni se dibuja ni se juzga
let dudosa = confia(adentro, [.rodillaDerecha], 0.15)
vale(dudosa[.rodillaDerecha] == nil && R.fallas(s, dudosa, base)[.rodillasAdentro] == nil, "una rodilla que casi no se ve no se juzga")
vale(R.valor(s, confia(abajo, [.tobilloDerecho, .tobilloIzquierdo], 0.1), base) == nil, "sin tobillos no se inventa una medida")
vale(cerca(R.valor(s, confia(abajo, [.tobilloDerecho], 0.1), base), R.valor(s, abajo, base)!), "con un tobillo tapado se usa el otro")
vale(R.fallas(s, CoachPose(puntos: [:], proporcion: 1), base).isEmpty && CoachPose(puntos: [:], proporcion: 1).caja == nil, "sin cuerpo no hay nada que corregir")

// El palito cae donde el video: llena la vista, centrado y recortado
let tel = R.marcoLleno(proporcion: 0.75, ancho: 390, alto: 844)
vale(cerca(tel.alto, 844, 0.01) && cerca(tel.ancho, 633, 0.01) && cerca(tel.x, -121.5, 0.01), "en un teléfono de pie sobra a los lados y se recorta parejo")
let ipad = R.marcoLleno(proporcion: 4.0 / 3, ancho: 1180, alto: 820)
vale(cerca(ipad.ancho, 1180, 0.01) && cerca(ipad.alto, 885, 0.01) && cerca(ipad.y, -32.5, 0.01), "en un iPad acostado sobra arriba y abajo")
vale(R.aPantalla(.init(0.5, 0.5), tel, espejo: true) == CoachVector(195, 422), "el centro queda en el centro")
let ve = R.visible(tel, ancho: 390, alto: 844, espejo: true)
vale(cerca(ve.ancho, 390.0 / 633, 0.001) && cerca(ve.alto, 1, 0.001) && cerca(ve.x, 121.5 / 633, 0.001), "se sabe qué parte de la imagen se ve de verdad")
let corrida = R.visible(R.Marco(x: 0, y: 0, ancho: 200, alto: 100), ancho: 100, alto: 100, espejo: true)
vale(corrida.x == 0.5 && corrida.ancho == 0.5, "en espejo, lo que se ve a la izquierda de la pantalla es la derecha de la imagen")

// El encuadre
let todo = R.Marco(x: 0, y: 0, ancho: 1, alto: 1)
func escala(_ p: CoachPose, _ k: Double, _ dx: Double = 0) -> CoachPose { var r = p; r.puntos = p.puntos.mapValues { CoachPunto(0.5 + ($0.x - 0.5) * k + dx, 0.55 + ($0.y - 0.55) * k, $0.confianza) }; return r }
let bien = escala(dePie, 0.9)
vale(CoachEncuadre.mira(bien, visible: todo, luz: 0.5) == .bien, "completa y al centro: bien")
vale(CoachEncuadre.mira(nil, visible: todo, luz: 0.5) == .sinPersona && CoachEncuadre.mira(nil, visible: todo, luz: 0.02) == .pocaLuz, "sin nadie, se dice; a oscuras, se pide luz")
vale(CoachEncuadre.mira(escala(dePie, 1.3), visible: todo, luz: 0.5) == .atras && CoachEncuadre.mira(confia(bien, [.tobilloDerecho, .tobilloIzquierdo], 0.1), visible: todo, luz: 0.5) == .atras, "muy cerca o sin los pies: un paso atrás")
vale(CoachEncuadre.mira(escala(dePie, 0.4), visible: todo, luz: 0.5) == .cerca, "muy lejos: acércate")
vale(CoachEncuadre.mira(escala(dePie, 0.9, -0.25), visible: todo, luz: 0.5) == .izquierda, "corrida hacia su derecha: muévete a tu izquierda")
vale(CoachEncuadre.mira(escala(dePie, 0.9, 0.25), visible: todo, luz: 0.5) == .derecha, "corrida hacia su izquierda: muévete a tu derecha")
vale(CoachEncuadre.mira(volteada(escala(dePie, 0.9, -0.25)), visible: todo, luz: 0.5) == .izquierda, "con la imagen volteada se dice el mismo lado")

// Los puntos: sin temblor, sin saltos, y la misma persona
var suave = CoachSuave(), ultimo: CoachPose?, peor = 0.0
for i in 0..<60 {
    let ruido = (i % 2 == 0 ? 1.0 : -1.0) * 0.006, q = suave.pasa(mueve(dePie, CoachUnion.allCases, ruido, ruido), t: Double(i) / 15)
    if i > 20, let a = ultimo, let b = q { peor = max(peor, abs(a.puntos[.cuello]!.x - b.puntos[.cuello]!.x)) }
    ultimo = q
}
vale(peor < 0.006, "quieta, el temblor de la cámara baja a menos de la mitad")
let brinco = suave.pasa(mueve(dePie, [.munecaDerecha], 0.4), t: 4.0)!
vale(abs(brinco.puntos[.munecaDerecha]!.x - dePie.puntos[.munecaDerecha]!.x) < 0.02, "un salto imposible de un cuadro no se dibuja")
var mov = CoachSuave(), atraso = 0.0
for i in 0..<30 { let x = Double(i) * 0.02; if let q = mov.pasa(mueve(dePie, CoachUnion.allCases, x), t: Double(i) / 15), i > 10 { atraso = max(atraso, dePie.puntos[.cuello]!.x + x - q.puntos[.cuello]!.x) } }
vale(atraso < 0.03, "en movimiento el palito casi no se queda atrás")
let sinMuneca = confia(dePie, [.munecaDerecha], 0.05)
vale(mov.pasa(sinMuneca, t: 2.0)?[.munecaDerecha] != nil && mov.pasa(sinMuneca, t: 2.4)?[.munecaDerecha] == nil, "una unión que falta un instante no parpadea; si sigue faltando, se quita")
vale(mov.pasa(nil, t: 2.45) == nil, "sin persona no se dibuja nada")
let regreso = mov.pasa(escala(dePie, 0.9, 0.2), t: 5)!
vale(regreso.puntos[.cuello]! == escala(dePie, 0.9, 0.2).puntos[.cuello]!, "al volver aparece en su lugar, sin venir volando desde donde estaba")

var sigue = CoachSeguidor()
let yo = escala(dePie, 0.7, -0.15), otra = escala(dePie, 1.0, 0.25)
vale(sigue.elige([yo], t: 0) == yo && sigue.elige([otra, yo], t: 0.1) == yo && sigue.elige([yo, otra], t: 0.2) == yo, "si entra otra persona más grande, sigue a la misma")
vale(sigue.elige([otra], t: 0.5) == nil && sigue.elige([yo, otra], t: 1.0) == yo, "si se tapa un momento, no salta a la otra")
vale(sigue.elige([otra], t: 4) == otra, "si se fue de verdad, sigue a quien está")

// Corregir sin regañar
var cor = CoachCorrector()
vale(cor.lee([.rodillasAdentro: 1.5], t: 0) == nil && cor.lee([.rodillasAdentro: 1.5], t: 0.3) == nil && cor.lee([.rodillasAdentro: 1.5], t: 0.7) == .rodillasAdentro, "un error de un instante no se corrige; si sigue, sí")
var cambios = 0, previa = cor.actual
for i in 0..<60 { let r = cor.lee([.rodillasAdentro: i % 2 == 0 ? 0.9 : 1.1], t: 0.8 + Double(i) / 15); if r != previa { cambios += 1; previa = r } }
vale(cambios == 0, "justo en el límite no parpadea")
vale((0..<15).allSatisfy { cor.lee([.rodillasAdentro: 0.85], t: 4.8 + Double($0) / 100) == .rodillasAdentro } && cor.lee([.rodillasAdentro: 0.85], t: 5.6) == .rodillasAdentro, "casi corregido todavía no basta: se quita al estar bien de verdad")
_ = cor.lee([.rodillasAdentro: 0.2], t: 6); vale(cor.lee([.rodillasAdentro: 0.2], t: 6.5) == nil, "al corregirse, se quita")
var dos = CoachCorrector()
_ = dos.lee([.brazosAbajo: 2], t: 0); _ = dos.lee([.brazosAbajo: 2, .troncoDerecha: 2], t: 1); let uno = dos.lee([.brazosAbajo: 2, .troncoDerecha: 2], t: 1.7)
vale(uno == .brazosAbajo && dos.lee([.brazosAbajo: 2, .troncoDerecha: 2], t: 3.2) == .troncoDerecha, "una a la vez: la más importante espera su turno y pasa")
var pac = CoachPaciencia(), veces = 0
for i in 0..<900 where pac.toca("Abre las rodillas.", t: Double(i) / 15) { veces += 1 }
vale(veces == CoachUmbral.vecesIgual, "en un minuto la misma frase se dice como mucho \(CoachUmbral.vecesIgual) veces")

// La marca: lo sostenido, no un pico
var sos = CoachSostenido()
for i in 0..<15 { sos.lee(i == 7 ? 90 : 10, t: Double(i) / 15) }
vale(sos.mejor == 0, "en un segundo todavía no hay marca")
for i in 15..<60 { sos.lee(30, t: Double(i) / 15) }
vale(sos.mejor == 30, "un pico de un cuadro no cuenta; lo sostenido sí")
var hueco = CoachSostenido(); hueco.lee(40, t: 0); hueco.lee(40, t: 3)
vale(hueco.mejor == 0, "si no se vio en medio, no se da por sostenido")

// Una vuelta entera, con el reloj de la cámara (15 lecturas por segundo)
func corre(_ t: CoachTanda, desde: Double = 0, hasta: Double = 60, _ pose: (Double) -> CoachPose?) -> (CoachVuelta, [String], [CoachFalla]) {
    var v = CoachVuelta(t), dichas: [String] = [], corregidas: [CoachFalla] = []
    var i = 0
    while Double(i) / 15 < hasta, v.estado != .lista, v.estado != .rendida {
        let h = Double(i) / 15, r = v.lee(pose(h), t: h)
        if let d = r.decir { dichas.append(d) }
        if let f = r.falla, corregidas.last != f { corregidas.append(f) }
        i += 1
    }
    return (v, dichas, corregidas)
}
let quieta = CoachPose.muestra(.sentadilla, t: 0)
for t in CoachTanda.todas {
    let (v, d, c) = corre(t) { CoachPose.muestra(t.ejercicio, lado: t.lado, t: max(0, $0 - 1)) }
    vale(v.estado == .lista && v.midio < 9 && CoachNivel.de(v.mejor, t.ejercicio) >= .normal && c.isEmpty && d.first == t.empieza, "bien hecha: «\(t.nombre)» termina sola con marca (\(R.texto(v.mejor, t.ejercicio))) y sin correcciones \(c)")
}
let mal = corre(s) { h in h < 3 ? quieta : adentro }
vale(mal.0.estado == .lista && mal.0.mejor == 0 && mal.1.filter { $0 == CoachFalla.rodillasAdentro.frase }.count <= 3 && mal.2 == [.rodillasAdentro], "mal hecha todo el tiempo: se corrige pocas veces, termina sola y no se inventa una marca")
let arreglo = corre(s) { h in h < 3 ? quieta : h < 7 ? adentro : abajo }
vale(arreglo.0.mejor >= CoachUmbral.nivel(.sentadilla).excelente && arreglo.1.contains(CoachFalla.rodillasAdentro.frase), "si se corrige a tiempo, la marca cuenta")
let ida = corre(s) { h in h < 3 ? quieta : h < 8 ? nil : abajo }
vale(ida.0.estado == .lista && ida.0.midio < 7 && ida.1.contains(CoachVuelta.tePerdi), "si se pierde la persona, avisa, el reloj espera y al volver sigue")
let sola = corre(s) { h in h < 3 ? quieta : nil }
vale(sola.0.estado == .rendida && sola.0.mejor == 0, "si no vuelve, se para sola: nada espera para siempre")
vale(corre(pl) { _ in quieta }.0.estado == .rendida, "si nunca se pone de lado, se para sola")
let corta = corre(ld) { h in h < 3 ? CoachPose.muestra(.lateral, lado: .derecha, t: 0) : inclina(CoachPose.muestra(.lateral, lado: .derecha, t: 1.1), -8) }
vale(corta.1.filter { $0 == CoachFalla.pocoRecorrido.frase }.count == 1 && corta.0.estado == .lista, "si llega poco, una sola frase de ánimo y sin rojo")
vale(CoachFalla.pocoRecorrido.soloAnima && R.marcas(.pocoRecorrido, abajo).isEmpty, "el ánimo no pone nada en rojo")
var hablando = CoachVuelta(s), dichoEncima = false
for i in 0..<90 { if hablando.lee(i < 20 ? quieta : adentro, t: Double(i) / 15, callada: false).decir.map({ $0 != s.empieza }) ?? false { dichoEncima = true } }
vale(!dichoEncima, "si Alma ya está hablando, no se corrige encima")

// La ropa según el clima
vale(R.ropa(paraGrados: 24) == .calor && R.ropa(paraGrados: 38) == .calor, "24 grados o más: shorts y camiseta")
vale(R.ropa(paraGrados: 23) == .templado && R.ropa(paraGrados: 15) == .templado, "de 15 a 23: leggings y camiseta")
vale(R.ropa(paraGrados: 14) == .frio && R.ropa(paraGrados: -5) == .frio, "14 o menos: manga larga")
vale(R.ropa(paraGrados: 23.4) == .templado && R.ropa(paraGrados: 23.5) == .calor && R.ropa(paraGrados: 14.4) == .frio && R.ropa(paraGrados: 14.5) == .templado, "con decimales cuenta el grado redondo")
vale(R.ropa(paraGrados: nil) == .templado && R.ropa(paraGrados: .nan) == .templado && R.ropa(paraGrados: .infinity) == .templado, "sin dato del clima: leggings y camiseta")
vale(CoachRopa.allCases.map(\.textura) == ["coach-ropa-calor", "coach-ropa-templado", "coach-ropa-frio"], "cada ropa tiene su textura")

// La figura de Alma y sus tres ropas: la templada viene pintada en la figura; la de calor y la de frío, sueltas a su lado
let sueltas: Set<CoachRopa> = [.calor, .frio]
vale(CoachRopa.deLaFigura == .templado && CoachVestir.archivos == ["coach-alma.usdz", "coach-ropa-calor.jpg", "coach-ropa-frio.jpg"], "van tres archivos: la figura con su ropa templada, la de calor y la de frío")
vale(CoachVestir.toca(.calor, hay: sueltas) == .textura(.calor) && CoachVestir.toca(.frio, hay: sueltas) == .textura(.frio), "con calor o con frío se le pone su textura")
vale(CoachVestir.toca(.templado, hay: sueltas) == .deLaFigura && CoachVestir.toca(.templado, hay: sueltas).queda == .templado, "templado es la que trae la figura: vuelve a ella sin archivo aparte")
vale(CoachRopa.allCases.allSatisfy { CoachVestir.toca($0, hay: []) == .deLaFigura && CoachVestir.toca($0, hay: []).queda == .templado }, "si la textura no está o no se puede leer, se queda con la que trae: nunca sin ropa")
vale(CoachVestir.toca(.calor, hay: [.frio]) == .deLaFigura && CoachVestir.toca(.frio, hay: [.calor]) == .deLaFigura, "si falta la suya no se pone la de otro clima")
vale(CoachRopa.allCases.allSatisfy { CoachVestir.toca($0, hay: Set(CoachRopa.allCases)).queda == $0 }, "con todas las texturas queda puesta la que se pidió")
vale(CoachVestir.toca(R.ropa(paraGrados: 30), hay: sueltas).queda == .calor && CoachVestir.toca(R.ropa(paraGrados: 8), hay: sueltas).queda == .frio && CoachVestir.toca(R.ropa(paraGrados: nil), hay: sueltas).queda == .templado, "del clima a lo que se ve: 30 grados, shorts; 8, manga larga; sin dato, leggings y camiseta")

// La caída: una figura que no sirve no se enseña
let dedosAlma: [String] = ["middle", "index", "ring", "pinky", "thumb"].flatMap { d in ["01", "02", "03"].map { d + "_" + $0 } }
let ladoAlma: [String] = ["clavicle", "upperarm", "lowerarm", "hand", "thigh", "calf", "foot", "ball"] + dedosAlma
let huesosAlma: [String] = ["pelvis", "spine_01", "spine_02", "spine_03", "neck_01", "head"] + ladoAlma.map { $0 + "_l" } + ladoAlma.map { $0 + "_r" }
vale(huesosAlma.count == 52 && CoachHueso.alcanza(huesosAlma) && huesosAlma.compactMap(CoachHueso.de).count == 17, "los 52 huesos de la figura de Alma alcanzan: 17 se mueven y los dedos, la cabeza y las manos siguen a su papá")
vale(CoachMuestraQue.sirve(huesos: huesosAlma, caras: 20_000, conPiel: true, alto: 1.31), "la figura con sus huesos, su cuerpo, su piel y su alto se enseña")
vale(!CoachMuestraQue.sirve(huesos: huesosAlma.filter { $0 != "thigh_l" }, caras: 20_000, conPiel: true, alto: 1.31) && !CoachMuestraQue.sirve(huesos: [], caras: 20_000, conPiel: true, alto: 1.31), "sin un hueso que hace falta, no")
vale(!CoachMuestraQue.sirve(huesos: huesosAlma, caras: 0, conPiel: true, alto: 1.31) && !CoachMuestraQue.sirve(huesos: huesosAlma, caras: 20_000, conPiel: false, alto: 1.31), "sin cuerpo o con el cuerpo suelto de los huesos, tampoco: sería un esqueleto que no se ve")
let altosMalos: [Double] = [0, -1.3, .nan, .infinity, 1e-4]
vale(altosMalos.allSatisfy { !CoachMuestraQue.sirve(huesos: huesosAlma, caras: 20_000, conPiel: true, alto: $0) }, "sin un alto que se pueda medir, tampoco")
vale(CoachMuestraQue.toca(hayFigura: CoachMuestraQue.sirve(huesos: huesosAlma, caras: 0, conPiel: true, alto: 1.31), hayVideo: false) == .silueta, "y entonces sale lo que había: la silueta, nunca una pantalla vacía")

// Los archivos de la figura están en el repo, cada uno de menos de 3 MB y los tres de menos de 6 MB (la prueba corre desde la raíz)
let carpetaFigura = "Alma/Recursos/Coach/"
func pesa(_ archivo: String) -> Int { ((try? FileManager.default.attributesOfItem(atPath: carpetaFigura + archivo))?[.size] as? NSNumber)?.intValue ?? 0 }
let pesos: [Int] = CoachVestir.archivos.map(pesa), enCarpeta: [String] = (try? FileManager.default.contentsOfDirectory(atPath: carpetaFigura)) ?? []
vale(pesos.allSatisfy { $0 > 100_000 && $0 <= 3_000_000 } && pesos.reduce(0, +) <= 6_000_000, "la figura y sus ropas están en \(carpetaFigura) y pesan poco: \(pesos.map { $0 / 1000 }) KB")
vale(enCarpeta.sorted() == CoachVestir.archivos.sorted(), "en esa carpeta solo van los archivos finales: nada de material de trabajo")

// La cámara no se abre con la tapa puesta
vale(CoachPuerta.de(tapada: false, lleva: 0) == .abre && CoachPuerta.de(tapada: false, lleva: 60) == .abre, "sin la tapa, la cámara se abre")
vale(stride(from: 0.0, through: 120, by: 0.1).allSatisfy { CoachPuerta.de(tapada: true, lleva: $0) != .abre }, "con la tapa puesta, la cámara nunca se abre")
vale(CoachPuerta.de(tapada: true, lleva: 0.4) == .espera && CoachPuerta.de(tapada: true, lleva: 3) == .seQueda, "la tapa de la pregunta del permiso se espera un momento; si la persona se fue, no")

// Los niveles, los textos y lo que se guarda
for e in [CoachEjercicio.sentadilla, .lateral, .piernas] {
    let u = CoachUmbral.nivel(e)
    vale(0 < u.normal && u.normal < u.excelente && u.excelente < u.tope && CoachNivel.de(u.normal - 0.1, e) == .bajo && CoachNivel.de(u.normal, e) == .normal && CoachNivel.de(u.excelente, e) == .excelente, "los niveles de «\(e.nombre)» van en orden")
}
vale(R.simetria(derecha: 30, izquierda: 27) == "Los dos lados llegan parejo." && R.simetria(derecha: 20, izquierda: 32) == "Tu lado izquierdo llega 12° más.", "izquierda contra derecha, en palabras")
vale(CoachTexto.todas.allSatisfy { $0.count <= 100 && !$0.isEmpty } && Set(CoachTexto.todas).count == CoachTexto.todas.count, "las frases son cortas y no se repiten")
vale(CoachFalla.allCases.allSatisfy { CoachTexto.todas.contains($0.frase) } && CoachTanda.todas.allSatisfy { CoachTexto.todas.contains($0.empieza) }, "todo lo que se dice en vivo se arma antes: nada llega tarde")
let r1 = CoachResultado(ld, 28.44)
vale(r1.valor == 28.4 && r1.nivel == .excelente && r1.tanda == ld, "la marca se guarda con una décima y su nivel")
var h = CoachHistoria()
for i in 0..<80 { h = h.con(CoachSesion(fecha: Date(timeIntervalSince1970: Double(i) * 86400), resultados: [CoachResultado(ld, Double(i) / 4)])) }
vale(h.sesiones.count == CoachHistoria.tope && h.mejor(ld) == 19.8 && h.mejor(li) == nil, "se guardan las últimas \(CoachHistoria.tope) y se sabe la mejor de cada lado")
vale(h.con(CoachSesion(fecha: Date(), resultados: [])) == h, "una sesión vacía no se guarda")
let ida2 = try! JSONDecoder().decode(CoachHistoria.self, from: JSONEncoder().encode(h))
vale(ida2 == h, "lo guardado se vuelve a leer igual")
let claves = String(data: try! JSONEncoder().encode(h), encoding: .utf8)!
vale(!claves.contains("puntos") && !claves.contains("peso") && !claves.contains("foto"), "no se guardan puntos del cuerpo, peso ni fotos")
vale(CoachTexto.resultado(r1, antes: 20) == "Muy bien. Es tu mejor marca." && CoachTexto.resultado(CoachResultado(s, 0), antes: nil).contains("No pasa nada"), "al terminar se dice cómo fue, sin regañar")

#if canImport(SceneKit)
do {   // en la Mac: un muñeco de triángulos con el esqueleto de Unreal, para ver con qué nombres abre SceneKit los huesos de un USD
    let tronco: [(String, String, [Double])] = [("pelvis", "", [0, 0.9, 0]), ("spine_01", "pelvis", [0, 1, 0]), ("spine_02", "spine_01", [0, 1.1, 0]),
                                                ("spine_03", "spine_02", [0, 1.25, 0]), ("neck_01", "spine_03", [0, 1.4, 0]), ("head", "neck_01", [0, 1.5, 0])]
    let lado: [(String, String, [Double])] = [("clavicle", "spine_03", [0.05, 1.37, 0]), ("upperarm", "clavicle", [0.15, 1.34, 0]), ("lowerarm", "upperarm", [0.25, 1.1, 0]),
                                              ("hand", "lowerarm", [0.36, 0.93, 0]), ("thigh", "pelvis", [0.08, 0.88, 0]), ("calf", "thigh", [0.1, 0.48, 0]), ("foot", "calf", [0.1, 0.08, 0])]
    var todos = tronco
    for (l, x) in [("l", 1.0), ("r", -1.0)] { todos += lado.map { h in ("\(h.0)_\(l)", lado.contains { $0.0 == h.1 } ? "\(h.1)_\(l)" : h.1, [h.2[0] * x, h.2[1], h.2[2]]) } }
    func ruta(_ n: String) -> String { let papa = todos.first { $0.0 == n }!.1; return papa.isEmpty ? n : ruta(papa) + "/" + n }
    func donde(_ n: String) -> [Double] { todos.first { $0.0 == n }?.2 ?? [0, 0, 0] }
    func matriz(_ v: [Double]) -> String { "((1,0,0,0),(0,1,0,0),(0,0,1,0),(\(v[0]),\(v[1]),\(v[2]),1))" }
    let union = todos.map { "\"\(ruta($0.0))\"" }.joined(separator: ","), n = todos.count
    let junta = todos.map { matriz($0.2) }.joined(separator: ","), reposo = todos.map { h in matriz(zip(h.2, donde(h.1)).map { $0 - $1 }) }.joined(separator: ",")
    let puntos = todos.flatMap { h in [[0, 0, 0], [0.03, 0, 0], [0, 0.03, 0]].map { "(\(h.2[0] + $0[0]),\(h.2[1] + $0[1]),\(h.2[2] + $0[2]))" } }.joined(separator: ",")
    let usda = """
    #usda 1.0
    ( defaultPrim = "Alma"
      metersPerUnit = 1
      upAxis = "Y" )
    def SkelRoot "Alma" ( prepend apiSchemas = ["SkelBindingAPI"] )
    {
        def Skeleton "Esqueleto"
        {
            uniform token[] joints = [\(union)]
            uniform matrix4d[] bindTransforms = [\(junta)]
            uniform matrix4d[] restTransforms = [\(reposo)]
        }
        def Mesh "Cuerpo" ( prepend apiSchemas = ["SkelBindingAPI", "MaterialBindingAPI"] )
        {
            int[] faceVertexCounts = [\(Array(repeating: "3", count: n).joined(separator: ","))]
            int[] faceVertexIndices = [\((0..<n * 3).map(String.init).joined(separator: ","))]
            rel material:binding = </Alma/Ropa>
            point3f[] points = [\(puntos)]
            matrix4d primvars:skel:geomBindTransform = \(matriz([0, 0, 0]))
            int[] primvars:skel:jointIndices = [\((0..<n * 3).map { "\($0 / 3),0,0,0" }.joined(separator: ","))] ( elementSize = 4
                interpolation = "vertex" )
            float[] primvars:skel:jointWeights = [\((0..<n * 3).map { _ in "1,0,0,0" }.joined(separator: ","))] ( elementSize = 4
                interpolation = "vertex" )
            rel skel:skeleton = </Alma/Esqueleto>
            uniform token subdivisionScheme = "none"
        }
        def Material "Ropa"
        {
            token outputs:surface.connect = </Alma/Ropa/Luz.outputs:surface>
            def Shader "Luz"
            {
                uniform token info:id = "UsdPreviewSurface"
                color3f inputs:diffuseColor = (0.5, 0.5, 0.5)
                token outputs:surface
            }
        }
    }
    """
    let u = FileManager.default.temporaryDirectory.appendingPathComponent("muneco-coach.usda")
    try! usda.write(to: u, atomically: true, encoding: .utf8)
    var nombres: [String] = [], piel = false, telas: [String] = [], codo: SCNNode?, hombro: SCNNode?
    if let e = try? SCNScene(url: u, options: nil) {
        e.rootNode.enumerateHierarchy { x, _ in
            if let q = x.name { nombres.append(q) }
            telas += x.geometry?.materials.compactMap(\.name) ?? []
            if x.name.flatMap(CoachHueso.de) == .segmento(.brazoIzquierdo) { hombro = x }
            if x.name.flatMap(CoachHueso.de) == .segmento(.antebrazoIzquierdo) { codo = x }
        }
        e.rootNode.enumerateHierarchy { x, _ in if let k = x.skinner, let h = hombro { piel = piel || k.bones.contains { $0 === h } } }
        if let h = hombro, let c = codo {
            vale(simd_distance(h.simdWorldPosition, simd_float3(0.15, 1.34, 0)) < 0.01, "el hueso está donde dice el modelo")
            h.simdWorldOrientation = simd_quatf(angle: .pi, axis: simd_float3(0, 0, 1)) * h.simdWorldOrientation
            vale(simd_distance(c.simdWorldPosition, simd_float3(0.05, 1.58, 0)) < 0.01, "al girar el hombro, el codo lo sigue")
        }
    }
    vale(CoachHueso.alcanza(nombres), "SceneKit abre el esqueleto de Unreal y salen los huesos que hacen falta: \(nombres)")
    vale(piel, "la piel va pegada a esos mismos huesos")
    vale(telas.contains { $0.lowercased().contains("ropa") }, "el material de la ropa conserva su nombre: \(telas)")
}
do {   // en la Mac: la figura de Alma de verdad, la que va en la app, abierta como la abre CoachFigura
    let u = URL(fileURLWithPath: carpetaFigura + CoachMuestraQue.archivoFigura + ".usdz")
    var nombres: [String] = [], caras = 0, conPiel = false, conColor = false, donde: [String: simd_float3] = [:]
    let e = try? SCNScene(url: u, options: nil)
    vale(e != nil, "SceneKit abre la figura de Alma (\(u.lastPathComponent))")
    e?.rootNode.enumerateHierarchy { x, _ in
        if let q = x.name { nombres.append(q); donde[q.split(separator: "/").last.map(String.init) ?? q] = x.simdWorldPosition }
        caras += x.geometry?.elements.reduce(0) { $0 + $1.primitiveCount } ?? 0
        for m in x.geometry?.materials ?? [] where m.name?.lowercased().contains("ropa") ?? false { conColor = conColor || m.diffuse.contents != nil }
    }
    e?.rootNode.enumerateHierarchy { x, _ in if let k = x.skinner { conPiel = conPiel || k.bones.contains { $0.name.flatMap(CoachHueso.de) == .segmento(.pelvis) } } }
    let cuello = donde["neck_01"] ?? simd_float3(), tobillo = donde["foot_r"] ?? simd_float3(), punta = donde["ball_r"] ?? simd_float3(), brazoIzq = donde["upperarm_l"] ?? simd_float3()
    vale(CoachMuestraQue.sirve(huesos: nombres, caras: caras, conPiel: conPiel, alto: Double(cuello.y - tobillo.y)), "la figura de Alma sirve: sus huesos, \(caras) caras con piel y \(cuello.y - tobillo.y) m del tobillo al cuello")
    vale(huesosAlma.allSatisfy { donde[$0] != nil }, "trae los 52 huesos que la prueba da por sabidos")
    vale(abs(cuello.y - 1.395) < 0.01 && abs(tobillo.y - 0.086) < 0.01 && punta.z > tobillo.z + 0.05 && brazoIzq.x > 0.1, "está derecha, con los pies en el piso, mirando al frente y con su izquierda a su izquierda")
    vale(conColor, "el material de la ropa trae pintada la ropa templada")
    for r in CoachRopa.allCases where r != .deLaFigura {
        let f = CGImageSourceCreateWithURL(URL(fileURLWithPath: carpetaFigura + r.textura + ".jpg") as CFURL, nil).flatMap { CGImageSourceCreateImageAtIndex($0, 0, nil) }
        vale(f?.width == 2048 && f?.height == 2048, "la textura de \(r.rawValue) se puede leer y mide lo mismo que la de la figura")
    }
}
#endif

print(fallas == 0 ? "OK" : "\(fallas) fallas")
exit(fallas == 0 ? 0 : 1)
