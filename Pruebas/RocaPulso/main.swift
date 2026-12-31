import Foundation

// Prueba pura del pulso de la roca (Alma/RocaPulso.swift): xcrun swiftc Alma/RocaPulso.swift Pruebas/RocaPulso/main.swift
var fallas = 0
func ok(_ c: Bool, _ m: String) { if c { print("✓ " + m) } else { print("✗ " + m); fallas += 1 } }
func cerca(_ a: Double, _ b: Double, _ e: Double = 1e-9) -> Bool { abs(a - b) < e }

// 1 · el ciclo: 3,6 s, empieza y termina en 0, llega a 1 a la mitad, nunca sale de 0…1
ok(cerca(RocaPulso.fase(0), 0) && cerca(RocaPulso.fase(1.8), 1) && cerca(RocaPulso.fase(3.6), 0, 1e-6), "1 · fase: 0 al empezar, 1 a la mitad, 0 al terminar (3,6 s)")
ok(stride(from: -10.0, through: 50.0, by: 0.137).allSatisfy { let f = RocaPulso.fase($0); return f >= 0 && f <= 1 }, "1 · fase siempre entre 0 y 1 (también con reloj negativo)")
ok(RocaPulso.fase(.nan) == 0 && RocaPulso.fase(.infinity) == 0, "1 · un reloj inválido no rompe la fase")

// 2 · siempre respira: quieta y en llamada cambia de tamaño a lo largo del ciclo
let quieta = stride(from: 0.0, to: 3.6, by: 0.05).map { RocaPulso.respira($0, enLlamada: false, quieto: false) }
let llamada = stride(from: 0.0, to: 3.6, by: 0.05).map { RocaPulso.respira($0, enLlamada: true, quieto: false) }
ok((quieta.max()! - quieta.min()!) > 0.025 && quieta.min()! >= 0.97 - 1e-9 && quieta.max()! <= 1 + 1e-9, "2 · quieta respira (se encoge hasta 3 %)")
ok((llamada.max()! - llamada.min()!) > 0.015 && llamada.min()! >= 1 - 1e-9 && llamada.max()! <= 1.02 + 1e-9, "2 · en llamada respira (crece hasta 2 %)")
ok(RocaPulso.respira(0.9, enLlamada: true, quieto: true) == 1, "2 · con «reducir movimiento» se queda quieta")

// 3 · la voz: crece con el nivel (Alma, Claudio o tú), hasta 20 %, y un nivel malo no la congela
ok(RocaPulso.voz(0) == 1 && cerca(RocaPulso.voz(1), 1.2) && cerca(RocaPulso.voz(5), 1.2), "3 · la voz la agranda hasta 20 % y no más")
ok(RocaPulso.voz(0.25) < RocaPulso.voz(0.5) && RocaPulso.voz(0.5) < RocaPulso.voz(0.9), "3 · más voz, más grande")
ok(RocaPulso.voz(.nan) == 1 && RocaPulso.voz(-3) == 1, "3 · un nivel inválido cuenta como silencio")
ok(stride(from: 0.0, to: 7.2, by: 0.3).allSatisfy { RocaPulso.total($0, nivel: 0.7, enLlamada: true, quieto: false) > RocaPulso.total($0, nivel: 0, enLlamada: true, quieto: false) }, "3 · hablando, siempre más grande que callada (la respiración no tapa la voz)")
let conVoz = stride(from: 0.0, to: 3.6, by: 0.05).map { RocaPulso.total($0, nivel: 0.5, enLlamada: true, quieto: false) }
ok((conVoz.max()! - conVoz.min()!) > 0.015, "3 · con la voz sigue respirando (el pulso nunca se detiene)")

// 4 · el halo: su propia capa, respira y sube con la voz, nunca pasa de 1
ok(RocaPulso.halo(1.8, nivel: 0, quieto: false) > RocaPulso.halo(0, nivel: 0, quieto: false), "4 · el halo respira con la piedra")
ok(RocaPulso.halo(0, nivel: 1, quieto: false) > RocaPulso.halo(0, nivel: 0, quieto: false) && RocaPulso.halo(1.8, nivel: 1, quieto: false) <= 1, "4 · el halo sube con la voz y no pasa de 1")

// 5 · la gelatina de la voz (la de la web, RocaTokens.Gelatina): rebota, se bambolea en cada golpe y no se rompe
let gel = RocaPulso.Gelatina(); gel.azar = { 0.25 }
var tg = 100.0, maxV = 0.0, maxW = 0.0, cruces = 0, antesV = 0.0
for i in 0..<180 { tg += 1.0 / 60; gel.paso(tg, nivel: i < 90 ? 0.9 : 0); maxV = max(maxV, gel.v); maxW = max(maxW, abs(gel.w)); if (gel.v - 0.135) * (antesV - 0.135) < 0 { cruces += 1 }; antesV = gel.v }
ok(maxV > 0.05 && maxV <= RocaTokens.Gelatina.tope + 1e-9, "5 · con la voz crece (hasta el tope de 20 %)")
ok(maxW > 0.01 && maxW <= RocaTokens.Gelatina.bamboleoMax + 1e-9, "5 · cada golpe de voz la bambolea (sin pasar de ±9 %)")
ok(cruces >= 2, "5 · rebota (gelatina) en vez de quedarse firme")
for _ in 0..<240 { tg += 1.0 / 60; gel.paso(tg, nivel: 0) }
ok(abs(gel.v) < 0.01 && abs(gel.w) < 0.01, "5 · en silencio vuelve a su tamaño")
ok(gel.v >= RocaTokens.Gelatina.piso - 1e-9, "5 · nunca más chica que en reposo (piso)")
gel.paso(tg + 0.016, nivel: .nan); gel.paso(.nan, nivel: 0.5)
ok([gel.v, gel.w].allSatisfy { $0.isFinite }, "5 · un nivel o un reloj inválido no la rompen")
ok(RocaTokens.ciclo == 3.6 && RocaTokens.Gelatina.resorte == 0.34 && RocaTokens.Gelatina.amortiguacion == 0.36, "5 · los mismos números que la web (roca.json)")

