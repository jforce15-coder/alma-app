// Pruebas de la parte pura del Explorador del estabilizador (Alma/EstabilizadorReglas.swift). Usa el registro del anillo.
//   swiftc Alma/DiagnosticoAnilloPuro.swift Alma/EstabilizadorReglas.swift Pruebas/Estabilizador/main.swift -o /tmp/estabilizador && /tmp/estabilizador
// Las corre el robot en cada PR (testflight.yml, «Probar el explorador del estabilizador»).
// Los paquetes esperados salen del programa público om-research (gimbal.py, el que giró un OM3): mismos bytes, mismo CRC.
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
func hexa(_ s: String) -> [UInt8] { s.split(separator: " ").map { UInt8($0, radix: 16)! } }
func ver(_ b: [UInt8]) -> String { b.map { String(format: "%02x", $0) }.joined(separator: " ") }

// MARK: - CRC de DUML

revisa(Estab.crc8([0x55, 0x15, 0x04]) == 0xA9, "CRC-8 de la cabecera de un giro: a9 (como om-research)")
revisa(Estab.crc16([0x55, 0x15, 0x04, 0xA9]) == 0xDF0C, "CRC-16 de la cabecera: df0c, la semilla que usa om-research para el cuerpo")
revisa(Estab.crc16(Array("123456789".utf8)) == 0x7109, "CRC-16 de DJI sobre «123456789»: 7109")

// MARK: - Los paquetes de giro (byte a byte contra om-research)

let rotatePy = Estab.girar(yaw: 1500, tiempo: 10, modo: .velocidad)
revisa(rotatePy == hexa("55 15 04 a9 02 04 01 00 00 04 0c dc 05 00 00 00 00 80 0a 86 7e"), "el giro de rotate.py (velocidad 150°/s): " + ver(rotatePy))
let barrido = Estab.girar(yaw: 450, tiempo: 10, modo: .relativo)
revisa(barrido == hexa("55 15 04 a9 02 04 01 00 00 04 14 c2 01 00 00 00 00 04 0a 77 11"), "el barrido de la página web (45° relativo): " + ver(barrido))

let esperados: [Estab.Orden: String] = [
    .izquierda: "55 15 04 a9 02 04 01 00 00 04 0c 6a ff 00 00 00 00 80 0a 5b 3b",
    .parar: "55 15 04 a9 02 04 01 00 00 04 0c 00 00 00 00 00 00 80 0a 2c 40",
    .derecha: "55 15 04 a9 02 04 01 00 00 04 0c 96 00 00 00 00 00 80 0a 07 cd",
    .pasoIzquierda: "55 15 04 a9 02 04 01 00 00 04 14 6a ff 00 00 00 00 04 0a a9 50",
    .pasoDerecha: "55 15 04 a9 02 04 01 00 00 04 14 96 00 00 00 00 00 04 0a f5 a6",
    // Fase 1b: centrar = 04·4C 01 01 con respuesta (hackathon_sciencespo_2026, OM3), ya no el ángulo absoluto 0.
    .centrar: "55 0f 04 a2 02 04 01 00 40 04 4c 01 01 82 0e",
]
for o in Estab.Orden.giros {
    revisa(o.bytes == hexa(esperados[o] ?? ""), "botón «" + o.titulo + "»: " + ver(o.bytes))
}
let soloGiros: [Estab.Orden] = [.izquierda, .parar, .derecha, .pasoIzquierda, .pasoDerecha]
revisa(soloGiros.allSatisfy { $0.bytes.count == 21 && $0.paquete(seq: 9) == $0.bytes }, "cada giro mide 21 bytes y siempre va con el número 1 (como om-research)")
revisa(Estab.Orden.giros.count + Estab.Orden.candidatos.count == Estab.Orden.allCases.count, "cada botón está en una de las dos listas")

