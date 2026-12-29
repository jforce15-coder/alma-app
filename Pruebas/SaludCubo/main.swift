// La portada de Health y su cubo se ponen de acuerdo (Alma/Health/SaludPortadaReglas.swift con AvatarReglas, de
// Alma/Health/EscaneoReglas.swift): lo que la portada cree que ocupa la silueta es lo que la cámara del cubo deja ver, en
// cualquier pantalla. Las corre el robot en cada PR (testflight.yml, «Probar la portada de Health»).
import Foundation

var fallas = 0
func vale(_ c: Bool, _ q: String) { print((c ? "✓ " : "✗ ") + q); if !c { fallas += 1 } }

let A = AvatarReglas.self, S = SaludPortadaReglas.self
let formas: [Double] = [0.25, 0.3, 0.46, 0.5, 0.69, 0.75, 1, 1.33, 1.44, 2.17, 4]
for p in EscaneoParte.allCases {
    let cabe = formas.allSatisfy { (f: Double) -> Bool in
        // De cerca (como abre), el ancho que tiene que entrar, medido en altos del cubo.
        let ocupa: Double = A.anchoQueEntra(p).cerca / A.cuadro(p, forma: f).cerca
        return ocupa <= S.silueta + 1e-9
    }
    vale(cabe, "\(p.rawValue): de cerca la silueta no ocupa más ancho del que la portada le cuenta")
}
// Pantallas de verdad (ancho, alto, orilla, arriba, abajo): si los datos van al lado, la silueta como abre no llega a la columna.
let pantallas: [(Double, Double, Double, Double, Double)] = [(852, 393, 59, 0, 21), (932, 430, 59, 0, 21), (812, 375, 50, 0, 21), (667, 375, 0, 0, 0),
                                                              (1180, 820, 0, 24, 20), (1366, 1024, 0, 24, 20), (1133, 744, 0, 24, 20)]
var libres = true, todasAlLado = true
for (ancho, alto, orilla, arriba, abajo) in pantallas {
    if !S.alLado(ancho: ancho, alto: alto, orilla: orilla, arriba: arriba, abajo: abajo, cuantos: 3) { todasAlLado = false }
    let f: Double = A.forma(ancho: ancho, alto: alto)
    for p in EscaneoParte.allCases {
        let silueta: Double = A.anchoQueEntra(p).cerca / A.cuadro(p, forma: f).cerca * alto
        let bordeSilueta: Double = ancho / 2 + silueta / 2, bordeColumna: Double = ancho - orilla - S.margen - S.columna
        if bordeSilueta > bordeColumna { libres = false }
    }
}
vale(todasAlLado, "acostado, en iPhone y iPad, los datos van al lado")
vale(libres, "y ahí la silueta, como abre, no llega a la columna de datos")
// De pie la silueta llena el ancho: por eso los datos van abajo, sobre la neblina.
let dePie: Double = A.forma(ancho: 393, alto: 852)
vale(!S.alLado(ancho: 393, alto: 852, orilla: 0, arriba: 59, abajo: 34, cuantos: 3) && A.cuadro(.cuerpo, forma: dePie).cerca * dePie >= A.anchoQueEntra(.cuerpo).cerca - 1e-9, "de pie los hombros entran completos y los datos van abajo")

print(fallas == 0 ? "Portada y cubo: todo bien" : "Portada y cubo: \(fallas) fallas")
exit(fallas == 0 ? 0 : 1)
