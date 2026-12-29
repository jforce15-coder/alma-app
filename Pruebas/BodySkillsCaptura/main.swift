// Pruebas de leer una captura de la app del gimnasio (BodySkills/BodySkillsCapturaReglas.swift): qué cifra es de quién, en
// español e inglés, y sobre todo lo que NO se debe leer. Corren solas, sin iOS:
//   swiftc BodySkills/BodySkillsReglas.swift BodySkills/BodySkillsCapturaReglas.swift Pruebas/BodySkillsCaptura/main.swift -o /tmp/bs-captura && /tmp/bs-captura
// Las corre el robot en cada PR (testflight.yml, «Probar Mi cuerpo»). Todas las cifras son inventadas, de nadie.
import Foundation

var fallas = 0
func vale(_ c: Bool, _ q: String) { print((c ? "✓ " : "✗ ") + q); if !c { fallas += 1 } }

let R = BodySkillsCapturaReglas.self
typealias C = BodySkillsComponente
typealias Z = BodySkillsZona
/// Un renglón de prueba: el ancho sale de las letras, como en una pantalla.
func t(_ s: String, _ x: Double, _ y: Double, alto: Double = 40, conf: Double = 1) -> BodySkillsRenglon {
    BodySkillsRenglon(s, x: x, y: y, ancho: Double(s.count) * alto * 0.5, alto: alto, confianza: conf)
}
func comp(_ l: [BodySkillsRenglon]) -> [C: Int] { R.leer(l).componentes.mapValues(\.valor) }
func izq(_ l: [BodySkillsRenglon]) -> [Z: Int] { R.leer(l).izq.mapValues(\.valor) }
func der(_ l: [BodySkillsRenglon]) -> [Z: Int] { R.leer(l).der.mapValues(\.valor) }

// MARK: Componentes
let cuatro: [C: Int] = [.fuerza: 71, .flexibilidad: 72, .metabolismo: 73, .cardio: 74]
let lista = [t("Components", 40, 40, alto: 60),
             t("Strength", 40, 200), t("71 years", 800, 200), t("Flexibility", 40, 300), t("72 years", 800, 300),
             t("Metabolism", 40, 400), t("73 years", 800, 400), t("Cardio", 40, 500), t("74 years", 800, 500)]
vale(comp(lista) == cuatro, "en lista: el nombre a la izquierda y sus años a la derecha")
vale(comp(lista.reversed()) == cuatro, "no importa en qué orden llegan los renglones")
let cuadros = [t("Strength", 40, 200), t("71 years", 40, 260), t("Flexibility", 600, 200), t("72 years", 600, 260),
               t("Metabolism", 40, 500), t("73 years", 40, 560), t("Cardio", 600, 500), t("74 years", 600, 560)]
vale(comp(cuadros) == cuatro, "en cuadros de dos en dos: los años debajo del nombre")
let encima = [t("71 years", 40, 200), t("Strength", 40, 260), t("72 years", 600, 200), t("Flexibility", 600, 260),
              t("73 years", 40, 500), t("Metabolism", 40, 560), t("74 years", 600, 500), t("Cardio", 600, 560)]
vale(comp(encima) == cuatro, "en cuadros con los años encima del nombre tampoco se cruzan")
let centrados = [t("Strength", 200, 200), t("71 years", 200, 260), t("Flexibility", 700, 200), t("72 years", 720, 260),
                 t("Cardio", 220, 500), t("74 years old", 160, 560)]
vale(comp(centrados) == [.fuerza: 71, .flexibilidad: 72, .cardio: 74], "centrados, con la cifra más ancha que el nombre")
let partidos = [t("Strength", 40, 200), t("71", 40, 250, alto: 90), t("years", 140, 290, alto: 36),
                t("Cardio", 40, 500), t("74", 40, 550, alto: 90), t("years", 42, 645, alto: 36)]
vale(comp(partidos) == [.fuerza: 71, .cardio: 74], "la cifra grande y «years» chico en dos renglones se juntan")
vale(comp([t("Fuerza", 40, 200), t("71 años", 800, 200), t("Flexibilidad 72 años", 40, 300), t("METABOLISMO", 40, 400), t("73 AÑOS", 800, 400), t("Cardio · 74 años", 40, 500)]) == cuatro,
     "en español, con mayúsculas y con todo en un renglón")