// Los candidatos de la segunda vuelta, con número de paquete 7 (CRC de cálculo propio, el mismo que valida los paquetes
// reales del OM3 de Juan, más abajo).
let candidatos: [Estab.Orden: String] = [
    .centrar: "55 0f 04 a2 02 04 07 00 40 04 4c 01 01 4f 56",
    .dormirAlterna: "55 0f 04 a2 02 04 07 00 40 04 0d b5 2a 3a c8",
    .dormir: "55 0f 04 a2 02 04 07 00 40 04 0d f2 7e f5 d7",
    .orientacion: "55 0f 04 a2 02 04 07 00 40 04 3a 01 00 c7 11",
    .modo0: "55 0f 04 a2 02 04 07 00 40 04 4c 00 00 1e 5e",
    .modo1: "55 0f 04 a2 02 04 07 00 40 04 4c 01 00 c6 47",
    // Calibración: 04·08 00 (dji-firmware-tools), un solo byte de datos; la cabecera 55 0e 04 66 es la de los paquetes reales de 14 bytes.
    .calibrar: "55 0e 04 66 02 04 07 00 40 04 08 00 5a 92",
]
for (o, h) in candidatos {
    revisa(o.paquete(seq: 7) == hexa(h), "«" + o.titulo + "» con número 7: " + ver(o.paquete(seq: 7)))
}
revisa(Estab.Orden.candidatos.allSatisfy { !$0.fuente.isEmpty && $0.titulo.count <= 24 }, "cada candidato dice de dónde sale")
revisa(Estab.siguiente(1) == 2 && Estab.siguiente(UInt16.max) == 1, "el número de paquete sigue y salta el 0")
revisa(Estab.paquete(.centrar, seq: 3) == Estab.Orden.centrar.paquete(seq: 3), "la acción «centrar» usa el mismo paquete que el botón")
revisa(Estab.paquete(.reposo, seq: 3) == Estab.Orden.dormirAlterna.paquete(seq: 3), "la acción «reposo» usa dormir o despertar")
revisa(Estab.paquete(.sport, seq: 3) == nil, "Sport: sin bytes públicos, no se manda nada")

// Topes del Onboard SDK: nada se pasa de lo que acepta el estabilizador.
let loco = Estab.girar(yaw: 99999, pitch: -99999, roll: 99999, tiempo: 999, modo: .absoluto)
revisa(Array(loco[11..<19]) == Estab.i16(3200) + Estab.i16(350) + Estab.i16(-900) + [0x05, 0xFF], "ángulos y tiempo con tope (yaw 320°, roll 35°, pitch −90°, 25,5 s)")
let rapido = Estab.girar(yaw: -99999, tiempo: 10, modo: .velocidad)
revisa(Array(rapido[11..<13]) == Estab.i16(-1800), "velocidad con tope (180°/s)")
revisa(Estab.i16(-150) == [0x6A, 0xFF], "−15° en dos bytes, al revés (little endian)")

let veintiuno = [UInt8](repeating: 0, count: 21)
revisa(Estab.pedazos(veintiuno, de: 20).map { $0.count } == [20, 1], "21 bytes en pedazos de 20: 20 y 1")
revisa(Estab.pedazos(veintiuno, de: 182).count == 1, "con MTU grande va entero")
revisa(Estab.pedazos([1, 2, 3], de: 0).count == 3, "un tamaño 0 no cuelga: de a 1")

// MARK: - Leer lo que llega

let bat = hexa("55 10 04 56 04 02 01 00 00 05 06 5a 00 01 3e 77")
var l = Estab.Lector()
revisa(l.meter(Array(bat[0..<7])).isEmpty, "medio paquete: todavía nada")
let ps = l.meter(Array(bat[7...]))
revisa(ps.count == 1 && ps.first?.crcBien == true && ps.first?.conjunto == 0x05 && ps.first?.cmd == 0x06, "el resto: un paquete entero con su CRC bien")
revisa(ps.first?.datos == [0x5A, 0x00, 0x01] && ps.first?.emisor == 0x04 && ps.first?.receptor == 0x02, "datos, emisor y receptor")
if let p = ps.first, let b = Estab.bateria(p) { revisa(b.porcentaje == 90 && b.cargando, "batería (probable): 90 %, cargando") }
else { revisa(false, "batería (probable): 90 %, cargando") }
let enVivo = ps.first.map { Estab.describir($0) } ?? ""
revisa(enVivo == "04→02 · 05·06 batería (probable) · 5a 00 01", "la línea en vivo: " + enVivo)
revisa(l.buffer.isEmpty, "no sobra nada")

