import Foundation

var fallas = 0
func vale(_ c: Bool, _ q: String) { print((c ? "✓ " : "✗ ") + q); if !c { fallas += 1 } }

let S = EscaneoSoloReglas.self
func visto(luz: Double = 0.5, arriba: Double? = 0.9, abajo: Double? = 0.1, centro: Double? = 0.5) -> EscaneoSoloVisto {
    EscaneoSoloVisto(luz: luz, arriba: arriba, abajo: abajo, centro: centro)
}

// El encuadre del cuerpo: de la cabeza a los pies
vale(S.aviso(.cuerpo, visto()) == .completo, "de la cabeza a los pies, con aire y al centro: completo")
vale(S.aviso(.cuerpo, visto(luz: 0.05)) == .pocaLuz && S.aviso(.cuerpo, visto(luz: .nan)) == .pocaLuz, "sin luz, lo primero que se dice es la luz")
vale(S.aviso(.cuerpo, visto(arriba: nil, abajo: nil, centro: nil)) == .sinPersona, "sin nadie enfrente, se dice")
vale(S.aviso(.cuerpo, visto(arriba: nil, abajo: nil)) == .alejate, "muy cerca (ni cabeza ni pies): aléjate")
vale(S.aviso(.cuerpo, visto(arriba: 0.99, abajo: 0.01)) == .alejate, "se cortan la cabeza y los pies: aléjate")
vale(S.aviso(.cuerpo, visto(arriba: 0.7, abajo: nil)) == .bajalo, "no se ven los pies y sobra arriba: baja el teléfono")
vale(S.aviso(.cuerpo, visto(arriba: 0.95, abajo: 0.02)) == .alejate, "no se ven los pies y no sobra arriba: aléjate")
vale(S.aviso(.cuerpo, visto(arriba: nil, abajo: 0.3)) == .subelo, "se corta la cabeza y sobra abajo: sube el teléfono")
vale(S.aviso(.cuerpo, visto(arriba: 1.02, abajo: 0.08)) == .alejate, "se corta la cabeza y no sobra abajo: aléjate")
vale(S.aviso(.cuerpo, visto(arriba: 0.6, abajo: 0.3)) == .acercate, "muy lejos, se ve chico: acércate")
vale(S.aviso(.cuerpo, visto(centro: 0.9)) == .alCentro && S.aviso(.cuerpo, visto(centro: 0.1)) == .alCentro, "a un lado: al centro")
vale(S.aviso(.cuerpo, visto(arriba: .nan)) == .alejate && S.aviso(.cuerpo, visto(centro: .nan)) == .sinPersona, "con números rotos no se rompe ni da por bueno el cuadro")
vale(S.aviso(.cuerpo, visto(arriba: 0.9, abajo: 0.05)) != .completo, "los tobillos pegados al borde no bastan: los pies tienen que caber")
vale(S.coronilla(nariz: 0.8, tobillo: 0.1) > 0.8 && S.coronilla(nariz: 0.8, tobillo: nil) > 0.8 && S.coronilla(nariz: 0.8, tobillo: 0.9) > 0.8, "la coronilla siempre queda arriba de la nariz")

// El encuadre de la cara
vale(S.aviso(.cara, visto(arriba: 0.7, abajo: 0.3)) == .completo, "la cara de buen tamaño y al centro: completo")
vale(S.aviso(.cara, visto(arriba: 0.9, abajo: 0.1)) == .alejate, "la cara llena el cuadro: aleja el teléfono")
vale(S.aviso(.cara, visto(arriba: 0.55, abajo: 0.45)) == .acercate, "la cara se ve chica: acerca el teléfono")
vale(S.aviso(.cara, visto(arriba: 0.99, abajo: 0.6)) == .subelo && S.aviso(.cara, visto(arriba: 0.4, abajo: 0.01)) == .bajalo, "la cara cortada arriba o abajo: mueve el teléfono")
vale(S.aviso(.cara, visto(arriba: 0.7, abajo: 0.3, centro: 0.85)) == .alCentro, "la cara a un lado: céntrala")

