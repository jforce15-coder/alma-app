// Pruebas de los Moments en el grupo (Clubs/ClubsMomentsGrupoReglas.swift; T5, Hub Decisión 067): vigentes 24 h, anillo si
// hay uno sin ver, sin circulito si no compartió (supuesto S4); dónde va el circulito; la hoja uno tras otro (por dónde
// empieza, ir y volver, cuánto dura, las barritas, lo que queda visto al cerrar); quién suena en chico; y lo que compartes
// desde Moments por la Puerta a Clubs (vigente 24 h, archivos seguros, tuyo y ya visto). Las corre el robot en cada PR
// (testflight.yml, «Probar Clubs»). Datos inventados.
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}

typealias M = ClubsMomentsGrupoReglas

let ahora = Date(timeIntervalSince1970: 1_797_000_000)
func moment(_ id: String, de: String, horas: Double, visto: Bool) -> ClubsMoment {
    ClubsMoment(id: id, de: de, titulo: id, creado: ahora.addingTimeInterval(-horas * 3600), dibujo: nil, archivo: nil, visto: visto)
}
let ms = [moment("a", de: "ana", horas: 2, visto: true), moment("b", de: "ana", horas: 30, visto: false),
          moment("c", de: "ana", horas: 5, visto: true), moment("d", de: "beto", horas: 1, visto: false),
          moment("e", de: "ana", horas: -1, visto: false)]
revisa(M.vigencia == 24 * 3600, "un Moment vale 24 horas en el grupo (S4)")
revisa(M.vigentes(ms, de: "ana", ahora: ahora).map { $0.id } == ["c", "a"], "vigentes: solo las últimas 24 h, del más viejo al más nuevo")
revisa(!M.anillo(ms, de: "ana", ahora: ahora), "sin anillo si ya viste sus vigentes (el viejo sin ver no cuenta)")
revisa(M.anillo(ms, de: "beto", ahora: ahora), "con anillo si hay uno sin ver")
revisa(M.vigentes(ms, de: "carla", ahora: ahora).isEmpty && !M.anillo(ms, de: "carla", ahora: ahora), "sin Moments, sin circulito")

// MARK: - El circulito: portada, anillo y cuántos
let ci = M.circulito(ms, de: "ana", ahora: ahora)
revisa(ci?.portada.id == "a" && ci?.anillo == false && ci?.cuantos == 2, "el circulito muestra su Moment vigente más nuevo, sin anillo si ya los viste")
revisa(M.circulito(ms, de: "beto", ahora: ahora)?.anillo == true, "con anillo si hay uno sin ver")
revisa(M.circulito(ms, de: "carla", ahora: ahora) == nil, "quien no compartió no lleva circulito")
revisa(M.circulito([moment("x", de: "ana", horas: 25, visto: false)], de: "ana", ahora: ahora) == nil, "lo de hace más de 24 h ya no cuenta")
revisa(M.circulito([moment("x", de: "ana", horas: 23.9, visto: false)], de: "ana", ahora: ahora) != nil, "lo de hace 23,9 h todavía cuenta")

// MARK: - Dónde va: del lado de afuera, un poco arriba, del tamaño del banco
func cerca(_ a: Double, _ b: Double) -> Bool { abs(a - b) < 0.001 }
let der = M.lugarCirculito(x: 100, y: 0, tam: 40)
revisa(der.dx > 0 && der.dy < 0, "a la derecha del centro, el circulito va afuera y hacia arriba")
let izq = M.lugarCirculito(x: -100, y: 0, tam: 40)
revisa(izq.dx < 0 && izq.dy < 0, "a la izquierda, también afuera y hacia arriba")
revisa(cerca((der.dx * der.dx + der.dy * der.dy).squareRoot(), 40 * M.circulitoLejos) && cerca(der.diametro, 40 * M.circulitoTam),
       "lejos y tamaño en proporción a la persona (0,6 y 0,48 como el banco)")
let abajo = M.lugarCirculito(x: 0, y: 120, tam: 30)
revisa(abajo.dy > 0, "abajo del centro, el circulito va hacia abajo (nunca hacia el centro)")
let enMedio = M.lugarCirculito(x: 0, y: 0, tam: 30)
revisa(enMedio.dx.isFinite && enMedio.dy.isFinite, "sin lugar todavía, no da números raros")

// MARK: - La hoja: uno tras otro
let vs = M.vigentes(ms, de: "ana", ahora: ahora)   // c (visto), a (visto)
revisa(M.empezar(vs) == 0, "si ya los viste todos, empieza por el primero")
let mezcla = [moment("p", de: "eva", horas: 3, visto: true), moment("q", de: "eva", horas: 2, visto: false), moment("r", de: "eva", horas: 1, visto: false)]
revisa(M.empezar(M.vigentes(mezcla, de: "eva", ahora: ahora)) == 1, "empieza por el primero que no viste")
revisa(M.ir(0, paso: 1, de: 3) == 1 && M.ir(1, paso: 1, de: 3) == 2, "tocar a la derecha pasa al siguiente")
revisa(M.ir(2, paso: 1, de: 3) == nil, "después del último, la hoja se cierra")
revisa(M.ir(0, paso: -1, de: 3) == 0 && M.ir(2, paso: -1, de: 3) == 1, "tocar a la izquierda vuelve (antes del primero se queda en él)")
revisa(M.ir(0, paso: 1, de: 0) == nil, "sin Moments no hay a dónde ir")
revisa(M.segundos(video: nil) == M.segundosSinVideo && M.segundosSinVideo == 4, "lo dibujado se queda 4 s (como el banco)")
revisa(M.segundos(video: 8) == 8 && M.segundos(video: 0.2) == M.segundosMinimo && M.segundos(video: 90) == M.segundosMaximo,
       "un video se queda lo que dura, entre el mínimo y el máximo")