let conRaya = R.leer([t("Strength", 40, 200), t("71 years", 800, 200), t("Cardio", 40, 300), t("—", 800, 300)])
vale(conRaya.componentes.count == 1 && conRaya.sinDatoComponentes == [.cardio] && conRaya.componentes[.cardio] == nil, "la raya es «sin dato», nunca un cero")
vale(comp([t("Biological age", 40, 100), t("75 years", 40, 160), t("Strength", 40, 300), t("71 years", 40, 360)]) == [.edad: 75, .fuerza: 71], "la edad biológica no se confunde con la fuerza")
let tapado = R.leer([t("Your age 80 years", 40, 40), t("80 years", 40, 90)] + lista)
vale(tapado.componentes.mapValues(\.valor) == cuatro, "una edad suelta arriba no se le pone a nadie")

// Lo que NO es una edad
for frase in ["5 years younger", "Your strength is 71 years", "71 years ago", "Strength up 3 years", "71 yearsly", "Cardio training 74 years", "7174 years", "71.5 years"] {
    vale(comp([t("Strength", 40, 200), t(frase, 40, 260)]).isEmpty, "no es una medida: «\(frase)»")
}
vale(comp([t("Strength", 40, 200), t("71", 40, 260)]).isEmpty, "un número sin «años» no es una edad")
vale(comp([t("71 years", 40, 260)]).isEmpty, "unos años sin nombre no son de nadie")
vale(comp([t("Strength", 40, 200), t("3 years", 40, 260), t("Cardio", 40, 400), t("190 years", 40, 460)]).isEmpty, "una edad imposible no entra")
let perdida = R.leer([t("Strength", 40, 200), t("71 years", 800, 200), t("72 years", 800, 300), t("Cardio", 40, 500), t("74 years", 800, 500)])
vale(perdida.componentes.mapValues(\.valor) == [.cardio: 74] && perdida.choques == [.componente(.fuerza)], "si no se leyó un nombre, su cifra no se le regala al de arriba: queda vacío y se avisa")

// MARK: Flexibilidad
let tarjetas = [t("Flexibility", 40, 40, alto: 60),
                t("Neck", 40, 200), t("Normal", 800, 200), t("Left 11°", 40, 260), t("Right 12°", 500, 260),
                t("Chest", 40, 400), t("Low", 800, 400), t("Left 21°", 40, 460), t("Right 22°", 500, 460),
                t("Lat Flex", 40, 600), t("Excellent", 800, 600), t("Left 31°", 40, 660), t("Right 32°", 500, 660),
                t("Hip", 40, 800), t("No data yet", 40, 860),
                t("Hamstrings", 40, 1000), t("Normal", 800, 1000), t("Left 51°", 40, 1060), t("Right 52°", 500, 1060)]
let f = R.leer(tarjetas)
vale(f.izq.mapValues(\.valor) == [.cuello: 11, .pecho: 21, .lateral: 31, .isquios: 51], "tarjetas a lo ancho: el lado izquierdo de cada zona")
vale(f.der.mapValues(\.valor) == [.cuello: 12, .pecho: 22, .lateral: 32, .isquios: 52], "y el derecho")
vale(f.niveles == [.cuello: .normal, .pecho: .bajo, .lateral: .excelente, .isquios: .normal], "cada zona con su nivel")
vale(f.sinDatoZonas == [.cadera] && f.componentes.isEmpty && f.sinDatoComponentes.isEmpty && f.choques.isEmpty, "«No data yet» es de la cadera, y no del título Flexibility")
vale(!(f.izq.values.contains { $0.duda } || f.der.values.contains { $0.duda }), "lo que se leyó claro no se marca")
let conAnios = R.leer([t("72 years", 500, 50)] + tarjetas)
vale(conAnios.componentes.mapValues(\.valor) == [.flexibilidad: 72] && conAnios.izq.count == 4, "la edad junto al título sí es de Flexibilidad, con sus zonas")
let rejilla = [t("Neck", 40, 200), t("Left 11°", 40, 260), t("Right 12°", 260, 260), t("Chest", 600, 200), t("Left 21°", 600, 260), t("Right 22°", 820, 260),
               t("Hip", 40, 500), t("Left 41°", 40, 560), t("Right 42°", 260, 560), t("Hamstrings", 600, 440), t("Left 51°", 600, 500), t("Right 52°", 820, 500)]
