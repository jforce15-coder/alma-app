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
    .centrar: "55 15 04 a9 02 04 01 00 00 04 14 00 00 00 00 00 00 05 14 f9 cb",
]
for o in Estab.Orden.allCases {
    revisa(o.bytes == hexa(esperados[o] ?? ""), "botón «" + o.titulo + "»: " + ver(o.bytes))
}
revisa(Estab.Orden.allCases.allSatisfy { $0.bytes.count == 21 }, "cada giro mide 21 bytes (largo 0x15)")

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
var evs: [D.Evento] = []
for i in 0..<3000 {
    let c = i % 10 == 0 ? "FFF5" : "FFF4"
    evs.append(D.Evento(t: Double(i) * 0.05, servicio: "FFF0", caracteristica: c, hex: "5510045604020100000506" + "5a00013e77"))
}
let mks = [D.Marca(t: 1, gesto: "joystick"), D.Marca(t: 2, gesto: "al revés")]
let r = Estab.registro(disp, servicios: osmo, eventos: evs, marcas: mks, fecha: Date(timeIntervalSince1970: 0), app: "1.0 (1)")
revisa((r["dispositivo"] as? [String: Any])?["nombre"] as? String == D.quitado, "el nombre de una persona no sale")
revisa((r["veredicto"] as? [String: String])?["clave"] == "propio", "veredicto con la clave que entiende el Hub («propio»)")
revisa(D.tamano(r) <= D.maxBytes, "cabe en el Hub (\(D.tamano(r)) bytes)")
revisa((r["marcas"] as? [[String: Any]])?.count == 2, "las marcas se quedan")
revisa(Estab.gestos.allSatisfy { $0.count <= 20 }, "cada marca cabe en los 20 caracteres del Hub")

print(fallos == 0 ? "Todo bien" : "\(fallos) fallaron")
exit(fallos == 0 ? 0 : 1)
