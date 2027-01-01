import Charts
import SwiftUI
import UIKit

/// Más datos de Health: la página de Health de antes, completa (Juan, 29-dic-2026: «Lo que tenemos actualmente va a
/// permanecer, pero como opciones secundarias»). Se llega desde la portada 3D (SaludVista) con «Ver más datos» y se vuelve a
/// ella con la flecha de arriba. El cuerpo contado como la Colección 2026 de Alma: siete capítulos a pantalla completa (foto
/// editorial, titular en Cormorant con la segunda línea en itálica, la vuelta a Health a la izquierda y el capítulo a la
/// derecha) con tarjetas de vidrio que muestran Apple Salud y el anillo. Usa los mismos datos que la portada (un solo SaludModelo).
struct SaludMasDatos: View {
    @ObservedObject var m: SaludModelo
    @Environment(\.dismiss) private var cerrar
    @State private var capitulo = "Tu cuerpo hoy"
    @State private var oscuro = false
    @State private var detalle: Medida?
    @State private var conexion = false
    @State private var ajustes = false
    @State private var respira = false
    @State private var coach = false

    var body: some View {
        GeometryReader { g in
            let ancho = g.size.width, arriba = g.safeAreaInsets.top
            ZStack(alignment: .top) {
                ScrollView(.vertical) {
                    LazyVStack(spacing: 0) {
                        portada(ancho, arriba)
                        descanso(ancho, arriba)
                        pulso(ancho, arriba)
                        movimiento(ancho, arriba)
                        deporte(ancho, arriba)
                        respirar(ancho, arriba)
                        elAnillo(ancho, arriba)
                    }
                }
                .scrollIndicators(.hidden)
                .coordinateSpace(name: "salud")
                .onPreferenceChange(PosCapitulo.self) { pos in
                    // el capítulo que cruza el 42 % de la pantalla da nombre a la firma de arriba
                    let actual = pos.filter { $0.value <= g.size.height * 0.42 }.max { $0.value < $1.value }?.key ?? "Tu cuerpo hoy"
                    if actual != capitulo { withAnimation(.easeInOut(duration: 0.35)) { capitulo = actual; oscuro = actual == "Descanso" } }
                }
                .modifier(SaludTapa())
                firma(arriba)   // fuera de la tapa: siempre se puede volver
            }
            .ignoresSafeArea()
        }
        .background(Color(hex: 0xE8DCCD))
        .statusBarHidden(false)
        .preferredColorScheme(.light)
        .onAppear { m.cargar() }
        .sheet(item: $detalle) { k in DetalleVista(m: m, medida: k, conectar: { detalle = nil; DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { abrirConexion() } }) }
        .sheet(isPresented: $ajustes) { AjustesAnillo(m: m) }
        .fullScreenCover(isPresented: $conexion) { ConexionVista(m: m) }
        .fullScreenCover(isPresented: $respira) { RespiraVista() }
        .fullScreenCover(isPresented: $coach) { CoachVista() }
    }

    private func abrirConexion() { m.reiniciarConexion(); Portal.shared.pasar(tono: .claro) { conexion = true } }

    // MARK: - La firma del deck

    private func firma(_ arriba: CGFloat) -> some View {
        HStack {
            // La flecha vuelve a la portada de Health (el 3D), que es clara.
            Button { Portal.shared.pasar(tono: .claro) { cerrar() } } label: {
                HStack(spacing: 8) { Image(systemName: "chevron.left").font(.system(size: 11, weight: .semibold)); Text("HEALTH").tracking(3.5) }
            }
            .accessibilityLabel("Volver a Health")
            Spacer()
            Text(capitulo.uppercased()).tracking(3.5).id(capitulo).transition(.opacity)
        }
        .font(Tipo.sans(11, .medium))
        .foregroundStyle(oscuro ? Color(hex: 0xF5EFE8) : Tinta.tinta)
        .padding(.horizontal, 24)
        .padding(.top, max(arriba, 16) + 4)
        .frame(maxWidth: .infinity)
    }

    // MARK: - Capítulos

