import Foundation

/// Modo de bajo consumo → vidrio claro simple (Hub, Decisión 033 «Vidrio del momento»; Juan, 11-dic-2026).
/// Con el iPhone o el iPad en Modo de bajo consumo, la app le pone a las páginas de Spacio AM html data-ahorro="1"
/// y sa-nav.js (vidrioMomento) cambia el menú al vidrio básico; al salir del modo se quita y vuelve el de día o de noche.
/// Lógica pura: la prueba es Pruebas/Ahorro/main.swift («Probar el vidrio con ahorro de energía» en testflight.yml).
enum AhorroReglas {
    /// El atributo que lee el Hub (js/sa-nav.js, vidrioMomento: html[data-ahorro="1"]).
    static let atributo = "data-ahorro"

    /// Solo las páginas de Spacio AM: a las de afuera no se les marca nada.
    static func paraSpacio(_ host: String?) -> Bool {
        guard let h = host?.lowercased(), !h.isEmpty else { return false }
        return h == "spacioam.com" || h.hasSuffix(".spacioam.com")
    }

    /// El JavaScript que pone (activo) o quita (inactivo) la marca en <html>.
    static func js(activo: Bool) -> String {
        let cambio = activo ? "e.setAttribute('\(atributo)','1')" : "e.removeAttribute('\(atributo)')"
        return "(function(){var e=document.documentElement;if(e){try{\(cambio)}catch(x){}}})();"
    }

    /// Lo que se corre en una página según su dirección y el modo del aparato; nil si la página no es de Spacio AM.
    static func jsPara(host: String?, activo: Bool) -> String? {
        paraSpacio(host) ? js(activo: activo) : nil
    }
}
