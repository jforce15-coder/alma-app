import SwiftUI
import UIKit

/// La pantalla de Pedazos: una sola, igual en iPhone, iPad y computadora (en grande solo cambia el ancho, nunca el orden).
/// Arriba el equipo, luego qué medir, el botón, lo que va midiendo y el resultado. Colores y letras del tema de Alma
/// (Tema, TemaReglas) y la roca oficial (RocaAlma), que se mueve solo mientras mide.
struct PedazosVista: View {
    typealias R = PedazosReglas
    @EnvironmentObject private var e: PedazosEstado
    @Environment(\.colorScheme) private var esquema
    @State private var copiado = false

    private var oscuro: Bool { esquema == .dark }
    private var fondoHex: UInt32 { oscuro ? TemaReglas.avisoOscuro : TemaReglas.fondo }
    private var tarjetaHex: UInt32 { oscuro ? 0x2A2826 : TemaReglas.alabastro }
    private var tinta: Tema.Tintas { Tema.tintas(sobre: tarjetaHex) }
    private var tintaFondo: Tema.Tintas { Tema.tintas(sobre: fondoHex) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                encabezado
                equipo
                if !e.midiendo { eleccion }
                boton
                if e.midiendo { avance }
                if e.etapa == .terminada { resultado }
                Text("Nada sale de este equipo. El modelo de prueba son números inventados y se borra al terminar.")
                    .font(Tema.letra(TemaReglas.nota))
                    .foregroundStyle(tintaFondo.suave)
            }
            .padding(20)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
        }
        .background(Tema.color(fondoHex).ignoresSafeArea())
    }

    // MARK: - Partes

    private var encabezado: some View {
        HStack(spacing: 14) {
            RocaAlma(diametro: 52, fija: !e.midiendo)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(R.nombre).font(Tema.letra(TemaReglas.titulo)).foregroundStyle(tintaFondo.principal)
                Text("Modelo grande por pedazos").font(Tema.letra(TemaReglas.cuerpo)).foregroundStyle(tintaFondo.suave)
            }
        }
        .padding(.top, 8)
    }

    private var equipo: some View {
        tarjeta("Este equipo") {
            fila("Memoria", R.tamanoTexto(e.memoriaFisica))
            fila("Libre para la app", R.tamanoTexto(e.memoriaLibre))
            fila("Disco libre", R.tamanoTexto(e.discoLibre))
            fila("Calor", e.calor.nombre, alerta: e.calor >= .caliente)
        }
    }

    private var eleccion: some View {
        tarjeta("Qué medir") {
            if e.opciones.isEmpty {
                Text("No hay lugar en el disco: hace falta dejar \(R.tamanoTexto(R.margenDisco + R.gb)) libres. Borra algo y vuelve a abrir la app.")
                    .font(Tema.letra(TemaReglas.cuerpo)).foregroundStyle(tinta.principal)
            } else {
                Text("Tamaño del modelo").font(Tema.letra(TemaReglas.etiqueta)).foregroundStyle(tinta.suave)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 104), spacing: 8)], spacing: 8) {
                    ForEach(e.opciones, id: \.gb) { o in
                        let si = o.gb == e.elegida
                        Button { e.elegir(o.gb) } label: {
                            VStack(spacing: 2) {
                                Text("\(o.gb) GB").font(Tema.letra(TemaReglas.subtitulo))
                                Text(o.cabe ? "cabe entero" : "por pedazos").font(Tema.letra(TemaReglas.nota))
                            }
                            .frame(maxWidth: .infinity, minHeight: 56)
                            .foregroundStyle(si ? Tema.color(TemaReglas.tintaSobre(TemaReglas.tinta)) : tinta.principal)
                            .background(RoundedRectangle(cornerRadius: 14).fill(si ? Tema.color(TemaReglas.tinta) : Tema.color(fondoHex)))
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("\(o.gb) gigas, \(o.cabe ? "cabe entero" : "por pedazos")")
                        .accessibilityAddTraits(si ? .isSelected : [])
                    }
                }
                if let p = e.plan {
                    Text(R.planTexto(p) + ".").font(Tema.letra(TemaReglas.nota)).foregroundStyle(tinta.suave)
                }
                Text("Duración").font(Tema.letra(TemaReglas.etiqueta)).foregroundStyle(tinta.suave).padding(.top, 4)
                Picker("Duración", selection: $e.minutos) {
                    ForEach(R.duraciones, id: \.self) { Text("\($0) min").tag($0) }
                }
                .pickerStyle(.segmented)
                .frame(minHeight: 44)
            }
        }
    }

    private var boton: some View {
        Button {
            if e.midiendo { e.parar() } else { copiado = false; e.medir() }
        } label: {
            Text(e.midiendo ? "Parar" : (e.etapa == .terminada ? "Medir otra vez" : "Medir"))
                .font(Tema.letra(TemaReglas.subtitulo, .seminegrita))
                .frame(maxWidth: .infinity, minHeight: 52)
                .foregroundStyle(Tema.color(TemaReglas.tintaSobre(e.midiendo ? TemaReglas.tinta : TemaReglas.coralLetra)))
                .background(RoundedRectangle(cornerRadius: 16).fill(Tema.color(e.midiendo ? TemaReglas.tinta : TemaReglas.coralLetra)))
        }
        .buttonStyle(.plain)
        .disabled(!e.midiendo && e.plan == nil)
        .opacity(!e.midiendo && e.plan == nil ? 0.4 : 1)
    }

    private var avance: some View {
        tarjeta(titulo(e.etapa)) {
            switch e.etapa {
            case .preparando(let f), .cargando(let f):
                ProgressView(value: f).tint(Tema.color(TemaReglas.coral))
                Text("\(R.numero(f * 100, 0)) %").font(Tema.letra(TemaReglas.nota)).foregroundStyle(tinta.suave)
            default:
                if let m = e.ultima {
                    Text("\(R.numero(m.palabrasPorSegundo)) palabras por segundo")
                        .font(Tema.letra(TemaReglas.titulo)).foregroundStyle(tinta.principal)
                    fila("Lectura del disco", "\(R.numero(m.lecturaMBs, 0)) MB/s")
                    fila("Memoria usada", R.tamanoTexto(m.memoria))
                    if let b = m.bateria { fila("Batería", "\(R.numero(b * 100, 0)) %") }
                } else {
                    Text("Empezando…").font(Tema.letra(TemaReglas.cuerpo)).foregroundStyle(tinta.suave)
                }
                if let f = e.falta { fila("Falta", R.tiempoTexto(f)) }
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func titulo(_ etapa: PedazosEstado.Etapa) -> String {
        switch etapa {
        case .preparando: return "Preparando el modelo"
        case .cargando: return "Subiendo a la memoria"
        default: return "Midiendo"
        }
    }

    @ViewBuilder private var resultado: some View {
        tarjeta("Resultado") {
            if let v = e.veredicto {
                Text(v.frase).font(Tema.letra(TemaReglas.subtitulo)).foregroundStyle(tinta.principal)
            }
            if let i = e.informe {
                Text(i).font(Tema.letra(TemaReglas.nota)).foregroundStyle(tinta.principal).textSelection(.enabled)
                HStack(spacing: 10) {
                    Button {
                        UIPasteboard.general.string = i
                        copiado = true
                    } label: {
                        Label(copiado ? "Copiado" : "Copiar", systemImage: copiado ? "checkmark" : "doc.on.doc")
                            .frame(maxWidth: .infinity, minHeight: 44)
                    }
                    ShareLink(item: i) {
                        Label("Compartir", systemImage: "square.and.arrow.up").frame(maxWidth: .infinity, minHeight: 44)
                    }
                }
                .font(Tema.letra(TemaReglas.cuerpo, .medio))
                .buttonStyle(.bordered)
                .tint(Tema.color(TemaReglas.tintaSobre(tarjetaHex)))
            } else if let f = e.fin {
                Text(f.frase + (f == .completa ? "" : " No alcanzó a medir: prueba otra vez."))
                    .font(Tema.letra(TemaReglas.cuerpo)).foregroundStyle(tinta.principal)
            }
        }
    }

    // MARK: - Piezas

    private func tarjeta<C: View>(_ titulo: String, @ViewBuilder _ contenido: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(titulo).font(Tema.letra(TemaReglas.etiqueta)).textCase(.uppercase).foregroundStyle(tinta.suave)
            contenido()
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 20).fill(Tema.color(tarjetaHex)))
        .overlay(RoundedRectangle(cornerRadius: 20).stroke(Tema.color(TemaReglas.bordeAviso(oscuro: oscuro)), lineWidth: 1))
    }

    private func fila(_ que: String, _ valor: String, alerta: Bool = false) -> some View {
        HStack {
            Text(que).foregroundStyle(tinta.suave)
            Spacer()
            Text(valor).monospacedDigit().foregroundStyle(alerta ? tinta.acento : tinta.principal)
        }
        .font(Tema.letra(TemaReglas.cuerpo))
        .accessibilityElement(children: .combine)
    }
}
