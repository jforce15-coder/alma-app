// Pruebas del centro del Grupo privado (Clubs/ClubsCentroReglas.swift; T2, Hub Decisión 067): lo que dice en silencio, y
// que se mueve con la cuenta de la roca y no con otra: con nivel 0 la escala es la del reposo (RocaPulso.respira y
// RocaPulso.halo); la reacción a la voz es la de RocaPulso.Gelatina; con «Reducir movimiento», halo 0,5 fijo y nada se mueve.
// T4 suma aquí lo que muestra mientras suena una nota. Las corre el robot en cada PR (testflight.yml, «Probar Clubs»).
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
func cerca(_ a: Double, _ b: Double, _ e: Double = 1e-9) -> Bool { abs(a - b) <= e }

typealias Ce = ClubsCentroReglas

revisa(Ce.etiqueta(nuevas: 0) == "Al día" && Ce.etiqueta(nuevas: -3) == "Al día", "sin nuevas: «Al día»")
revisa(Ce.etiqueta(nuevas: 1) == "1 nueva", "una: «1 nueva»")
revisa(Ce.etiqueta(nuevas: 5) == "5 nuevas", "varias: «5 nuevas»")

// El pulso: el de la roca (3,6 s, (1 − cos) / 2); la vista anima media vuelta de ida y otra de vuelta.
revisa(cerca(Ce.mediaRespiracion * 2, RocaPulso.periodo) && RocaPulso.periodo == 3.6, "el pulso dura 3,6 s, el de la roca")
revisa(Ce.curva == (0.37, 0.0, 0.63, 1.0), "la curva del pulso es la del banco ((1 − cos) / 2)")

// En silencio, la respiración «quieta» de la roca: la misma cuenta que RocaPulso.
let ts = (0..<200).map { Double($0) * 0.037 }
revisa(ts.allSatisfy { cerca(Ce.quieta(fase: RocaPulso.fase($0), quieto: false).escala, RocaPulso.respira($0, enLlamada: false, quieto: false)) },
       "quieta: la escala es RocaPulso.respira (se encoge al respirar)")
revisa(ts.allSatisfy { cerca(Ce.quieta(fase: RocaPulso.fase($0), quieto: false).halo, RocaPulso.halo($0, nivel: 0, quieto: false)) },
       "quieta: el halo es RocaPulso.halo sin voz")
let q0 = Ce.quieta(fase: 0, quieto: false), q1 = Ce.quieta(fase: 1, quieto: false)
revisa(q0.escala == 1 && cerca(q1.escala, 1 + RocaTokens.quieta) && q1.halo > q0.halo && q1.luz > q0.luz, "al respirar se achica un poco y brilla más")

// Con nivel 0 la escala es la del reposo.
let G0 = RocaPulso.Gelatina()
G0.azar = { 0.3 }
for i in 0..<240 { G0.paso(100 + Double(i) / 60, nivel: 0) }
var reposo = true
for t in ts {
    let p = RocaPulso.fase(t)
    let sinVoz = Ce.cuadro(fase: p, voz: Ce.Voz(), quieto: false)
    let callada = Ce.cuadro(fase: p, voz: Ce.voz(de: G0, q: 0, luzBase: Ce.luzQuieta, haloBase: Ce.haloQuieto), quieto: false)
    if sinVoz != Ce.quieta(fase: p, quieto: false) || callada != sinVoz { reposo = false }
    let sonandoSinNivel = Ce.cuadro(fase: p, voz: Ce.voz(de: G0, q: 1, luzBase: Ce.luzSonando, haloBase: Ce.haloSonando), quieto: false)
    if !cerca(sonandoSinNivel.escala, RocaPulso.respira(t, enLlamada: true, quieto: false)) || sonandoSinNivel.estira != 0 { reposo = false }
}
revisa(reposo, "con nivel 0 la escala es la del reposo (y, sonando sin voz, la respiración de la llamada de RocaPulso)")
revisa(Ce.enReposo(G0, q: 0) && !Ce.enReposo(G0, q: 0.5), "en reposo se puede apagar el bucle; mientras suena, no")

