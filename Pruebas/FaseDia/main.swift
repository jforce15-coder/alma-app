// Pruebas de la Fase del día (Alma/FaseDiaReglas.swift), el espejo de faseDia() del Hub (Decisión 113). Corren solas, sin iOS:
//   swiftc Alma/FaseDiaReglas.swift Pruebas/FaseDia/main.swift -o /tmp/fase-dia && /tmp/fase-dia
// Las corre el robot en cada PR (testflight.yml, «Probar fase del día»).
import Foundation

var fallos = 0
func revisa(_ ok: Bool, _ que: String, linea: Int = #line) {
    if ok { print("✓ " + que) } else { fallos += 1; print("✗ " + que + " (línea \(linea))") }
}

let gt = TimeZone(identifier: "America/Guatemala")!
var cal = Calendar(identifier: .gregorian); cal.timeZone = gt
func hora(_ h: Int, _ m: Int = 0, zona: TimeZone = gt) -> Date {
    var c = Calendar(identifier: .gregorian); c.timeZone = zona
    return c.date(from: DateComponents(year: 2026, month: 12, day: 18, hour: h, minute: m))!
}
func hm(_ d: Date) -> Double { let c = cal.dateComponents([.hour, .minute], from: d); return Double(c.hour!) + Double(c.minute!) / 60 }
let lat = 14.63, lon = -90.51
let F = FaseDiaReglas.self

do {
    let (sale, pone) = F.salePone(hora(12), lat: lat, lon: lon, zona: gt)
    revisa(hm(pone) >= 17 + 35.0 / 60 && hm(pone) <= 17 + 50.0 / 60, "la puesta en Guatemala el 18-dic cae entre 17:35 y 17:50 (\(hm(pone)))")
    revisa(hm(sale) >= 6 + 10.0 / 60 && hm(sale) <= 6 + 25.0 / 60, "la salida entre 6:10 y 6:25 (\(hm(sale)))")
    func f(_ d: Date) -> FaseDia { F.fase(d, lat: lat, lon: lon, zona: gt) }
    revisa(f(hora(12)) == .dia, "12:00 → día")
    revisa(f(hora(3)) == .noche, "3:00 → noche")
    revisa(f(sale.addingTimeInterval(600)) == .amanecer, "salida + 10 min → amanecer")
    revisa(f(pone.addingTimeInterval(-600)) == .atardecer, "puesta − 10 min → atardecer")
    revisa(f(pone.addingTimeInterval(1200)) == .anochecer, "puesta + 20 min → anochecer")
    revisa(f(pone.addingTimeInterval(3600)) == .noche, "puesta + 60 min → noche")
    let sinLugar = F.salePone(hora(12), lat: nil, lon: nil, zona: gt)
    revisa(sinLugar.0 == sale && sinLugar.1 == pone, "sin ubicación, la zona de Guatemala usa su lugar de la tabla")
}

do {
    let tk = TimeZone(identifier: "Asia/Tokyo")!
    func f(_ h: Int, _ m: Int) -> FaseDia { F.fase(hora(h, m, zona: tk), lat: nil, lon: nil, zona: tk) }
    revisa(f(18, 5) == .dia && f(18, 15) == .atardecer, "zona sin lugar: 18:05 → día, 18:15 → atardecer (puesta a las 18:30)")
    revisa(f(18, 29) == .atardecer, "18:29 → atardecer")
    revisa(f(18, 31) == .anochecer, "18:31 → anochecer")
    revisa(f(19, 16) == .noche, "18:31 + 45 min → noche (sinSol 18,5)")
    revisa(f(6, 10) == .amanecer && f(5, 59) == .noche, "6:00 es la salida sin sol")
}

do {
    var vistas = Set<FaseDia>()
    var t = hora(0)
    while t < hora(23, 59) { vistas.insert(F.fase(t, lat: lat, lon: lon, zona: gt)); t.addTimeInterval(600) }
    revisa(vistas.count == FaseDia.allCases.count, "las 5 fases salen en un día recorriendo cada 10 min")
}

print(fallos == 0 ? "Todo bien." : "\(fallos) fallo(s).")
exit(fallos == 0 ? 0 : 1)