vale(izq(rejilla) == [.cuello: 11, .pecho: 21, .cadera: 41, .isquios: 51] && der(rejilla) == [.cuello: 12, .pecho: 22, .cadera: 42, .isquios: 52],
     "en dos columnas, aunque no estén a la misma altura")
let rejillaCentro = [t("Hip", 220, 200), t("Left 41°", 40, 260), t("Right 42°", 260, 260), t("Neck", 760, 200), t("Left 11°", 600, 260), t("Right 12°", 820, 260)]
vale(izq(rejillaCentro) == [.cadera: 41, .cuello: 11] && der(rejillaCentro) == [.cadera: 42, .cuello: 12], "en dos columnas con el nombre al centro")
vale(izq([t("Neck", 40, 200), t("Left", 40, 260), t("Right", 500, 260), t("11°", 40, 310), t("12°", 500, 310)]) == [.cuello: 11], "el lado en un renglón y los grados debajo")
vale(der([t("Neck", 40, 200), t("Left", 40, 260), t("11°", 40, 310), t("Right", 40, 380), t("12°", 40, 430)]) == [.cuello: 12], "todo en una sola columna")
vale(der([t("Neck", 40, 200), t("11°", 40, 260), t("Left", 40, 310), t("12°", 500, 260), t("Right", 500, 310)]) == [.cuello: 12], "los grados encima del lado")
let es = R.leer([t("Cuello Excelente", 40, 200), t("Izquierda 11° Derecha 12°", 40, 260), t("Flexión lateral", 40, 400), t("Izq. 31º", 40, 460), t("Der. 32˚", 500, 460),
                 t("Isquiotibiales", 40, 600), t("Sin datos todavía", 40, 660)])
vale(es.izq.mapValues(\.valor) == [.cuello: 11, .lateral: 31] && es.der.mapValues(\.valor) == [.cuello: 12, .lateral: 32] && es.niveles == [.cuello: .excelente] && es.sinDatoZonas == [.isquios],
     "en español, con otros signos de grado y varios datos en un renglón")

// Ante la duda, vacío
let sinSigno = R.leer([t("Neck", 40, 200), t("Left 11", 40, 260), t("Right 12o", 500, 260)])
vale(sinSigno.izq[.cuello] == BodySkillsLeido(valor: 11, duda: true) && sinSigno.der[.cuello] == BodySkillsLeido(valor: 12, duda: true), "sin el signo de grados se lee, pero marcado para revisar")
vale(izq([t("Neck", 40, 200), t("Left 110", 40, 260), t("Right 12°", 500, 260)]).isEmpty, "«110» sin signo puede ser 11° mal leído: queda vacío")
vale(izq([t("Neck", 40, 200), t("Left 190°", 40, 260)]).isEmpty, "unos grados imposibles no entran")
vale(R.leer([t("Neck", 40, 200), t("Left 11°", 40, 260, conf: 0.3)]).izq[.cuello]?.duda == true, "lo que el teléfono leyó con poca seguridad se marca")
vale(izq([t("Neck", 40, 200), t("11°", 40, 260), t("Right 12°", 500, 260)]).isEmpty, "unos grados sin lado no se le ponen a un lado")
let sinNombre = R.leer([t("Neck", 40, 200), t("Left 11°", 40, 260), t("Right 12°", 500, 260), t("Left 21°", 40, 460), t("Right 22°", 500, 460)])
vale(!sinNombre.hayCifras && sinNombre.choques == [.grados(.cuello, .izq), .grados(.cuello, .der)], "si se perdió el nombre de una tarjeta, sus grados no se mezclan con los de arriba")
let hueco = R.leer([t("Neck", 40, 200), t("No data yet", 40, 260), t("Left 21°", 40, 460), t("Right 22°", 500, 460)])
vale(hueco.izq.isEmpty && hueco.der.isEmpty, "una zona sin datos no toma los de la tarjeta de abajo")
vale(R.leer([t("Neck", 40, 200), t("Low", 40, 260), t("Normal", 200, 260), t("Excellent", 400, 260), t("Left 11°", 40, 320)]).niveles.isEmpty, "si salen los tres niveles (la escala), no se elige ninguno")
for frase in ["Turn left 30° and hold", "Right now", "Left −11°", "Left 11.5°", "Low back 20°", "Neck pain 30°"] {
    vale(!R.leer([t("Neck", 40, 200), t(frase, 40, 260)]).hayCifras, "no es una medida: «\(frase)»")
}