    private func portada(_ w: CGFloat, _ a: CGFloat) -> some View {
        let s = m.sueno, e = m.ultimo("hrv")
        let l1 = s.map { $0.minutos >= 420 ? "Dormiste bien." : $0.minutos >= 360 ? "Dormiste lo justo." : "Dormiste poco." } ?? (m.pasos != nil || e != nil ? "Buenos días." : "Tu cuerpo, hoy.")
        let l2 = s == nil && e == nil && m.pasos == nil ? "Alma lo escucha." : ((e ?? 60) >= 45 ? "Hoy vas en calma." : "Hoy, con pausas.")
        return Capitulo(nombre: "Tu cuerpo hoy", foto: "cap-cuerpo", pie: Color(hex: 0x9A7757), ancho: w, arriba: a) {
            Titulo(l1, l2).aparece(0)
            Text(m.permiso == true ? "Alma revisó tu noche y tu pulso." : "Conecta tu anillo o Apple Salud para ver tu día.").font(Tipo.sans(15)).padding(.top, 14).aparece(1)
        } tarjetas: {
            Rejilla(columnas: 3) {
                TarjetaCifra("Sueño", s.map { Formato.hm($0.minutos) } ?? "—").boton { detalle = .sueno }.aparece(2)
                TarjetaCifra("Pulso", Formato.n(m.ultimo("ritmo")), "lpm", punto: true).boton { detalle = .ritmo }.aparece(3)
                TarjetaCifra("Oxígeno", Formato.n(m.ultimo("oxigeno")), "%").boton { detalle = .oxigeno }.aparece(4)
                TarjetaCifra("HRV", Formato.n(m.ultimo("hrv")), "ms").boton { detalle = .hrv }.aparece(5)
                TarjetaCifra("Temp.", Formato.n(m.ultimo("temp"), 1), "°").boton { detalle = .temperatura }.aparece(6)
                TarjetaCifra("Pasos", Formato.miles(m.pasos)).boton { detalle = .pasos }.aparece(7)
            }
            // Tu avatar ya no va aquí: es la portada de Health (SaludVista), a pantalla completa. El cuerpo se ve en un solo lugar.
        }
    }

    private func descanso(_ w: CGFloat, _ a: CGFloat) -> some View {
        let s = m.sueno
        let noches = m.dias.compactMap { $0.valores["sueno"] }
        return Capitulo(nombre: "Descanso", foto: "cap-noche", pie: Color(hex: 0x4E525C), ancho: w, arriba: a, oscuro: true) {
            Titulo("Descansa.", s == nil ? "Alma cuida la noche." : "Alma cuidó tu noche.").aparece(0)
        } tarjetas: {
            Vidrio(oscuro: true) {
                Etiqueta("Tu noche", color: Color(hex: 0xF2B39E))
                Text(s.map { Formato.hm($0.minutos) } ?? "—").font(Tipo.serif(58, .medium)).padding(.top, 2)
                if let s { Hipnograma(fases: s.fases).frame(height: 70).padding(.top, 12) }
                Text(s == nil ? "Duerme con tu anillo y aquí verás tu noche." : "Profundo \(Formato.hm(m.suma("p"))) · REM \(Formato.hm(m.suma("r")))")
                    .font(Tipo.sans(12)).opacity(0.75).padding(.top, 10)
                if noches.count >= 3 {
                    Text("Promedio de \(noches.count) noches: \(Formato.hm(noches.reduce(0, +) / Double(noches.count)))").font(Tipo.sans(12)).opacity(0.75)
                }
            }.boton { detalle = .sueno }.aparece(1)
            Rejilla(columnas: 2) {
                TarjetaCifra("Te dormiste", s?.inicio ?? "—", oscuro: true).aparece(2)
                TarjetaCifra("Despertaste", s?.fin ?? "—", oscuro: true).aparece(3)
            }
        }
    }

