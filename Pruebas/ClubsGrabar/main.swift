// Pruebas de grabar una nota del grupo (Clubs/ClubsGrabarReglas.swift, T3; Hub Decisión 067): el tope de 10 s (Juan,
// 16-dic-2026: «El mensaje dura el tiempo que la persona que lo subió elija… máximo 10 segundos»), los cinco casos del botón
// (mantener y soltar, toque y otro toque, deslizar para cancelar, muy corta, al tope), las maneras de dejar algo, los
// permisos, la envolvente y la nota que queda. Las corre el robot en cada PR (testflight.yml, «Probar Clubs»).
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}

typealias G = ClubsGrabarReglas

// Los números (tinta).
revisa(G.tope == 10, "el tope es 10 s (Juan, 16-dic-2026)")
revisa(G.mantener == 0.3 && G.corta == 0.6 && G.cancelarArriba == 56, "toque 0,3 s, corta 0,6 s, cancelar a 56 pt (banco v2)")
revisa(G.mantener < G.corta && G.corta < G.tope, "toque < corta < tope")
revisa(G.etiqueta(0) == "0:00 / 10 s" && G.etiqueta(3.7) == "0:03 / 10 s", "el tiempo junto al botón")
revisa(G.etiqueta(14) == "0:10 / 10 s" && G.etiqueta(-2) == "0:00 / 10 s" && G.etiqueta(.nan) == "0:00 / 10 s", "nunca más que el tope ni menos que cero")
revisa(G.etiquetaCentro(3.2) == "Tú 0:03 / 10 s", "en el centro: «Tú 0:03 / 10 s»")
revisa(G.avance(0) == 0 && G.avance(5) == 0.5 && G.avance(12) == 1 && G.avance(-1) == 0 && G.avance(.infinity) == 0, "el aro se llena en 10 s")

// Caso 1: mantener y soltar manda lo que mantuvo (quien graba elige cuánto dura).
var b = G.Boton()
revisa(!b.grabando && b.fase == .quieto, "de fábrica nadie graba")
revisa(b.apretar(100) == .empezar && b.fase == .manteniendo, "apretar empieza a grabar al instante")
revisa(b.segundos(103.5) == 3.5, "lleva 3,5 s")
revisa(b.soltar(103.5) == .mandar(3.5) && b.fase == .quieto, "soltar a los 3,5 s manda una nota de 3,5 s")
b = G.Boton()
_ = b.apretar(0)
revisa(b.soltar(7.2) == .mandar(7.2), "la duración es la que eligió quien graba (7,2 s)")

// Caso 2: un toque deja grabando y otro toque manda.
b = G.Boton()
_ = b.apretar(10)
revisa(b.soltar(10.2) == .nada && b.fase == .fija && b.grabando, "un toque de 0,2 s deja grabando")
revisa(b.soltar(11) == .nada, "soltar otra vez sin tocar no hace nada")
revisa(b.apretar(13) == .mandar(3) && b.fase == .quieto, "el segundo toque manda lo grabado entre los dos (3 s)")
revisa(b.soltar(13.1) == .nada, "soltar ese segundo toque no hace nada más")
b = G.Boton()
_ = b.apretar(0)
revisa(b.soltar(0.3) == .muyCorta, "0,3 s exactos ya no es toque: es una nota (y es muy corta)")

// Caso 3: deslizar 56 pt hacia arriba muestra «Suelta para cancelar»; soltar ahí cancela.
b = G.Boton()
_ = b.apretar(0)
b.mover(arriba: 30)
revisa(b.fase == .manteniendo, "subir 30 pt no cancela")
b.mover(arriba: 56)
revisa(b.fase == .cancelando, "subir 56 pt: «Suelta para cancelar»")
revisa(G.pista(b.fase, modo: .camara, segundos: 2) == "Suelta para cancelar", "la línea dice «Suelta para cancelar»")
b.mover(arriba: 20)
revisa(b.fase == .manteniendo, "volver a bajar sigue grabando")
b.mover(arriba: 80)
revisa(b.soltar(4) == .cancelada && b.fase == .quieto, "soltar arriba cancela: no se manda nada")
b = G.Boton()
_ = b.apretar(0)
_ = b.soltar(0.1)
b.mover(arriba: 90)
revisa(b.fase == .fija, "con un toque (sin dedo) deslizar no aplica")
b = G.Boton()
_ = b.apretar(0)
revisa(b.interrumpir() == .cancelada, "si iOS corta el toque mientras mantiene, se cancela")
b = G.Boton()
_ = b.apretar(0)
_ = b.soltar(0.1)
revisa(b.interrumpir() == .nada && b.fase == .fija, "si había quedado grabando con un toque, sigue")

