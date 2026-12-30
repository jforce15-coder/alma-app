import AVFoundation
import SwiftUI
import UIKit
import VisionKit

/// Ajustes → Tú → «Tarjeta» (Puente: accion "tarjetaAlma"). El aspecto lo eligió Juan (22-dic-2026: «Elegí c pero quiero que al
/// ingresar la interfaz para ingresar la tarjeta sea como A»): la hoja con los montos es la C y el recorrido para agregarla, la A.
/// Solo pinta: lo que sirve lo dice TarjetaTelefonoReglas, la guarda TarjetaTelefono y los montos son de TarjetaMontos.
struct TarjetaTelefonoVista: View {
    @ObservedObject private var tarjeta = TarjetaTelefono.shared
    @ObservedObject private var montos = TarjetaMontos.shared
    @Environment(\.dismiss) private var cerrar
    @Environment(\.scenePhase) private var fase
    @Environment(\.colorScheme) private var esquema
    @Environment(\.accessibilityReduceMotion) private var quieto
    private typealias Paso = TarjetaTelefonoReglas.Paso
    private enum Campo { case numero, vence, codigo }
    @State private var paso: Paso = TarjetaTelefono.shared.resumen == nil ? .vacia : .guardada
    @State private var numero = ""
    @State private var vence = ""
    @State private var codigo = ""
    @State private var aviso = ""
    @State private var leyo = false
    @State private var mirando = false
    @State private var quitar = false
    @State private var grabando = UIScreen.main.isCaptured
    @State private var conCara = true
    /// Face ID (o la huella) y la cámara, para Alma: se miran al abrir y al volver de Ajustes.
    @State private var estado = TarjetaTelefono.estado
    @State private var camaraNegada = false
    @FocusState private var foco: Campo?
    typealias R = TarjetaTelefonoReglas

    private var c: TarjetaColores { TarjetaColores(oscuro: esquema == .dark) }
    private var aparato: String { UIDevice.current.userInterfaceIdiom == .pad ? "iPad" : "teléfono" }
    private var cifrasCodigo: Int { R.cifrasCodigo(R.cifras(numero)) }

    /// Con la app a medio salir (el selector de apps le toma una foto) o la pantalla grabándose, no se ve el número.
    /// Mientras Face ID pregunta (mirando) la app está «inactiva» y no se tapa: ahí solo hay puntos (R.aLaVista).
    private var tapada: Bool {
        let fuera = fase == .background || (fase == .inactive && !mirando)
        return (fuera && paso != .vacia) || (grabando && R.tapaGrabando(paso))
    }
    private var esAmex: Bool { cifrasCodigo == 4 }

    var body: some View {
        VStack(spacing: 0) {
            barra
            ScrollView {
                VStack(spacing: 14) {
                    if paso == .guardada { guardada } else { recorrido }
                }
                .padding(.horizontal, 16).padding(.top, 6).padding(.bottom, 16)
            }
            .scrollBounceBehavior(.basedOnSize)
            pie.padding(.horizontal, 16).padding(.bottom, 12)
        }
        .foregroundStyle(c.tinta)
        .background(c.fondo.ignoresSafeArea())
        .overlay {
            if tapada {
                c.fondo.ignoresSafeArea()
                    .overlay { if grabando { Text("Deja de grabar la pantalla para ver tu tarjeta.").font(Tipo.sans(15)).foregroundStyle(c.tinta).padding(24) } }
            }
        }
        .presentationDetents(paso == .guardada ? [.height(500), .large] : [.large])
        .interactiveDismissDisabled(mirando)
        .confirmationDialog("¿Quitar esta tarjeta?", isPresented: $quitar, titleVisibility: .visible) {
            Button("Sí, quitarla", role: .destructive) { tarjeta.borrar(); cerrar() }
            Button("Dejarla", role: .cancel) {}
        } message: { Text("Se borra de este \(aparato) y Alma ya no puede usarla.") }
        .onReceive(NotificationCenter.default.publisher(for: UIScreen.capturedDidChangeNotification)) { _ in grabando = UIScreen.main.isCaptured }
        .onChange(of: fase) { _, f in if f == .active { mirarPermisos() } }
        .onAppear { mirarPermisos(); montos.cargar() }
        .onDisappear { limpiar(); montos.guardarYa() }
    }

