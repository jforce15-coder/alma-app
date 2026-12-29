// Pruebas de la foto borrosa en la app (Alma/FotoFundidaReglas.swift; Juan, 24-dic-2026; Hub Decisión 195). Corren solas:
//   swiftc Alma/FotoFundidaReglas.swift Pruebas/FotoFundida/main.swift -o /tmp/foto-fundida && /tmp/foto-fundida
// Las corre el robot en cada PR (testflight.yml, «Probar Foto fundida»).
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
typealias F = FotoFundidaReglas

let a = F.archivo("https://ejemplo.invalid/foto-1.jpg"), b = F.archivo("https://ejemplo.invalid/foto-2.jpg")
revisa(a != nil && a == F.archivo("https://ejemplo.invalid/foto-1.jpg") && a != b, "cada foto tiene su archivo, siempre el mismo")
revisa(a?.count == 20 && a?.hasSuffix(".jpg") == true && a?.allSatisfy { "0123456789abcdef.jpg".contains($0) } == true, "el nombre es solo hexadecimal (nada de la dirección)")
revisa(F.archivo("http://ejemplo.invalid/x.jpg") == nil && F.archivo("javascript:alert(1)") == nil && F.archivo("file:///etc/x") == nil && F.archivo("") == nil && F.archivo("https://") == nil,
       "solo direcciones https")
revisa(F.archivo("https://x.invalid/" + String(repeating: "a", count: 3000)) == nil, "una dirección enorme no se guarda")
let t1 = F.tamano(ancho: 1600, alto: 900), t2 = F.tamano(ancho: 300, alto: 1200)
revisa(t1.ancho == 16 && t1.alto == 9 && t2.alto == 16 && t2.ancho == 4, "la copia mide 16 px de lado mayor, sin deformarse")
revisa(F.tamano(ancho: 4000, alto: 2).alto == 1 && F.tamano(ancho: 0, alto: 10).ancho == 16 && F.tamano(ancho: .nan, alto: 10).alto == 16, "nunca menos de 1 px ni un tamaño raro")
revisa(F.fundido(quieto: false) == 0.25 && F.fundido(quieto: true) == 0, "el fundido; con Reducir movimiento, sin fundido")
revisa(F.enMemoria > 0 && F.enMemoria <= 60, "la memoria de la sesión tiene tope")

print(fallos == 0 ? "\nTodo bien." : "\n\(fallos) fallo(s).")
exit(fallos == 0 ? 0 : 1)