// Lo que se dice
let frases = EscaneoParte.allCases.flatMap { p in EscaneoSoloAviso.allCases.map { S.texto($0, p) } }
vale(frases.allSatisfy { !$0.isEmpty && $0.count <= 45 }, "cada aviso es una frase corta: se lee de lejos y se dice rápido")
vale(EscaneoParte.allCases.allSatisfy { p in Set(EscaneoSoloAviso.allCases.map { S.texto($0, p) }).count == EscaneoSoloAviso.allCases.count }, "cada aviso dice algo distinto")
vale(S.texto(.alejate, .cuerpo) == "Aléjate un paso." && S.texto(.completo, .cuerpo) == "Ya te veo completo." && S.fin(.cuerpo) == "Listo, ya puedes acercarte.", "las frases que pidió Juan, tal cual")
vale(S.apoya(.cuerpo).contains("pecho") && S.apoya(.cara).contains("cara"), "la primera frase dice cómo poner el teléfono")
vale(S.noTeVi(.cuerpo, .pocaLuz).contains("luz") && S.noTeVi(.cuerpo, .alejate).contains("pies") && S.noTeVi(.cara, .acercate).contains("cara"), "al rendirse dice qué faltó")
vale(S.debeDecir("a", ultimo: nil, hace: 100) && !S.debeDecir("a", ultimo: "a", hace: 3) && S.debeDecir("a", ultimo: "a", hace: S.repite), "la misma frase no se repite enseguida")
vale(!S.debeDecir("b", ultimo: "a", hace: 0.5) && S.debeDecir("b", ultimo: "a", hace: S.entreFrases), "una frase nueva no pisa a la anterior antes de que se entienda")

// La cuenta atrás
vale(!S.empiezaCuenta(bienHace: 0.5) && S.empiezaCuenta(bienHace: S.firme) && !S.empiezaCuenta(bienHace: .nan), "la cuenta empieza cuando lleva un rato viéndose completo")
vale(S.cuentaAtras(pasaron: 0) == 3 && S.cuentaAtras(pasaron: 1.2) == 2 && S.cuentaAtras(pasaron: 2.9) == 1 && S.cuentaAtras(pasaron: 3) == nil, "3, 2, 1 y ya")
vale(S.cuentaAtras(pasaron: -1) == 3 && S.cuentaAtras(pasaron: .nan) == 3, "con el reloj roto, la cuenta no se salta")
vale(S.sigueCuenta(.alCentro) && S.sigueCuenta(.completo) && !S.sigueCuenta(.sinPersona) && !S.sigueCuenta(.pocaLuz), "la cuenta sigue si se mueve un poco; si se va o falta luz, vuelve a encuadrar")

// Los límites: nada espera para siempre
vale(!S.seRindeEncuadre(incompletoHace: 19, pasaron: 30) && S.seRindeEncuadre(incompletoHace: 20, pasaron: 30), "20 s viéndose incompleto o sin luz: se rinde, lo dice y deja reintentar")
vale(!S.seRindeEncuadre(incompletoHace: nil, pasaron: 60) && S.seRindeEncuadre(incompletoHace: nil, pasaron: S.topeEncuadre) && S.seRindeEncuadre(incompletoHace: nil, pasaron: .nan), "con nadie enfrente da tiempo de acomodar el teléfono, pero tampoco espera para siempre")
vale(S.sinCompleto == 20 && S.topeEncuadre > S.sinCompleto && S.topeAbrir > 0 && S.topePausa > 0 && S.despedida > 0 && S.antesDeContar > 0 && S.gracia > 0, "cada pantalla del modo solo tiene su límite")
vale(EscaneoParte.allCases.allSatisfy { p in !S.seRindeVuelta(p, sinVerHace: 2, pasaron: S.duracion(p)) && S.seRindeVuelta(p, sinVerHace: S.perdido(p), pasaron: 5) && S.seRindeVuelta(p, sinVerHace: 0, pasaron: S.topeVuelta(p)) && S.seRindeVuelta(p, sinVerHace: .nan, pasaron: 1) }, "la vuelta se detiene si lo pierde de vista o si las fotos no salen")
vale(EscaneoParte.allCases.allSatisfy { S.topeVuelta($0) > S.duracion($0) }, "el tope de la vuelta deja terminar una vuelta normal")