    // MARK: - Arriba

    private var barra: some View {
        ZStack {
            Text(paso == .guardada ? "Tarjeta" : "Tu tarjeta").font(Tipo.sans(16, .semibold)).accessibilityAddTraits(.isHeader)
            HStack {
                if paso == .codigo { Button("Atrás") { corregir() }.disabled(mirando) }
                else if paso != .guardada { Button("Cancelar") { cancelar() } }
                Spacer()
                if paso == .guardada { Button("Listo") { cerrar() }.fontWeight(.semibold) }
            }
            .font(Tipo.sans(16, .medium)).foregroundStyle(c.accion).frame(minHeight: 44)
        }
        .padding(.horizontal, 16).padding(.top, 14)
    }

    // MARK: - Agregarla (el recorrido de la A): el hueco es la cámara, la tarjeta y su reverso

    private var recorrido: some View {
        VStack(spacing: 16) {
            zona.aspectRatio(1.586, contentMode: .fit).frame(maxWidth: 330)
            if let t = titulo {
                Text(t).font(Tipo.serif(30)).multilineTextAlignment(.center).accessibilityAddTraits(.isHeader)
            }
            let g = aviso.isEmpty ? guia : aviso
            if !g.isEmpty {
                Text(g).font(Tipo.sans(14)).foregroundStyle(aviso.isEmpty ? c.suave : c.tinta).multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder private var zona: some View {
        switch paso {
        case .vacia:
            Button { tocarHueco() } label: { hueco }.buttonStyle(.plain)
                .disabled(estado != .lista)
                .accessibilityLabel(hayCamara ? "Aquí va tu tarjeta. Tomarle foto" : "Aquí va tu tarjeta. Escribirla")
        case .foto:
            LectorTarjeta { l in leida(l) }
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                .overlay { TarjetaEsquinas().stroke(leyo ? c.coral : Color.white, style: StrokeStyle(lineWidth: 3, lineCap: .round)).padding(12) }
                .accessibilityElement(children: .ignore).accessibilityLabel("Cámara: pon tu tarjeta enfrente")
        default:
            TarjetaVoltea(grados: paso == .codigo && !esAmex ? 180 : 0, quieto: quieto) { frente } dorso: { dorso }
                .background { campoCodigo }
        }
    }

    private var hueco: some View {
        VStack(spacing: 8) {
            Image(systemName: hayCamara ? "camera" : "creditcard").font(.system(size: 28)).foregroundStyle(c.accion)
            Text("Aquí va tu tarjeta").font(Tipo.sans(15, .medium)).foregroundStyle(c.suave)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .overlay { RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(c.suave.opacity(0.6), style: StrokeStyle(lineWidth: 1.8, dash: [6, 5])) }
        .contentShape(Rectangle())
    }

    private var frente: some View {
        TarjetaCara(marca: R.marca(R.cifras(numero)) ?? "") {
            if paso == .mano {
                TextField("", text: $numero, prompt: Text("0000 0000 0000 0000").foregroundColor(.white.opacity(0.45)))
                    .keyboardType(.phonePad).textContentType(.creditCardNumber).focused($foco, equals: .numero)
                    .onChange(of: numero) { antes, n in numeroCambio(antes, n) }
                    .accessibilityLabel("Número de la tarjeta")
            } else {
                let n = R.aLaVista(numero, paso: paso, preguntando: mirando)
                Text(n).accessibilityLabel("Número " + n)
            }
        } vence: {
            if paso == .mano {
                TextField("", text: $vence, prompt: Text("Vence").foregroundColor(.white.opacity(0.6)))
                    .keyboardType(.phonePad).textContentType(.creditCardExpiration).focused($foco, equals: .vence)
                    .onChange(of: vence) { antes, n in venceCambio(antes, n) }
                    .accessibilityLabel("Vence, mes y año")
            } else {
                Text(vence.isEmpty ? "" : "Vence " + vence)
            }
        }
        .privacySensitive()
        // American Express lleva el código adelante: no se gira y las 4 cajas salen aquí.
        .overlay(alignment: .trailing) {
            if paso == .codigo, esAmex {
                TarjetaCasillas(escritas: codigo.count, cuantas: 4, borde: c.coral).padding(.trailing, 22).offset(y: -12)
                    .contentShape(Rectangle()).onTapGesture { foco = .codigo }
            }
        }
        .accessibilityHidden(paso == .codigo)
    }

    private var dorso: some View {
        TarjetaDorso(escritas: codigo.count, cuantas: cifrasCodigo, borde: c.coral)
            .contentShape(Rectangle())
            .onTapGesture { foco = .codigo }
            .accessibilityHidden(true)
    }

    /// El campo de verdad va detrás de la tarjeta (el reverso solo pinta puntos): siempre puesto, para que el teclado no baje al girar.
    private var campoCodigo: some View {
        SecureField("", text: $codigo)
            .keyboardType(.phonePad).textContentType(.creditCardSecurityCode).focused($foco, equals: .codigo)
            .onChange(of: codigo) { _, n in codigoCambio(n) }
            .frame(height: 44).opacity(0.02).allowsHitTesting(false)
            .accessibilityLabel("Código de seguridad, \(cifrasCodigo) números")
            .accessibilityHidden(paso != .codigo)
    }

    private var titulo: String? {
        switch paso {
        case .foto: return "Ponla aquí"
        case .confirma: return "¿Está bien el número?"
        default: return nil
        }
    }

    private var guia: String {
        switch paso {
        case .vacia:
            if let no = R.falta(estado, cara: conCara) { return no }
            return camaraNegada ? "Alma no tiene permiso para usar la cámara. Escríbela, o dale permiso en Ajustes." : "Alma la llena en tus compras y tú tocas Pagar."
        case .foto: return "Alma la lee sola. No hay que tocar nada."
        case .mano: return foco == .vence ? "Ahora, cuándo vence: mes y año." : "Escribe el número de adelante."
        case .codigo: return esAmex ? "Escribe los 4 números chicos de adelante." : "Dale la vuelta y escribe los 3 números."
        case .confirma, .guardada: return ""
        }
    }

    // MARK: - Abajo

    @ViewBuilder private var pie: some View {
        VStack(spacing: 8) {
            switch paso {
            case .vacia:
                if estado != .lista {
                    if estado == .sinPermiso { TarjetaBoton("Abrir Ajustes", tono: .lleno, c) { abrirAjustes() } }
                } else if camaraNegada {
                    TarjetaBoton("Escribirla", tono: .lleno, c) { escribirla() }
                    TarjetaBoton("Dar permiso", icono: "camera", tono: .suave, c) { abrirAjustes() }
                } else if hayCamara {
                    TarjetaBoton("Tomarle foto", icono: "camera", tono: .lleno, c) { abrirCamara() }
                    TarjetaBoton("Escribirla", tono: .suave, c) { escribirla() }
                } else {
                    TarjetaBoton("Escribirla", tono: .lleno, c) { escribirla() }
                }
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "lock").font(.system(size: 13)).accessibilityHidden(true)
                    Text("Se guarda solo en este \(aparato) y se abre con \(conCara ? "tu cara" : "tu huella"). La foto no se guarda.")
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }
                .font(Tipo.sans(12.5)).foregroundStyle(c.suave).padding(.top, 4)
            case .foto:
                TarjetaBoton("Mejor la escribo", tono: .suave, c) { escribirla() }
            case .confirma:
                TarjetaBoton("Sí, está bien", tono: .lleno, c) { confirmada() }
                TarjetaBoton("Corregir", tono: .suave, c) { corregir() }
                TarjetaBoton("Otra foto", tono: .suave, c) { abrirCamara() }
            case .codigo:
                // Face ID se pide solo al completar el código; el botón queda si no se confirmó.
                if estado == .sinPermiso, !mirando {
                    TarjetaBoton("Abrir Ajustes", tono: .lleno, c) { abrirAjustes() }
                } else if !aviso.isEmpty, !mirando, codigo.count == cifrasCodigo {
                    TarjetaBoton(conCara ? "Guardar con tu cara" : "Guardar con tu huella", icono: conCara ? "faceid" : "touchid", tono: .lleno, c) { guardar() }
                }
            case .guardada:
                HStack(spacing: 8) {
                    TarjetaBoton("Cambiarla", tono: .suave, c) { limpiar(); ir(.vacia) }
                    TarjetaBoton("Quitarla", tono: .rojo, c) { quitar = true }
                }
            case .mano:
                if R.numeroLleno(numero), vence.count == 5 { TarjetaBoton("Seguir", tono: .lleno, c) { pedirCodigo() } }
            }
        }
    }

    // MARK: - Guardada (la hoja de la C): la mini tarjeta y los montos

    @ViewBuilder private var guardada: some View {
        if let r = tarjeta.resumen {
            HStack(spacing: 12) {
                TarjetaFondo().frame(width: 54, height: 34).clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous)).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 1) {
                    Text("Termina en " + r.ultimos4).font(Tipo.sans(15.5, .semibold))
                    Text(tarjeta.sirve ? "Guardada en este \(aparato)" : "Venció " + r.vence + ": cámbiala").font(Tipo.sans(12.5)).foregroundStyle(c.suave)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 14).padding(.vertical, 12)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(c.tarjeta))
            .accessibilityElement(children: .combine)
        }
        VStack(spacing: 0) {
            monto(.dia, "Al día", "Prepara sin preguntarte")
            Rectangle().fill(c.linea).frame(height: 0.5).padding(.leading, 14)
            monto(.mes, "Al mes", "Como máximo")
        }
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(c.tarjeta))
        Text(textoMontos).font(Tipo.sans(13)).foregroundStyle(montos.aviso.isEmpty ? c.suave : c.tinta)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 6)
        if !montos.aviso.isEmpty { TarjetaBoton("Probar otra vez", tono: .suave, c) { montos.otraVez() } }
    }

    private var textoMontos: String {
        if !montos.aviso.isEmpty { return montos.aviso }
        guard let m = montos.montos else { return "Buscando tus montos…" }
        return R.regla(m, cara: conCara)
    }

    private func monto(_ cual: R.Cual, _ nombre: String, _ nota: String) -> some View {
        let v: Double? = cual == .dia ? montos.montos?.dia : montos.montos?.mes
        let texto = v.map { R.dolares($0) } ?? "…"
        return HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 1) {
                Text(nombre).font(Tipo.sans(15.5))
                Text(nota).font(Tipo.sans(12.5)).foregroundStyle(c.suave)
            }
            .accessibilityElement(children: .combine)
            Spacer(minLength: 4)
            HStack(spacing: 0) {
                signo("minus", "Bajar", nombre, texto, activo: (v ?? 0) > 0) { montos.mover(cual, mas: false) }
                Text(texto).font(Tipo.sans(15.5, .semibold)).monospacedDigit().lineLimit(1).frame(minWidth: 62).accessibilityHidden(true)
                signo("plus", "Subir", nombre, texto, activo: v.map { $0 < R.topeMonto } ?? false) { montos.mover(cual, mas: true) }
            }
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(c.toque))
        }
        .padding(.leading, 14).padding(.trailing, 10).padding(.vertical, 8)
    }

    private func signo(_ icono: String, _ que: String, _ nombre: String, _ valor: String, activo: Bool, _ accion: @escaping () -> Void) -> some View {
        Button(action: accion) {
            Image(systemName: icono).font(.system(size: 15, weight: .medium)).frame(width: 44, height: 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain).opacity(activo ? 1 : 0.3).disabled(!activo)
        .accessibilityLabel(que + " el monto " + nombre.lowercased()).accessibilityValue(valor)
    }

    // MARK: - Lo que pasa

    private var hayCamara: Bool { DataScannerViewController.isSupported && !camaraNegada }

    private func mirarPermisos() {
        conCara = TarjetaTelefono.conCara
        estado = TarjetaTelefono.estado
        camaraNegada = DataScannerViewController.isSupported && AVCaptureDevice.authorizationStatus(for: .video) == .denied
    }
    private func abrirAjustes() { if let u = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(u) } }

    private func ir(_ p: Paso) {
        withAnimation(quieto ? .easeInOut(duration: 0.2) : .timingCurve(0.32, 0.72, 0, 1, duration: 0.62)) { paso = p }
        let dice = [titulo ?? "", guia].filter { !$0.isEmpty }.joined(separator: ". ")
        if !dice.isEmpty { DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { UIAccessibility.post(notification: .announcement, argument: dice) } }
    }

    private func tocarHueco() { if hayCamara { abrirCamara() } else { escribirla() } }

    private func cancelar() {
        let salir = paso == .vacia && tarjeta.resumen == nil
        limpiar()
        if salir { cerrar() } else { ir(tarjeta.resumen == nil ? .vacia : .guardada) }
    }

    private func abrirCamara() {
        limpiar()
        AVCaptureDevice.requestAccess(for: .video) { si in
            DispatchQueue.main.async {
                if si, DataScannerViewController.isAvailable { ir(.foto); return }
                mirarPermisos()
                ir(.vacia)
                if !camaraNegada { decir("La cámara no está disponible ahora. Escríbela.") }
            }
        }
    }

    private func leida(_ l: R.Lectura) {
        guard paso == .foto, !leyo else { return }
        leyo = true
        numero = R.agrupar(l.numero ?? ""); vence = l.vence ?? ""
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { if paso == .foto, leyo { ir(.confirma) } }
    }

    private func confirmada() {
        if vence.isEmpty { ir(.mano); enfocar(.vence) } else { pedirCodigo() }
    }

    /// A mano con lo que ya hay: lo que leyó la cámara o lo escrito, al volver del código.
    private func corregir() { aviso = ""; codigo = ""; ir(.mano); enfocar(.numero) }

    private func escribirla() { limpiar(); ir(.mano); enfocar(.numero) }

    /// Un campo recién puesto acepta el foco en la vuelta siguiente.
    private func enfocar(_ campo: Campo) { DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { if paso == .mano { foco = campo } } }

    private func pedirCodigo() {
        if let no = R.noFrente(numero: numero, vence: vence) { decir(no); return }
        aviso = ""; codigo = ""
        ir(.codigo)
        numero = R.agrupar(numero)
        foco = .codigo
    }

    private func numeroCambio(_ antes: String, _ n: String) {
        guard paso == .mano else { return }
        let g = R.trasEscribir(antes, n, agrupa: R.agrupar)
        if g != n { numero = g; return }
        guard n.count > antes.count, foco == .numero, R.numeroLleno(g) else { return }
        if SesionesReglas.pareceTarjeta(R.cifras(g)) { aviso = ""; if vence.isEmpty { foco = .vence } else { pedirCodigo() } }
        else { decir("Revisa el número: no es el de una tarjeta.") }
    }

    private func venceCambio(_ antes: String, _ n: String) {
        guard n.count > antes.count else { return }
        let g = R.venceAlEscribir(n)
        if g != n { vence = g; return }
        if g.count == 5 { pedirCodigo() }
    }

    private func codigoCambio(_ n: String) {
        let g = String(R.cifras(n).prefix(cifrasCodigo))
        if g != n { codigo = g; return }
        guard paso == .codigo, g.count == cifrasCodigo else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { if paso == .codigo, codigo == g { guardar() } }
    }

    private func guardar() {
        guard !mirando else { return }
        let (t, no) = R.armar(numero: numero, vence: vence, codigo: codigo)
        guard let t else { decir(no ?? R.noGuardo); return }
        mirando = true
        aviso = ""
        tarjeta.guardarConCara(t) { error in
            mirando = false
            mirarPermisos()
            if let error { decir(error); return }
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            limpiar()
            ir(.guardada)
            UIAccessibility.post(notification: .announcement, argument: "Tu tarjeta quedó guardada.")
        }
    }

    private func decir(_ t: String) {
        aviso = t
        UIAccessibility.post(notification: .announcement, argument: t)
    }

    private func limpiar() { numero = ""; vence = ""; codigo = ""; aviso = ""; leyo = false; foco = nil }
}

