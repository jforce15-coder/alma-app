// Pruebas del nivel parejo en la llamada (Alma/NivelLlamadaReglas.swift; Hub #1160 y #1161, Juan, 2-dic-2026).
//   swiftc Alma/FonemasES.swift Alma/VozKokoroReglas.swift Alma/VozPocketReglas.swift Alma/NivelLlamadaReglas.swift Pruebas/NivelLlamada/main.swift -o /tmp/nivel-llamada && /tmp/nivel-llamada
// Las corre el robot en cada PR (testflight.yml, «Probar el nivel parejo de la llamada»). Audio sintético (tonos): el audio
// de ElevenLabs nunca se usa como entrada.
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
typealias N = NivelLlamadaReglas
typealias G = VozPocketReglas
let hz = 48000   // el formato de la llamada de Alma (agent_output_audio_format pcm_48000)

func tono(_ db: Float, _ seg: Double, desde: Int = 0) -> [Float] {
    let amp = pow(10, db / 20) * Float(2).squareRoot()   // un seno con ese nivel (RMS) en dB
    return (0..<Int(Double(hz) * seg)).map { amp * Float(sin(2 * Double.pi * 220 * Double($0 + desde) / Double(hz))) }
}
func silencio(_ seg: Double) -> [Float] { [Float](repeating: 0, count: Int(Double(hz) * seg)) }
func rmsDb(_ a: ArraySlice<Float>) -> Float { 20 * log10(G.rms(Array(a)) + 1e-9) }
/// Como llega de ElevenLabs: en trozos (aquí de 100 ms), con el estado que sigue de uno a otro.
func porTrozos(_ a: [Float], _ e: inout N.Estado) -> [Float] {
    var out: [Float] = []
    for i in stride(from: 0, to: a.count, by: hz / 10) { out += N.nivelar(Array(a[i..<min(a.count, i + hz / 10)]), &e, hz: hz) }
    return out
}

// La misma función de la voz gratis (no una copia): con sus valores de siempre da lo mismo que antes.
let muestra = tono(-20, 0.5).map { $0 * 0.7 } + tono(-32, 0.5)
var p1 = G.Pulido(), p2 = G.Pulido()
revisa(G.nivelar(muestra, &p1) == G.nivelar(muestra, &p2, hz: G.hz, objetivo: G.nivelObjetivo), "la voz gratis sigue igual (24 kHz y −26,5 dB de fábrica)")

// Nada de voz: tal cual
var e0 = N.Estado()
let calla = silencio(0.5)
revisa(porTrozos(calla, &e0) == calla && e0.fondo == nil, "el silencio pasa igual y no mueve el fondo")

// Una voz pareja queda igual: no sube ni baja el volumen general
var e1 = N.Estado()
let pareja = tono(-20, 2)
let p = porTrozos(pareja, &e1)
revisa(p.count == pareja.count, "no pierde ni agrega muestras")
revisa(abs(rmsDb(p[(hz / 2)...]) - rmsDb(pareja[(hz / 2)...])) < 0.5, "una voz que ya va pareja suena igual (ElevenLabs no se baja a −26,5 dB)")

// Una oración fuerte y luego una suave, con una pausa: la suave sube; la fuerte no baja
var e2 = N.Estado()
let fuerte = tono(-18, 2), suave = tono(-30, 2, desde: 2 * hz), pausa = silencio(0.3)
let entra = fuerte + pausa + suave
let sale = porTrozos(entra, &e2)
let iS = fuerte.count + pausa.count
let antes = rmsDb(fuerte[(hz / 2)..<(3 * hz / 2)]) - rmsDb(suave[(hz / 2)..<(3 * hz / 2)])
let despues = rmsDb(sale[(hz / 2)..<(3 * hz / 2)]) - rmsDb(sale[(iS + hz / 2)..<(iS + 3 * hz / 2)])
revisa(antes > 11 && despues < antes - 3 && despues > 2, String(format: "de una oración a otra: de %.1f dB de diferencia a %.1f dB (se empareja sin aplanar)", antes, despues))
revisa(abs(rmsDb(sale[(hz / 2)..<(3 * hz / 2)]) - rmsDb(fuerte[(hz / 2)..<(3 * hz / 2)])) < 1, "la oración fuerte casi no cambia (el volumen general se queda)")
revisa(sale[fuerte.count..<iS].allSatisfy { $0 == 0 }, "la pausa sigue en silencio (no se le sube ruido)")

