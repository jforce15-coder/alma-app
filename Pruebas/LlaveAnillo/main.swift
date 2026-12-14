// Pruebas de la llave del anillo (Alma/LlaveAnilloReglas.swift, proyecto pjmxnprl8n409).
//   swiftc Alma/LlaveAnilloReglas.swift Pruebas/LlaveAnillo/main.swift -o /tmp/llave-anillo && /tmp/llave-anillo
// Las corre el robot en cada PR (testflight.yml, «Probar la llave del anillo»).
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
typealias R = LlaveAnilloReglas

/// Manda la misma señal cada 0,5 s durante `dura` segundos (con el reloj) y devuelve los cambios.
func senal(_ e: inout R.Estado, _ rssi: Int, desde t0: Double, dura: Double) -> [R.Cambio] {
    var cambios: [R.Cambio] = [], t = t0
    while t <= t0 + dura + 0.0001 {
        if let c = R.paso(&e, .senal(rssi), t: t) { cambios.append(c) }
        if let c = R.paso(&e, .reloj, t: t) { cambios.append(c) }
        t += R.cadaLectura
    }
    return cambios
}

/// Llave encendida, anillo emparejado conectado, app a la vista.
func lista() -> R.Estado {
    var e = R.Estado.inicial(encendida: true)
    _ = R.paso(&e, .conectado(esElEmparejado: true), t: 0)
    return e
}

// MARK: - De fábrica y apagada

revisa(R.deFabrica == false, "de fábrica la llave está apagada (lo más seguro), aunque el anillo ya esté emparejado")
var apagada = R.Estado.inicial(encendida: false)
revisa(apagada.abierta, "apagada: Alma abre como siempre")
revisa(R.paso(&apagada, .desconectado, t: 100) == nil && apagada.abierta, "apagada: el anillo que se va no cierra nada")
revisa(R.aviso(.desconectado, apagada) == nil, "apagada: ningún aviso")
revisa(!R.llaveSinFaceID(apagada), "apagada: la llave del login nunca sale sin Face ID")

// MARK: - La señal: media móvil e histéresis

var m = R.Media()
for r in [-50, -60, -70, -80, -90, -100] { m.sumar(r) }
revisa(m.valores.count == R.muestras, "la media guarda solo las últimas \(R.muestras) lecturas")
revisa(m.valor == -80, "media de las últimas cinco: −80")
m.sumar(127); m.sumar(0)
revisa(m.valores.count == R.muestras && m.valor == -80, "127 (iOS sin lectura) y 0 no cuentan")
revisa(R.Media().valor == nil, "sin lecturas no hay media")

revisa(R.nivel(-55, antes: .sinSenal) == .pegado, "−55 dBm: pegado")
revisa(R.nivel(-70, antes: .sinSenal) == .cerca, "−70 dBm: cerca")
revisa(R.nivel(-85, antes: .sinSenal) == .lejos, "−85 dBm: lejos")
revisa(R.nivel(nil, antes: .pegado) == .sinSenal, "sin media: sin señal")
revisa(R.nivel(-80, antes: .cerca) == .cerca, "histéresis: −80 desde cerca sigue cerca (hay que caer 6 dB bajo −78)")
revisa(R.nivel(-85, antes: .cerca) == .lejos, "−85 desde cerca: ya es lejos")
revisa(R.nivel(-63, antes: .pegado) == .pegado, "histéresis: −63 desde pegado sigue pegado")
revisa(R.nivel(-70, antes: .pegado) == .cerca, "−70 desde pegado baja a cerca")
revisa(R.nivel(-77, antes: .lejos) == .cerca, "subir no espera: −77 desde lejos ya es cerca")
revisa(R.Nivel.pegado.abre && R.Nivel.cerca.abre && !R.Nivel.lejos.abre && !R.Nivel.sinSenal.abre, "abren pegado y cerca; lejos y sin señal no")

// MARK: - Solo el anillo emparejado de este iPhone