var l2 = Estab.Lector()
let dos = l2.meter([0x00, 0x13, 0x55] + rotatePy + bat)
revisa(dos.count == 2 && dos.first?.cmd == 0x0C && dos.last?.cmd == 0x06, "basura antes y dos paquetes pegados: salen los dos")
var malo = rotatePy; malo[15] ^= 0xFF
var l3 = Estab.Lector()
let m = l3.meter(malo)
revisa(m.count == 1 && m.first?.crcBien == false && (m.first.map { Estab.describir($0) } ?? "").hasSuffix("CRC malo"), "un dato cambiado: se avisa «CRC malo»")
var l4 = Estab.Lector()
revisa(l4.meter([0x55, 0x00, 0x00, 0x00, 0x55]).isEmpty && l4.buffer == [0x55], "cabecera falsa: se salta y espera el siguiente 0x55")
revisa(Estab.contar(dos) == ["04·0c": 1, "05·06": 1], "cuenta por comando")
revisa(Estab.nombre(conjunto: 0x04, cmd: 0x14) == "girar a un ángulo" && Estab.nombre(conjunto: 0x09, cmd: 0x01) == "", "nombres solo de lo que se sabe")

// MARK: - Paquetes reales del OM3 de Juan (primera prueba, 11-dic-2026): el CRC propio los acepta

func deHex(_ h: String) -> [UInt8] {
    var out: [UInt8] = []
    var i = h.startIndex
    while i < h.endIndex, let j = h.index(i, offsetBy: 2, limitedBy: h.endIndex) {
        out.append(UInt8(h[i..<j], radix: 16)!)
        i = j
    }
    return out
}
let reales = ["55130403e5020000400457000000000100160f", "551104920402fb000004191400000025ef", "551204c70402fb0000042700003002009a56",
              "551504a9040278d40000f10000000000000000870f", "550e046604027d0000041c27d28a", "55130403e50200004004570000000001c01ac9"]
var lr = Estab.Lector()
let rp = lr.meter(reales.flatMap { deHex($0) })
revisa(rp.count == 6 && rp.allSatisfy { $0.crcBien }, "los 6 paquetes reales salen enteros y con el CRC bien")
revisa(rp.first.map { Estab.esBotones($0) } == true && rp.first?.datos == [0, 0, 0, 0, 1, 0], "el latido es 04·57 con 00 00 00 00 01 00")
revisa(Estab.cambios(rp[0].datos, rp[5].datos) == "byte 5: 00→c0", "lo que cambió en 04·57: " + Estab.cambios(rp[0].datos, rp[5].datos))
revisa(Estab.cambios([1], [1]) == "igual" && Estab.cambios([1], [1, 2]) == "byte 1: –→02", "cambios: igual y un byte de más")

// MARK: - Sin repetidos

func repite(_ p: Estab.Paquete, seq: UInt16) -> Estab.Paquete { var q = p; q.seq = seq; return q }
var f = Estab.Filtro()
let latido = rp[0]
revisa(f.nuevo(latido) && !f.nuevo(latido) && !f.nuevo(latido), "el latido pasa una vez; los repetidos no")
revisa(f.nuevo(rp[5]) && f.nuevo(latido), "pasa cuando cambia, y otra vez cuando vuelve")
let f1 = rp[3]
revisa(f.nuevo(f1) && !f.nuevo(repite(f1, seq: 0x1234)), "otro número de paquete con los mismos datos: repetido")
revisa(f.repetidos == 3, "cuenta los repetidos (\(f.repetidos))")
func batPaq(_ d: [UInt8]) -> Estab.Paquete {
    Estab.Paquete(emisor: 0xE5, receptor: 2, seq: 0, tipo: 0, conjunto: 5, cmd: 6, datos: d, crcBien: true, crudo: [])
}
revisa(Estab.igual(batPaq([0x4C, 0x9E, 0x1D]), batPaq([0x4C, 0xAF, 0x1D])), "batería: el mismo porcentaje es repetido")
revisa(!Estab.igual(batPaq([0x4C, 0x9E]), batPaq([0x4B, 0x9E])), "batería: otro porcentaje pasa")
var malCRC = latido; malCRC.crcBien = false
revisa(!Estab.igual(latido, malCRC), "un CRC malo nunca es repetido")

