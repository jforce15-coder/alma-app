// Pruebas de «Tu tarjeta en este iPhone» (Alma/TarjetaTelefonoReglas.swift; Hub Decisión 071, enmienda del 22-dic-2026): qué
// se lee con la cámara (y qué no), qué sirve al escribirla, qué se enseña y qué dice Face ID. Solo números de prueba.
//   swiftc Alma/TarjetaTelefonoReglas.swift Alma/TarjetaReglas.swift Alma/SesionesReglas.swift Pruebas/TarjetaTelefono/main.swift -o /tmp/tt && /tmp/tt
// Las corre el robot en cada PR (testflight.yml, «Probar tu tarjeta en este iPhone»).
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
typealias R = TarjetaTelefonoReglas
let hoy = DateComponents(calendar: Calendar(identifier: .gregorian), year: 2026, month: 12, day: 22).date!
let visa = "4242424242424242", amex = "378282246310005", master = "5555555555554444"

// La cámara
do {
    revisa(R.leer(["BANCO DE PRUEBA", "4242 4242 4242 4242", "VALID THRU 07/29", "PERSONA DE PRUEBA"], ahora: hoy) == R.Lectura(numero: visa, vence: "07/29"), "número y vencimiento de una tarjeta")
    revisa(R.leer(["4242 4242 4242 4242 07/29"], ahora: hoy) == R.Lectura(numero: visa, vence: "07/29"), "todo en un renglón")
    revisa(R.leer(["4242\n4242\n4242\n4242", "07/29"], ahora: hoy).numero == visa && R.leer(["4242 4242", "4242 4242"], ahora: hoy).numero == visa, "vertical: el número en varios renglones")
    revisa(R.leer(["3782 822463 10005"], ahora: hoy).numero == amex, "American Express (4 · 6 · 5)")
    revisa(R.leer(["VALID FROM 01/24 THRU 07/29"], ahora: hoy).vence == "07/29" && R.leer(["01/27", "07/2029"], ahora: hoy).vence == "07/29", "con dos fechas, la más lejana")
    for l in ["4242 4242 4242 4243", "Tel. 1800 4242 4242", "0000 0000 0000 0000", "4242 4242 4242", "Cuenta 42424242424242424242"] {
        revisa(R.leer([l], ahora: hoy).numero == nil, "no es una tarjeta: " + l)
    }
    for l in ["11/26", "13/29", "22/12/2028", "07/99", "123"] { revisa(R.leer([l], ahora: hoy).vence == nil, "no es un vencimiento que sirva: " + l) }
    let a = R.Lectura(numero: visa, vence: nil).con(R.Lectura(numero: master, vence: "07/29"))
    revisa(a == R.Lectura(numero: visa, vence: "07/29") && a.completa, "otra mirada completa lo que falta sin cambiar lo que ya se vio")
}

// Escribirla
do {
    revisa(R.agrupar("4242424242424242") == "4242 4242 4242 4242" && R.agrupar("42424") == "4242 4" && R.agrupar("4242") == "4242", "el número en grupos de 4")
    revisa(R.agrupar(amex) == "3782 822463 10005", "American Express en 4 · 6 · 5")
    revisa(R.conBarra("07") == "07" && R.conBarra("072") == "07/2" && R.conBarra("0729") == "07/29" && R.conBarra("7/29") == "07/29" && R.conBarra("07/2029") == "07/29" && R.conBarra("7/") == "7/" && R.conBarra("7/2") == "7/2", "el vencimiento mientras se escribe")
    let t = R.armar(numero: "4242 4242 4242 4242", vence: "07/29", codigo: "123", ahora: hoy)
    revisa(t.tarjeta == TarjetaReglas.Tarjeta(numero: visa, mes: 7, anio: 2029, cvc: "123") && t.no == nil, "bien escrita: lista para guardar")
    revisa(R.armar(numero: "4242 4242 4242 4241", vence: "07/29", codigo: "123", ahora: hoy).no?.contains("número") == true, "número mal: lo dice")
    revisa(R.armar(numero: visa, vence: "", codigo: "123", ahora: hoy).no?.contains("vencimiento") == true && R.armar(numero: visa, vence: "11/26", codigo: "123", ahora: hoy).no?.contains("venció") == true, "sin vencimiento o vencida: lo dice")
    revisa(R.armar(numero: visa, vence: "12/26", codigo: "123", ahora: hoy).tarjeta != nil, "la que vence este mes todavía sirve")
    revisa(R.armar(numero: visa, vence: "07/29", codigo: "1234", ahora: hoy).no?.contains("3 cifras") == true && R.armar(numero: amex, vence: "07/29", codigo: "123", ahora: hoy).no?.contains("4 cifras") == true && R.armar(numero: amex, vence: "07/29", codigo: "1234", ahora: hoy).tarjeta != nil, "el código: 3 cifras, 4 en American Express")
}