// La vuelta: fotos solas a ritmo fijo
vale(S.total(.cuerpo) == 48 && S.cada(.cuerpo) * Double(S.total(.cuerpo)) >= 40 && S.cada(.cuerpo) * Double(S.total(.cuerpo)) <= 50, "cuerpo: 48 fotos en una vuelta de 40 a 50 s")
vale(S.total(.cara) >= EscaneoReglas.fotosMinimas && S.total(.cuerpo) >= EscaneoReglas.fotosMinimas, "siempre salen más fotos que el mínimo para armar")
vale(S.tramos(.cuerpo).count == 4 && Set(S.tramos(.cuerpo).map { $0.fotos }).count == 1, "la vuelta del cuerpo va en cuatro cuartos iguales: la voz avisa en cada uno")
vale(S.tramos(.cara).map { $0.texto }.joined().contains("izquierda") && S.tramos(.cara).map { $0.texto }.joined().contains("derecha") && S.tramos(.cara).map { $0.texto }.joined().contains("sube") && S.tramos(.cara).map { $0.texto }.joined().contains("baja"), "la cara: a la izquierda, a la derecha, arriba y abajo")
vale(!S.tocaFoto(.cuerpo, fotos: 0, enVuelo: false, pasaron: 1) && S.tocaFoto(.cuerpo, fotos: 0, enVuelo: false, pasaron: S.arranque), "la primera foto espera a que se oiga «gira»")
vale(!S.tocaFoto(.cuerpo, fotos: 5, enVuelo: false, pasaron: S.arranque + 4.9) && S.tocaFoto(.cuerpo, fotos: 5, enVuelo: false, pasaron: S.arranque + 5), "una foto cada segundo, ni antes")
vale(!S.tocaFoto(.cuerpo, fotos: 5, enVuelo: true, pasaron: 100), "una foto a la vez: no pide otra mientras la anterior se guarda")
vale(!S.tocaFoto(.cuerpo, fotos: 48, enVuelo: false, pasaron: 1000) && !S.tocaFoto(.cuerpo, fotos: -1, enVuelo: false, pasaron: 1000) && !S.tocaFoto(.cuerpo, fotos: 1, enVuelo: false, pasaron: .nan), "nunca toma más fotos de las que lleva la vuelta")
vale(S.tramo(.cuerpo, fotos: 0) == 0 && S.tramo(.cuerpo, fotos: 11) == 0 && S.tramo(.cuerpo, fotos: 12) == 1 && S.tramo(.cuerpo, fotos: 36) == 3 && S.tramo(.cuerpo, fotos: 99) == 3, "el tramo sale de las fotos que lleva")
vale(!S.completa(.cuerpo, fotos: 47) && S.completa(.cuerpo, fotos: 48) && S.completa(.cara, fotos: S.total(.cara)), "la vuelta está completa con todas sus fotos")
vale(S.avance(.cuerpo, fotos: 0) == 0 && S.avance(.cuerpo, fotos: 24) == 0.5 && S.avance(.cuerpo, fotos: 480) == 1 && S.avance(.cuerpo, fotos: -3) == 0, "el anillo va de 0 a 1 y no se pasa")
vale(S.foto(1, heic: true) == "foto-001.heic" && S.foto(48, heic: false) == "foto-048.jpg" && S.foto(7, heic: true) < S.foto(12, heic: true), "las fotos quedan en orden en su carpeta")

print(fallas == 0 ? "Escaneo solo: todo bien" : "Escaneo solo: \(fallas) fallas")
exit(fallas == 0 ? 0 : 1)