// Caso 4: menos de 0,6 s no se manda.
b = G.Boton()
_ = b.apretar(0)
revisa(b.soltar(0.5) == .muyCorta && b.fase == .quieto, "0,5 s: «Muy corta», no se manda")
b = G.Boton()
_ = b.apretar(0)
revisa(b.soltar(0.6) == .mandar(0.6), "0,6 s ya se manda")
b = G.Boton()
_ = b.apretar(0)
_ = b.soltar(0.1)
revisa(b.apretar(0.4) == .muyCorta, "dos toques muy seguidos: muy corta")

// Caso 5: al tope corta sola, en 10 s exactos.
b = G.Boton()
_ = b.apretar(50)
revisa(b.tic(59.95) == .nada && b.grabando, "a los 9,95 s sigue grabando")
revisa(b.tic(60) == .mandar(10) && !b.grabando, "a los 10 s corta sola y manda 10 s exactos")
revisa(b.soltar(61) == .nada, "soltar después del tope no manda otra")
b = G.Boton()
_ = b.apretar(0)
revisa(b.tic(12.7) == .mandar(10), "aunque el tic llegue tarde, la nota dura 10 s")
b = G.Boton()
_ = b.apretar(0)
_ = b.soltar(0.1)
revisa(b.tic(10) == .mandar(10), "con un toque también corta al tope")
b = G.Boton()
_ = b.apretar(0)
b.mover(arriba: 60)
revisa(b.tic(10) == .cancelada, "si al tope estaba en «Suelta para cancelar», cancela")
b = G.Boton()
_ = b.apretar(0)
b.parar()
revisa(!b.grabando && b.tic(20) == .nada, "parar (se cierra la pantalla) no manda nada")
revisa(b.segundos(5) == 0, "sin grabar, 0 s")

// La goma.
revisa(G.escala(.quieto) == 1 && G.escala(.manteniendo) == 1.08 && G.escala(.fija) == 1.08 && G.escala(.cancelando) == 0.92, "crece 8 % al grabar y se encoge al cancelar")

// Las líneas junto al botón.
revisa(G.pista(.manteniendo, modo: .camara, segundos: 3.4) == "Cámara 0:03 de 10 s · suelta para enviar", "mientras mantiene")
revisa(G.pista(.fija, modo: .audio, segundos: 2) == "Audio 0:02 de 10 s · toca para enviar", "con un toque, solo audio")
revisa(G.pista(.quieto, modo: .camara, segundos: 0) == nil, "sin grabar, sin línea")
revisa(G.enviada(.camara, segundos: 3.4) == "Nota con video de 0:03 enviada", "enviada con video")
revisa(G.enviada(.audio, segundos: 10) == "Tope de 10 s: nota de voz de 0:10 enviada", "enviada al tope")
revisa(G.enviada(.audio, segundos: 0.6) == "Nota de voz de 0:01 enviada", "una nota corta dice 0:01")
revisa(G.pistaModo(soloAudio: true) == "Solo audio: se ve tu foto" && G.pistaModo(soloAudio: false) == "Con cámara (de fábrica)", "el interruptor")
revisa(G.nombreBoton(.camara, grabando: false).hasPrefix("Grabar con cámara"), "VoiceOver nombra el botón")

// Las maneras de dejar algo: con cámara de fábrica.
revisa(G.modo(soloAudio: false) == .camara && G.modo(soloAudio: true) == .audio, "de fábrica con cámara; «Solo audio» graba la voz")
revisa(G.Modo.camara.tipo == .video && G.Modo.audio.tipo == .voz && G.Modo.foto.tipo == .foto && G.Modo.texto.tipo == .texto, "cada manera es su tipo de nota")
revisa(G.Modo.camara.usaCamara && G.Modo.camara.usaMicrofono && !G.Modo.audio.usaCamara && G.Modo.foto.usaCamara && !G.Modo.foto.usaMicrofono && !G.Modo.texto.usaCamara, "qué usa cada una")
revisa(G.ladoDeFabrica == .frontal && G.Lado.frontal.otro == .trasera && G.Lado.trasera.otro == .frontal, "la cámara frontal de fábrica y girar")