// MARK: - Piezas

/// Los colores de Ajustes (Hub alma/inicio.html, --aj-*), de día y de noche.
struct TarjetaColores {
    let oscuro: Bool
    private func de(_ dia: UInt32, _ noche: UInt32) -> Color { Color(hex: oscuro ? noche : dia) }
    var fondo: Color { de(0xF2EFEC, 0x121111) }
    var tarjeta: Color { de(0xFFFFFF, 0x1F1D1C) }
    var tinta: Color { de(0x2F3030, 0xF3EEE9) }
    var suave: Color { de(0x6F6867, 0xA59D97) }
    var accion: Color { de(0xB3553E, 0xF0957D) }
    var rojo: Color { de(0xB8452A, 0xF0846A) }
    var boton: Color { de(0x2F3030, 0xF3EEE9) }
    var botonLetra: Color { de(0xFFFFFF, 0x1B1A19) }
    var coral: Color { Color(hex: 0xE9826A) }
    var toque: Color { oscuro ? Color.white.opacity(0.09) : Color(hex: 0x3E3F3F, opacity: 0.07) }
    var linea: Color { oscuro ? Color.white.opacity(0.12) : Color(hex: 0x3E3F3F, opacity: 0.13) }
}

struct TarjetaBoton: View {
    enum Tono { case lleno, suave, rojo }
    let texto: String
    let icono: String?
    let tono: Tono
    let c: TarjetaColores
    let accion: () -> Void
    init(_ texto: String, icono: String? = nil, tono: Tono, _ c: TarjetaColores, accion: @escaping () -> Void) {
        self.texto = texto; self.icono = icono; self.tono = tono; self.c = c; self.accion = accion
    }
    var body: some View {
        Button(action: accion) {
            HStack(spacing: 9) {
                if let i = icono { Image(systemName: i).font(.system(size: 17, weight: .medium)) }
                Text(texto).font(Tipo.sans(16, .semibold))
            }
            .foregroundStyle(tono == .lleno ? c.botonLetra : tono == .rojo ? c.rojo : c.tinta)
            .frame(maxWidth: .infinity, minHeight: 50)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(tono == .lleno ? c.boton : c.toque))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// El fondo de la tarjeta dibujada: grafito con la luz coral en la esquina (también la mini).
struct TarjetaFondo: View {
    var body: some View {
        LinearGradient(colors: [Color(hex: 0x59504B), Color(hex: 0x393534), Color(hex: 0x262423)], startPoint: .topLeading, endPoint: .bottomTrailing)
            .overlay {
                LinearGradient(colors: [Color(hex: 0xE9826A, opacity: 0.8), Color(hex: 0xE9826A, opacity: 0.25), Color(hex: 0xE9826A, opacity: 0)],
                               startPoint: .topTrailing, endPoint: UnitPoint(x: 0.6, y: 0.62))
            }
    }
}

struct TarjetaCara<Numero: View, Vence: View>: View {
    let marca: String
    @ViewBuilder let numero: () -> Numero
    @ViewBuilder let vence: () -> Vence
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Tu tarjeta").font(Tipo.serif(22))
            Spacer(minLength: 6)
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(LinearGradient(colors: [Color(hex: 0xE8CFB4), Color(hex: 0xBF9C7B)], startPoint: .topLeading, endPoint: .bottomTrailing))
                .frame(width: 42, height: 32).accessibilityHidden(true)
            Spacer(minLength: 6)
            numero().font(Tipo.sans(21, .medium)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6)
            HStack {
                vence().font(Tipo.sans(14)).monospacedDigit().frame(minWidth: 90, minHeight: 30, alignment: .leading)
                Spacer(minLength: 4)
                Text(marca).font(Tipo.sans(12.5)).opacity(0.85)
            }
        }
        .foregroundStyle(Color(hex: 0xFBF4EF)).tint(Color(hex: 0xE9826A))
        .padding(.horizontal, 22).padding(.top, 14).padding(.bottom, 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background(TarjetaFondo())
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .dynamicTypeSize(...DynamicTypeSize.large)
    }
}

/// Las cajas del código. Pinta puntos, nunca los números.
struct TarjetaCasillas: View {
    let escritas: Int
    let cuantas: Int
    let borde: Color
    var body: some View {
        HStack(spacing: 5) {
            ForEach(0..<cuantas, id: \.self) { i in
                RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Color.white).frame(width: 32, height: 36)
                    .overlay { if i < escritas { Circle().fill(Color(hex: 0x262423)).frame(width: 9, height: 9) } }
                    .overlay { if i == escritas { RoundedRectangle(cornerRadius: 6, style: .continuous).stroke(borde, lineWidth: 2) } }
            }
        }
        .padding(5).background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Color(hex: 0xEFE7DF)))
    }
}

