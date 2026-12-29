// Pruebas de «Qué puede este equipo» (Alma/EsteEquipoReglas.swift): cada renglón dice la verdad de este equipo y nunca promete de más.
//   swiftc Alma/EsteEquipoReglas.swift Pruebas/EsteEquipo/main.swift -o /tmp/este-equipo && /tmp/este-equipo
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}

typealias E = EsteEquipoReglas

let todo = E.renglones(voz: .neural, dictado: .listo, modeloListo: true, modelo: "Este equipo puede.", loDeHoy: .init(partes: ["agenda", "reservas", "decisiones"], cuando: "hoy a las 5"))
revisa(todo.map(\.titulo) == ["Voz", "Dictado", "Modelo de Apple", "Lo de hoy"], "los cuatro, en orden")
revisa(todo.allSatisfy(\.listo), "con todo en el equipo, los cuatro listos")
revisa(Set(todo.map(\.id)).count == 4, "cada renglón con su id")

let nada = E.renglones(voz: .iphone, dictado: .conInternet, modeloListo: false, modelo: "Falta encender Apple Intelligence.", loDeHoy: nil)
revisa(nada.map(\.listo) == [true, false, false, false], "sin nada bajado, solo la voz del iPhone sirve")
revisa(nada[2].frase == "Falta encender Apple Intelligence.", "del modelo dice el porqué, tal cual")
revisa(nada[0].frase.contains("voz del iPhone"), "sin voz neural lo dice")

revisa(E.deVoz(.bajando(0.426)).frase.contains("(42 %)"), "bajando: dice cuánto va")
revisa(E.deVoz(.bajando(.nan)).frase.contains("(0 %)") && E.deVoz(.bajando(7)).frase.contains("(100 %)"), "un avance raro no rompe")

revisa(E.Dictado.ver(permiso: true, enElEquipo: true) == .listo, "dictado con permiso y en el equipo: listo")
revisa(E.Dictado.ver(permiso: nil, enElEquipo: true) == .porPedir, "sin haber pedido el permiso: falta pedirlo")
revisa(E.Dictado.ver(permiso: false, enElEquipo: true) == .sinPermiso && E.Dictado.ver(permiso: false, enElEquipo: false) == .sinPermiso, "sin permiso: eso va primero")
revisa(E.Dictado.ver(permiso: true, enElEquipo: false) == .conInternet && E.Dictado.ver(permiso: nil, enElEquipo: false) == .conInternet, "si el equipo no sabe, necesita internet")
revisa([E.Dictado.porPedir, .sinPermiso, .conInternet].allSatisfy { !E.deDictado($0).listo }, "solo listo cuenta como listo")

revisa(todo[3].frase.contains("tu agenda, quién llega y quién sale y tus decisiones. Guardado hoy a las 5."), "lo de hoy: qué contesta y de cuándo es")
revisa(E.deLoDeHoy(.init(partes: ["agenda"], cuando: "ayer a las 5")).frase.contains("sin internet tu agenda. Guardado ayer a las 5."), "con una sola parte, solo esa")
revisa(!E.deLoDeHoy(.init(partes: ["notas", "proyectos"], cuando: "hoy a las 5")).listo, "lo que Alma no contesta sin señal no se promete")
revisa(!E.deLoDeHoy(.init(partes: [], cuando: "hoy a las 5")).listo, "una copia vacía es nada guardado")

print(fallos == 0 ? "\nTodo bien." : "\n\(fallos) fallos.")
exit(fallos == 0 ? 0 : 1)