revisa(M.segundos(video: .nan) == M.segundosSinVideo && M.segundos(video: 0) == M.segundosSinVideo, "un video sin duración legible usa los 4 s")
revisa(M.barras(total: 3, actual: 1, avance: 0.5) == [1, 0.5, 0], "las barritas: las de antes llenas, la de ahora a la mitad, las de después vacías")
revisa(M.barras(total: 2, actual: 0, avance: 3) == [1, 0] && M.barras(total: 2, actual: 0, avance: .nan) == [0, 0], "la barrita nunca pasa de 0 a 1")
revisa(M.barras(total: 0, actual: 0, avance: 0).isEmpty, "sin Moments, sin barritas")

// MARK: - Al cerrar: quedan vistos (y el circulito sin anillo)
let deEva = M.vigentes(mezcla, de: "eva", ahora: ahora)
let vistosEva = M.vistosAlCerrar(deEva)
revisa(vistosEva == ["q", "r"], "al cerrar quedan vistos sus vigentes que no habías visto")
let despues = M.marcar(mezcla, vistos: vistosEva)
revisa(M.circulito(despues, de: "eva", ahora: ahora)?.anillo == false, "y su circulito queda sin anillo")
revisa(M.marcar(ms, vistos: ["d"]).first { $0.id == "a" } == ms.first { $0.id == "a" }, "marcar no toca a los demás")

// MARK: - La cabecera de la hoja y quién suena en chico
revisa(M.detalle(moment("z", de: "ana", horas: 6, visto: false), numero: 1, de: 2, ahora: ahora) == "hace 6 h · 1 de 2", "«hace 6 h · 1 de 2» (como el banco)")
revisa(M.hace(ahora.addingTimeInterval(-30), ahora: ahora) == "ahora" && M.hace(ahora.addingTimeInterval(-40 * 60), ahora: ahora) == "hace 40 min",
       "«ahora» y «hace 40 min»")
func nota(de: String) -> ClubsNota {
    ClubsNota(id: "n", de: de, tipo: .voz, creada: ahora, duracion: 3, envolvente: [], texto: "Hola", archivo: nil, dibujo: nil, vista: false)
}
let nombres = ["abril": "Abril"]
revisa(M.suena(grabando: false, nota: nota(de: "abril"), nombre: { nombres[$0] }) == .habla(persona: "Abril"), "mientras suena una nota, arriba se ve quién habla")
revisa(M.suena(grabando: true, nota: nota(de: "abril"), nombre: { nombres[$0] }) == .grabas, "si grabas, arriba dice «Tú grabas»")
revisa(M.suena(grabando: false, nota: nil, nombre: { nombres[$0] }) == .silencio && M.Suena.silencio.detalle == "en silencio", "sin nada sonando: «El grupo · en silencio»")
revisa(M.Suena.habla(persona: "Abril").detalle == "suena ahora", "«suena ahora»")

// MARK: - Compartir desde Moments (la Puerta a Clubs)
revisa(M.nombreArchivo(id: "abc", extension: "MOV") == "abc.mov" && M.nombreArchivo(id: "abc", extension: "") == "abc.mov"
       && M.nombreArchivo(id: "abc", extension: "../x") == "abc.x", "el archivo compartido se nombra con su id y una extensión limpia")
revisa(M.archivoSeguro("abc.mov") && !M.archivoSeguro("../abc.mov") && !M.archivoSeguro("a/b.mov") && !M.archivoSeguro(".oculto") && !M.archivoSeguro(""),
       "nunca un archivo fuera de la carpeta de Clubs")
func compartido(_ id: String, horas: Double, archivo: String? = nil) -> M.Compartido {
    M.Compartido(id: id, titulo: "Moment", creado: ahora.addingTimeInterval(-horas * 3600), archivo: archivo ?? id + ".mov")
}
let viejos = [compartido("v1", horas: 30), compartido("v2", horas: 2), compartido("malo", horas: 1, archivo: "../fuera.mov")]
let ag = M.agregar(compartido("n1", horas: 0), a: viejos, ahora: ahora)
revisa(ag.lista.map(\.id) == ["v2", "n1"], "al compartir, lo vigente se queda (en orden) y lo vencido sale")
revisa(ag.borrar == ["v1.mov"], "el archivo vencido se borra del teléfono (y el que no es seguro nunca se toca)")
revisa(M.agregar(compartido("v2", horas: 0), a: viejos, ahora: ahora).lista.filter { $0.id == "v2" }.count == 1, "el mismo id no se repite")
let mios = M.comoMoments(ag.lista, de: "tu", carpeta: "/x/Clubs/Moments", ahora: ahora)
revisa(mios.count == 2 && mios.allSatisfy { $0.de == "tu" && $0.visto && $0.dibujo == nil }, "lo que compartiste sale en TU circulito, ya visto (es tuyo)")
revisa(mios.first?.archivo == "/x/Clubs/Moments/v2.mov" && mios.first?.id == "mio-v2", "con la ruta completa en la carpeta de Clubs")
revisa(M.comoMoments([M.Compartido(id: "s", titulo: "", creado: ahora, archivo: "s.mov")], de: "tu", carpeta: "/c", ahora: ahora).first?.titulo == M.tituloDeFabrica,
       "sin título se llama «Moment»")
revisa(M.circulito(mios, de: "tu", ahora: ahora)?.portada.id == "mio-n1", "y tu circulito muestra el último que compartiste")

print(fallos == 0 ? "\nTodo bien." : "\n\(fallos) fallos.")
exit(fallos == 0 ? 0 : 1)
