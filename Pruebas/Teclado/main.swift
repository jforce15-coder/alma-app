// Pruebas del teclado del iPad (Alma/TecladoReglas.swift): la app solo cuenta si hay un teclado físico; la página decide el
// Modo tableta o el Modo escritorio (modoDe, js/alma-escritorio.js del Hub).
//   swiftc Alma/TecladoReglas.swift Pruebas/Teclado/main.swift -o /tmp/teclado && /tmp/teclado
// Las corre el robot en cada PR (testflight.yml, «Probar el teclado del iPad»).
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
typealias T = TecladoReglas

revisa(T.conectado(.alAbrir, hayTeclado: false) == false, "al abrir sin teclado: Modo tableta (todo con toques)")
revisa(T.conectado(.alAbrir, hayTeclado: true) == true, "al abrir con el teclado puesto: Modo escritorio")
revisa(T.conectado(.conecto, hayTeclado: false) == true, "al conectar un teclado: sí hay teclado, aunque GameController tarde en verlo")
revisa(T.conectado(.desconecto, hayTeclado: false) == false, "al quitar el único teclado: vuelve el Modo tableta")
revisa(T.conectado(.desconecto, hayTeclado: true) == true, "al quitar uno de dos teclados: sigue el Modo escritorio")
revisa(T.avisar(antes: false, ahora: true) && T.avisar(antes: true, ahora: false), "cada cambio se le cuenta a la página")
revisa(!T.avisar(antes: true, ahora: true) && !T.avisar(antes: false, ahora: false), "un aviso repetido no se manda dos veces")
revisa(T.funcion == "AlmaEscritorio.teclado" && T.accion == "teclado", "el puente con la página: { accion: \"teclado\" } y AlmaEscritorio.teclado(on)")

if fallos > 0 { print("\(fallos) fallo(s)"); exit(1) }
print("Todo bien")
