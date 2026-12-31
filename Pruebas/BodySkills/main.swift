// Pruebas de «Mi cuerpo» (BodySkills/BodySkillsReglas.swift): qué vale como cifra, cómo se juntan las fechas, el avance y lo de
// Apple Salud. Corren solas, sin iOS:
//   swiftc BodySkills/BodySkillsReglas.swift Pruebas/BodySkills/main.swift -o /tmp/body-skills && /tmp/body-skills
// Las corre el robot en cada PR (testflight.yml, «Probar Mi cuerpo»). Todas las cifras son inventadas, de nadie.
import Foundation

var fallas = 0
func vale(_ c: Bool, _ q: String) { print((c ? "✓ " : "✗ ") + q); if !c { fallas += 1 } }

let R = BodySkillsReglas.self
typealias M = BodySkillsMedicion
var gt = Calendar(identifier: .gregorian); gt.timeZone = TimeZone(identifier: "America/Guatemala")!
let hoy = "2031-11-20"

// Las casillas
let k = BodySkillsCampo.componente(.fuerza), g = BodySkillsCampo.grados(.cuello, .izq)
vale(R.casilla("", k) == .vacia && R.casilla("  ", g) == .vacia, "una casilla vacía está bien: es «no hay dato»")
vale(R.casilla(" 71 ", k) == .bien(71) && R.casilla("0", g) == .bien(0) && R.casilla("180", g) == .bien(180), "una cifra posible vale")
for malo in ["9", "111", "abc", "7a", "-7", "71.5", "0071", "٧١"] { vale(R.casilla(malo, k) == .mal, "no vale como edad: «\(malo)»") }
vale(R.casilla("181", g) == .mal && R.casilla("9999999999999999999999", g) == .mal, "ni unos grados imposibles")

// El borrador
var b = BodySkillsBorrador(textos: [k: "71", g: "11", .grados(.cuello, .der): "12"], niveles: [.cuello: .normal, .pecho: .bajo], dudas: [k])
let m = R.medicion(b, dia: hoy)
vale(m?.componentes == [.fuerza: 71] && m?.flex == [.cuello: BodySkillsFlex(izq: 11, der: 12, nivel: .normal)], "se guarda lo que la persona ve; un nivel sin grados no")
b.escribe(k, "71"); vale(b.dudas == [k], "sin cambiar nada, la duda sigue marcada")
b.escribe(k, "70"); vale(b.dudas.isEmpty && b.textos[k] == "70", "al corregirla, deja de ser duda")
b.escribe(k, "7x"); vale(R.medicion(b, dia: hoy) == nil, "con una casilla mal escrita no se guarda nada")
vale(R.medicion(BodySkillsBorrador(niveles: [.cuello: .bajo]), dia: hoy) == nil && R.medicion(BodySkillsBorrador(), dia: hoy) == nil, "sin ninguna cifra no hay qué guardar")

// Las fechas
let noche = gt.date(from: DateComponents(year: 2031, month: 11, day: 3, hour: 23, minute: 30))!
vale(R.dia(noche, gt) == "2031-11-03", "a las 11:30 de la noche sigue siendo el día de la persona, no el de UTC")
vale(R.fecha("2031-11-03", gt).map { R.dia($0, gt) } == "2031-11-03" && R.fecha("hola", gt) == nil && R.fecha("2031-13-01", gt) == nil, "el día va y vuelve igual, y uno roto no existe")
vale(R.corta("2031-11-03", hoy: hoy) == "3 nov" && R.corta("2030-01-09", hoy: hoy) == "9 ene 2030", "la fecha corta lleva el año solo si es otro")

// El historial
let a1 = M(dia: "2031-09-01", componentes: [.fuerza: 74, .cardio: 60], flex: [.cuello: BodySkillsFlex(izq: 10, der: 14, nivel: .bajo)])
let a2 = M(dia: "2031-11-03", componentes: [.fuerza: 71])
let l = R.guardar(a1, en: R.guardar(a2, en: [])!)!
vale(l.map(\.dia) == ["2031-09-01", "2031-11-03"], "las fechas quedan en orden aunque se guarden al revés")
let encima = R.guardar(M(dia: "2031-09-01", componentes: [.fuerza: 75], flex: [.cuello: BodySkillsFlex(izq: 9)]), en: l)!
vale(encima.count == 2 && encima[0].componentes == [.fuerza: 75, .cardio: 60] && encima[0].flex[.cuello] == BodySkillsFlex(izq: 9, der: 14, nivel: .bajo),
     "el mismo día se corrige solo lo que trae; lo demás se queda")