// Otras capturas y casos raros
for otra in [[], [t("", 0, 0)], [t("Hola", 40, 40), t("Total 71", 40, 90)], [t("Steps 8000", 40, 40), t("12:30", 40, 90)]] {
    vale(!R.leer(otra).entendida, "una captura de otra cosa no se entiende (\(otra.first?.texto ?? "vacía"))")
}
vale(!R.leer([BodySkillsRenglon("Strength", x: 0, y: 0, ancho: 0, alto: 0), BodySkillsRenglon("71 years", x: 0, y: 0, ancho: 0, alto: 0)]).entendida, "medidas rotas no tumban la lectura")
vale(!R.leer((0..<300).map { t("Left Right 11° 12° Neck Chest", Double($0), Double($0)) }).hayCifras, "un montón de renglones encimados no inventa cifras")

// MARK: Varias juntas
let otraFuerza = R.leer([t("Strength", 40, 200), t("79 years", 800, 200)])
let junta = R.juntar([R.leer(lista), f])
vale(junta.componentes.count == 4 && junta.izq.count == 4 && junta.sinDatoZonas == [.cadera] && junta.niveles.count == 4, "componentes y flexibilidad se juntan en una sola revisión")
vale(R.juntar([R.leer(lista), R.leer(lista)]) == R.leer(lista), "la misma captura dos veces no cambia nada")
let pelea = R.juntar([R.leer(lista), otraFuerza])
vale(pelea.componentes[.fuerza] == nil && pelea.componentes.count == 3 && pelea.choques == [.componente(.fuerza)], "dos capturas que dicen distinto dejan esa casilla vacía")
let completa = R.juntar([R.leer([t("Hip", 40, 200), t("Left 41°", 40, 260)]), f])
vale(completa.izq[.cadera]?.valor == 41 && completa.sinDatoZonas.isEmpty, "si una trae el dato que a la otra le faltaba, queda el dato")
vale(!R.juntar([]).entendida, "sin capturas, nada")

// MARK: Lo que ve la persona
let b = R.borrador(junta)
vale(b.textos.count == 12 && b.textos[.componente(.fuerza)] == "71" && b.textos[.grados(.isquios, .der)] == "52" && b.dudas.isEmpty && b.niveles[.pecho] == .bajo, "la revisión trae cada cifra en su casilla")
vale(R.borrador(sinSigno).dudas == [.grados(.cuello, .izq), .grados(.cuello, .der)], "y marca las dudosas")
vale(R.motivo(junta, capturas: 2) == nil && R.motivo(pelea, capturas: 2) == nil && R.motivo(sinNombre, capturas: 1) == nil, "con algo que revisar, se abre la revisión")
vale(R.motivo(R.leer([t("Hola", 1, 1)]), capturas: 1)?.contains("No entendí esa captura") == true, "si no se entiende, lo dice")
vale(R.motivo(R.leer([t("Cardio", 40, 300), t("—", 800, 300)]), capturas: 1)?.contains("todavía no hay datos") == true, "si la captura no trae datos, lo dice")
vale([R.motivo(R.leer([]), capturas: 3), R.motivo(R.leer([t("Hip", 1, 1), t("No data yet", 1, 60)]), capturas: 1)].allSatisfy { $0?.contains("No se guardó nada") == true }, "y aclara que no se guardó nada")
vale(R.nota(sinEntender: 0, choques: 0) == nil && R.nota(sinEntender: 2, choques: 1)?.contains("2 capturas") == true, "la nota de la revisión solo sale si hay algo que decir")

print(fallas == 0 ? "TODO BIEN" : "\(fallas) FALLAS")
exit(fallas == 0 ? 0 : 1)
