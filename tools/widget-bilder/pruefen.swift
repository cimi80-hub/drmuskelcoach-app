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
        // Eintrag aus dem Widget: zählt sofort mit, aber nur an seinem Tag, und lässt sich zurücknehmen
        let store = UserDefaults(suiteName: "widget-pruefung")!; store.removePersistentDomain(forName: "widget-pruefung")
        let skyr = WidgetData.Quick(fid: "x", name: "Skyr", amount: "250 g", grams: 250, unit: "g", kcal100: 60, p100: 10), noon = DayState.parse("2026-12-27")!.addingTimeInterval(12 * 3600)
        QuickEntry(skyr, at: noon).save(store); QuickEntry(skyr, at: noon.addingTimeInterval(1)).save(store)
        var all = QuickEntry.all(store); precondition(all.count == 2 && all[0].meal == "mittag" && all[0].date == "2026-12-27")
        let plus = DayState(d, on: noon, pending: all); precondition(plus.kcal == 1540.4 && plus.protein == 146 && plus.pending.count == 2)
        precondition(DayState(d, on: noon.addingTimeInterval(86400), pending: all).kcal == 0)
        all.last!.remove(store); precondition(QuickEntry.all(store).count == 1)
        for (h, m) in [(10.4, "fruehstueck"), (10.5, "mittag"), (15, "snack"), (17.5, "abend"), (0, "fruehstueck")] {
            precondition(QuickEntry.meal(DayState.parse("2026-12-27")!.addingTimeInterval(h * 3600)) == m)
        }
        print("Widget: Tageswechsel in Ordnung")
    }
}