// MARK: - La actitud (04·05)

func f32b(_ x: Float) -> [UInt8] { let u = x.bitPattern; return [UInt8(u & 0xFF), UInt8((u >> 8) & 0xFF), UInt8((u >> 16) & 0xFF), UInt8(u >> 24)] }
func actPaq(_ d: [UInt8]) -> Estab.Paquete {
    Estab.Paquete(emisor: 4, receptor: 2, seq: 0, tipo: 0, conjunto: 4, cmd: 5, datos: d, crcBien: true, crudo: [])
}
func conCuaternion(qx: Double, qy: Double, qz: Double, qw: Double) -> [UInt8] {
    [UInt8](repeating: 0, count: 24) + f32b(Float(qx)) + f32b(Float(qy)) + f32b(Float(qz)) + f32b(Float(qw)) + [UInt8](repeating: 0, count: 5)
}
func cerca(_ a: Double, _ b: Double) -> Bool { abs(a - b) < 0.5 }
let s45 = sin(Double.pi / 4), c45 = cos(Double.pi / 4)
if let a = Estab.actitud(actPaq(conCuaternion(qx: 0, qy: 0, qz: s45, qw: c45))) {
    revisa(a.cuaternion && cerca(a.yaw, 90) && cerca(a.pitch, 0) && cerca(a.roll, 0), "cuaternión de 45 bytes: yaw 90° (" + Estab.textoActitud(a) + ")")
    revisa(Estab.horizontal(a) == false, "yaw 90° y pitch 0: vertical")
} else { revisa(false, "cuaternión de 45 bytes: yaw 90°") }
let p20 = -40.0 / 2 * Double.pi / 180
if let a = Estab.actitud(actPaq(conCuaternion(qx: 0, qy: sin(p20), qz: 0, qw: cos(p20)))) {
    revisa(cerca(a.pitch, -40) && Estab.despierto(a) == false, "pitch −40°: dormido (" + Estab.textoActitud(a) + ")")
} else { revisa(false, "pitch −40°: dormido") }
if let a = Estab.actitud(actPaq(conCuaternion(qx: 0, qy: 0, qz: 1, qw: 0))) {
    revisa(Estab.horizontal(a) == true && Estab.despierto(a) == true, "yaw 180°: horizontal y despierto")
} else { revisa(false, "yaw 180°: horizontal") }
revisa(Estab.actitud(actPaq(conCuaternion(qx: 0, qy: 0, qz: 0, qw: 0.2))) == nil, "un cuaternión que no mide 1: no se sabe")
let corto = Estab.actitud(actPaq(Estab.i16(-150) + Estab.i16(20) + Estab.i16(900)))
revisa(corto == Estab.Actitud(pitch: -15, roll: 2, yaw: 90, cuaternion: false), "datos cortos: pitch, roll, yaw en décimas")
revisa(Estab.horizontal(corto) == nil && Estab.despierto(nil) == nil, "sin cuaternión no se adivina el lado; sin actitud, tampoco si duerme")
revisa(Estab.actitud(latido) == nil, "el latido no es actitud")
revisa(cerca(Estab.angulo(179, -179), 2) && cerca(Estab.angulo(10, 370), 0), "ángulos dando la vuelta por 360")
let a1 = actPaq(conCuaternion(qx: 0, qy: 0, qz: s45, qw: c45))
let a2 = actPaq(conCuaternion(qx: 0, qy: 0, qz: sin(0.4 * Double.pi), qw: cos(0.4 * Double.pi)))
revisa(Estab.igual(a1, a1) && !Estab.igual(a1, a2), "actitud: igual si se movió menos de 2°; 54° de diferencia pasa")