/// El reverso: la banda, la firma y las cajas del código.
struct TarjetaDorso: View {
    let escritas: Int
    let cuantas: Int
    let borde: Color
    var body: some View {
        VStack(spacing: 0) {
            Rectangle().fill(Color(hex: 0x0E0D0D)).frame(height: 42).padding(.top, 26)
            Spacer(minLength: 6)
            TarjetaCasillas(escritas: escritas, cuantas: cuantas, borde: borde)
                .frame(maxWidth: .infinity, alignment: .trailing)
                .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Color(hex: 0xEFE7DF)))
                .padding(.horizontal, 22)
            Spacer(minLength: 6)
            Text("El código de atrás").font(Tipo.sans(12.5)).foregroundStyle(Color(hex: 0xFBF4EF)).opacity(0.9)
                .frame(maxWidth: .infinity, alignment: .trailing).padding(.horizontal, 22).padding(.bottom, 14)
        }
        .background(LinearGradient(colors: [Color(hex: 0x423D3B), Color(hex: 0x262423)], startPoint: .topLeading, endPoint: .bottomTrailing))
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .dynamicTypeSize(...DynamicTypeSize.large)
    }
}

/// La vuelta de la tarjeta: gira de verdad y cambia de cara a la mitad. Con «Reducir movimiento» no gira: una cara se funde en la otra.
struct TarjetaVoltea<Frente: View, Dorso: View>: View, Animatable {
    var grados: Double
    let quieto: Bool
    let frente: Frente
    let dorso: Dorso
    init(grados: Double, quieto: Bool, @ViewBuilder frente: () -> Frente, @ViewBuilder dorso: () -> Dorso) {
        self.grados = grados; self.quieto = quieto; self.frente = frente(); self.dorso = dorso()
    }
    var animatableData: Double {
        get { grados }
        set { grados = newValue }
    }
    var body: some View {
        let atras: Double = quieto ? grados / 180 : (grados >= 90 ? 1 : 0)
        ZStack {
            frente.opacity(1 - atras).allowsHitTesting(grados < 90)
            dorso.rotation3DEffect(.degrees(quieto ? 0 : 180), axis: (x: 0, y: 1, z: 0)).opacity(atras).allowsHitTesting(grados >= 90)
        }
        .rotation3DEffect(.degrees(quieto ? 0 : grados), axis: (x: 0, y: 1, z: 0), perspective: 0.35)
    }
}