// Sin escalones: la ganancia se mueve despacio dentro de la oración
var e3 = N.Estado()
let cae = tono(-18, 1.5) + tono(-27, 1.5, desde: Int(1.5 * Double(hz)))
let n3 = porTrozos(cae, &e3)
let B = hz / 100
var pasoMax: Float = 0
for k in 1..<(n3.count / B) {
    let g = rmsDb(n3[(k * B)..<((k + 1) * B)]) - rmsDb(cae[(k * B)..<((k + 1) * B)])
    let g0 = rmsDb(n3[((k - 1) * B)..<(k * B)]) - rmsDb(cae[((k - 1) * B)..<(k * B)])
    pasoMax = max(pasoMax, abs(g - g0))
}
revisa(pasoMax < 0.5, String(format: "la ganancia se mueve como mucho %.2f dB cada 10 ms (sin bombeo)", pasoMax))
revisa(n3.allSatisfy { abs($0) <= G.picoMax + 1e-4 }, "nada pasa de 0,9: sin recortes")

// Algo muy fuerte de golpe tras lo suave: nada pasa de 0,9
var e4 = N.Estado()
let golpe = porTrozos(tono(-34, 1) + tono(-3, 0.5, desde: hz), &e4)
revisa(golpe.allSatisfy { abs($0) <= G.picoMax + 1e-4 }, "un golpe fuerte tras lo suave no se sube ni se recorta")

// El fondo se queda en un rango sano
var e5 = N.Estado()
_ = porTrozos(tono(-50, 1) + tono(-38, 1), &e5)
revisa((e5.fondo ?? 0) < N.fondoMin, "un fondo muy bajo se mide como es…")
let bajo = porTrozos(tono(-38, 1), &e5)
revisa(bajo.allSatisfy { abs($0) <= G.picoMax + 1e-4 }, "…pero el objetivo no baja de \(N.fondoMin) dB")

// PCM de 16 bits como llega de ElevenLabs
var e6 = N.Estado()
let cero = Data(count: 9600)
revisa(N.nivelarPCM16(cero, &e6, hz: hz) == cero, "PCM en silencio: los mismos bytes")
var e7 = N.Estado()
var pcm = Data()
for x in tono(-20, 0.2) { let v = UInt16(bitPattern: Int16((x * 32767).rounded())); pcm.append(UInt8(v & 0xff)); pcm.append(UInt8(v >> 8)) }
let pcmSale = N.nivelarPCM16(pcm, &e7, hz: hz)
revisa(pcmSale.count == pcm.count, "PCM: el mismo largo")
var dif = 0
for i in stride(from: 0, to: pcm.count, by: 2) {
    let a = Int(Int16(bitPattern: UInt16(pcm[i]) | (UInt16(pcm[i + 1]) << 8))), b = Int(Int16(bitPattern: UInt16(pcmSale[i]) | (UInt16(pcmSale[i + 1]) << 8)))
    dif = max(dif, abs(a - b))
}
revisa(dif < 600, "PCM: el primer trozo de una voz pareja casi no cambia (little endian bien leído; \(dif))")
revisa(N.nivelarPCM16(Data([1]), &e7, hz: hz) == Data([1]), "un byte suelto no rompe nada")

// Cuándo se nivela
revisa(N.aplica(conVozLocal: false, encendido: true), "la voz de ElevenLabs en la llamada: sí")
revisa(!N.aplica(conVozLocal: true, encendido: true), "la voz local ya viene nivelada (y su tecleo y su «ajá» son bajitos a propósito): no")
revisa(!N.aplica(conVozLocal: false, encendido: false), "si el Hub la apaga (nivel_llamada: false): no")
revisa(N.encendido(nil) && N.encendido([:]) && N.encendido(["nivel_llamada": true]) && !N.encendido(["nivel_llamada": false]), "de fábrica encendido; la ficha la puede apagar")

print(fallos == 0 ? "\nTodo bien." : "\n\(fallos) fallo(s).")
exit(fallos == 0 ? 0 : 1)