// Los permisos.
revisa(G.antes(.camara, camara: .si, microfono: .si) == .grabar, "con los dos permisos, graba")
revisa(G.antes(.camara, camara: .preguntar, microfono: .si) == .pedir, "falta preguntar la cámara: se pide y ese toque no graba")
revisa(G.antes(.camara, camara: .no, microfono: .si) == .sinCamara, "sin cámara: lo dice")
revisa(G.antes(.audio, camara: .no, microfono: .si) == .grabar, "solo audio no necesita la cámara")
revisa(G.antes(.audio, camara: .si, microfono: .no) == .sinMicrofono, "sin micrófono no graba")
revisa(G.antes(.foto, camara: .si, microfono: .no) == .grabar, "la foto no necesita el micrófono")
revisa(G.textoPermiso(.grabar) == nil && G.textoPermiso(.sinCamara)?.contains("Solo audio") == true, "qué se lee si falta un permiso")

// El texto corto (la última opción).
revisa(G.textoCorto("  Voy  \n ") == "Voy", "sin espacios de más")
revisa(G.textoCorto("   ") == nil && G.textoCorto("") == nil, "vacío no se manda")
revisa(G.textoCorto(String(repeating: "a", count: 200))?.count == 90, "hasta 90 letras")

// La envolvente: 20 por segundo, de 0 a 1, hasta el tope.
revisa(G.nivel(rms: 0) == 0 && G.nivel(rms: 1) == 1 && G.nivel(rms: .nan) == 0, "silencio 0, lo más fuerte 1")
revisa(G.nivel(rms: 0.001) == 0, "más bajo que -50 dB es silencio")
let medio = G.nivel(rms: pow(10, -25.0 / 20))
revisa(abs(medio - 0.5) < 0.001, "-25 dB es la mitad")
var env = G.Envolvente(frecuencia: 48_000)
revisa(env.porPaso == 2_400, "a 48 kHz, 2 400 muestras por nivel (20 por segundo)")
let segundo = [Float](repeating: 0.5, count: 48_000)
let ultimo = env.agregar(segundo)
revisa(env.niveles.count == 20 && ultimo != nil && env.niveles.allSatisfy { $0 > 0.8 }, "un segundo de voz son 20 niveles")
for _ in 0 ..< 15 { env.agregar(segundo) }
revisa(env.niveles.count == G.Envolvente.maximo && G.Envolvente.maximo == 200, "nunca más que los niveles de 10 s")
revisa(env.para(segundos: 3).count == 60 && env.para(segundos: 30).count == 200, "los niveles de una nota de 3 s")
var cero = G.Envolvente(frecuencia: 0)
revisa(cero.porPaso == 2_205 && cero.agregar([]) == nil, "sin frecuencia, la de fábrica; sin muestras, sin nivel")

// La nota que queda.
let ahora = Date(timeIntervalSince1970: 1_800_000_000)
let n = G.nota(.camara, segundos: 12, envolvente: [Float](repeating: 0.3, count: 300), texto: "Voy", archivo: "/tmp/x.mp4", ahora: ahora)
revisa(n.tipo == .video && n.duracion == 10 && n.envolvente.count == 200 && n.texto == "Voy" && n.archivo == "/tmp/x.mp4" && n.vista, "con cámara: video, nunca más que el tope")
let v = G.nota(.audio, segundos: 2.5, envolvente: [Float](repeating: 0.3, count: 80), texto: "", archivo: "/tmp/x.m4a", ahora: ahora)
revisa(v.tipo == .voz && v.duracion == 2.5 && v.envolvente.count == 50, "solo audio: su envolvente cortada a lo que dura")
let f = G.nota(.foto, segundos: 4, envolvente: [0.5], texto: "", archivo: "/tmp/x.jpg", ahora: ahora)
revisa(f.tipo == .foto && f.duracion == 0 && f.envolvente.isEmpty, "la foto no dura ni suena")
let t = G.nota(.texto, segundos: 0, envolvente: [], texto: "Voy", archivo: nil, ahora: ahora)
revisa(t.tipo == .texto && t.archivo == nil && t.texto == "Voy" && t.creada == ahora, "el texto, sin archivo")

print(fallos == 0 ? "\nTodo bien." : "\n\(fallos) fallos.")
exit(fallos == 0 ? 0 : 1)
