import Foundation

// Tu cara en 3D se perfecciona y no se cambia: el molde, las tomas que se suman, lo ajeno que no entra, deshacer y lo guardado.
// MARK: El molde
vale(molde.forma.puntos.count < 60_000 && molde.centro.count > 1_000 && otroMolde.forma.puntos.count < 60_000, "el molde sale de los avatares que ya trae la app, liviano")
vale(CaraZona.allCases.allSatisfy { z in molde.zona.contains(z) } && (molde.forma.puntos.map(\.y).min() ?? 0) > -0.2, "el molde es una cabeza con sus cinco zonas, sin el resto del cuerpo")
vale(CaraMolde(cuerpo: FiguraMalla()) == nil, "sin cuerpo no hay molde, y no se cae")

// MARK: Sumar (Juan: «se van sumando y perfeccionando»)
let casi: Set<CaraZona> = [.centro, .mandibula, .frente, .izquierda, .derecha]
let solo = CaraJunta(puntos: molde.forma.puntos, visto: [], tomas: [], lugares: [CaraLugar()])
guard let una = CaraSuma.junta([tomas[0]], molde: molde), let cuatro = CaraSuma.junta(Array(tomas.prefix(4)), molde: molde) else { print("✗ las tomas se suman"); exit(1) }
let e0 = error(solo, yo, casi), e1s = tomas.prefix(4).compactMap { CaraSuma.junta([$0], molde: molde) }.map { error($0, yo, casi) }, e4 = error(cuatro, yo, casi)
print("  el molde solo: \(e0) mm · una toma: \(e1s) mm · cuatro: \(e4) mm")
vale(e1s.allSatisfy { $0 < e0 * 0.6 }, "una toma ya acerca el molde a la persona")
vale(e1s.count == 4 && e1s.allSatisfy { e4 < $0 * 0.92 }, "cuatro tomas con grano acercan más que cualquiera de ellas sola")
let escalaUna = Double(una.lugares.first?.escala ?? 0)
vale(abs(escalaUna - 1.0526) < 0.02, "el tamaño de verdad lo pone la toma, no el molde")
let alReves = CaraSuma.junta(tomas.prefix(4).reversed(), molde: molde)
vale(alReves.map { separados($0, cuatro) < 1e-5 } ?? false, "el orden de las tomas da igual")
vale(zip(una.puntos, molde.forma.puntos).allSatisfy { CaraCuenta.largo($0 - $1) <= CaraSuma.tope + 0.001 }, "una sola toma tiene tope: no puede llevarse el molde a otro lado")

// MARK: Deshacer
let nueva = tomas[4], cinco = CaraSuma.junta(Array(tomas.prefix(5)), molde: molde), deshecha = CaraSuma.junta(Array((Array(tomas.prefix(4)) + [nueva]).dropLast()), molde: molde)
vale(cinco.map { separados($0, cuatro) > 1e-5 } ?? false && deshecha.map { separados($0, cuatro) == 0 } ?? false, "deshacer la última devuelve exactamente lo de antes")
let muchas = (0..<CaraSuma.guardaMax).map { k -> CaraToma in var t = tomas[k % 5]; t.calidad = 0.3 + Float(k) * 0.05; return t }
vale(CaraSuma.cuentan(muchas).count == CaraSuma.usa && CaraSuma.cuentan(muchas).allSatisfy { $0.calidad > 0.39 } && CaraSuma.guardaMax > CaraSuma.usa, "cuentan las mejores tomas, y se guarda alguna de más para poder deshacer")

vale(CaraSuma.sobra(muchas) == 0 && CaraSuma.sobra(Array(muchas.dropLast())) == nil, "al pasar del tope sale la peor de antes, que ya no contaba")

