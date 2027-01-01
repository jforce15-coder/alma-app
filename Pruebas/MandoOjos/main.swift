import Foundation
import ImageIO
// Los ojos de Alma Control sobre fotos de verdad (las capturas del simulador): lee el texto, el cerebro lo encuentra y las
// reglas deciden. Lo corre .github/workflows/alma-control.yml:  /tmp/ojos <carpeta con lista.png, codigo.png, trabaja.png, si.png>

func foto(_ n: String) -> CGImage {
    let u = URL(fileURLWithPath: CommandLine.arguments[1]).appendingPathComponent(n + ".png")
    guard let s = CGImageSourceCreateWithURL(u as CFURL, nil), let i = CGImageSourceCreateImageAtIndex(s, 0, nil) else { print("FALLA: no está \(u.path)"); exit(1) }
    return i
}
var fallas = 0
func revisa(_ bien: Bool, _ que: String) { print((bien ? "OK    " : "FALLA ") + que); if !bien { fallas += 1 } }

// Qué se ve en cada captura: así se sabe que Alma abrió la función y no otra pantalla.
let espera = ["apagada": "Encender", "inicio": "Conectar", "preparar": "Preparar este iPhone", "lista": "Hazlo", "codigo": "Cancelar", "trabaja": "Parar", "si": "Sí, hazlo"]
for (n, texto) in espera.sorted(by: { $0.key < $1.key }) {
    let vistos = try MandoOjos.leer(foto(n)).textos.map(\.texto)
    print("\(n): " + vistos.joined(separator: " · "))
    revisa(vistos.contains { MandoReglas.llano($0).contains(MandoReglas.llano(texto)) }, "«\(n)» muestra «\(texto)»")
}

let trabaja = try MandoOjos.leer(foto("trabaja"))
if case .hacer(.tocar(let x, let y)) = MandoCerebroLocal.buscar("Parar", trabaja) {
    revisa((0.35...0.65).contains(x) && (0.4...0.9).contains(y), "encuentra «Parar» en la foto, en \(x), \(y)")
} else { revisa(false, "no encontró «Parar»: \(trabaja.textos.map(\.texto))") }

let si = try MandoOjos.leer(foto("si"))
if case .hacer(let toque) = MandoCerebroLocal.buscar("Sí, hazlo", si) {
    let v = MandoReglas.revisar(toque, pantalla: si, app: MandoApps.todas[0], afuera: true, aprobada: nil)
    if case .pideSi = v { revisa(true, "tocar «Sí, hazlo» pide el sí") } else { revisa(false, "tocar «Sí, hazlo» dio \(v)") }
} else { revisa(false, "no encontró «Sí, hazlo»: \(si.textos.map(\.texto))") }

// La pantalla de inicio de la función nombra contraseñas, pagos y bancos: leída de una foto, es privada.
let inicio = try MandoOjos.leer(foto("inicio")), lista = try MandoOjos.leer(foto("lista"))
revisa(MandoReglas.pantallaPrivada(inicio) != nil || MandoReglas.pantallaPrivada(lista) != nil, "reconoce una pantalla que habla de contraseñas, pagos y bancos")
revisa(MandoReglas.pantallaPrivada(trabaja) == nil, "la de «Parar» no es privada")
exit(fallas == 0 ? 0 : 1)
