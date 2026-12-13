// Pruebas de los enlaces universales (Alma/EnlaceUniversalReglas.swift, Juan 5-dic-2026).
//   swiftc Alma/EnlaceUniversalReglas.swift Pruebas/EnlaceUniversal/main.swift -o /tmp/enlace-universal && /tmp/enlace-universal
// Las corre el robot en cada PR (testflight.yml, «Probar los enlaces universales»).
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
func destino(_ s: String) -> String? { EnlaceUniversalReglas.destino(URL(string: s)!)?.absoluteString }

// MARK: - Lo que abre la app (en esa página)

revisa(destino("https://hub.spacioam.com/alma/inicio.html?prueba=pg-123") == "https://hub.spacioam.com/alma/inicio.html?prueba=pg-123",
       "la Prueba guiada abre el inicio de la app con su ?prueba=")
revisa(destino("https://hub.spacioam.com/alma/prueba.html?id=pr:pjmxkkdjf8465") == "https://hub.spacioam.com/alma/prueba.html?id=pr:pjmxkkdjf8465",
       "la prueba directa (alma/prueba.html?id=, Juan 12-dic-2026) abre la app en esa prueba, sin el inicio")
revisa(destino("https://hub.spacioam.com/alma/prueba.html?id=pv:1AbC_d-9") == "https://hub.spacioam.com/alma/prueba.html?id=pv:1AbC_d-9",
       "y un prototipo suelto (pv:)")
revisa(destino("https://hub.spacioam.com/alma/proyectos.html") == "https://hub.spacioam.com/alma/proyectos.html", "otra página de /alma/")
revisa(destino("https://hub.spacioam.com/alma/") == "https://hub.spacioam.com/alma/", "la carpeta /alma/")
revisa(destino("https://hub.spacioam.com/alma/inicio?prueba=a%20b#arriba") == "https://hub.spacioam.com/alma/inicio?prueba=a%20b#arriba",
       "sin .html, con la consulta codificada y el ancla tal cual")
revisa(destino("https://HUB.Spacioam.com/alma/inicio.html") == "https://hub.spacioam.com/alma/inicio.html", "el dominio en mayúsculas también")
revisa(destino("https://hub.spacioam.com:443/alma/inicio.html") == "https://hub.spacioam.com/alma/inicio.html", "con el puerto 443 de siempre")

// MARK: - Lo que se ignora (seguridad: solo https://hub.spacioam.com/alma/…)

revisa(destino("https://evil.com/alma/inicio.html") == nil, "otro dominio, nunca")
revisa(destino("https://hub.spacioam.com.evil.com/alma/inicio.html") == nil, "un dominio que solo empieza igual, nunca")
revisa(destino("https://evilhub.spacioam.com/alma/inicio.html") == nil, "otro subdominio, nunca")
revisa(destino("https://spacioam.com/alma/inicio.html") == nil, "spacioam.com sin hub, no")
revisa(destino("http://hub.spacioam.com/alma/inicio.html") == nil, "http sin s, no")
revisa(destino("alma://abrir?u=https%3A%2F%2Fhub.spacioam.com%2Falma%2F") == nil, "alma:// va por su propio camino (Navegador.abrir(desdeEnlace:))")
revisa(destino("https://juan@hub.spacioam.com/alma/inicio.html") == nil, "con usuario en el enlace, no")
revisa(destino("https://hub.spacioam.com:8443/alma/inicio.html") == nil, "otro puerto, no")
revisa(destino("https://hub.spacioam.com/hola/") == nil, "hola sigue en Safari")
revisa(destino("https://hub.spacioam.com/login/") == nil, "login sigue en Safari")
revisa(destino("https://hub.spacioam.com/kindle/") == nil, "kindle sigue en Safari")
revisa(destino("https://hub.spacioam.com/") == nil, "la raíz del Hub sigue en Safari")
revisa(destino("https://hub.spacioam.com/alma") == nil, "/alma sin la barra no es de /alma/*")
revisa(destino("https://hub.spacioam.com/almacen/x.html") == nil, "una ruta que solo empieza con «alma», no")
revisa(destino("https://hub.spacioam.com/alma/../login/") == nil, "/alma/../ no sale de /alma/")
revisa(destino("https://hub.spacioam.com/alma/%2E%2E/login/") == nil, "tampoco con los puntos codificados")
revisa(destino("https://hub.spacioam.com/alma/./inicio.html") == nil, "ni con «.»")

if fallos > 0 { print("\(fallos) prueba(s) fallaron"); exit(1) }
print("Enlaces universales: todo bien")
