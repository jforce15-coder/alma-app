// Prueba de lógica de un video a pantalla completa (Alma/VideoCompletoReglas.swift). Sin iOS ni red.
import Foundation
typealias R = VideoCompletoReglas
var fallos = 0
func revisa(_ ok: Bool, _ que: String) { print((ok ? "✓ " : "✗ ") + que); if !ok { fallos += 1 } }
func v(_ w: Double, _ h: Double, visto: Double = 1, sonido: Bool = true, tocado: Bool = false, fondo: Bool = false) -> R.Video {
    R.Video(sonido: sonido, tocado: tocado, fondo: fondo, ancho: w, alto: h, visto: visto)
}
func es(_ x: R.Video, _ w: Double, _ h: Double, escala: Double = 1, ya: Bool = false) -> Bool { R.principal(x, escala: escala, ancho: w, alto: h, ya: ya) }

// El video principal, en cada aparato y posición
revisa(es(v(1194, 672), 1194, 740), "iPad acostado, de lado a lado")
revisa(es(v(834, 469), 834, 1060), "iPad de pie")
revisa(es(v(390, 219), 390, 700), "iPhone de pie")
revisa(es(v(640, 360), 844, 390), "iPhone acostado, con franjas a los lados")
revisa(es(v(980, 551), 834, 1060, escala: 834.0 / 980), "una página de computadora, que se ve más chica")
revisa(es(v(200, 356), 390, 560), "un video vertical que llena el alto")

// Lo que no es
revisa(!es(v(1194, 672, sonido: false), 1194, 740), "en silencio y sin tocarlo, no")
revisa(es(v(1194, 672, sonido: false, tocado: true), 1194, 740), "en silencio, si lo tocó la persona, sí")
revisa(!es(v(1194, 672, sonido: false, tocado: true, fondo: true), 1194, 740), "un fondo que se repite en silencio, ni tocándolo")
revisa(!es(v(300, 169), 1194, 740), "un anuncio o una miniatura, no")
revisa(!es(v(1194, 90), 1194, 740), "un anuncio en tira de borde a borde, no")
revisa(!es(v(1194, 672, visto: 0.3), 1194, 740), "si la persona ya bajó y casi no se ve, no")
revisa(!es(v(0, 0), 1194, 740) && !es(v(500, 300), 0, 0) && !es(v(500, 300), 390, 700, escala: 0), "sin medidas, no")

// Al esconderse las barras la página crece: no van y vienen
let justo = v(300, 444)
revisa(es(justo, 600, 740) && es(justo, 600, 834, ya: true) && !es(justo, 600, 834), "el que entró justo se queda cuando la página crece")
revisa(!es(v(500, 281), 1194, 834, ya: true), "si se achica de verdad, sale")

// Lo que piden los marcos juntos
let cine = R.Marco(video: v(1194, 672)), nada = R.Marco(), campo = R.Marco(campo: true), clave = R.Marco(clave: true)
func pide(_ m: [R.Marco], tocada: Bool = true) -> R.Pide { R.pide(m, tocada: tocada, escala: 1, ancho: 1194, alto: 740, ya: false) }
revisa(pide([nada, cine]) == .video && pide([]) == .nada && pide([nada]) == .nada, "basta un marco con el video, también de otro sitio")
revisa(pide([cine, campo]) == .volver && pide([cine, clave]) == .volver, "un campo de escribir o una contraseña en otro marco devuelve las barras")

revisa(pide([cine], tocada: false) == .nada && pide([campo], tocada: false) == .volver, "sin un toque de la persona en la página, nada se esconde")

// El cupo de marcos
var t = R.Marcos()
for i in 0..<R.Marcos.cupo { t.dice("v\(i)", cine, 0) }
t.dice("otro", cine, 0)
revisa(t.lista.count == R.Marcos.cupo && pide(t.lista) == .video, "con el cupo lleno, otro video no entra")
t.dice("campo", campo, 1)
revisa(t.lista.count == R.Marcos.cupo && pide(t.lista) == .volver && !t.clave, "un campo de escribir entra aunque esté lleno")
t.dice("clave", clave, 1)
revisa(t.lista.count == R.Marcos.cupo && t.clave && t.lista.contains(campo), "algo privado también, y no saca al campo")
t.dice("clave", nada, 2)
revisa(!t.clave, "al quitarse, deja de contar")
t.vencen(5.5)
revisa(t.lista == [nada], "el que ya no habla se va")