// Lo que se enseña y lo que dice Face ID
do {
    let r = R.resumen(TarjetaReglas.Tarjeta(numero: visa, mes: 7, anio: 2029, cvc: "987"))
    revisa(r.nombre == "Visa •••• 4242" && r.vence == "07/29" && R.marca(master) == "Mastercard" && R.marca("9999") == nil, "marca, últimos 4 y vencimiento")
    let p = R.paraPagina(r, ahora: hoy), texto = String(describing: p)
    revisa(Set(p.keys) == ["tipo", "hay", "ultimos4", "nombre", "vence", "vencida"] && !texto.contains(visa) && !texto.contains("987") && (p["vencida"] as? Bool) == false, "a la página, nunca el número ni el código")
    revisa((R.paraPagina(nil)["hay"] as? Bool) == false && R.paraPagina(nil).count == 2, "sin tarjeta: solo que no hay")
    revisa(R.motivo(TarjetaReglas.Permiso(sitio: "campero.com", usd: 14, hasta: hoy)) == "Pagar US$ 14.00 en campero.com", "Face ID dice cuánto y dónde")
    revisa(R.topeFaceID + SesionesReglas.topeJS * 3 <= SesionesReglas.topePaso("tarjeta"), "Face ID y las tres respuestas de la página caben en el paso")
}

// El paso de un campo al otro y los montos
do {
    revisa(R.numeroLleno("4242 4242 4242 4242") && !R.numeroLleno("4242 4242 4242 424") && R.numeroLleno("3782 822463 10005") && !R.numeroLleno("3782 822463 1000"), "el número completo pasa solo al vencimiento")
    revisa(R.venceAlEscribir("7") == "07" && R.venceAlEscribir("1") == "1" && R.venceAlEscribir("0") == "0" && R.venceAlEscribir("072") == "07/2", "el vencimiento con el teclado de números")
    revisa(R.noFrente(numero: visa, vence: "07/29", ahora: hoy) == nil && R.noFrente(numero: visa, vence: "11/26", ahora: hoy) != nil && R.noFrente(numero: "4242", vence: "07/29", ahora: hoy) != nil, "lo de adelante se revisa antes de darle la vuelta")
    typealias M = R.Montos
    revisa(R.mover(M(dia: 0, mes: 0), .dia, mas: true) == M(dia: 10, mes: 50) && R.mover(M(dia: 50, mes: 50), .dia, mas: true) == M(dia: 60, mes: 100), "al subir el día, el mes lo acompaña")
    revisa(R.mover(M(dia: 60, mes: 100), .mes, mas: false) == M(dia: 50, mes: 50) && R.mover(M(dia: 0, mes: 0), .mes, mas: false) == M(dia: 0, mes: 0), "el día nunca pasa del mes ni baja de nada")
    revisa(R.mover(M(dia: 25, mes: 200), .dia, mas: true).dia == 30 && R.mover(M(dia: 25, mes: 200), .dia, mas: false).dia == 20 && R.mover(M(dia: 0, mes: 5000), .mes, mas: true).mes == 5000, "desde un monto que no es redondo y hasta el tope")
    revisa(R.dolares(0) == "Nada" && R.dolares(50) == "US$50" && R.dolares(1000) == "US$1,000" && R.dolares(12.5) == "US$12.50", "cómo se escribe un monto")
    revisa(R.regla(M(dia: 0, mes: 0)).contains("todavía no paga") && R.regla(M(dia: 0, mes: 200)).hasPrefix("Alma te pregunta antes de cada compra.") && R.regla(M(dia: 60, mes: 200)).hasPrefix("Hasta US$60 al día") && R.regla(M(dia: 60, mes: 200), cara: false).hasSuffix("tu huella."), "la frase dice cuándo paga y cuándo pregunta")
    revisa(R.montos(["dia": 60, "mes": 200.5]) == M(dia: 60, mes: 200.5) && R.montos(["dia": 60]) == nil && R.montos(nil) == nil, "los montos solo salen del Hub: sin ellos, ninguno inventado")
}

print(fallos == 0 ? "Tu tarjeta en este iPhone: todo bien" : "Tu tarjeta en este iPhone: \(fallos) fallos")
exit(fallos == 0 ? 0 : 1)