let id = "6F1C2B4A-0000-4000-8000-00000000ABCD"
revisa(R.esElEmparejado(conectado: id, guardado: id.lowercased()), "el mismo identificador (sin importar mayúsculas): es el emparejado")
revisa(!R.esElEmparejado(conectado: "7A1C2B4A-0000-4000-8000-00000000ABCD", guardado: id), "otro anillo (otro identificador): no")
revisa(!R.esElEmparejado(conectado: "R02_ABCD", guardado: "R02_ABCD"), "un nombre no es identificador: nunca abre por el nombre")
revisa(!R.esElEmparejado(conectado: nil, guardado: id) && !R.esElEmparejado(conectado: id, guardado: nil), "sin conectado o sin guardado: no")
revisa(!R.esElEmparejado(conectado: "", guardado: ""), "vacíos: no")

var otro = R.Estado.inicial(encendida: true)
_ = R.paso(&otro, .conectado(esElEmparejado: false), t: 0)
revisa(senal(&otro, -50, desde: 0, dura: 10).isEmpty && !otro.abierta, "otro anillo pegado 10 s: Alma sigue cerrada")

// MARK: - Abrir: pegado o cerca sostenido 2 s

var e = lista()
revisa(!e.abierta && e.motivo == .alAbrir, "con la llave encendida, Alma empieza cerrada")
revisa(R.titulo(e) == "Alma está cerrada", "al abrir dice «Alma está cerrada»")
var c = senal(&e, -70, desde: 0, dura: 1.5)
revisa(c.isEmpty && !e.abierta, "cerca 1,5 s: todavía no abre")
c = senal(&e, -70, desde: 2.0, dura: 0.5)
revisa(c == [.abrir(porAnillo: true)] && e.abierta && e.armada, "cerca 2 s sostenido: abre con el anillo")

var corta = lista()
_ = senal(&corta, -70, desde: 0, dura: 0.5)
_ = senal(&corta, -100, desde: 1.0, dura: 3.5)       // un rato lejos corta la cuenta
c = senal(&corta, -70, desde: 5.0, dura: 1.5)
revisa(c.isEmpty && !corta.abierta, "si se corta (se alejó), los 2 s empiezan de nuevo")

var lejos = lista()
revisa(senal(&lejos, -92, desde: 0, dura: 30).isEmpty && !lejos.abierta, "lejos 30 s: nunca abre")

var fondo = lista()
_ = R.paso(&fondo, .segundoPlano, t: 0)
revisa(senal(&fondo, -55, desde: 0, dura: 5).isEmpty && !fondo.abierta, "en segundo plano no abre (se abre al mirarla)")

// MARK: - Cerrar: lejos o sin señal sostenido 15 s

var ab = lista(); _ = senal(&ab, -60, desde: 0, dura: 3)
c = senal(&ab, -95, desde: 3.5, dura: 14)
revisa(c.isEmpty && ab.abierta, "lejos 14 s: sigue abierta")
c = senal(&ab, -95, desde: 18.0, dura: 2)
revisa(c == [.bloquear(.lejos)] && !ab.abierta, "lejos 15 s: se cierra por lejos")
revisa(R.titulo(ab) == "Dejaste el teléfono" && R.detalle(ab).contains("se alejó"), "y dice «Dejaste el teléfono»")
revisa(ab.entradaSolaHasta == nil, "cerrada, la entrada sola se pierde")

var pico = lista(); _ = senal(&pico, -60, desde: 0, dura: 3)
var cs: [R.Cambio] = []
for i in 0..<60 { let t = 3.5 + Double(i) * 0.5; cs += senal(&pico, i % 4 == 0 ? -100 : -62, desde: t, dura: 0) }
revisa(cs.isEmpty && pico.abierta, "un pico suelto de señal mala no cierra (media móvil)")

var desc = lista(); _ = senal(&desc, -60, desde: 0, dura: 3)
_ = R.paso(&desc, .desconectado, t: 4)
var t = 4.0, cambio: R.Cambio?
while t < 30, cambio == nil { t += 0.5; cambio = R.paso(&desc, .reloj, t: t) }
revisa(cambio == .bloquear(.sinSenal) && abs(t - 19) < 0.01, "se desconecta: se cierra a los 15 s, por sin señal")
revisa(R.detalle(desc).contains("desconectó"), "dice que el anillo se desconectó")

var mudo = lista(); _ = senal(&mudo, -60, desde: 0, dura: 3)
t = 3; cambio = nil
while t < 40, cambio == nil { t += 0.5; cambio = R.paso(&mudo, .reloj, t: t) }
revisa(cambio == .bloquear(.sinSenal), "conectado pero sin lecturas de señal: también se cierra (sin señal)")

