// Pruebas de los controles de Alma en el Centro de control (Alma/ControlesReglas.swift, Juan 15-dic-2026): qué controles
// hay, su nombre, su símbolo y qué abre cada uno.
//   swiftc Alma/ControlesReglas.swift Pruebas/Controles/main.swift -o /tmp/controles && /tmp/controles
// Las corre el robot en cada PR (testflight.yml, «Probar Controles»).
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
typealias R = ControlesReglas

// MARK: - Los controles que pidió Juan

let todos = R.Control.allCases
revisa(todos.count == 10, "diez controles: Alma, Moment, Jam Studio, Find by ALMA, Mensajes, Modo calle, Traducir, Sala, Ordenar y Nota rápida")
revisa(todos.first == .alma, "Alma va primero en la galería (es el principal)")
let titulos = todos.map { R.ficha($0).titulo }
revisa(titulos == ["Alma", "Moment", "Jam Studio", "Find by ALMA", "Mensajes", "Modo calle", "Traducir", "Sala", "Ordenar", "Nota rápida"],
       "los nombres, en español simple y en orden")
revisa(Set(titulos).count == titulos.count, "ningún nombre repetido")
for c in todos {
    let f = R.ficha(c)
    revisa(!f.titulo.isEmpty && f.titulo.count <= 12, "«\(f.titulo)» cabe en el control chico (12 letras como mucho)")
    revisa(!f.descripcion.isEmpty && f.descripcion.hasSuffix("."), "«\(f.titulo)» dice en la galería qué hace, en una frase")
    revisa(!f.simbolo.isEmpty && !f.simbolo.contains(" "), "«\(f.titulo)» tiene símbolo")
}

// MARK: - El kind (fijo: si cambia, el control puesto en el Centro de control se pierde)

revisa(R.kind(.alma) == "com.spacioam.alma.control.alma", "el kind de Alma es fijo")
revisa(R.kind(.moment) == "com.spacioam.alma.control.moment", "el kind de Moment es fijo")
revisa(Set(todos.map(R.kind)).count == todos.count, "cada control con su kind, sin repetir")
for c in todos { revisa(R.kind(c).hasPrefix("com.spacioam.alma."), "el kind de «\(c.rawValue)» es de la app de Alma") }

// MARK: - El id del intent

for c in todos { revisa(R.control(id: c.rawValue) == c, "el id «\(c.rawValue)» vuelve a su control") }
revisa(R.control(id: " moment\n") == .moment, "con espacios de más, también")
revisa(R.control(id: nil) == nil, "sin id, nada")
revisa(R.control(id: "") == nil, "vacío, nada")
revisa(R.control(id: "otro") == nil, "un control que no existe (o de otra versión) no hace nada")
revisa(R.control(id: "ALMA") == nil, "el id es exacto")

// MARK: - El símbolo

revisa(R.ficha(.alma).propio && R.ficha(.alma).simbolo == R.simboloAlma, "Alma lleva su símbolo propio: los dos ojos Λ")
revisa(R.simboloAlma == "alma.ojos", "el símbolo propio es el del catálogo de la extensión (alma.ojos.symbolset)")
revisa(todos.filter { R.ficha($0).propio } == [.alma], "solo Alma lleva símbolo propio; los demás son de Apple")
revisa(R.ficha(.calle).simbolo == "figure.walk", "Modo calle, el mismo símbolo de su atajo de Siri")
revisa(R.ficha(.traducir).simbolo == "translate", "Traducir, el mismo símbolo del Modo Alice en Siri")
revisa(R.ficha(.ordenar).simbolo == "folder.badge.gearshape", "Ordenar, el mismo símbolo de su atajo de Siri")

// MARK: - Qué abre cada uno

revisa(R.ficha(.alma).accion == .hablar(nil), "Alma: abre la app escuchándote (como «Pregúntale a Alma» sin texto)")
revisa(R.ficha(.nota).accion == .hablar(R.notaRapida), "Nota rápida: abre la voz diciéndole a Alma que le vas a dictar una nota")
revisa(R.notaRapida.lowercased().contains("nota"), "la frase de Nota rápida dice «nota»")
revisa(R.ficha(.moment).accion == .enlace("alma://camara?tipo=moments"), "Moment: la Cámara de Alma en Moments")
revisa(R.ficha(.calle).accion == .enlace("alma://calle"), "Modo calle: lo mismo que alma://calle (enciende o apaga)")
revisa(R.ficha(.traducir).accion == .enlace("alma://alice"), "Traducir: lo mismo que alma://alice (el Modo Alice)")
revisa(R.ficha(.ordenar).accion == .enlace("alma://ordenar"), "Ordenar: lo mismo que alma://ordenar")
revisa(R.ficha(.jam).accion == .pagina("https://hub.spacioam.com/alma/musica-estudio.html"), "Jam Studio: el Music Studio del Hub")
revisa(R.ficha(.sala).accion == .pagina("https://hub.spacioam.com/sala/"), "Sala: la Sala de Alma sin código (arma una nueva para compartir)")
revisa(R.ficha(.navegador).accion == .navegador, "Find by ALMA: el botón Navegador del inicio")
revisa(R.ficha(.mensajes).accion == .chat, "Mensajes: el chat con Alma")

for c in todos {
    switch R.ficha(c).accion {
    case .enlace(let e):
        let u = URL(string: e)
        revisa(u?.scheme == "alma" && !(u?.host ?? "").isEmpty, "«\(c.rawValue)» abre un enlace alma:// con su host")
    case .pagina(let p):
        let u = URL(string: p)
        revisa(u?.scheme == "https" && u?.host == "hub.spacioam.com", "«\(c.rawValue)» abre una página del Hub (https, solo hub.spacioam.com)")
    default: break
    }
}

// MARK: - La cámara en Moments

revisa(R.tipoCamara(URL(string: "alma://camara?tipo=moments")!) == "moments", "alma://camara?tipo=moments pide Moments")
revisa(R.tipoCamara(URL(string: "alma://camara?tipo=MOMENTS")!) == "moments", "el tipo sin importar mayúsculas")
revisa(R.tipoCamara(URL(string: "alma://camara?tipo=video")!) == "video", "también video")
revisa(R.tipoCamara(URL(string: "alma://camara")!) == nil, "alma://camara solo: la cámara abre como siempre")
revisa(R.tipoCamara(URL(string: "alma://camara?tipo=raro")!) == nil, "un tipo que no existe: como siempre")
revisa(R.tipoCamara(URL(string: "alma://alice?tipo=moments")!) == nil, "solo vale para la cámara")
revisa(R.tipoCamara(URL(string: "https://camara/?tipo=moments")!) == nil, "solo con el esquema alma://")
if case .enlace(let e) = R.ficha(.moment).accion { revisa(R.tipoCamara(URL(string: e)!) == "moments", "el enlace del control Moment pide Moments") }

// MARK: - El chat

revisa(R.chatJS.contains("SANav.chat({})"), "Mensajes abre el chat de Alma del inicio (SANav.chat)")
revisa(R.chatJS.contains("setTimeout(f,500)") && R.chatJS.hasSuffix("(30)"), "espera a que la página esté lista (cada 0,5 s, hasta 15 s)")
revisa(!R.chatJS.contains("\n"), "el JavaScript va en una línea")

print(fallos == 0 ? "\nOK: los controles de Alma en el Centro de control" : "\n\(fallos) fallo(s)")
exit(fallos == 0 ? 0 : 1)
