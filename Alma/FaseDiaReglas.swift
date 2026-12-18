import Foundation

/// La Fase del día (amanecer, día, atardecer, anochecer, noche): el espejo en Swift de faseDia() de js/sa-nav.js y de sol()
/// de js/alma-fondo.js del Hub (Decisión 035 y 041 del Hub), para que los mapas de la app cambien con la hora igual que la
/// Barra de arriba del inicio (Decisión 113 del Hub, Juan 14-dic-2026: versión E y «los mapas siguen la fase del día»).
/// Mismos bordes que FASE en sa-nav.js. Sin fundido: el mapa cambia de golpe en el minuto del borde (el fundido es del
/// vidrio del Hub). Lógica pura (solo Foundation); la prueba vive en Pruebas/FaseDia.
enum FaseDia: String, CaseIterable { case amanecer, dia, atardecer, anochecer, noche }

enum FaseDiaReglas {
    /// Los mismos valores que FASE en sa-nav.js (18,5 = 6:30 p. m. cuando no hay sol que calcular).
    static let amanecerMin = 30.0, atardecerAntes = 20.0, anochecerMin = 45.0
    static let sinSol = (sale: 6.0, pone: 18.5)
    /// Si no hay ubicación, el lugar de la zona horaria del teléfono.
    static let lugares: [String: (Double, Double)] = ["Europe/Madrid": (39.47, -0.376), "America/Guatemala": (14.63, -90.51)]

    /// La salida (sale = true) o la puesta del sol de ese día (fórmula NOAA, copia de sol() de alma-fondo.js).
    static func sol(dia: Date, lat: Double, lon: Double, sale: Bool) -> Date {
        var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "UTC")!
        let medianoche = cal.startOfDay(for: dia)
        let n = Double(cal.ordinality(of: .day, in: .year, for: dia) ?? 1), r = Double.pi / 180
        let g = 2 * Double.pi / 365 * (n - 1 + 0.5)
        let eq = 229.18 * (0.000075 + 0.001868 * cos(g) - 0.032077 * sin(g) - 0.014615 * cos(2 * g) - 0.040849 * sin(2 * g))
        let de = 0.006918 - 0.399912 * cos(g) + 0.070257 * sin(g) - 0.006758 * cos(2 * g) + 0.000907 * sin(2 * g)
            - 0.002697 * cos(3 * g) + 0.00148 * sin(3 * g)
        let c = cos(90.833 * r) / (cos(lat * r) * cos(de)) - tan(lat * r) * tan(de)
        let ha = acos(max(-1, min(1, c))) / r
        return medianoche.addingTimeInterval((720 - 4 * (lon + (sale ? ha : -ha)) - eq) * 60)
    }

    /// La salida y la puesta que tocan: el sol del lugar, el de la zona horaria o 6:00 y 18:30 en hora local.
    static func salePone(_ ahora: Date, lat: Double?, lon: Double?, zona: TimeZone = .current) -> (Date, Date) {
        if let la = lat, let lo = lon { return (sol(dia: ahora, lat: la, lon: lo, sale: true), sol(dia: ahora, lat: la, lon: lo, sale: false)) }
        if let l = lugares[zona.identifier] { return (sol(dia: ahora, lat: l.0, lon: l.1, sale: true), sol(dia: ahora, lat: l.0, lon: l.1, sale: false)) }
        var cal = Calendar(identifier: .gregorian); cal.timeZone = zona
        let o = cal.startOfDay(for: ahora)
        return (o.addingTimeInterval(sinSol.sale * 3600), o.addingTimeInterval(sinSol.pone * 3600))
    }

    /// La fase de ese momento (bordes como faseDia()).
    static func fase(_ ahora: Date, lat: Double?, lon: Double?, zona: TimeZone = .current) -> FaseDia {
        let (sale, pone) = salePone(ahora, lat: lat, lon: lon, zona: zona)
        let m = 60.0
        if ahora < sale || ahora >= pone.addingTimeInterval(anochecerMin * m) { return .noche }
        if ahora < sale.addingTimeInterval(amanecerMin * m) { return .amanecer }
        if ahora < pone.addingTimeInterval(-atardecerAntes * m) { return .dia }
        if ahora < pone { return .atardecer }
        return .anochecer
    }
}
