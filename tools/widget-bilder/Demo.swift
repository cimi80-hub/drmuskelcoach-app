import SwiftUI

// Nur zum Prüfen im Simulator: zeigt die echten Widget-Ansichten mit Beispieldaten in Originalgröße.
// Diese Datei gehört nicht zur ausgelieferten App (siehe aufnehmen.sh).
let scene = ProcessInfo.processInfo.environment["SZENE"] ?? "heute"

func demo() -> [DayState] {
    let now = Date(), key = DayState.key, day = { (n: Int) in key(DayState.calendar.date(byAdding: .day, value: n, to: now)!) }
    let week = key(DayState.monday(now))
    let de = ["day": "Dein Tag", "due": "Heute dran", "today": "Heute", "rest": "Ruhetag", "done": "Erledigt", "left": "kcal übrig", "over": "kcal drüber",
              "protein": "g Eiweiß", "noPlan": "Noch kein Plan", "foodOff": "Ernährung gehört zur Vollversion.",
              "go_training": "Training", "go_food": "Essen", "go_coach": "Coach", "go_voice": "Sprache", "go_search": "Suchen", "undo": "Rückgängig", "quickHint": "Was du oft isst, erscheint hier."]
    let ru = ["day": "Твой день", "due": "Сегодня по плану", "today": "Сегодня", "rest": "День отдыха", "done": "Готово", "left": "ккал осталось", "over": "ккал сверх",
              "protein": "г белка", "go_training": "Тренировка", "go_food": "Питание", "go_coach": "Тренер", "go_voice": "Голос", "go_search": "Поиск", "undo": "Отменить"]
    func food(_ k: Double, _ p: Double) -> WidgetData.Food { .init(day: day(0), kcal: k, p: p, goalKcal: 2150, goalP: 156) }
    func plan(_ name: String, _ info: String, _ dates: [String], done: String? = nil, _ text: String = "2 von 3 Trainings") -> WidgetData.Training {
        .init(name: name, info: info, dates: dates, doneDay: done == nil ? nil : day(0), doneName: done, week: week, weekText: text, weekEmpty: "0 von 3 Trainings")
    }
    let quick: [WidgetData.Quick] = [("Skyr", 250, 63, 11), ("Banane", 120, 93, 1), ("Haferflocken", 60, 370, 13), ("Hähnchendöner mit Knoblauchsoße", 380, 195, 12)]
        .map { .init(fid: $0.0, name: $0.0, amount: "\(Int($0.1)) g", grams: $0.1, unit: "g", kcal100: $0.2, p100: $0.3) }
    var list: [WidgetData]
    switch scene {
    case "heute": list = [WidgetData(loc: "de", t: de, food: food(1240, 96), training: plan("Brust & Trizeps", "6 Übungen", [day(0), day(2)])),
                          WidgetData(loc: "de", t: de, food: food(0, 0), training: plan("Beine & Po", "7 Übungen", [day(2)])),
                          WidgetData(loc: "de", t: de, food: food(2480, 171), training: plan("Rücken", "6 Übungen", [day(2)], done: "Brust & Trizeps"))]
    default: list = [WidgetData(loc: "ru", t: ru, food: food(1240, 96), training: plan("Ноги, ягодицы и пресс", "6 упражнений", [day(0)], "2 из 3 тренировок")),
                     WidgetData(loc: "de", t: de, food: food(1240, 96), training: plan("Ganzkörper – Schwerpunkt Schultern und Rücken", "8 Übungen", [day(0)])),
                     WidgetData(loc: "de", t: de, food: nil, training: nil)]
    }
    if scene == "heute" { list[0].quick = quick; list[1].quick = quick; list[2].quick = [] } else { list[0].quick = Array(quick.prefix(1)) }
    return list.enumerated().map { DayState($1, on: now, pending: scene == "heute" && $0 == 1 ? [QuickEntry(quick[0]), QuickEntry(quick[0])] : []) }
}

@main
struct DemoApp: App { var body: some Scene { WindowGroup { DemoView().environment(\.locale, Locale(identifier: "de")) } } }

/// Speichert, liest und löscht im echten Schlüsselbund des Simulators
let store: String = {
    let q = WidgetData.Quick(fid: "x", name: "Skyr", amount: "250 g", grams: 250, unit: "g", kcal100: 60, p100: 10)
    QuickEntry.all().forEach { $0.remove() }
    QuickEntry(q, at: Date(timeIntervalSince1970: 1)).save(); QuickEntry(q, at: Date(timeIntervalSince1970: 2)).save()
    let a = QuickEntry.all(); a.last?.remove(); let b = QuickEntry.all(); b.forEach { $0.remove() }
    SharedStore.set("widget", "1"); SharedStore.set("widget", "2"); let w = SharedStore.get("widget"); SharedStore.remove("widget")
    let ok = a.count == 2 && b.count == 1 && b[0].ts == 1000 && w == "2" && QuickEntry.all().isEmpty
    return ok ? "Speicher ✓" : "Speicher FEHLER \(a.count) \(b.count) \(w ?? "-")"
}()

struct DemoView: View {
    var body: some View {
        let d = demo()
        VStack(spacing: 8) {
            tile(DayMedium(s: d[0]), 338)
            ForEach(0..<3, id: \.self) { i in tile(FoodMedium(s: d[i], fullColor: i != 2), 338) }
            HStack(spacing: 22) { tile(FoodSmall(s: d[1]), 158); tile(TrainingSmall(s: d[1]), 158) }
            HStack(spacing: 20) {
                FoodCircular(s: d[0]).frame(width: 72, height: 72)
                TrainingRectangular(s: d[0]).frame(width: 160, height: 72)
                Text(store).font(.caption)
            }.foregroundStyle(.white)
        }.frame(maxWidth: .infinity, maxHeight: .infinity).background(Color(red: 0.14, green: 0.25, blue: 0.35)).ignoresSafeArea()
    }
    /// Kleinste übliche Größe (iPhone mit 6,1 Zoll): Was hier passt, passt überall
    func tile(_ v: some View, _ w: CGFloat) -> some View {
        v.padding(16).frame(width: w, height: 158).background(Look.background).clipShape(RoundedRectangle(cornerRadius: 24))
    }
}