vale(R.guardar(M(dia: hoy), en: l) == l, "una medición vacía no agrega fecha")
vale(R.resumen(a1) == "2 componentes · 1 zona" && R.resumen(a2) == "1 componente", "cada fecha dice qué trae, sin sus cifras")
let llena = (0..<R.tope).map { M(dia: String(format: "%04d-01-01", 1000 + $0), componentes: [.fuerza: 50]) }
vale(R.guardar(a2, en: llena) == nil && R.guardar(M(dia: "1000-01-01", componentes: [.fuerza: 51]), en: llena)?.count == R.tope, "con el tope lleno no se borra una vieja: lo dice, y corregir sí se puede")
let ida = BodySkillsGuardado(usaPeso: false, mediciones: encima)
vale((try? JSONDecoder().decode(BodySkillsGuardado.self, from: JSONEncoder().encode(ida))) == ida, "lo guardado vuelve igual del archivo")

// El avance, sin juzgar
let anios = (uno: " año", varios: " años"), grados = (uno: "°", varios: "°")
vale(R.avance(R.componente(.fuerza, l), unidad: anios, hoy: hoy) == "3 años menos que el 1 sep", "dice cuánto cambió y desde cuándo")
vale(R.avance([.init(valor: 60, dia: "2030-11-03"), .init(valor: 61, dia: "2031-11-03")], unidad: anios, hoy: hoy) == "1 año más que el 3 nov 2030", "en singular y con el año")
vale(R.avance([.init(valor: 11, dia: "2031-01-02"), .init(valor: 11, dia: "2031-02-02")], unidad: grados, hoy: hoy) == "Igual que el 2 ene", "igual es igual")
vale(R.avance(R.componente(.cardio, l), unidad: anios, hoy: hoy) == nil && R.avance([], unidad: anios, hoy: hoy) == nil, "con una sola medida no hay avance que contar")
vale(R.zona(.cuello, .der, l) == [.init(valor: 14, dia: "2031-09-01")] && R.ultima(.cuello, l)?.dia == "2031-09-01" && R.ultima(.pecho, l) == nil, "cada lado con su historia")
let unLado = R.guardar(M(dia: hoy, flex: [.cuello: BodySkillsFlex(izq: 15)]), en: l)!
vale(R.ultima(.cuello, unLado)?.flex == BodySkillsFlex(izq: 15), "la última vez no mezcla lados de fechas distintas")
vale(R.lados(BodySkillsFlex(izq: 10, der: 14)) == "4° de diferencia: llega más el lado derecho" && R.lados(BodySkillsFlex(izq: 14, der: 10))?.contains("izquierdo") == true, "la diferencia entre lados")
vale(R.lados(BodySkillsFlex(izq: 10, der: 10)) == "Los dos lados, iguales" && R.lados(BodySkillsFlex(izq: 10)) == nil, "iguales se dice; con un solo lado no hay diferencia")