// MARK: - Toques, acciones y Sport

var tq = Estab.Toques()
_ = tq.cambia(true, t: 0); _ = tq.cambia(false, t: 0.1)
_ = tq.cambia(true, t: 0.3); _ = tq.cambia(false, t: 0.4)
revisa(tq.revisar(t: 0.6) == nil, "dos toques: todavía puede venir otro")
revisa(tq.revisar(t: 0.9) == .toques(2), "dos toques: después de la pausa")
revisa(tq.revisar(t: 1.5) == nil, "se avisa una sola vez")
_ = tq.cambia(true, t: 2); _ = tq.cambia(false, t: 2.1); _ = tq.cambia(true, t: 2.3)
revisa(tq.revisar(t: 2.5) == nil, "toque y apretado: todavía no")
revisa(tq.revisar(t: 3.1) == .mantener(antes: 1), "toque y mantener: «mantener» después de 1 toque")
revisa(tq.cambia(false, t: 4) == nil && tq.revisar(t: 5) == nil, "al soltar no se repite")
_ = tq.cambia(true, t: 6); _ = tq.cambia(false, t: 6.1); _ = tq.cambia(true, t: 6.25); _ = tq.cambia(false, t: 6.35)
_ = tq.cambia(true, t: 6.5); _ = tq.cambia(false, t: 6.6)
revisa(tq.revisar(t: 7.2) == .toques(3), "tres toques")
revisa(Estab.accion(.gatillo, .toques(2)) == .centrar && Estab.accion(.m, .toques(2)) == .orientacion
       && Estab.accion(.m, .toques(3)) == .reposo && Estab.accion(.gatillo, .mantener(antes: 1)) == .sport,
       "como Mimo: gatillo ×2 centra, ×2 y mantener Sport; M ×2 gira, M ×3 duerme")
revisa(Estab.accion(.m, .toques(1)) == nil && Estab.accion(.gatillo, .mantener(antes: 0)) == nil, "lo demás no hace nada")
revisa(Estab.mapaBotones.isEmpty && Estab.apretado([0, 0x40], Estab.Bit(byte: 1, mascara: 0x40)) == true
       && Estab.apretado([0], Estab.Bit(byte: 3, mascara: 1)) == nil, "el mapa de botones espera la segunda vuelta")

var sp = Estab.Sport()
var cambiosSport: [(Double, Estab.Sport.Cambio)] = []
var t = 0.0
func paso(_ g: Double, hasta: Double) { while t < hasta { if let c = sp.medir(g, t: t) { cambiosSport.append((t, c)) }; t += 0.1 } }
paso(0.02, hasta: 5)
paso(0.6, hasta: 5.8)      // una sacudida corta: no
paso(0.02, hasta: 10)
revisa(cambiosSport.isEmpty && !sp.activo, "una sacudida de menos de 1,5 s no pasa a Sport")
paso(0.6, hasta: 14)
revisa(cambiosSport.count == 1 && cambiosSport[0].1 == .entrar && sp.activo, "caminar rápido: pasa a Sport")
paso(0.2, hasta: 30)       // entre los dos umbrales: se queda
revisa(cambiosSport.count == 1 && sp.activo, "entre 0,12 y 0,35 g se queda en Sport (histéresis)")
paso(0.02, hasta: 34)
revisa(cambiosSport.count == 1, "calmo menos de 8 s: todavía Sport")
paso(0.02, hasta: 45)
revisa(cambiosSport.count == 2 && cambiosSport[1].1 == .salir && !sp.activo, "calmo 8 s: vuelve a como estaba")

// MARK: - Reposo automático

