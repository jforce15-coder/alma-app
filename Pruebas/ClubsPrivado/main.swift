// Pruebas de la Capa privada del grupo (Clubs/ClubsPrivadoReglas.swift, T12; supuestos S12 y S13; Hub Decisión 067): grabando
// tapa y no suena (por la única forma de no sonar, ClubsColaReglas.puedeSonar), el selector de apps tapa, un aviso de captura
// por persona por minuto y, sin capa segura, el grupo se monta igual (nunca se cae). Las corre el robot en cada PR
// (testflight.yml, «Probar Clubs»). Datos inventados.
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}

typealias P = ClubsPrivadoReglas

// Grabando: tapado, con su texto, y la nota no suena.
let grabando = P.estado(pantallaGrabada: true, activa: true)
revisa(grabando == .grabando && P.tapado(grabando), "grabando la pantalla: el grupo se tapa")
revisa(P.texto(grabando) == "Pausado mientras se graba la pantalla", "grabando dice «Pausado mientras se graba la pantalla»")
revisa(!ClubsColaReglas.puedeSonar(enLlamada: false, pantallaGrabada: true), "grabando, la nota no suena (la única forma de no sonar)")
revisa(P.estado(pantallaGrabada: true, activa: false) == .grabando, "grabando y fuera de foco: gana grabando (dice por qué)")

// Selector de apps: tapado.
let selector = P.estado(pantallaGrabada: false, activa: false)
revisa(selector == .selector && P.tapado(selector), "en el selector de apps el grupo se tapa")
revisa(P.texto(selector) == "Grupo privado" && P.icono(selector) == "lock.fill", "el selector muestra solo «Grupo privado»")
revisa(ClubsColaReglas.puedeSonar(enLlamada: false, pantallaGrabada: false), "en el selector la nota sigue (con la pantalla bloqueada también)")

// Normal: nada tapa.
let normal = P.estado(pantallaGrabada: false, activa: true)
revisa(normal == .normal && !P.tapado(normal) && P.texto(normal) == nil, "normal: el grupo se ve")

// Aviso de captura: uno por persona por minuto.
let t0 = Date(timeIntervalSince1970: 1_797_000_000)
var avisos = P.Avisos()
revisa(avisos.toca("tu", ahora: t0), "la primera captura avisa")
revisa(!avisos.toca("tu", ahora: t0.addingTimeInterval(30)), "otra captura a los 30 s no avisa otra vez")
revisa(!avisos.toca("tu", ahora: t0.addingTimeInterval(59.9)), "ni a los 59,9 s")
revisa(avisos.toca("ana", ahora: t0.addingTimeInterval(30)), "otra persona sí avisa (por persona)")
revisa(avisos.toca("tu", ahora: t0.addingTimeInterval(60)), "al minuto vuelve a avisar")
revisa(avisos.toca("tu", ahora: t0), "con el reloj hacia atrás, avisa y vuelve a contar")
revisa(P.intervaloAviso == 60, "un aviso por persona por minuto")
revisa(P.lineaCaptura(nombre: "Tú", soyYo: true) == "Tú intentaste tomar una captura", "«Tú intentaste tomar una captura»")
revisa(P.lineaCaptura(nombre: "Lucía", soyYo: false) == "Lucía intentó tomar una captura", "«Lucía intentó tomar una captura»")
revisa(P.lineaCaptura(nombre: "  ", soyYo: false) == "Alguien intentó tomar una captura", "sin nombre: «Alguien…»")

// La capa segura: por su capa, nunca por su nombre; sin capa, el grupo se monta igual.
revisa(P.capaSegura([0, 1]) == 0, "la primera capa del campo que es de una de sus vistas")
revisa(P.capaSegura([nil, 2]) == 2, "si la primera capa no es de una vista, la siguiente que sí")
revisa(P.capaSegura([]) == nil && P.capaSegura([nil, nil]) == nil, "sin vistas con capa: no hay capa segura")
revisa(P.montaje(vista: nil) == .sinCapa, "sin capa segura: el grupo se monta sin ella (no se cae)")
revisa(P.montaje(vista: 0) == .capaSegura, "con capa segura: el grupo va dentro")
revisa(P.notaSinCapa.contains("El grupo se ve igual"), "sin capa se anota y dice que el grupo se ve igual")

print(fallos == 0 ? "OK: la Capa privada del grupo" : "FALLAN \(fallos)")
exit(fallos == 0 ? 0 : 1)
