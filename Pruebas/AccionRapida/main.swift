// Pruebas de las entradas rápidas a Alma (Alma/AccionRapidaReglas.swift, Juan 14-dic-2026): la Cámara desde la pantalla
// de inicio y el Modo Alice desde el botón de Acción.
//   swiftc Alma/AccionRapidaReglas.swift Pruebas/AccionRapida/main.swift -o /tmp/accion-rapida && /tmp/accion-rapida
// Las corre el robot en cada PR (testflight.yml, «Probar las entradas rápidas (Cámara y Modo Alice)»).
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
typealias R = AccionRapidaReglas

// MARK: - Qué abre cada acción rápida

revisa(R.destino(tipo: "com.spacioam.alma.camara") == .camara, "«Cámara» del ícono abre la Cámara de Alma")
revisa(R.destino(tipo: R.tipoCamara) == .camara, "el tipo guardado es el mismo que se reconoce")
revisa(R.destino(tipo: " com.spacioam.alma.camara\n") == .camara, "con espacios de más, también")
revisa(R.destino(tipo: "com.spacioam.alma.otra") == nil, "una acción que no es de Alma no hace nada")
revisa(R.destino(tipo: "") == nil, "vacía, nada")
revisa(R.destino(tipo: "camara") == nil, "solo «camara» (sin el prefijo de la app), nada")
revisa(R.destino(tipo: "COM.SPACIOAM.ALMA.CAMARA") == nil, "el tipo es exacto (iOS lo manda tal cual de project.yml)")

// MARK: - Lo mismo que alma://camara

revisa(R.enlace(.camara) == "alma://camara", "la acción rápida y el atajo abren lo mismo que alma://camara")
revisa(R.enlace(.alice) == "alma://alice", "el atajo «Modo Alice» (botón de Acción) abre lo mismo que alma://alice")
revisa(R.Destino(rawValue: "alice") == .alice, "el host alice es el Modo Alice")
revisa(R.destino(tipo: "com.spacioam.alma.alice") == nil, "el Modo Alice no es acción rápida del ícono (va por el atajo de la app)")
revisa(Set(R.Destino.allCases.map { $0.rawValue }).count == R.Destino.allCases.count, "cada destino con su host, sin repetir")
for d in R.Destino.allCases {
    revisa(URL(string: R.enlace(d))?.host == d.rawValue, "el enlace de «\(d.rawValue)» lleva su host (el que mira .onOpenURL)")
}

// MARK: - Cuándo se abre

revisa(R.momento(activa: false, segundosDesdeVentana: 30) == .alActivarse, "con la app aún sin estar a la vista, espera a que lo esté")
revisa(R.momento(activa: false, segundosDesdeVentana: nil) == .alActivarse, "app cerrada (sin ventana todavía): espera")
revisa(R.momento(activa: true, segundosDesdeVentana: nil) == .alActivarse, "a la vista pero sin ventana conectada: espera")
revisa(R.momento(activa: true, segundosDesdeVentana: 30) == .en(0), "app abierta hace rato: la Cámara sale al instante")
revisa(R.momento(activa: true, segundosDesdeVentana: R.listaTras) == .en(0), "justo cuando la pantalla está lista: al instante")
revisa(R.momento(activa: true, segundosDesdeVentana: 0.25) == .en(R.listaTras - 0.25), "recién abierta: espera solo lo que le falta")
revisa(R.momento(activa: true, segundosDesdeVentana: -1) == .alActivarse, "un reloj raro (negativo): espera, no abre a ciegas")
revisa(R.esperaAlActivarse(segundosDesdeVentana: nil) == R.listaTras, "al ponerse a la vista sin saber de la ventana: el tiempo completo")
revisa(R.esperaAlActivarse(segundosDesdeVentana: 0.4) == R.listaTras - 0.4, "al ponerse a la vista: lo que le falta a la pantalla")
revisa(R.esperaAlActivarse(segundosDesdeVentana: 5) == 0, "al ponerse a la vista con la pantalla lista: al instante")
revisa(R.listaTras > 0 && R.listaTras <= 1.5, "la espera de la pantalla recién abierta es corta (más de 0, máximo 1,5 s)")

print(fallos == 0 ? "\nOK: la Cámara desde el inicio y el Modo Alice desde el botón de Acción" : "\n\(fallos) fallo(s)")
exit(fallos == 0 ? 0 : 1)
