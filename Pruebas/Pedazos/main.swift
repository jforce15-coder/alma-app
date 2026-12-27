// Pruebas de Pedazos, la app aparte que mide el modelo por pedazos (Pedazos/PedazosReglas.swift; Juan, 27-dic-2026:
// «Sí, constrúyela»).
//   swiftc Pedazos/PedazosReglas.swift Pruebas/Pedazos/main.swift -o /tmp/pedazos && /tmp/pedazos
// Las corre el robot en cada PR (testflight.yml, «Probar Pedazos»).
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
typealias P = PedazosReglas
let GB = P.gb, MB = P.mb

// MARK: - El plan

// 17 GB libres: la mitad (8,5 GB) alcanza para las 32 capas y el búfer.
let p8en16 = P.plan(tamano: 8 * GB, memoriaLibre: 17 * GB)
revisa(p8en16.cabeEntero && p8en16.delDisco == 0 && p8en16.bytesPorPalabra == 0, "8 GB con 17 GB libres caben enteros: nada se lee del disco")
revisa(!P.plan(tamano: 8 * GB, memoriaLibre: 16 * GB).cabeEntero, "con 16 GB libres justos ya no: el búfer de lectura también ocupa")
revisa(p8en16.capaBytes == 256 * MB && p8en16.tamano == 8 * GB, "8 GB en 32 capas son capas de 256 MB")

let p8en4 = P.plan(tamano: 8 * GB, memoriaLibre: 4 * GB)
// La mitad de 4 GB (2 GB) menos el búfer de 16 MB: caben 7 capas de 256 MB.
revisa(p8en4.residentes == 7 && p8en4.delDisco == 25, "8 GB con 4 GB libres: 7 capas en la memoria y 25 del disco (la mitad, menos el búfer)")
revisa(p8en4.bytesPorPalabra == 25 * 256 * MB, "cada palabra lee lo que no cabe")
revisa(p8en4.memoriaQuieta == 7 * 256 * MB, "la memoria quieta es la de las capas que se quedan")
revisa(!p8en4.cabeEntero, "8 GB no caben en 4 GB libres")

let sinMemoria = P.plan(tamano: 4 * GB, memoriaLibre: 0)
revisa(sinMemoria.residentes == 0 && sinMemoria.delDisco == 32, "sin memoria libre, todo se lee del disco")
let negativa = P.plan(tamano: 4 * GB, memoriaLibre: -5)
revisa(negativa.residentes == 0, "una memoria negativa (un error del sistema) cuenta como cero")
let justo = P.plan(tamano: 2 * GB, memoriaLibre: 4 * GB + 2 * P.pedazo)
revisa(justo.cabeEntero, "si cabe justo, con el búfer descontado, cabe entero")
let casi = P.plan(tamano: 2 * GB, memoriaLibre: 4 * GB)
revisa(!casi.cabeEntero && casi.residentes == 31, "sin espacio para el búfer, la última capa va al disco")

let raro = P.plan(tamano: 1 * GB + 12345, memoriaLibre: 1 * GB)
revisa(raro.capaBytes % MB == 0 && raro.tamano == raro.capaBytes * 32, "la capa se redondea a MB enteros (el disco sin caché pide bloques alineados)")
let mini = P.plan(tamano: 10, memoriaLibre: 0)
revisa(mini.capaBytes == MB, "una capa nunca mide menos de 1 MB")
let unaCapa = P.plan(tamano: 1 * GB, memoriaLibre: 8 * GB, capas: 0)
revisa(unaCapa.capas == 1, "cero capas cuenta como una")
let fraccionLoca = P.plan(tamano: 4 * GB, memoriaLibre: 8 * GB, fraccion: 7)
revisa(fraccionLoca.cabeEntero, "una fracción de más de 1 se queda en 1")

// MARK: - La memoria libre

revisa(P.memoriaLibre(disponible: 3 * GB, fisica: 8 * GB) == 3 * GB, "en el iPhone manda lo que iOS deja libre")
revisa(P.memoriaLibre(disponible: 0, fisica: 16 * GB) == 8 * GB, "en la computadora (iOS dice 0), la mitad de la memoria del equipo")