// El aviso de cómo volver
var av = R.Aviso()
revisa(av.empieza(10), "sale la primera vez")
av.termina(12)
revisa(!av.cumplido && av.empieza(20), "si el aviso se corta, vuelve a salir")
av.termina(20 + R.avisoDura)
revisa(av.cumplido && !av.empieza(40), "después de su tiempo entero, ya no")
var otro = R.Aviso(); _ = otro.empieza(0); otro.trajoBarra(); otro.termina(1)
revisa(otro.cumplido, "si la persona trajo una barra, ya sabe cómo")
var seguido = R.Aviso(); _ = seguido.empieza(0); seguido.termina(2); _ = seguido.empieza(2); seguido.termina(4)
revisa(!seguido.cumplido, "dos pedazos no suman uno entero")

// Ahora, y la pantalla completa que pide una página
func per(_ l: Bool = true, _ a: Bool = true, _ c: Bool = false, _ v: Bool = false, _ t: Bool = false) -> Bool { R.permiso(lugar: l, admite: a, clave: c, voz: v, teclado: t) }
revisa(per() && !per(false) && !per(true, false) && !per(true, true, true) && !per(true, true, false, true) && !per(true, true, false, false, true),
       "una llamada, algo privado en un marco, la voz o el teclado quitan el permiso")
revisa(!R.cierra(permiso: true, aLaVista: true, prestada: false) && R.cierra(permiso: false, aLaVista: true, prestada: false)
       && R.cierra(permiso: true, aLaVista: false, prestada: false) && R.cierra(permiso: true, aLaVista: true, prestada: true), "se cierra sin permiso, en una pestaña de atrás o con Los 4")

// Dónde se puede: con una sola cosa en contra, no
func ad(_ n: Bool = true, _ m: Bool = true, _ p: Bool = false, _ d: Bool = false, _ l: Bool = false) -> Bool { R.admite(navegar: n, mirada: m, privada: p, delicada: d, prestada: l) }
revisa(ad(), "una página de fuera, mirada y sin nada privado")
revisa(!ad(false) && !ad(true, false) && !ad(true, true, true) && !ad(true, true, false, true) && !ad(true, true, false, false, true),
       "ni en la de Alma, ni sin mirar, ni con algo privado, ni en un banco, ni con Los 4 trabajando")

// Lo que llega de la página
let bien: [String: Any] = ["id": "abc", "campo": false, "clave": false, "video": ["sonido": true, "tocado": false, "fondo": false, "ancho": 640.5, "alto": 360, "visto": 1] as [String: Any]]
revisa(R.leer(bien)?.id == "abc" && R.leer(bien)?.marco.video == v(640.5, 360), "se lee")
revisa(R.leer(["id": "a", "campo": true, "video": NSNull()] as [String: Any])?.marco == campo, "sin video")
revisa(R.leer(nil) == nil && R.leer("x") == nil && R.leer(["campo": true]) == nil && R.leer(["id": String(repeating: "x", count: 21)]) == nil, "lo que no se entiende se ignora")
let raro = R.leer(["id": "a", "video": ["sonido": true, "ancho": Double.nan, "alto": -5.0, "visto": 9.0] as [String: Any]] as [String: Any])?.marco.video
revisa(raro == v(0, 0), "medidas imposibles, en cero")

// Las orillas (iPad acostado: 834 de alto, 24 arriba y 20 abajo)
func b(_ y: Double, _ a: Double = 0, _ c: Double = 0) -> R.Borde? { R.borde(y: y, alto: 834, arriba: R.franja(segura: 24), abajo: R.franja(segura: 20), barraArriba: a, barraAbajo: c) }
revisa(b(5) == .arriba && b(32) == .arriba && b(33) == nil, "la de arriba")
revisa(b(830) == .abajo && b(802) == .abajo && b(801) == nil && b(400) == nil, "la de abajo; en medio, nada")
revisa(b(60, 70) == .arriba && b(60) == nil && b(770, 0, 80) == .abajo && b(770) == nil, "con la barra a la vista, tocarla la mantiene")
revisa(b(770, 70, 0) == nil && b(60, 0, 80) == nil, "cada barra, la suya")
revisa(b(-1) == nil && b(900) == nil && R.borde(y: 0, alto: 0, arriba: 32, abajo: 32) == nil, "fuera de la pantalla, nada")
revisa(R.franja(segura: 59) == 59 && R.franja(segura: 0) == 32, "en el iPhone, la zona de la cámara entera")

revisa(R.aviso("cine.example").hasPrefix("cine.example · ") && R.aviso("").hasPrefix("Toca"), "el aviso dice en qué sitio estás")
print(fallos == 0 ? "OK: Un video a pantalla completa" : "FALLARON \(fallos)")
exit(fallos == 0 ? 0 : 1)