// 6 · un solo brillo interno (Juan, 4-dic-2026): suave, blanco cálido con tono anaranjado; una expresión lo tiñe, no suma otro
let reposo = RocaTokens.luzNucleo + RocaTokens.luzTinte, rojo: UInt32 = 0xFF5A48
func canales(_ c: UInt32) -> [UInt32] { [(c >> 16) & 0xFF, (c >> 8) & 0xFF, c & 0xFF] }
ok(RocaTokens.luzFuerza > 0 && RocaTokens.luzFuerza <= 0.7, "6 · el brillo interno es más suave (fuerza ≤ 0,7)")
ok(RocaTokens.luzTinte.allSatisfy { let k = canales($0); return k[0] > k[1] && k[1] > k[2] && k[2] >= 0x90 }, "6 · su tinte es blanco cálido con tono anaranjado (nada de naranja saturado)")
ok(RocaBrillo.mezcla(0x000000, hacia: 0xFFFFFF, 0.5) == 0x808080 && RocaBrillo.mezcla(0x123456, hacia: nil, 1) == 0x123456 && RocaBrillo.mezcla(0x123456, hacia: 0xFFFFFF, .nan) == 0x123456, "6 · la mezcla de colores (y sin color o con k inválido, el mismo)")
ok(RocaBrillo.colores(nil) == reposo && RocaBrillo.colores(rojo, tine: 0) == reposo, "6 · sin expresión, el brillo es exacto el de reposo")
let enojado = RocaBrillo.colores(rojo)
ok(enojado.suffix(3).allSatisfy { $0 == rojo } && canales(enojado[0])[1] < canales(reposo[0])[1] && enojado[0] != rojo, "6 · con enojo el brillo oficial se pone rojo (el tinte entero; el núcleo, en parte)")
var fu = RocaBrillo.Fundido()
ok(fu.ahora(5, quieto: false) == reposo, "6 · al empezar, el brillo de reposo")
fu.cambia(a: rojo, t: 10, quieto: false)
let medio = fu.ahora(10 + RocaTokens.luzFundido / 2, quieto: false)
ok(fu.ahora(10, quieto: false) == reposo && fu.ahora(10 + RocaTokens.luzFundido, quieto: false) == enojado && medio != reposo && medio != enojado, "6 · cambia de color con un fundido, sin saltos")
fu.cambia(a: nil, t: 10 + RocaTokens.luzFundido / 2, quieto: false)
ok(fu.ahora(10 + RocaTokens.luzFundido / 2, quieto: false) == medio && fu.ahora(100, quieto: false) == reposo, "6 · si cambia a mitad, sigue desde donde iba y vuelve a su color de reposo")
fu.cambia(a: rojo, t: 200, quieto: true)
ok(fu.ahora(200, quieto: true) == enojado, "6 · con «reducir movimiento», el color cambia sin fundido")

// 7 · una sola cara (Juan, 17-dic-2026): los ojos redondos de la roca del inicio, con los números de la web (roca.json)
let O = RocaTokens.Ojos.self
ok(O.x > 0.2 && O.x < 0.35 && O.y < -0.25 && O.y > -0.4 && O.r > 0.07 && O.r < 0.11, "7 · dos ojos redondos arriba del centro, separados y chicos (los de rocaCaraPose en reposo)")
let parp = stride(from: 0.0, to: O.parpadeo * 3, by: 0.01).map { RocaPulso.parpadeo($0, quieto: false) }
ok(parp.allSatisfy { $0 >= 0 && $0 <= O.cierra + 1e-9 } && parp.max()! > O.cierra * 0.9, "7 · parpadea y nunca cierra más que Ojos.cierra")
ok(Double(parp.filter { $0 > 0 }.count) * 0.01 <= 3 * O.dura + 0.05, "7 · el parpadeo dura poco (Ojos.dura por cada ciclo)")
ok(RocaPulso.parpadeo(O.parpadeo / 2 + O.dura / 2, quieto: true) == 0 && RocaPulso.parpadeo(.nan, quieto: false) == 0, "7 · con «reducir movimiento» o un reloj inválido, los ojos quedan abiertos")
ok(RocaPulso.parpadeo(-O.parpadeo / 2 + O.dura / 2, quieto: false) > 0, "7 · con reloj negativo también parpadea (sin saltos)")

// 8 · el borde de Alma expandida respira con la piedra (la web: .84 + .32 · el pulso de sa-nav; nunca un ciclo propio)
let P = RocaPulso.periodo
ok(abs(RocaPulso.borde(0, quieto: false) - 0.84) < 1e-9 && abs(RocaPulso.borde(P / 2, quieto: false) - 1.16) < 1e-9, "8 · el borde va de 0,84 a 1,16, como en la web")
ok(stride(from: 0.0, to: P * 3, by: 0.05).allSatisfy { abs(RocaPulso.borde($0, quieto: false) - (0.84 + 0.32 * RocaPulso.fase($0))) < 1e-9 }, "8 · el borde sube y baja en fase con el halo (el mismo ciclo de la piedra)")
ok(RocaPulso.borde(P / 2, quieto: true) == 1 && RocaPulso.borde(.nan, quieto: false) == 0.84, "8 · con «reducir movimiento», fijo en 1; con un reloj inválido, sin saltar")

if fallas > 0 { print("\(fallas) falla(s)"); exit(1) }
print("Todo bien.")