// MARK: Lo ajeno y lo roto no se suman
vale(sirve(CaraSuma.revisa(tomas[4], molde: molde, base: cuatro)) == nil && sirve(CaraSuma.revisa(tomas[1], molde: molde, base: una)) == nil, "otra toma de la misma cara sí se suma")
vale(sirve(CaraSuma.revisa(tomas[0], molde: otroMolde, base: nil)) == nil, "la primera toma se acomoda en cualquiera de los dos moldes")
vale([UInt64(77), 78, 81].allSatisfy { sirve(CaraSuma.revisa(toma(persona(molde, $0, 0.007, escala: 1), 9), molde: molde, base: cuatro)) == .noCalza }, "una forma que se aparta bastante de la base no se suma")
vale(sirve(CaraSuma.revisa(toma(persona(otroMolde, 5, 0.006, escala: 1), 9), molde: molde, base: cuatro)) == .noCalza, "ni una cabeza de otra medida")
func esfera(_ r: Float) -> CaraToma {
    var m = FiguraMalla()
    for i in 0...60 { for k in 0..<60 { let a = Double(i) / 60 * Double.pi, b = Double(k) / 60 * 2 * Double.pi; m.puntos.append(V3(Float(sin(a) * cos(b)), Float(cos(a)), Float(sin(a) * sin(b))) * r) } }
    for i in 0..<60 { for k in 0..<60 { let a = UInt32(i * 60 + k), b = UInt32(i * 60 + (k + 1) % 60), c = a + 60, d = b + 60; m.indices += [a, b, d, a, d, c] } }
    return CaraToma(forma: m, confianza: [UInt8](repeating: 255, count: m.puntos.count), finos: [], calidad: 1)
}
vale(sirve(CaraSuma.revisa(esfera(0.09), molde: molde, base: nil)) == .noEsCara, "una pelota no es una cara")
let bultoRaro = CaraToma(forma: FiguraMalla(puntos: yo.puntos.map { V3($0.x * 0.5 + $0.y * 0.6, $0.y * 1.8, $0.z * 0.7) }, indices: yo.indices), confianza: [UInt8](repeating: 255, count: yo.puntos.count), finos: [], calidad: 1)
vale(sirve(CaraSuma.revisa(bultoRaro, molde: molde, base: nil)) != nil, "un bulto alargado y torcido no es una cara")
var rota = tomas[1]; rota.forma.puntos[7].y = .nan
var cortada = tomas[1]; cortada.forma.indices[0] = 9_999_999
vale(sirve(CaraSuma.revisa(rota, molde: molde, base: cuatro)) == .rota && sirve(CaraSuma.revisa(cortada, molde: molde, base: cuatro)) == .rota && sirve(CaraSuma.revisa(CaraToma(), molde: molde, base: nil)) == .rota, "una malla rota, cortada o vacía no se suma")
var enorme = tomas[1]; enorme.forma.puntos[7].y = 3e38
var lejana = tomas[1]; lejana.forma.puntos[7].x = -2.5
vale(!enorme.sana && !lejana.sana && tomas[1].sana && sirve(CaraSuma.revisa(enorme, molde: molde, base: cuatro)) == .rota && CaraSuma.leeToma(CaraSuma.guarda(enorme)) == nil, "un punto a más de dos metros es un archivo dañado: no se suma ni se abre")
vale(CaraSuma.antigua(tomas[1].forma.puntos + [V3(3e38, 0, 0)], molde: molde) == nil && CaraFuera.allCases.allSatisfy { $0.texto.hasSuffix("Tu 3D sigue igual.") && !$0.texto.contains("persona") }, "tampoco en el 3D de antes, y se dice sin hablar de quién es")
vale(CaraSuma.junta(Array(tomas.prefix(4)) + [rota, cortada, CaraToma()], molde: molde).map { separados($0, cuatro) == 0 } ?? false, "y aunque llegara a la cuenta, no cambia nada")

// MARK: Lo que no se vio queda como estaba
if let media = CaraSuma.junta([toma(yo, 321) { $0.x > 0.004 }], molde: molde) {
    let movido = { (f: (V3) -> Bool) -> Float in zip(media.puntos, molde.forma.puntos).filter { f($0.1) }.map { CaraCuenta.largo($0.0 - $0.1) }.max() ?? 0 }
    vale(movido { $0.x < -0.04 } < 1e-5 && movido { $0.x > 0.02 } > 0.002, "media cara vista mejora su lado y no toca el otro")
    // Sin costuras: dos puntos vecinos del molde nunca se separan de golpe.
    var salto: Float = 0
    for t in stride(from: 0, to: molde.forma.indices.count, by: 3) { let a = Int(molde.forma.indices[t]), b = Int(molde.forma.indices[t + 1]); if abs(molde.forma.puntos[a].x) < 0.02 { salto = max(salto, CaraCuenta.largo((media.puntos[a] - molde.forma.puntos[a]) - (media.puntos[b] - molde.forma.puntos[b]))) } }
    print("  salto mayor entre vecinos: \(salto * 1000) mm")
    vale(salto < 0.003, "el paso entre lo visto y lo no visto es suave")
    let z = CaraSuma.zonas(media, molde: molde)
    vale(CaraSuma.falta(z) == .derecha && CaraSuma.falta(CaraSuma.zonas(cuatro, molde: molde)) == nil, "dice qué lado falta mejorar, y con todo visto no pide nada")
} else { vale(false, "media cara también se suma") }

// MARK: Lo guardado de antes: una nube de puntos en metros, sin decir para dónde mira
let vuelta = CaraPose.paso(giro: V3(0, 2.3, 0), mueve: V3(0.4, 1.5, -0.7))
let vieja = CaraSuma.antigua(yo.puntos.map { vuelta.lleva($0) }, molde: molde)
vale(vieja.map { sirve(CaraSuma.revisa($0, molde: molde, base: cuatro)) == nil } ?? false, "un 3D de antes con una cabeza de verdad entra como una toma más")
vale(CaraSuma.antigua(bultoRaro.forma.puntos, molde: molde) == nil && CaraSuma.antigua([], molde: molde) == nil, "si lo guardado es un bulto, no se usa de base")