// La voz: la gelatina de RocaPulso y no otra cuenta.
let G = RocaPulso.Gelatina()
G.azar = { 0.3 }
var igual = true, reacciona = false, bambolea = false, dentro = true
for i in 0..<600 {
    let t = 200 + Double(i) / 60
    let nivel = (i / 12) % 3 == 0 ? 0.95 : 0.05                   // golpes de voz
    G.paso(t, nivel: nivel)
    let p = RocaPulso.fase(t)
    let c = Ce.cuadro(fase: p, voz: Ce.voz(de: G, q: 1, luzBase: Ce.luzSonando, haloBase: Ce.haloSonando), quieto: false)
    if !cerca(c.escala, 1 + RocaTokens.llamada * p + G.v) || !cerca(c.estira, G.w) || !cerca(c.angulo, G.angulo) { igual = false }
    if G.v > 0.05 { reacciona = true }
    if abs(G.w) > 0.01 { bambolea = true }
    if !(c.escala <= 1 + RocaTokens.llamada + RocaTokens.Gelatina.tope + 1e-9 && c.escala >= 1 + RocaTokens.Gelatina.piso - 1e-9) { dentro = false }
    if !(c.halo >= 0 && c.halo <= 1 && c.luz >= 0 && c.luz <= 1) { dentro = false }
}
revisa(igual, "sonando, el tamaño y el bamboleo son los de RocaPulso.Gelatina (v y w), sin otra cuenta")
revisa(reacciona && bambolea, "la voz lo hace crecer y bambolear")
revisa(dentro, "nunca crece más que el tope de la gelatina ni se achica de más; halo y luz entre 0 y 1")
let medio = Ce.cuadro(fase: 0.5, voz: Ce.voz(de: G, q: 0.5, luzBase: Ce.luzQuieta, haloBase: Ce.haloQuieto), quieto: false)
let quietaMedio = Ce.quieta(fase: 0.5, quieto: false)
let llamadaMedio = 1 + RocaTokens.llamada * 0.5 + G.v
revisa(cerca(medio.escala, (quietaMedio.escala + llamadaMedio) / 2), "a mitad del paso (q 0,5), la mitad entre quieta y sonando: no salta")

// Con «Reducir movimiento»: quieto, sin gelatina, halo 0,5 fijo (nunca más de 3 destellos por segundo).
var fijo = true
for t in ts {
    let c = Ce.cuadro(fase: RocaPulso.fase(t), voz: Ce.voz(de: G, q: 1, luzBase: Ce.luzSonando, haloBase: Ce.haloSonando), quieto: true)
    if c != Ce.reducido || Ce.quieta(fase: RocaPulso.fase(t), quieto: true) != Ce.reducido { fijo = false }
}
revisa(fijo, "con Reducir movimiento todo queda igual en cada instante")
revisa(Ce.reducido.halo == 0.5 && Ce.reducido.halo == RocaTokens.haloReducir && Ce.reducido.halo == RocaPulso.halo(1, nivel: 1, quieto: true),
       "con Reducir movimiento, halo 0,5 fijo (el de la roca)")
revisa(Ce.reducido.escala == 1 && Ce.reducido.estira == 0, "con Reducir movimiento, sin respirar ni gelatina")

// Lo inválido no lo rompe.
let raro = Ce.cuadro(fase: .nan, voz: Ce.Voz(v: .nan, w: 0, env: .infinity, angulo: 0, q: .nan, luzBase: 0.2, haloBase: 0.5), quieto: false)
revisa(raro.escala.isFinite && raro.halo.isFinite && raro.luz.isFinite, "una fase o una voz inválida no lo rompen")
revisa(Ce.limpia(-1) == 0 && Ce.limpia(2) == 1 && Ce.limpia(.nan) == 0, "limpia deja todo entre 0 y 1")
revisa(cerca(Ce.luzFuerza, 0.5 * RocaTokens.luzFuerza), "la luz de adentro, con la fuerza de la de la roca")

// La Foto que habla (T3 de foto-que-habla): solo tu nota de solo voz mueve tu foto (R-01).
revisa(Ce.hablaMiFoto(soloVoz: true, esMia: true), "tu nota de solo voz: habla tu foto")
revisa(!Ce.hablaMiFoto(soloVoz: true, esMia: false), "la nota de otro nunca mueve una foto (R-01)")
revisa(!Ce.hablaMiFoto(soloVoz: false, esMia: true), "con video se ve lo grabado, no la foto")

print(fallos == 0 ? "\nTodo bien." : "\n\(fallos) fallos.")
exit(fallos == 0 ? 0 : 1)