// MARK: - Los tamaños que se ofrecen

let op = P.opciones(memoriaFisica: 8 * GB, memoriaLibre: 4 * GB, discoLibre: 100 * GB)
revisa(op.map(\.gb) == [1, 2, 4, 8, 16], "un iPhone de 8 GB prueba hasta 16 GB (el doble de su memoria)")
revisa(op.first(where: { $0.gb == 1 })?.cabe == true && op.first(where: { $0.gb == 2 })?.cabe == false, "1 GB cabe; 2 GB ya no (la mitad de 4 GB libres, menos el búfer)")
revisa(P.recomendada(op)?.gb == 2, "se elige sola la más chica que ya no cabe: la que prueba el truco")

let poco = P.opciones(memoriaFisica: 8 * GB, memoriaLibre: 4 * GB, discoLibre: 6 * GB)
revisa(poco.map(\.gb) == [1, 2], "con 6 GB libres en el disco, solo lo que deja 3 GB de margen")
let nada = P.opciones(memoriaFisica: 8 * GB, memoriaLibre: 4 * GB, discoLibre: 2 * GB)
revisa(nada.isEmpty && P.recomendada(nada) == nil, "sin disco libre no se ofrece nada")
let grande = P.opciones(memoriaFisica: 128 * GB, memoriaLibre: 100 * GB, discoLibre: 500 * GB)
revisa(grande.allSatisfy(\.cabe) && P.recomendada(grande)?.gb == 32, "si todo cabe (una computadora grande), la más grande")
let chico = P.opciones(memoriaFisica: 0, memoriaLibre: 0, discoLibre: 100 * GB)
revisa(chico.map(\.gb) == [1], "sin saber la memoria, solo 1 GB")

// MARK: - La duración

revisa(P.segundos(minutos: 3) == 180, "3 minutos son 180 segundos")
revisa(P.segundos(minutos: 60) == 600, "nada mide más de 10 minutos")
revisa(P.segundos(minutos: 0) == 60, "menos de 1 minuto cuenta como 1")
revisa(P.duraciones.allSatisfy { $0 <= P.topeMinutos }, "las duraciones que se ofrecen no pasan del tope")

// MARK: - El calor

revisa(P.Calor(estado: 0) == .tranquilo && P.Calor(estado: 3) == .muyCaliente, "los 4 niveles de iOS")
revisa(P.Calor(estado: 9) == .muyCaliente && P.Calor(estado: -1) == .tranquilo, "un nivel desconocido se acomoda al más cercano")
revisa(P.debeParar(.muyCaliente) && !P.debeParar(.caliente) && !P.debeParar(.tranquilo), "solo «muy caliente» para la medida")
revisa(P.Calor.tibio < P.Calor.caliente, "los niveles se comparan")

// MARK: - Las muestras

let m1 = P.muestra(segundo: 2, antes: (segundo: 1, procesados: 0, leidos: 0), procesados: 4 * GB, leidos: 1 * GB,
                   tamano: 8 * GB, memoria: 1 * GB, calor: .tibio, bateria: 0.8)
revisa(abs(m1.palabrasPorSegundo - 0.5) < 1e-9, "media pasada por el modelo en 1 segundo = 0,5 palabras por segundo")
revisa(abs(m1.lecturaMBs - 1024) < 1e-9, "1 GB leído en 1 segundo = 1024 MB/s")
let m0 = P.muestra(segundo: 1, antes: (segundo: 1, procesados: 0, leidos: 0), procesados: 1 * GB, leidos: 0,
                   tamano: 0, memoria: 0, calor: .tranquilo, bateria: nil)
revisa(m0.palabrasPorSegundo == 0 && m0.palabrasPorSegundo.isFinite, "sin tamaño ni tiempo no divide entre cero")
let atras = P.muestra(segundo: 3, antes: (segundo: 2, procesados: 9, leidos: 9), procesados: 1, leidos: 1,
                      tamano: 8, memoria: 0, calor: .tranquilo, bateria: nil)
