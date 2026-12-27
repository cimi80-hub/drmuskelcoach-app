import SwiftUI

// Nur zum Prüfen im Simulator: zeigt die echten Widget-Ansichten mit Beispieldaten in Originalgröße.
// Diese Datei gehört nicht zur ausgelieferten App (siehe aufnehmen.sh).
let scene = ProcessInfo.processInfo.environment["SZENE"] ?? "heute"

func demo() -> [DayState] {
    let now = Date(), key = DayState.key, day = { (n: Int) in key(DayState.calendar.date(byAdding: .day, value: n, to: now)!) }
    let week = key(DayState.monday(now))
    let de = ["day": "Dein Tag", "due": "Heute dran", "today": "Heute", "rest": "Ruhetag", "done": "Erledigt", "left": "kcal übrig", "over": "kcal drüber",
              "protein": "g Eiweiß", "noPlan": "Noch kein Plan", "foodOff": "Ernährung gehört zur Vollversion.",
              "go_training": "Training", "go_food": "Essen", "go_coach": "Coach"]
    let ru = ["day": "Твой день", "due": "Сегодня по плану", "today": "Сегодня", "rest": "День отдыха", "done": "Готово", "left": "ккал осталось", "over": "ккал сверх",
              "protein": "г белка", "go_training": "Тренировка", "go_food": "Питание", "go_coach": "Тренер"]
    func food(_ k: Double, _ p: Double) -> WidgetData.Food { .init(day: day(0), kcal: k, p: p, goalKcal: 2150, goalP: 156) }
    func plan(_ name: String, _ info: String, _ dates: [String], done: String? = nil, _ text: String = "2 von 3 Trainings") -> WidgetData.Training {
        .init(name: name, info: info, dates: dates, doneDay: done == nil ? nil : day(0), doneName: done, week: week, weekText: text, weekEmpty: "0 von 3 Trainings")
    }
    let list: [WidgetData]
    switch scene {
    case "heute": list = [WidgetData(loc: "de", t: de, food: food(1240, 96), training: plan("Brust & Trizeps", "6 Übungen", [day(0), day(2)])),
                          WidgetData(loc: "de", t: de, food: food(0, 0), training: plan("Beine & Po", "7 Übungen", [day(2)])),
                          WidgetData(loc: "de", t: de, food: food(2480, 171), training: plan("Rücken", "6 Übungen", [day(2)], done: "Brust & Trizeps"))]
    default: list = [WidgetData(loc: "ru", t: ru, food: food(1240, 96), training: plan("Ноги, ягодицы и пресс", "6 упражнений", [day(0)], "2 из 3 тренировок")),
                     WidgetData(loc: "de", t: de, food: food(1240, 96), training: plan("Ganzkörper – Schwerpunkt Schultern und Rücken", "8 Übungen", [day(0)])),
                     WidgetData(loc: "de", t: de, food: nil, training: nil)]
    }
    return list.map { DayState($0, on: now) }
}

@main
struct DemoApp: App { var body: some Scene { WindowGroup { DemoView().environment(\.locale, Locale(identifier: "de")) } } }

struct DemoView: View {
    var body: some View {
        VStack(spacing: 10) {
            ForEach(Array(demo().enumerated()), id: \.offset) { i, s in
                tile(DayMedium(s: s, fullColor: i != 1 || scene == "heute"), 338)
                if i < 2 { HStack(spacing: 22) { tile(FoodSmall(s: s), 158); tile(TrainingSmall(s: s), 158) } }
            }
            HStack(spacing: 20) {
                FoodCircular(s: demo()[0]).frame(width: 72, height: 72)
                TrainingRectangular(s: demo()[0]).frame(width: 160, height: 72)
                if scene != "heute" { tile(OpenAppView(), 130) }
            }.foregroundStyle(.white)
        }.frame(maxWidth: .infinity, maxHeight: .infinity).background(Color(red: 0.14, green: 0.25, blue: 0.35)).ignoresSafeArea()
    }
    /// Kleinste übliche Größe (iPhone mit 6,1 Zoll): Was hier passt, passt überall
    func tile(_ v: some View, _ w: CGFloat) -> some View {
        v.padding(16).frame(width: w, height: 158).background(Look.background).clipShape(RoundedRectangle(cornerRadius: 24))
    }
}