/// Las cuatro esquinas del visor.
struct TarjetaEsquinas: Shape {
    func path(in r: CGRect) -> Path {
        let l: CGFloat = 26
        var p = Path()
        p.move(to: CGPoint(x: r.minX, y: r.minY + l)); p.addLine(to: CGPoint(x: r.minX, y: r.minY)); p.addLine(to: CGPoint(x: r.minX + l, y: r.minY))
        p.move(to: CGPoint(x: r.maxX - l, y: r.minY)); p.addLine(to: CGPoint(x: r.maxX, y: r.minY)); p.addLine(to: CGPoint(x: r.maxX, y: r.minY + l))
        p.move(to: CGPoint(x: r.maxX, y: r.maxY - l)); p.addLine(to: CGPoint(x: r.maxX, y: r.maxY)); p.addLine(to: CGPoint(x: r.maxX - l, y: r.maxY))
        p.move(to: CGPoint(x: r.minX + l, y: r.maxY)); p.addLine(to: CGPoint(x: r.minX, y: r.maxY)); p.addLine(to: CGPoint(x: r.minX, y: r.maxY - l))
        return p
    }
}

/// La cámara que lee la tarjeta: VisionKit reconoce el texto en vivo, en el teléfono. No se toma ni se guarda ninguna imagen;
/// de aquí solo salen el número y el vencimiento. Va dentro del hueco de la tarjeta y se apaga al salir de él. Con el número y sin fecha a la vista espera 2 s y sigue.
struct LectorTarjeta: UIViewControllerRepresentable {
    let listo: (TarjetaTelefonoReglas.Lectura) -> Void