revisa(atras.palabrasPorSegundo == 0 && atras.lecturaMBs == 0, "un contador que retrocede no da números negativos")

// MARK: - La mediana y el resumen

revisa(P.mediana([]) == 0 && P.mediana([3]) == 3 && P.mediana([5, 1, 3]) == 3 && P.mediana([1, 2, 3, 4]) == 2.5, "la mediana")
revisa(P.resumir([]) == nil, "sin muestras no hay resumen")

func muestra(_ s: Double, _ v: Double, calor: P.Calor = .tranquilo, bateria: Double? = nil, memoria: Int64 = GB) -> P.Muestra {
    P.Muestra(segundo: s, palabrasPorSegundo: v, lecturaMBs: v * 1000, memoria: memoria, calor: calor, bateria: bateria)
}
// Las 2 primeras (el arranque) no cuentan; luego 2,0 al principio y 1,0 al final.
var serie: [P.Muestra] = [muestra(1, 9), muestra(2, 9)]
for s in 3...6 { serie.append(muestra(Double(s), 2, bateria: 0.90)) }
for s in 7...10 { serie.append(muestra(Double(s), 1.5, calor: .tibio)) }
for s in 11...14 { serie.append(muestra(Double(s), 1.5, calor: .caliente)) }
for s in 15...18 { serie.append(muestra(Double(s), 1, calor: .caliente, bateria: 0.86, memoria: 3 * GB)) }
let r = P.resumir(serie)!
revisa(r.palabrasPorSegundo == 1.5, "la velocidad es la mediana, sin el arranque")
revisa(r.alPrincipio == 2 && r.alFinal == 1, "el principio y el final son su cuarto de las muestras")
revisa(abs(r.caida - 0.5) < 1e-9, "bajó a la mitad del principio al final")
revisa(r.memoriaPico == 3 * GB, "la memoria es la más alta")
revisa(r.calorMaximo == .caliente && r.hastaCaliente == 11, "el calor máximo y cuándo llegó a caliente")
revisa(r.bateriaGastada != nil && abs(r.bateriaGastada! - 4) < 1e-9, "la batería bajó 4 puntos")
revisa(r.segundos == 18, "duró lo que dice la última muestra")
let corta = P.resumir([muestra(1, 3), muestra(2, 5)])!
revisa(corta.palabrasPorSegundo == 4, "con pocas muestras, cuentan todas")
revisa(corta.hastaCaliente == nil && corta.bateriaGastada == nil, "sin calor ni batería, no se inventan")
let fria = P.resumir([muestra(1, 0), muestra(2, 0)])!
revisa(fria.caida == 0, "sin velocidad no hay caída")

// MARK: - El veredicto y la estimación

revisa(P.veredicto(6) == .conversar && P.veredicto(5) == .conversar, "5 o más: sirve para conversar")
revisa(P.veredicto(4.9) == .tareasCortas && P.veredicto(1) == .tareasCortas, "de 1 a 5: tareas cortas")
revisa(P.veredicto(0.5) == .deFondo && P.veredicto(0.2) == .deFondo, "de 0,2 a 1: de fondo")
revisa(P.veredicto(0.1) == .noVale && P.veredicto(0) == .noVale, "menos de 0,2: no vale la pena")

// 8 GB, 25 capas del disco de 256 MB = 6,25 GB por palabra a 2 GB/s = 3,125 s; calcular 8 GB a 16 GB/s = 0,5 s.
let e = P.estimar(p8en4, lecturaBytesPorSegundo: Double(2 * GB), calculoBytesPorSegundo: Double(16 * GB))
revisa(abs(e - 1 / 3.625) < 1e-9, "la estimación suma leer lo que no cabe y calcular todo")
let eEntero = P.estimar(p8en16, lecturaBytesPorSegundo: 0, calculoBytesPorSegundo: Double(16 * GB))
revisa(abs(eEntero - 2) < 1e-9, "si cabe entero, solo cuenta el cálculo")
revisa(P.estimar(p8en4, lecturaBytesPorSegundo: 0, calculoBytesPorSegundo: Double(16 * GB)) == 0, "sin lectura medida, lo que no cabe no se estima")
revisa(P.estimar(p8en16, lecturaBytesPorSegundo: 0, calculoBytesPorSegundo: 0) == 0, "sin cálculo medido, nada")