    private func pulso(_ w: CGFloat, _ a: CGFloat) -> some View {
        let r = m.estadisticas("ritmo")
        return Capitulo(nombre: "Pulso", foto: "cap-pulso", pie: Color(hex: 0xAC9D8A), ancho: w, arriba: a) {
            Titulo("Tu pulso,", (m.ultimo("ritmo") ?? 60) < 80 ? "en calma." : "despierto.").aparece(0)
            Text("El anillo lo mide solo. Si quieres, mídelo ahora.").font(Tipo.sans(15)).padding(.top, 14).aparece(1)
        } tarjetas: {
            Vidrio {
                Etiqueta("Ritmo cardíaco", punto: true)
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(Formato.n(m.ultimo("ritmo"))).font(Tipo.serif(58, .medium)).contentTransition(.numericText())
                    Text("lpm").font(Tipo.sans(14)).foregroundStyle(Tinta.suave)
                    Image(systemName: "heart.fill").font(.system(size: 13)).foregroundStyle(Tinta.peach)
                        .symbolEffect(.pulse, isActive: m.midiendo == "ritmo")
                }
                LineaDia(puntos: m.serie("ritmo"), color: Tinta.peach).frame(height: 58).padding(.top, 8)
                Text(r.map { "\(Int($0.min))–\(Int($0.max)) lpm hoy · en reposo \(Int($0.min))" } ?? "Toca para ver tu día").font(Tipo.sans(12)).foregroundStyle(Tinta.suave)
            }.boton { detalle = .ritmo }.aparece(2)
            Rejilla(columnas: 2) {
                TarjetaCifra("Variabilidad", Formato.n(m.ultimo("hrv")), "ms", pie: Formato.hrv(m.ultimo("hrv"))).boton { detalle = .hrv }.aparece(3)
                TarjetaCifra("Oxígeno", Formato.n(m.ultimo("oxigeno")), "%", pie: "En sangre").boton { detalle = .oxigeno }.aparece(4)
            }
        }
    }

    private func movimiento(_ w: CGFloat, _ a: CGFloat) -> some View {
        let meta = m.pasos.map { min(100, $0 / 100) }
        return Capitulo(nombre: "Movimiento", foto: "cap-movimiento", pie: Color(hex: 0xCDB9A8), ancho: w, arriba: a) {
            Titulo("Muévete.", "Alma lleva\nla cuenta.").aparece(0)
        } tarjetas: {
            Pildora("Flexibilidad guiada") { Portal.shared.pasar(tono: .claro) { coach = true } }.aparece(1)
            Vidrio {
                Etiqueta("Pasos")
                Text(Formato.miles(m.pasos)).font(Tipo.serif(58, .medium)).contentTransition(.numericText())
                GeometryReader { g in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Tinta.tinta.opacity(0.12))
                        Capsule().fill(Tinta.peach).frame(width: g.size.width * CGFloat((meta ?? 0) / 100))
                    }
                }.frame(height: 3).padding(.top, 8)
                Text(meta.map { $0 >= 100 ? "Meta cumplida" : "Te faltan \(Formato.miles(10000 - (m.pasos ?? 0))) para tu meta" } ?? "Meta 10 000")
                    .font(Tipo.sans(12)).foregroundStyle(Tinta.suave).padding(.top, 6)
            }.boton { detalle = .pasos }.aparece(1)
            Rejilla(columnas: 3) {
                TarjetaCifra("km", Formato.n(m.km, 1)).aparece(2)
                TarjetaCifra("kcal", Formato.n(m.kcal)).aparece(3)
                TarjetaCifra("Meta", Formato.n(meta), "%").aparece(4)
            }
            Vidrio {
                Etiqueta("Hoy, hora por hora")
                BarrasHora(valores: m.pasosHora).frame(height: 54).padding(.top, 10)
                HStack { Text("0 h"); Spacer(); Text("6"); Spacer(); Text("12"); Spacer(); Text("18"); Spacer(); Text("24") }.font(Tipo.sans(10)).foregroundStyle(Tinta.suave).padding(.top, 4)
            }.boton { detalle = .pasos }.aparece(5)
        }
    }

    private func deporte(_ w: CGFloat, _ a: CGFloat) -> some View {
        let ej = m.ejercicios, tot = ej.reduce(0) { $0 + $1.min }, kc = ej.reduce(0) { $0 + $1.kcal }
        return Capitulo(nombre: "Deporte", foto: "cap-deporte", pie: Color(hex: 0xBCB1A7), ancho: w, arriba: a) {
            Titulo("Entrena.", tot >= 150 ? "Semana completa." : "Alma va contigo.").aparece(0)
        } tarjetas: {
            Rejilla(columnas: 3) {
                TarjetaCifra("Minutos", ej.isEmpty ? "—" : Formato.n(tot)).aparece(1)
                TarjetaCifra("Sesiones", ej.isEmpty ? "—" : "\(ej.count)").aparece(2)
                TarjetaCifra("kcal", ej.isEmpty ? "—" : Formato.miles(kc)).aparece(3)
            }
            Vidrio {
                Etiqueta("Esta semana")
                SemanaDeporte(ejercicios: ej).frame(height: 80).padding(.top, 10)
                if ej.isEmpty {
                    Text("Entrena con tu reloj o tu anillo y aquí verás tu semana.").font(Tipo.sans(12)).foregroundStyle(Tinta.suave).padding(.top, 6)
                } else {
                    ForEach(ej.suffix(3).reversed()) { x in FilaSesion(x: x) }
                }
            }.boton { detalle = .deporte }.aparece(4)
        }
    }

    private func respirar(_ w: CGFloat, _ a: CGFloat) -> some View {
        Capitulo(nombre: "Respira", foto: "cap-respira", pie: Color(hex: 0x82654F), ancho: w, arriba: a) {
            Titulo("Respira.", "Un minuto con Alma.").aparece(0)
            Text("Inhala cuando la roca crezca. Exhala cuando se encoja.").font(Tipo.sans(15)).padding(.top, 14).aparece(1)
        } tarjetas: {
            Pildora("Empezar") { Portal.shared.pasar(tono: .oscuro) { respira = true } }.aparece(2)
            Text("Inhala 4 · sostén 4 · exhala 6").font(Tipo.sans(12)).foregroundStyle(.white.opacity(0.85)).aparece(3)
        }
    }

    private func elAnillo(_ w: CGFloat, _ a: CGFloat) -> some View {
        Capitulo(nombre: "El anillo", foto: "cap-anillo", pie: Color(hex: 0xCBB396), ancho: w, arriba: a) {
            Titulo("Un toque.", "Alma está ahí.").aparece(0)
        } tarjetas: {
            Vidrio {
                HStack(spacing: 14) {
                    VStack(alignment: .leading, spacing: 2) {
                        Etiqueta("Tu anillo")
                        Text(m.conectado || m.guardado ? (m.nombreAnillo.isEmpty ? "Tu anillo" : m.nombreAnillo) : "Sin anillo").font(Tipo.serif(24, .medium))
                        Text(m.conectado ? "Conectado" + (m.bateria.map { " · batería \($0) %" + (m.cargando ? ", cargando" : "") } ?? "") : m.guardado ? "Esperando al anillo…" : "Toca para conectarlo")
                            .font(Tipo.sans(12)).foregroundStyle(Tinta.suave)
                    }
                    Spacer()
                    Chip(m.conectado ? "Ajustes" : "Conectar", claro: m.conectado)
                }
            }.boton { if m.conectado { ajustes = true } else { abrirConexion() } }.aparece(1)
            Vidrio {
                HStack(spacing: 14) {
                    VStack(alignment: .leading, spacing: 2) {
                        Etiqueta("Apple Salud")
                        Text("Tu reloj y tu iPhone").font(Tipo.serif(24, .medium))
                        Text(m.permiso == true ? "Leyendo tu último año" : "Pasos, pulso, sueño y ejercicios").font(Tipo.sans(12)).foregroundStyle(Tinta.suave)
                    }
                    Spacer()
                    Chip(m.permiso == true ? "Conectado" : "Conectar", claro: m.permiso == true)
                }
            }.boton { if m.permiso != true { m.pedirPermiso() } }.aparece(2)
        }
    }
}
