// Pruebas del Mandado de transporte (Alma/TransporteReglas.swift): leer lo que pide Alma, la espera, recogido, llegaste,
// el fin en camino y el estado que va a la página.
//   swiftc Alma/TransporteReglas.swift Pruebas/Transporte/main.swift -o /tmp/transporte && /tmp/transporte
// Las corre el robot en cada PR (testflight.yml, «Probar Transporte»).
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
typealias T = TransporteReglas
let ahora = Date(timeIntervalSince1970: 1_800_000_000)

revisa(T.herramienta == "pedir_transporte", "la herramienta es pedir_transporte (la misma del Hub)")
revisa(T.medio(["medio": " Uber "]) == "uber" && T.medio(["medio": "bus"]) == "bus", "el medio se lee limpio")
revisa(T.medio([:]) == nil && T.medio(["medio": "cohete"]) == nil, "sin medio (o uno raro): se muestran las opciones")
revisa(T.minutos(["minutos": 7]) == 7 && T.minutos(["minutos": "12"]) == 12 && T.minutos([:]) == nil, "los minutos como número o texto")
revisa(T.guardarCasa(["guardar_casa": true]) && T.guardarCasa(["guardar_casa": "sí"]) && !T.guardarCasa([:]), "guardar_casa")
let op = T.eventoOpciones(destino: "casa")
revisa(op["tipo"] as? String == "transporte" && op["que"] as? String == "opciones" && op["destino"] as? String == "casa", "el evento de las opciones")

let l = T.llegaEn(minutos: 5, ahora: ahora)
revisa(l.totalS == 300 && l.fin == ahora.addingTimeInterval(300), "llega en 5 min")
revisa(T.llegaEn(minutos: 0, ahora: ahora).totalS == 60 && T.llegaEn(minutos: 500, ahora: ahora).totalS == 3600, "los minutos van de 1 a 60")

revisa(T.recogido([5, 6, 7, 8]), "4 muestras sobre 4 m/s en 20 s: lo recogieron")
revisa(!T.recogido([5, 6, 7]), "con 3 muestras todavía no")
revisa(!T.recogido([5, 6, 3, 8]), "una lenta: todavía no")
revisa(!T.recogido([5, 6, 7, 8], cubre: 3), "4 lecturas en 3 s no son 20 s")
revisa(!T.recogido([4, 4, 4, 4]), "justo 4 m/s no cuenta (tiene que pasar)")

revisa(T.llego(distancia: 80, velocidad: 1), "cerca y quieto: llegaste")
revisa(!T.llego(distancia: 80, velocidad: 6), "cerca pero en movimiento: todavía no")
revisa(!T.llego(distancia: 200, velocidad: 0), "quieto pero lejos: todavía no")
revisa(!T.llego(distancia: 50, velocidad: -1), "sin velocidad del GPS no se inventa la llegada")

let f1 = T.finContigo(minutosViaje: 20, restante: 5000, total: 10000, ahora: ahora)
revisa(f1 == ahora.addingTimeInterval(600), "a la mitad del camino: la mitad de los minutos")
let f2 = T.finContigo(minutosViaje: 20, restante: 400, total: 100000, ahora: ahora)
revisa(f2 == ahora.addingTimeInterval(60), "faltan más de 300 m: nunca menos de 60 s")
let f3 = T.finContigo(minutosViaje: 20, restante: 100, total: 100000, ahora: ahora)
revisa(f3 < ahora.addingTimeInterval(60), "ya casi: puede ser menos de 60 s")
revisa(T.finContigo(minutosViaje: 10, restante: 500, total: 0, ahora: ahora) == ahora.addingTimeInterval(600), "sin total: todos los minutos")

let d = T.distancia(14.6, -90.5, 14.601, -90.5)
revisa(abs(d - 111) < 2, "la distancia en metros (0,001° de latitud ≈ 111 m)")
let m: [(Date, Double)] = [(ahora.addingTimeInterval(-30), 9), (ahora.addingTimeInterval(-10), 9), (ahora, 9)]
revisa(T.enVentana(m, ahora: ahora).count == 2, "solo las muestras de los últimos 20 s")

var t = T.Transporte(medio: "uber", destinoNombre: "Casa", finLat: 14.6, finLng: -90.5, minutosViaje: 18, fase: .pedido,
                     fin: nil, totalS: 0, empezo: "v1", musica: true, distanciaContigo: nil)
revisa((T.estado(nil)["activo"] as? Bool) == false && T.estado(nil).count == 1, "sin transporte: activo false (cierra todo)")
let e = T.estado(t)
revisa(e["activo"] as? Bool == true && e["fase"] as? String == "pedido" && e["destino_nombre"] as? String == "Casa"
       && e["medio"] as? String == "uber" && e["musica"] as? Bool == true && e["empezo"] as? String == "v1" && e["fin"] == nil,
       "el estado con las claves de la página")
t.fase = .enCamino; t.fin = l.fin; t.totalS = l.totalS
let e2 = T.estado(t)
revisa(e2["fase"] as? String == "en_camino" && e2["fin"] as? Int == 1_800_000_300 && e2["total_s"] as? Int == 300, "en camino: fin en segundos y total")
revisa(T.suena(t, enLlamada: false, musicaApp: true) && !T.suena(t, enLlamada: true, musicaApp: true), "el lo-fi calla con la llamada abierta")
revisa(!T.suena(t, enLlamada: false, musicaApp: false), "sin la música de espera de la app no suena")
t.fase = .contigo; t.fin = ahora.addingTimeInterval(12 * 60)
revisa(T.aviso(t, ahora: ahora) == "Te recogió: llegas en 12 min", "el aviso al recogerte")
t.fase = .llegaste
revisa(!T.suena(t, enLlamada: false, musicaApp: true), "al llegar se apaga el lo-fi")
revisa(T.aviso(t, ahora: ahora) == "Llegaste a Casa", "el aviso al llegar")
if let dd = try? JSONEncoder().encode(t), let t2 = try? JSONDecoder().decode(T.Transporte.self, from: dd) { revisa(t2 == t, "se guarda y se retoma igual") }
else { revisa(false, "se guarda y se retoma igual") }

print(fallos == 0 ? "Transporte: todo bien" : "Transporte: \(fallos) fallos")
exit(fallos == 0 ? 0 : 1)