    func makeUIViewController(context: Context) -> DataScannerViewController {
        let s = DataScannerViewController(recognizedDataTypes: [.text()], qualityLevel: .accurate, recognizesMultipleItems: true,
                                          isHighFrameRateTrackingEnabled: false, isGuidanceEnabled: false, isHighlightingEnabled: false)
        s.delegate = context.coordinator
        DispatchQueue.main.async { try? s.startScanning() }
        return s
    }
    func updateUIViewController(_ vc: DataScannerViewController, context: Context) {}
    static func dismantleUIViewController(_ vc: DataScannerViewController, coordinator: Coordinador) { vc.stopScanning() }
    func makeCoordinator() -> Coordinador { Coordinador(self) }

    @MainActor final class Coordinador: NSObject, DataScannerViewControllerDelegate {
        private let padre: LectorTarjeta
        private var visto = TarjetaTelefonoReglas.Lectura()
        private var hecho = false, esperando = false
        init(_ p: LectorTarjeta) { padre = p }
        func dataScanner(_ s: DataScannerViewController, didAdd items: [RecognizedItem], allItems: [RecognizedItem]) { mirar(s, allItems) }
        func dataScanner(_ s: DataScannerViewController, didUpdate items: [RecognizedItem], allItems: [RecognizedItem]) { mirar(s, allItems) }

