// Pruebas de Archivar en la isla (Alma/ArchivarReglas.swift; Hub Decisión 061): un toque por destello, como mucho 3, en
// fila y nunca más de 3 en un segundo; el mensaje del puente se limpia.
//   swiftc Alma/ArchivarReglas.swift Pruebas/Archivar/main.swift -o /tmp/archivar && /tmp/archivar
// Las corre el robot en cada PR (testflight.yml, «Probar Archivar en la isla»).
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
typealias A = ArchivarReglas

// 1 · el mensaje
let m: [String: Any] = ["accion": "archivar", "tareas": [["nombre": "  Revisar   la lista\n", "tinte": "#93B78E"], ["nombre": "Correo", "tinte": "url(x)"], ["nombre": ""], ["nombre": "Informe"], ["nombre": "Mesa"]], "resto": 2]
let t = A.tareas(m)
revisa(t.count == 3, "como mucho 3 tareas (las vacías no cuentan)")
revisa(t.first == A.Tarea(nombre: "Revisar la lista", tinte: "#93B78E"), "el nombre en una línea y el tinte que es color")
revisa(t[1].tinte == "", "un tinte que no es color se descarta")
revisa(A.tareas(["accion": "archivar"]).isEmpty && A.tareas(["tareas": "x"]).isEmpty, "sin tareas (o mal formadas): nada")

// 2 · los toques
let uno = A.toques(1, desdeUltima: 10)
revisa(uno == [A.Toque(en: 0, fuerza: A.fuerte)], "uno: un «pum» al llegar")
let tres = A.toques(7, desdeUltima: 10)
revisa(tres.count == 3 && tres.map { $0.en } == [0, A.fila, 2 * A.fila] && tres[1].fuerza == A.suave, "siete: 3 toques en fila, el primero más fuerte")
revisa(A.toques(0, desdeUltima: 10).isEmpty, "sin destellos, sin toques")
let pronto = A.toques(2, desdeUltima: 0.4)
revisa(abs(pronto[0].en - 0.6) < 1e-9, "otra tanda antes de 1 s espera lo que falta")
revisa(A.max <= 3 && Double(A.max - 1) * A.fila < A.cada, "nunca más de 3 en un segundo")
revisa(A.toques(1, desdeUltima: .infinity).first?.en == 0 && A.toques(1, desdeUltima: .nan).first?.en == 0, "la primera vez, al momento")

print(fallos == 0 ? "OK: Archivar en la isla" : "FALLAN \(fallos)")
exit(fallos == 0 ? 0 : 1)