// Lo de Apple Salud
vale(!R.medidas(usaPeso: false).contains(.peso) && R.medidas(usaPeso: true) == BodySkillsReglas.Medida.allCases, "si la persona no usa su peso, ni se pide")
func c(_ m: BodySkillsReglas.Medida, _ v: Double, _ i: Bool) -> String? { R.cifra(m, v, libras: i, pulgadas: i).map { $0.valor + "|" + $0.unidad } }
vale(c(.peso, 100, false) == "100|kg" && c(.peso, 100, true) == "220.5|lb" && c(.magra, 40.25, false).map { $0.hasSuffix("|kg") } == true, "kilos o libras, como la usa la persona")
vale(c(.altura, 200, false) == "200|cm" && c(.altura, 182.88, true) == "6′ 0″|" && c(.altura, 182, true) == "6′ 0″|" && c(.cintura, 101.6, true) == "40|in", "la altura en pies no pone 12 pulgadas")
vale(c(.grasa, 33.33, false) == "33.3|%" && c(.grasa, 133, false) == nil && c(.vo2, 33, true) == "33|ml/kg·min", "grasa en por ciento y VO2 máx")
// Con el peso oculto no sale nada de lo que se pueda sacar: masa magra ÷ (1 − grasa) es el peso.
let magraKg = 60.0, grasaPct = 25.0
vale(c(.peso, magraKg / (1 - grasaPct / 100), false) == "80|kg" && R.dicePeso(.magra) && R.dicePeso(.peso), "con la masa magra y la grasa sale el peso: la masa magra va con el peso")
vale(R.medidas(usaPeso: false) == [.grasa, .altura, .cintura, .vo2], "sin usar el peso, la masa magra tampoco se pide ni se lee")
vale(BodySkillsReglas.Medida.allCases.allSatisfy { m in [false, true].allSatisfy { i in R.dicePeso(m) || !["kg", "lb"].contains(R.cifra(m, 50, libras: i, pulgadas: i)?.unidad ?? "") } }, "ninguna cifra en kilos o libras queda fuera de lo que va con el peso")
vale(R.oculta(.peso, pesoVisible: false) && R.oculta(.magra, pesoVisible: false) && !R.oculta(.peso, pesoVisible: true) && !R.oculta(.magra, pesoVisible: true), "el peso y la masa magra se ocultan y se muestran juntos")
vale([.grasa, .altura, .cintura, .vo2].allSatisfy { !R.oculta($0, pesoVisible: false) && !R.dicePeso($0) }, "lo demás no se oculta: solo no dice el peso")
let todas = Dictionary(uniqueKeysWithValues: BodySkillsReglas.Medida.allCases.map { ($0, [BodySkillsReglas.Lectura(valor: 50, fecha: Date(timeIntervalSince1970: 0))]) })
vale(Set(R.sinPeso(todas).keys) == Set(R.medidas(usaPeso: false)) && R.sinPeso(todas)[.grasa] == todas[.grasa], "al apagar el peso se sueltan ya el peso y la masa magra, y lo demás se queda")
vale(R.notaPeso(usa: true).contains("masa magra") && R.notaPeso(usa: false).contains("masa magra") && R.notaOculta(.peso) == "Oculto" && R.notaOculta(.magra) == "Va con tu peso", "el interruptor y la casilla tapada dicen que la masa magra va con el peso")
vale([0, -1, .nan, .infinity, 5000].allSatisfy { v in BodySkillsReglas.Medida.allCases.allSatisfy { c($0, v, false) == nil } }, "un cero o un dato roto no sale")
func d(_ dia: String, _ v: Double) -> BodySkillsReglas.Lectura { .init(valor: v, fecha: R.fecha(dia, gt)!) }
let pesos = [d("2031-11-19", 100), d("2031-11-18", 101), d("2031-10-01", 103), d("2031-01-01", 110)]
vale(R.base(pesos, gt) == d("2031-10-01", 103), "se compara con la de hace cuatro semanas o más, no con la de ayer")
vale(R.avance(.peso, pesos, libras: false, pulgadas: false, hoy: hoy, gt) == "3 kg menos que el 1 oct", "el avance del peso")
vale(R.avance(.vo2, [d("2031-11-18", 33), d("2031-11-19", 34)], libras: false, pulgadas: false, hoy: hoy, gt) == "1 más que el 18 nov", "con pocos días, contra la más vieja")
vale(R.avance(.grasa, [d("2031-11-18", 33), d("2031-11-19", 33.01)], libras: false, pulgadas: false, hoy: hoy, gt) == "Igual que el 18 nov", "un cambio que no se nota es igual")
vale(R.avance(.peso, [d("2031-11-19", 100), d("2031-11-19", 101)], libras: false, pulgadas: false, hoy: hoy, gt) == nil && R.avance(.altura, pesos, libras: false, pulgadas: false, hoy: hoy, gt) == nil, "el mismo día no es avance, y la altura no avanza")

// Las tarjetas junto a la figura
let tj = R.tarjetas(l, vo2: d("2031-11-18", 33), hoy: hoy, gt), tv = R.tarjetas([], vo2: nil, hoy: hoy, gt)
vale(tj.map(\.id) == ["fuerza", "flexibilidad", "cardio", "metabolismo", "edad", "vo2"] && tv.map(\.id) == tj.map(\.id) && tv.allSatisfy { $0.valor == nil && $0.voz.hasSuffix("sin dato") }, "seis tarjetas, siempre en su lugar, y la que falta lo dice")
vale(tj.last?.valor == "33" && tj.last?.cuando == "18 nov" && tj.last?.voz == "VO2 máx: 33", "el VO2 máx con su fecha")
vale(tj.first { $0.id == "cardio" }?.valor == R.componente(.cardio, l).last.map { "\($0.valor)" }, "cada componente con su última cifra")
vale(Set(tj.map(\.id)).isDisjoint(with: BodySkillsReglas.Medida.allCases.filter(R.dicePeso).map(\.rawValue)) && tj.allSatisfy { !["kg", "lb"].contains($0.unidad) }, "junto a la figura nunca sale el peso ni lo que deja sacarlo")

// Los ejercicios
func e(_ dia: String, _ o: String, min: Double = 45, kcal: Double = 0) -> BodySkillsReglas.Ejercicio { .init(id: dia + o, tipo: "Fuerza", fecha: R.fecha(dia, gt)!, minutos: min, kcal: kcal, origen: o) }
vale(R.recientes((1...28).map { e(String(format: "2031-10-%02d", $0), "Una app") }).map { R.dia($0.fecha, gt) }.prefix(2) == ["2031-10-28", "2031-10-27"] && R.recientes((1...28).map { e(String(format: "2031-10-%02d", $0), "x") }).count == R.cuantosEjercicios, "los más nuevos primero, y pocos")
vale(e("2031-11-03", "Una app", kcal: 320.4).detalle(hoy: hoy, gt) == "3 nov · 45 min · 320 kcal" && e("2031-11-03", "x", min: 0).detalle(hoy: hoy, gt) == "3 nov", "lo que vale cero no sale")
vale(e("2031-11-03", " Una app ").quien == "Una app" && e("2031-11-03", " ").quien == "Apple Salud", "dice qué app lo guardó")

print(fallas == 0 ? "TODO BIEN" : "\(fallas) FALLAS")
exit(fallas == 0 ? 0 : 1)