        private func mirar(_ s: DataScannerViewController, _ items: [RecognizedItem]) {
            guard !hecho else { return }
            let textos: [String] = items.compactMap { i in
                if case .text(let t) = i { return t.transcript }
                return nil
            }
            visto = visto.con(TarjetaTelefonoReglas.leer(textos))
            if visto.completa { terminar(s); return }
            guard visto.numero != nil, !esperando else { return }
            esperando = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self, weak s] in if let s { self?.terminar(s) } }
        }

        private func terminar(_ s: DataScannerViewController) {
            guard !hecho else { return }
            hecho = true
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            padre.listo(visto)
        }
    }
}

/// La hoja sobre el inicio (ContentView): una línea allá y aquí todo lo demás. Se anota en PantallasEncima (Hub Decisión 142).
struct TarjetaTelefonoHoja: ViewModifier {
    let alAbrir: () -> Void
    @State private var abierta = false
    func body(content: Content) -> some View {
        content
            .background { Color.clear.sheet(isPresented: $abierta) { TarjetaTelefonoVista().presentationDragIndicator(.visible).presentationCornerRadius(28) } }
            .onReceive(NotificationCenter.default.publisher(for: .abrirTarjetaTelefono)) { _ in alAbrir(); abierta = true }
            .onChange(of: abierta) { _, a in PantallasEncima.shared.poner("tarjetaTelefono", a) }
    }
}

extension Notification.Name {
    /// Ajustes → «Tarjeta» (Puente: accion "tarjetaAlma").
    static let abrirTarjetaTelefono = Notification.Name("alma.tarjetaTelefono.abrir")
}
