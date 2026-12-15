import AppIntents
import SwiftUI
import WidgetKit

/// Los controles de Alma en el Centro de control (iOS 18 o más nuevo; Juan, 15-dic-2026). Qué controles hay, su nombre, su
/// símbolo y qué abre cada uno está en un solo lugar: ControlesReglas.swift. Aquí solo se arma cada botón: al tocarlo corre
/// ControlAlmaIntent, que abre la app y hace lo del control (ControlesAbre.swift).
/// Lo que la plataforma no deja (Apple): el control muestra un símbolo, su nombre y nada más que se mueva; la persona elige
/// el tamaño (chico, mediano o grande) y dónde va; la app no se mete en el módulo de la música de Apple.
/// Dos paquetes de cinco: así el armador de WidgetKit nunca pasa de diez piezas por bloque (IslaAlmaPaquete los suma).
@available(iOS 18.0, *)
struct ControlesAlmaUno: WidgetBundle {
    var body: some Widget {
        ControlAlma()
        ControlMoment()
        ControlJam()
        ControlNavegador()
        ControlMensajes()
    }
}

@available(iOS 18.0, *)
struct ControlesAlmaDos: WidgetBundle {
    var body: some Widget {
        ControlCalle()
        ControlTraducir()
        ControlSala()
        ControlOrdenar()
        ControlNota()
    }
}

/// Un control de Alma: un botón con su símbolo y su nombre (ControlesReglas.ficha).
@available(iOS 18.0, *)
enum BotonAlma {
    static func configuracion(_ c: ControlesReglas.Control) -> some ControlWidgetConfiguration {
        let f = ControlesReglas.ficha(c)
        return StaticControlConfiguration(kind: ControlesReglas.kind(c)) {
            ControlWidgetButton(action: ControlAlmaIntent(c)) {
                // El propio (los ojos Λ) sale del catálogo de esta extensión; los demás son de Apple.
                Label { Text(f.titulo) } icon: { f.propio ? Image(f.simbolo) : Image(systemName: f.simbolo) }
            }
        }
        .displayName(LocalizedStringResource(stringLiteral: f.titulo))
        .description(LocalizedStringResource(stringLiteral: f.descripcion))
    }
}

@available(iOS 18.0, *)
struct ControlAlma: ControlWidget {
    var body: some ControlWidgetConfiguration { BotonAlma.configuracion(.alma) }
}

@available(iOS 18.0, *)
struct ControlMoment: ControlWidget {
    var body: some ControlWidgetConfiguration { BotonAlma.configuracion(.moment) }
}

@available(iOS 18.0, *)
struct ControlJam: ControlWidget {
    var body: some ControlWidgetConfiguration { BotonAlma.configuracion(.jam) }
}

@available(iOS 18.0, *)
struct ControlNavegador: ControlWidget {
    var body: some ControlWidgetConfiguration { BotonAlma.configuracion(.navegador) }
}

@available(iOS 18.0, *)
struct ControlMensajes: ControlWidget {
    var body: some ControlWidgetConfiguration { BotonAlma.configuracion(.mensajes) }
}

@available(iOS 18.0, *)
struct ControlCalle: ControlWidget {
    var body: some ControlWidgetConfiguration { BotonAlma.configuracion(.calle) }
}

@available(iOS 18.0, *)
struct ControlTraducir: ControlWidget {
    var body: some ControlWidgetConfiguration { BotonAlma.configuracion(.traducir) }
}

@available(iOS 18.0, *)
struct ControlSala: ControlWidget {
    var body: some ControlWidgetConfiguration { BotonAlma.configuracion(.sala) }
}

@available(iOS 18.0, *)
struct ControlOrdenar: ControlWidget {
    var body: some ControlWidgetConfiguration { BotonAlma.configuracion(.ordenar) }
}

@available(iOS 18.0, *)
struct ControlNota: ControlWidget {
    var body: some ControlWidgetConfiguration { BotonAlma.configuracion(.nota) }
}