revisa(Estab.Reposo.tras == 600, "reposo automático de fábrica: 10 minutos")
var rz = Estab.Reposo(t: 0)
let despiertoA = Estab.Actitud(pitch: 0, roll: 0, yaw: 10, cuaternion: true)
rz.actitud(despiertoA, t: 0)
revisa(!rz.toca(t: 599, despierto: true), "antes de 10 min, nada")
rz.actitud(Estab.Actitud(pitch: 1, roll: 0, yaw: 12, cuaternion: true), t: 300)
revisa(!rz.toca(t: 600, despierto: nil), "sin saber si está despierto no se manda (la orden alterna)")
revisa(!rz.toca(t: 700, despierto: false), "si ya duerme, no se manda")
revisa(rz.toca(t: 600, despierto: true) && !rz.toca(t: 900, despierto: true), "10 min sin uso: a dormir, una sola vez")
rz.actitud(Estab.Actitud(pitch: 0, roll: 0, yaw: 40, cuaternion: true), t: 1000)
revisa(rz.ultimoUso == 1000 && !rz.mandado, "girarlo más de 5° cuenta como uso")
revisa(!rz.toca(t: 1599, despierto: true) && rz.toca(t: 1600, despierto: true), "otros 10 min sin uso: otra vez")

// MARK: - Vertical u horizontal (gravedad del iPhone)

var oz = Estab.Orientacion()
revisa(oz.medir(gx: 0, gy: -1, t: 0) == nil && oz.medir(gx: 0, gy: -1, t: 0.7) == .vertical, "de pie y quieto: vertical")
revisa(oz.medir(gx: -0.9, gy: -0.2, t: 1) == nil && oz.medir(gx: -0.9, gy: -0.2, t: 1.3) == nil, "girando: espera a que se quede")
revisa(oz.medir(gx: -0.95, gy: 0, t: 1.7) == .horizontalDerecha, "gravedad a x negativo: pantalla landscapeRight")
revisa(oz.medir(gx: -0.5, gy: -0.5, t: 2) == nil && oz.lado == .horizontalDerecha, "a medio camino no cambia")
revisa(oz.medir(gx: 0.1, gy: 0.1, t: 3) == nil && oz.medir(gx: 0.1, gy: 0.1, t: 5) == nil, "acostado en la mesa: no se sabe, no cambia")
_ = oz.medir(gx: 0.9, gy: 0, t: 6)
revisa(oz.medir(gx: 0.9, gy: 0, t: 6.7) == .horizontalIzquierda, "al otro lado: landscapeLeft")

revisa(Estab.girarPantalla(lado: .horizontalDerecha, estabilizador: true) && Estab.girarPantalla(lado: .vertical, estabilizador: false),
       "la pantalla gira si el iPhone y el estabilizador dicen lo mismo")
revisa(!Estab.girarPantalla(lado: .horizontalIzquierda, estabilizador: false) && !Estab.girarPantalla(lado: .vertical, estabilizador: nil),
       "si no coinciden o no se sabe, no se fuerza")
revisa(Estab.laAppLoManda.isEmpty, "por ahora los botones los resuelve el estabilizador solo (nunca los dos)")

// MARK: - Qué es este aparato

revisa(Estab.pareceOsmo(nombre: "OM3-1A2B", servicios: []), "«OM3-…» parece un Osmo")
revisa(Estab.pareceOsmo(nombre: "Osmo Mobile 3", servicios: []) && Estab.pareceOsmo(nombre: "DJI OM 4", servicios: []), "por el nombre Osmo o DJI")
revisa(Estab.pareceOsmo(nombre: "", servicios: ["0000FFF0-0000-1000-8000-00805F9B34FB"]), "sin nombre pero anuncia FFF0")
revisa(!Estab.pareceOsmo(nombre: "ZOOM 5", servicios: []) && !Estab.pareceOsmo(nombre: "AirPods", servicios: []), "otros no")

typealias D = DiagAnillo
let osmo = [D.Servicio(uuid: "180F", caracteristicas: [D.Caracteristica(uuid: "2A19", props: ["read", "notify"])]),
            D.Servicio(uuid: "FFF0", caracteristicas: [D.Caracteristica(uuid: "FFF1", props: ["read"]),
                                                       D.Caracteristica(uuid: "FFF4", props: ["notify"]),
                                                       D.Caracteristica(uuid: "FFF5", props: ["write", "writeNR"])])]
