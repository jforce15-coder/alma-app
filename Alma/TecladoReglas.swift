import Foundation

/// Modo tableta o Modo escritorio (Juan, 11-dic-2026: «Se deberían deshabilitar únicamente cuando haya conectado un teclado.
/// Sin teclado: modo tablet, todo touch… Con teclado: modo desktop; sí hay touch, pero la función principal es teclado y
/// trackpad o ratón»). La app solo cuenta el hecho: si hay un teclado físico conectado (Teclado.swift, GameController).
/// El modo lo decide la página con una sola función (modoDe, js/alma-escritorio.js del Hub; Decisión 030 del Hub): aquí
/// no se repite esa cuenta. Nunca el ancho de la pantalla.
/// Lógica pura, sin iOS: se prueba sola en Pruebas/Teclado (testflight.yml, «Probar el teclado del iPad»).
enum TecladoReglas {
    /// Lo que pasó con los teclados del aparato.
    enum Evento { case alAbrir, conecto, desconecto }

    /// ¿Hay un teclado físico? Al conectar, sí. Al abrir o al desconectar uno, lo dice GameController (si queda otro
    /// teclado, GCKeyboard.coalesced sigue ahí: desconectar uno de dos no apaga el Modo escritorio).
    static func conectado(_ e: Evento, hayTeclado: Bool) -> Bool {
        switch e {
        case .conecto: return true
        case .alAbrir, .desconecto: return hayTeclado
        }
    }

    /// Solo se le avisa a la página cuando cambia (conectar y desconectar a veces llegan dos veces seguidas).
    static func avisar(antes: Bool, ahora: Bool) -> Bool { antes != ahora }

    /// La función de la página que recibe el hecho (Puente.responder: solo a páginas de hub.spacioam.com).
    static let funcion = "AlmaEscritorio.teclado"

    /// Lo que la página pide para saberlo al cargar ({ accion: "teclado" }, js/alma-escritorio.js).
    static let accion = "teclado"
}
