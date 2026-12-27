import Foundation

// Prüft den Tageswechsel im Widget. Aufruf siehe .github/workflows/widget-pruefen.yml
@main
struct Pruefen {
    static func main() {
        let json = """
        {"loc":"de","t":{"rest":"Ruhetag"},"food":{"day":"2026-12-27","kcal":1240.4,"p":96,"goalKcal":2150,"goalP":156},
         "training":{"name":"Beine","info":"6 Übungen","dates":["2026-12-28","2026-12-30","2027-01-01"],"doneDay":"2026-12-27","doneName":"Brust",
                     "week":"2026-12-21","weekText":"2 von 3 Trainings","weekEmpty":"0 von 3 Trainings"}}
        """
        let d = try! JSONDecoder().decode(WidgetData.self, from: Data(json.utf8))
        func on(_ s: String) -> DayState { DayState(d, on: DayState.parse(s)!.addingTimeInterval(3600)) }
        let sun = on("2026-12-27"), mon = on("2026-12-28"), tue = on("2026-12-29"), late = on("2027-01-05")
        precondition(sun.kcal == 1240.4 && sun.number(sun.kcal) == "1.240" && sun.week == "2 von 3 Trainings")
        guard case .done("Brust") = sun.training else { fatalError("Sonntag") }
        precondition(mon.kcal == 0 && mon.protein == 0 && mon.week == "0 von 3 Trainings")
        guard case .today("Beine", "6 Übungen") = mon.training else { fatalError("Montag") }
        guard case let .rest(n?) = tue.training, n.hasPrefix("Mi"), n.hasSuffix("Beine") else { fatalError("Dienstag") }
        guard case .rest(nil) = late.training else { fatalError("später") }
        let leer = try! JSONDecoder().decode(WidgetData.self, from: Data(#"{"loc":"en","t":{},"food":null,"training":null}"#.utf8))
        guard case .none = DayState(leer, on: Date()).training else { fatalError("leer") }
        print("Widget: Tageswechsel in Ordnung")
    }
}