var vuelve = lista(); _ = senal(&vuelve, -60, desde: 0, dura: 3)
_ = senal(&vuelve, -95, desde: 3.5, dura: 10)
c = senal(&vuelve, -65, desde: 14, dura: 1)
c += senal(&vuelve, -95, desde: 15.5, dura: 10)
revisa(c.isEmpty && vuelve.abierta, "volvió cerca antes de los 15 s: la cuenta empieza de nuevo")

// MARK: - Siempre se puede entrar con Face ID

var fid = lista()
c = senal(&fid, -95, desde: 0, dura: 3)
revisa(R.paso(&fid, .faceID, t: 3.2) == .abrir(porAnillo: false) && fid.abierta, "Face ID abre aunque el anillo esté lejos")
revisa(!fid.armada, "con el anillo lejos, Face ID no arma el cierre")
revisa(senal(&fid, -95, desde: 3.5, dura: 60).isEmpty && fid.abierta, "y no se cierra a los 15 s (Juan entró con Face ID a propósito)")
_ = senal(&fid, -60, desde: 64, dura: 1)
revisa(fid.armada, "el anillo vuelve a estar cerca: se arma")
revisa(senal(&fid, -95, desde: 65.5, dura: 20).contains(.bloquear(.lejos)), "y si se va otra vez, ahora sí se cierra")
revisa(!fid.abierta && !R.llaveSinFaceID(fid), "cerrada: la llave del login no sale sin Face ID")

var sinAnillo = R.Estado.inicial(encendida: true)
revisa(R.paso(&sinAnillo, .faceID, t: 1) == .abrir(porAnillo: false), "sin anillo conectado, Face ID igual abre")
revisa(R.paso(&sinAnillo, .faceID, t: 2) == nil, "Face ID con Alma abierta: nada cambia")

// MARK: - Segundo plano

var sp = lista(); _ = senal(&sp, -60, desde: 0, dura: 3)
_ = R.paso(&sp, .segundoPlano, t: 4)
revisa(R.paso(&sp, .primerPlano, t: 14) == nil && sp.abierta, "afuera 10 s: al volver sigue abierta")
_ = senal(&sp, -60, desde: 14, dura: 1)
_ = R.paso(&sp, .segundoPlano, t: 20)
revisa(R.paso(&sp, .primerPlano, t: 60) == .bloquear(.alAbrir) && !sp.abierta, "afuera 40 s: al volver hay que abrir otra vez")
revisa(sp.nivel == .sinSenal && sp.media.valor == nil, "lo leído antes de salir no cuenta para abrir")
revisa(senal(&sp, -60, desde: 60, dura: 1.5).isEmpty, "1,5 s cerca al volver: todavía cerrada")
revisa(senal(&sp, -60, desde: 62, dura: 0.5) == [.abrir(porAnillo: true)], "2 s cerca al volver: abre con el anillo")

var cerr = lista(); _ = senal(&cerr, -60, desde: 0, dura: 1)   // cerca 1 s, sin abrir todavía
_ = R.paso(&cerr, .segundoPlano, t: 1.5)
revisa(R.paso(&cerr, .primerPlano, t: 3600) == nil && !cerr.abierta, "cerrada y vuelve una hora después: no abre con lo viejo")

var bg = lista(); _ = senal(&bg, -60, desde: 0, dura: 3)
_ = R.paso(&bg, .segundoPlano, t: 4)
_ = R.paso(&bg, .desconectado, t: 5)
revisa(R.aviso(.desconectado, bg) == .programar(segundos: 15), "en segundo plano el anillo se desconecta: aviso en 15 s")
revisa(R.aviso(.conectado(esElEmparejado: true), bg) == .cancelar, "si vuelve antes: se cancela el aviso")
revisa(R.aviso(.primerPlano, bg) == .cancelar, "si Juan abre Alma: se cancela (lo dice la pantalla)")
revisa(R.paso(&bg, .primerPlano, t: 8) == nil && bg.abierta, "vuelve a los 3 s de desconectarse: todavía abierta")
var bg2 = lista(); _ = senal(&bg2, -60, desde: 0, dura: 3)
_ = R.paso(&bg2, .segundoPlano, t: 4)
_ = R.paso(&bg2, .desconectado, t: 5)
revisa(R.paso(&bg2, .primerPlano, t: 30) == .bloquear(.sinSenal), "vuelve 25 s después sin anillo: cerrada, «Dejaste el teléfono»")

