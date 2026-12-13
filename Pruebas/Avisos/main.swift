// Pruebas de los avisos que tapan en las pestañas (Alma/AvisosReglas.swift; Juan, 13-dic-2026: «que no frene el progreso»).
// Corren solas, sin iOS, desde la raíz del repo:
//   swiftc Alma/AvisosReglas.swift Pruebas/Avisos/main.swift -o /tmp/avisos && /tmp/avisos
// Las corre el robot en cada PR (testflight.yml, «Probar los avisos que tapan»).
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}
typealias A = AvisosReglas

let reordenar = "Rearrange photos We can arrange your photos so the best ones show first. Rearrange photos Not now"
let tour = "New! Try the photo tour Group your photos by room so guests know what to expect. Skip tour Next"

// Lo que sí salta: el aviso de Airbnb que trabó a las pestañas y los anuncios comunes
do {
    revisa(A.cerrar(boton: "Not now", aviso: reordenar), "«Not now» en el aviso «Rearrange photos» de Airbnb (el que trabó a las pestañas)")
    revisa(!A.cerrar(boton: "Rearrange photos", aviso: reordenar), "nunca acepta lo que ofrece («Rearrange photos» cambiaría el anuncio)")
    revisa(A.cerrar(boton: "Skip tour", aviso: tour), "«Skip tour» en un recorrido de bienvenida")
    revisa(!A.cerrar(boton: "Next", aviso: tour), "«Next» no es saltar")
    revisa(A.cerrar(boton: "Close", aviso: "Get the app for a better experience"), "la «Close» (aria-label) de un anuncio de la app")
    revisa(A.cerrar(boton: "×", aviso: "¡Oferta! 20 % en tu primera estadía"), "la × de un anuncio")
    revisa(A.cerrar(boton: "Ahora no", aviso: "Activa las novedades de la semana"), "«Ahora no» en español")
    revisa(A.cerrar(boton: "Quizás más tarde", aviso: "¿Quieres probar la nueva herramienta?"), "«Quizás más tarde» con acentos")
    revisa(A.cerrar(boton: "  GOT IT! ", aviso: "Tip: drag photos to reorder them"), "«Got it!» con mayúsculas y signos")
}

// Lo que nunca toca: pagos, cuentas, borrar y publicar (es de Juan)
do {
    revisa(!A.cerrar(boton: "Cancel", aviso: "Delete this photo? This can't be undone. Delete Cancel"), "la confirmación de borrar no se toca (ni su «Cancel»)")
    revisa(!A.cerrar(boton: "Close", aviso: "Delete this photo? Close"), "ni su X: el aviso habla de borrar")
    revisa(!A.cerrar(boton: "Not now", aviso: "Add a payment method to get paid. Not now"), "un aviso de pagos es de Juan")
    revisa(!A.cerrar(boton: "Close", aviso: "Log in or sign up to continue"), "un aviso de entrar a la cuenta es de Juan")
    revisa(!A.cerrar(boton: "Close", aviso: "You have unsaved changes. Close"), "cambios sin guardar: es de Juan")
    revisa(!A.cerrar(boton: "Not now", aviso: "Publish your listing now? Not now"), "publicar: es de Juan")
    revisa(!A.cerrar(boton: "OK", aviso: String(repeating: "texto de la página ", count: 200)), "un contenedor largo ya es la página, no el aviso")
    revisa(!A.cerrar(boton: "", aviso: reordenar), "un botón sin nombre no se toca")
    revisa(A.seguro(reordenar) && !A.seguro("Remove photo from listing?"), "Esc solo en un aviso seguro")
}

// Lo que se dice y los topes
do {
    revisa(A.frase(["Not now"]) == "Cerré solo el aviso que tapaba («Not now») y seguí.", "la frase dice qué aviso se cerró")
    revisa(A.frase([]) == "", "sin avisos cerrados no se dice nada")
    revisa(A.reintentosMax == 2 && A.esperaS > 0.3 && A.esperaS < 2, "como mucho 2 avisos por toque, con una espera corta")
    revisa(A.instruccion.contains("sin preguntarle a Juan") && A.instruccion.contains("no aceptes"), "la instrucción dice: ciérralo tú, salta, no aceptes")
    revisa(A.js.contains("window.__almaAvisos") && A.js.contains("Not now".lowercased()), "el JS lleva la misma lista")
}

print(fallos == 0 ? "\nLos avisos que tapan cumplen." : "\n\(fallos) fallo(s).")
exit(fallos == 0 ? 0 : 1)