revisa(Estab.veredicto(osmo) == .listo, "FFF0 con FFF4 y FFF5: listo para girar")
revisa(Estab.veredicto(Array(osmo.prefix(1))) == .sinEscribir, "sin FFF0: no se puede girar")
revisa(Estab.veredicto([]) == .nada, "nada de nada")
revisa(Estab.textoVeredicto(.sinEscribir).contains("Mimo"), "si no está el canal, recuerda cerrar Mimo")

// MARK: - El registro para el Hub

var disp = D.Dispositivo(); disp.nombre = "iPhone de Juan"; disp.modelo = "OM3"
// 600 s de paquetes distintos (como si ya pasaron el Filtro), dos marcas al principio y una al final.
var evs: [D.Evento] = []
for i in 0..<3000 {
    let c = i % 10 == 0 ? "FFF5" : "FFF4"
    evs.append(D.Evento(t: Double(i) * 0.2, servicio: "FFF0", caracteristica: c, hex: String(repeating: "5a", count: 58)))
}
let mks = [D.Marca(t: 41.4, gesto: "joystick"), D.Marca(t: 55.7, gesto: "M ×3"), D.Marca(t: 590, gesto: "al revés")]
let r = Estab.registro(disp, servicios: osmo, eventos: evs, marcas: mks, repetidos: 9876, fecha: Date(timeIntervalSince1970: 0), app: "1.0 (1)")
let re = r["eventos"] as? [[String: Any]] ?? []
let ts = re.compactMap { $0["t"] as? Double }
revisa((r["dispositivo"] as? [String: Any])?["nombre"] as? String == D.quitado, "el nombre de una persona no sale")
revisa((r["veredicto"] as? [String: String])?["clave"] == "propio", "veredicto con la clave que entiende el Hub («propio»)")
revisa(D.tamano(r) <= Estab.maxBytes && re.count < evs.count, "cabe en el Hub (\(D.tamano(r)) bytes, \(re.count) paquetes)")
revisa((r["marcas"] as? [[String: Any]])?.count == 3, "las marcas se quedan")
let guardadosT = Set(ts)
for m in mks {
    let dentro = evs.filter { abs($0.t - m.t) <= Estab.ventana }.map { D.redondo($0.t) }
    revisa(!dentro.isEmpty && dentro.allSatisfy { guardadosT.contains($0) }, "«" + m.gesto + "»: los \(dentro.count) paquetes de ±3 s se guardan todos")
}
revisa(ts == ts.sorted(), "en orden de tiempo")
revisa(r["repetidos"] as? Int == 9876 && r["recortados"] as? Int == evs.count - re.count, "dice cuántos repetidos y recortados")
revisa((re.first?["hex"] as? String)?.count == 116, "la actitud entera cabe (58 bytes = 116 en hex)")
let soloLlega = evs.map { (e: D.Evento) -> D.Evento in var x = e; x.caracteristica = "FFF4"; return x }
let sinMarcas = Estab.registro(disp, servicios: osmo, eventos: soloLlega, marcas: [], fecha: Date(timeIntervalSince1970: 0), app: "1.0 (1)")
let ultimoT = (sinMarcas["eventos"] as? [[String: Any]])?.last?["t"] as? Double
revisa(ultimoT == D.redondo(evs[evs.count - 1].t), "sin marcas: se queda lo más nuevo")
let conEnvios = (r["eventos"] as? [[String: Any]] ?? []).filter { ($0["c"] as? String) == "FFF5" }.count
revisa(conEnvios > 0, "después de las marcas, lo que mandó Alma (\(conEnvios))")
revisa(Estab.gestos.allSatisfy { $0.count <= 20 }, "cada marca cabe en los 20 caracteres del Hub")
revisa(Set(Estab.gestos).count == Estab.gestos.count, "sin marcas repetidas")

print(fallos == 0 ? "Todo bien" : "\(fallos) fallaron")
exit(fallos == 0 ? 0 : 1)