var bg3 = lista(); _ = senal(&bg3, -60, desde: 0, dura: 3)
_ = R.paso(&bg3, .segundoPlano, t: 4)
_ = R.paso(&bg3, .desconectado, t: 5)
_ = R.paso(&bg3, .conectado(esElEmparejado: true), t: 10)
revisa(R.paso(&bg3, .primerPlano, t: 60) == .bloquear(.alAbrir), "se fue y volvió estando afuera: al volver se abre otra vez, sin «Dejaste el teléfono»")

var fgDesc = lista(); _ = senal(&fgDesc, -60, desde: 0, dura: 3)
_ = R.paso(&fgDesc, .desconectado, t: 4)
revisa(R.aviso(.desconectado, fgDesc) == nil, "con la app a la vista no hay notificación (lo dice la pantalla)")
var fidFondo = lista(); _ = R.paso(&fidFondo, .faceID, t: 1); _ = R.paso(&fidFondo, .segundoPlano, t: 2)
_ = R.paso(&fidFondo, .desconectado, t: 3)
revisa(R.aviso(.desconectado, fidFondo) == nil, "entró con Face ID sin anillo cerca: la desconexión no avisa")

// MARK: - Entrar a la sesión sin Face ID

var en = lista(); _ = senal(&en, -60, desde: 0, dura: 3)
revisa(R.llaveSinFaceID(en), "abierta con el anillo cerca: la llave del login sale sin Face ID")
var en2 = en
revisa(!R.tomarEntradaSola(&en2, pantallaEntrar: false, t: 4), "un pedido de estado de Ajustes no entra solo…")
revisa(!R.tomarEntradaSola(&en2, pantallaEntrar: true, t: 5), "…y gasta la entrada sola (cerrar sesión después no vuelve a entrar)")
revisa(R.tomarEntradaSola(&en, pantallaEntrar: true, t: 5), "la pantalla de entrar justo después de abrir con el anillo: entra sola")
revisa(!R.tomarEntradaSola(&en, pantallaEntrar: true, t: 6), "una sola vez por apertura")
var tarde = lista(); _ = senal(&tarde, -60, desde: 0, dura: 3)
revisa(!R.tomarEntradaSola(&tarde, pantallaEntrar: true, t: 3 + R.entradaSolaDura + 1), "pasado el minuto, ya no entra sola")
var porFace = R.Estado.inicial(encendida: true); _ = R.paso(&porFace, .faceID, t: 1)
revisa(!R.tomarEntradaSola(&porFace, pantallaEntrar: true, t: 2), "abierta con Face ID: no hay entrada sola")
var alejada = lista(); _ = senal(&alejada, -60, desde: 0, dura: 3); _ = senal(&alejada, -95, desde: 3.5, dura: 5)
revisa(!R.llaveSinFaceID(alejada), "abierta pero con el anillo lejos ahora: la llave del login pide Face ID")
var afuera = lista(); _ = senal(&afuera, -60, desde: 0, dura: 3); _ = R.paso(&afuera, .segundoPlano, t: 4)
revisa(!R.llaveSinFaceID(afuera), "en segundo plano: nunca sin Face ID")

// MARK: - Textos

var tx = R.Estado.inicial(encendida: true)
revisa(R.detalle(tx).contains("Buscando"), "sin anillo conectado: «Buscando tu anillo…»")
_ = R.paso(&tx, .conectado(esElEmparejado: true), t: 0)
revisa(R.detalle(tx).contains("Acerca"), "conectado pero sin señal cerca: «Acerca tu anillo…»")
_ = senal(&tx, -60, desde: 0, dura: 0.5)
revisa(R.detalle(tx).contains("Abriendo"), "cerca: «Abriendo con tu anillo…»")
revisa(R.senal(tx) == "Pegado · -60 dBm", "la señal para Ajustes: «Pegado · -60 dBm»")
revisa(R.senal(R.Estado.inicial(encendida: true)) == "Sin señal", "sin anillo: «Sin señal»")
revisa(R.avisoTitulo == "Dejaste el teléfono", "el aviso se llama «Dejaste el teléfono»")

print(fallos == 0 ? "Todo bien" : "\(fallos) fallos")
exit(fallos == 0 ? 0 : 1)
