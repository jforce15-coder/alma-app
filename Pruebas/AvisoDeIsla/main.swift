// Pruebas del aviso que sale de la isla (Alma/AvisoDeIslaReglas.swift; Juan, 24-dic-2026: «que salga de la isla y que pueda
// esconderse después de 2 minutos»). Las corre el robot en cada PR (testflight.yml, «Probar el aviso de la isla»).
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String) { if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que) } }
typealias R = AvisoDeIslaReglas
typealias A = AlmaEnIslaReglas

revisa(R.dura == 120, "se esconde a los 2 minutos")
let casos: [(String, CGFloat, CGFloat, CGFloat, CGSize)] = [
    ("iPhone con isla", 393, 852, 59, CGSize(width: 393, height: 852)), ("iPhone grande con isla", 440, 956, 62, CGSize(width: 440, height: 956)),
    ("iPhone acostado", 852, 393, 0, CGSize(width: 393, height: 852)), ("iPhone con muesca", 390, 844, 47, CGSize(width: 390, height: 844)),
    ("iPhone con botón", 375, 667, 0, CGSize(width: 375, height: 667)), ("iPad", 1024, 1366, 24, CGSize(width: 1024, height: 1366)),
]
for (n, w, h, arriba, pantalla) in casos {
    let ap = A.siempre(A.isla(ancho: w, alto: h, arriba: arriba, pantalla: pantalla), ancho: w, arriba: arriba)
    let e = R.escondido(ap).rect, a = R.abierto(ap, texto: 50).rect
    revisa(e == ap.isla, n + ": nace de la isla y vuelve a ella")
    revisa(a.minY == ap.isla.minY && abs(a.midX - ap.isla.midX) < 0.01 && a.contains(ap.isla), n + ": crece desde la isla, centrado")
    revisa(a.minX >= A.margen && a.maxX <= w - A.margen && a.width <= R.anchoTope, n + ": no se sale de la pantalla")
    revisa(R.arribaTexto(ap) >= ap.isla.maxY && R.arribaTexto(ap) + 50 <= a.maxY - R.aire + 0.01, n + ": el texto cabe entero y la cámara no lo tapa")
    revisa(R.abierto(ap, texto: 90).rect.height == a.height + 40, n + ": un texto más largo la hace más alta")
}
if fallos > 0 { print("\(fallos) fallos"); exit(1) }
print("Aviso de la isla: todo bien")
