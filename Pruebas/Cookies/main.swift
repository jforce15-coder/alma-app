// Pruebas de los avisos de cookies en las pestañas de agente (Alma/CookiesReglas.swift; Juan, 13-dic-2026).
// Corren solas, sin iOS, desde la raíz del repo:
//   swiftc Alma/CookiesReglas.swift Pruebas/Cookies/main.swift -o /tmp/cookies && /tmp/cookies
// Las corre el robot en cada PR (testflight.yml, «Probar los avisos de cookies»).
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
typealias C = CookiesReglas

let airbnb = "Help us improve your experience We use cookies and other technologies to personalize content, measure ads, and provide an optimized experience. Some cookies are required for the site to function, and cannot be turned off. By accepting, you agree to the Airbnb cookie policy. You can update your preferences any time. Accept all Only necessary"

do {
    revisa(C.normal("  Aceptar   TODAS  ") == "aceptar todas" && C.normal("Agree & Close") == "agree close" && C.normal("Términos") == "terminos", "normaliza: minúsculas, sin acentos, sin signos")
    revisa(C.tiene("discard this", "card") == false && C.tiene("credit card here", "credit card"), "palabras enteras (en «discard» no hay «card»)")
}

// Lo que sí toca: el aviso de cookies de Airbnb y los comunes
do {
    revisa(C.tocar(boton: "Accept all", dialogo: airbnb), "el «Accept all» del aviso de cookies de Airbnb (el que trabó al Navegador)")
    revisa(C.tocar(boton: "Aceptar todas", dialogo: "Usamos cookies propias y de terceros para mejorar tu experiencia."), "«Aceptar todas» en un aviso de cookies en español")
    revisa(C.tocar(boton: "Got it!", dialogo: "This website uses cookies to ensure you get the best experience."), "«Got it!»")
    revisa(C.tocar(boton: "OK", dialogo: "Este sitio usa cookies."), "«OK»")
    revisa(C.tocar(boton: "×", dialogo: "We value your privacy. We use cookies to enhance your browsing experience."), "la ×  de un aviso de cookies")
    revisa(C.tocar(boton: "Entendido", dialogo: "Al continuar aceptas el uso de cookies y el consentimiento GDPR."), "«Entendido»")
}

// Lo que nunca toca: pagos, cuentas, términos y permisos (es de Juan)
do {
    revisa(!C.tocar(boton: "Accept all", dialogo: "Help us improve. Accept to continue to payment with your credit card. Cookies."), "un diálogo que habla de pagos, aunque diga cookies")
    revisa(!C.tocar(boton: "I agree", dialogo: "By creating an account you agree to the Terms of Service and the cookie policy."), "aceptar los términos de una cuenta, nunca")
    revisa(!C.tocar(boton: "Pagar", dialogo: "Usamos cookies."), "un botón de pagar, nunca")
    revisa(!C.tocar(boton: "Allow", dialogo: "This site wants to send you notifications. Cookies."), "un permiso (notificaciones), nunca")
    revisa(!C.tocar(boton: "Log in", dialogo: "Cookies help us. Log in or sign up."), "iniciar sesión, nunca (es de Juan)")
    revisa(!C.tocar(boton: "Accept all", dialogo: "Accept the invitation to co-host this listing."), "sin cookies ni consentimiento en el diálogo, no toca")
    revisa(!C.tocar(boton: "Delete", dialogo: "Cookies"), "borrar, nunca")
    revisa(!C.tocar(boton: "Aceptar la reserva y continuar con el pago", dialogo: "Cookies"), "un botón largo no es un aviso")
    revisa(!C.tocar(boton: "Accept all", dialogo: String(repeating: "cookies ", count: 500)), "un contenedor enorme ya es la página")
}

// El JS de la pestaña lleva las mismas listas
do {
    let j = C.js
    revisa(j.contains("\"accept all\"") && j.contains("\"tarjeta\"") && j.contains("\"cookie\""), "el JS lleva las listas de las reglas")
    revisa(!j.contains("\\(") , "el JS quedó sin interpolaciones rotas")
    revisa(j.contains("function tocar(boton, dialogo)") && j.contains("el.click()"), "el JS tiene la misma prueba antes de tocar")
}

print(fallos == 0 ? "OK: avisos de cookies" : "FALLARON \(fallos)")
exit(fallos == 0 ? 0 : 1)