// MARK: - Cómo se escribe

revisa(P.numero(1.25, 1) == "1,2" || P.numero(1.25, 1) == "1,3", "decimales con coma")
revisa(P.numero(.infinity) == "0" && P.numero(.nan) == "0", "infinito o nada se escribe 0")
revisa(P.tamanoTexto(8 * GB) == "8 GB" && P.tamanoTexto(GB + GB / 2) == "1,5 GB" && P.tamanoTexto(512 * MB) == "512 MB", "los tamaños")
revisa(P.tiempoTexto(42) == "42 s" && P.tiempoTexto(180) == "3 min" && P.tiempoTexto(95) == "1 min 35 s", "los tiempos")
revisa(P.planTexto(p8en16).hasSuffix("cabe entero en la memoria"), "el plan entero se dice así")
revisa(P.planTexto(p8en4) == "8 GB en 32 capas: 7 en la memoria y 25 del disco", "el plan por pedazos se dice así")
revisa(P.planTexto(sinMemoria).hasSuffix("todas se leen del disco"), "el plan sin memoria se dice así")

let inf = P.informe(equipo: "iPhone17,1", sistema: "iOS 27.0", memoriaFisica: 8 * GB, memoriaLibre: 4 * GB, plan: p8en4,
                    resumen: r, calculoBytesPorSegundo: Double(16 * GB), fin: .completa)
revisa(inf.contains("Velocidad: 1,5 palabras por segundo"), "el informe dice la velocidad")
revisa(inf.contains("Lectura del disco: 1500 MB/s"), "el informe dice la lectura")
revisa(inf.contains("a «caliente» a los 11 s"), "el informe dice cuándo se calentó")
revisa(inf.contains("bajó 50 %"), "el informe dice cuánto lo frenó el calor")
revisa(inf.contains("Batería: bajó 4 puntos"), "el informe dice la batería")
revisa(inf.contains("Veredicto: Sirve para tareas cortas"), "el informe dice el veredicto")
revisa(inf.contains("Con otros tamaños") && inf.contains("16 GB ≈") && !inf.contains("8 GB ≈"), "estima los otros tamaños, no el medido")
revisa(inf.contains("Es el mejor caso"), "el informe dice que es el mejor caso")
revisa(inf.hasSuffix(P.Fin.completa.frase), "el informe termina con por qué terminó")
let sinLeer: [P.Muestra] = [
    P.Muestra(segundo: 1, palabrasPorSegundo: 3, lecturaMBs: 0, memoria: GB, calor: .tranquilo, bateria: nil),
    P.Muestra(segundo: 2, palabrasPorSegundo: 3, lecturaMBs: 0, memoria: GB, calor: .tranquilo, bateria: nil),
]
let infEntero = P.informe(equipo: "iPad", sistema: "iPadOS 27.0", memoriaFisica: 16 * GB, memoriaLibre: 12 * GB, plan: p8en16,
                          resumen: P.resumir(sinLeer)!, calculoBytesPorSegundo: Double(24 * GB), fin: .parada)
revisa(infEntero.contains("no hizo falta leer") && !infEntero.contains("Con otros tamaños"), "si cabe entero no inventa la lectura de los otros tamaños")
revisa(!infEntero.contains("Batería"), "sin batería medida no la menciona")
revisa(!infEntero.contains("@") && !inf.contains("@"), "el informe no lleva correos ni nada de nadie")

// MARK: - Por qué terminó

revisa(P.Fin.disco("lleno").frase.contains("lleno"), "un fallo del disco dice cuál")
revisa(Set([P.Fin.completa, .parada, .calor, .memoria, .atras].map(\.frase)).count == 5, "cada fin dice algo distinto")

print(fallos == 0 ? "Pedazos: todas las pruebas pasaron." : "Pedazos: \(fallos) fallaron.")
exit(fallos == 0 ? 0 : 1)