// MARK: De la toma al resultado, y lo que se guarda
let entera = R.arma(tomas[4], suelto: 0, base: R.Base(moldes: [molde, otroMolde], tomas: [])), ajena = R.arma(toma(persona(molde, 77, 0.007, escala: 1), 9), suelto: 0, base: R.Base(moldes: [molde], tomas: Array(tomas.prefix(2))))
vale(entera.compuerta == .pasa && entera.hecha?.molde == 0 && entera.hecha?.falta == nil, "una toma completa pasa entera por la compuerta, sobre el molde que mejor le queda")
vale(ajena.compuerta == .no(.noCalza, nil) && ajena.hecha == nil && R.texto(ajena.compuerta).contains("no se sumó"), "una toma ajena no deja nada que aceptar, y se dice")
vale(R.arma(tomas[4], suelto: 0.5, base: R.Base(moldes: [molde], tomas: [])).hecha == nil && R.arma(rota, suelto: 0, base: R.Base(moldes: [molde], tomas: [])).hecha == nil, "ni una en pedazos o rota")
let medio = R.arma(toma(yo, 321) { $0.x > -0.03 }, suelto: 0, base: R.Base(moldes: [molde], tomas: [])), completado = R.arma(toma(yo, 322) { $0.x > -0.03 }, suelto: 0, base: R.Base(moldes: [molde], tomas: [tomas[0]]))
vale(medio.compuerta == .falta(.derecha) && completado.compuerta == .pasa, "si a una toma le faltó un lado que otra ya vio, no hace falta repetirlo")
let nota = R.Resumen(molde: "hombre", falta: .derecha)
vale(R.Resumen.lee(nota.guardado) == nota && R.Resumen.lee(R.Resumen(molde: "mujer", falta: nil).guardado) == R.Resumen(molde: "mujer", falta: nil) && R.Resumen.lee(nil) == nil && R.Resumen.lee(Data()) == nil, "lo anotado se lee igual, y sin nota no se inventa")
let fina = CaraToma.fina(tomas[0].forma)
var conColor = tomas[0]
conColor.finos = fina.puntos.map { _ in SIMD4<UInt8>(200, 150, 120, 255) }
if let j = CaraSuma.junta([conColor], molde: molde) {
    let c = CaraSuma.viste(j, molde: molde), alto = (c.forma.puntos.map(\.y).max() ?? 0) - (c.forma.puntos.map(\.y).min() ?? 0), altoYo = (yo.puntos.map(\.y).max() ?? 0) - (yo.puntos.map(\.y).min() ?? 0)
    print("  lo que se ve: \(c.forma.puntos.count) puntos, \(c.forma.indices.count / 3) triángulos")
    vale(c.colores.count == c.forma.puntos.count && c.colores.allSatisfy { $0.w == 255 } && c.forma.puntos.count < 500_000, "todo punto que se ve lleva color, y pesa lo que el teléfono aguanta")
    vale(c.colores.contains { abs(Int($0.x) - 200) < 3 && abs(Int($0.y) - 150) < 3 && abs(Int($0.z) - 120) < 3 }, "el color de la toma llega como es")
    vale(abs(alto - altoYo) < 0.012, "sale en su tamaño real")
    // El archivo
    let d = CaraSuma.guarda(c), t = CaraSuma.guarda(conColor)
    vale(CaraSuma.leeCara(d).map { $0.forma.puntos == c.forma.puntos && $0.forma.indices == c.forma.indices && $0.colores == c.colores } ?? false, "lo que se guarda es lo que se lee")
    vale(CaraSuma.leeToma(t).map { $0.forma.puntos == conColor.forma.puntos && $0.confianza == conColor.confianza && $0.finos == conColor.finos && $0.calidad == conColor.calidad } ?? false, "la toma también, para poder volver a sumar")
    vale(CaraSuma.leeCara(d.prefix(d.count - 1)) == nil && CaraSuma.leeCara(Data()) == nil && CaraSuma.leeCara(Data(repeating: 7, count: 500)) == nil && CaraSuma.leeToma(d) == nil, "un archivo cortado, vacío o de otra cosa no se abre")
    let otra = CaraSuma.guarda(tomas[1])
    vale((try? CaraSuma.leeTomas([(n: 1, datos: t), (n: 4, datos: otra)]))?.map(\.n) == [1, 4] && (try? CaraSuma.leeTomas([]))?.isEmpty == true, "las tomas guardadas se leen todas, en su orden")
    vale([nil, Data(), otra.prefix(otra.count - 9)].allSatisfy { mala in (try? CaraSuma.leeTomas([(n: 1, datos: t), (n: 2, datos: mala), (n: 3, datos: otra)])) == nil }, "si una no se puede leer, no se sigue con las demás: nada se suma ni se quita")
    var malo = d; malo.replaceSubrange((32 + c.forma.puntos.count * 12)..<(36 + c.forma.puntos.count * 12), with: [255, 255, 255, 255])
    vale(CaraSuma.leeCara(malo) == nil, "un índice que apunta a la nada no se dibuja")
} else { vale(false, "con color también se suma") }
vale(CaraSuma.numero(CaraSuma.archivoToma(7)) == 7 && CaraSuma.archivoToma(7) < CaraSuma.archivoToma(12) && CaraSuma.numero("modelo.cara") == nil && CaraSuma.numero("toma-x.cara") == nil, "las tomas van numeradas en orden")

termina("Sumar tomas de la cara")
