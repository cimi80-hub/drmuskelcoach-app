import SwiftUI
import WidgetKit

struct Entry: TimelineEntry { var date: Date; var state: DayState? }

struct Provider: TimelineProvider {
    /// Beispiel für die Widget-Auswahl, solange es noch keine eigenen Daten gibt
    static var sample: WidgetData {
        let de = Locale.preferredLanguages.first?.hasPrefix("de") ?? true, today = DayState.key(Date())
        return WidgetData(loc: de ? "de" : "en",
            t: de ? ["day": "Dein Tag", "due": "Heute dran", "left": "kcal übrig", "protein": "g Eiweiß", "go_training": "Training", "go_food": "Essen", "go_coach": "Coach"]
                  : ["day": "Your day", "due": "Up today", "left": "kcal left", "protein": "g protein", "go_training": "Workout", "go_food": "Food", "go_coach": "Coach"],
            food: .init(day: today, kcal: 1240, p: 96, goalKcal: 2150, goalP: 156),
            training: .init(name: de ? "Brust & Trizeps" : "Chest & triceps", info: de ? "6 Übungen" : "6 exercises", dates: [today],
                            week: DayState.key(DayState.monday(Date())), weekText: de ? "2 von 3 Trainings" : "2 of 3 workouts", weekEmpty: ""))
    }
    func placeholder(in context: Context) -> Entry { Entry(date: Date(), state: DayState(Self.sample, on: Date())) }
    func getSnapshot(in context: Context, completion: @escaping (Entry) -> Void) {
        let d = WidgetData.load() ?? (context.isPreview ? Self.sample : nil)
        completion(Entry(date: Date(), state: d.map { DayState($0, on: Date()) }))
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<Entry>) -> Void) {
        let now = Date()
        guard let d = WidgetData.load() else { completion(Timeline(entries: [Entry(date: now, state: nil)], policy: .never)); return }
        let midnight = DayState.calendar.startOfDay(for: now)
        let days = [now] + (1...7).compactMap { DayState.calendar.date(byAdding: .day, value: $0, to: midnight) }
        completion(Timeline(entries: days.map { Entry(date: $0, state: DayState(d, on: $0)) }, policy: .atEnd))
    }
}

struct DayView: View {
    var entry: Entry
    @Environment(\.widgetRenderingMode) private var mode
    var body: some View {
        Group { if let s = entry.state { DayMedium(s: s, fullColor: mode == .fullColor) } else { OpenAppView() } }
            .containerBackground(for: .widget) { Look.background }
    }
}
struct FoodView: View {
    var entry: Entry
    @Environment(\.widgetFamily) private var family
    var body: some View {
        Group {
            if family == .accessoryCircular { FoodCircular(s: entry.state) }
            else if let s = entry.state { FoodSmall(s: s) } else { OpenAppView() }
        }.containerBackground(for: .widget) { Look.background }.widgetURL(Look.url("food"))
    }
}
struct TrainingView: View {
    var entry: Entry
    @Environment(\.widgetFamily) private var family
    var body: some View {
        Group {
            if family == .accessoryRectangular { TrainingRectangular(s: entry.state) }
            else if let s = entry.state { TrainingSmall(s: s) } else { OpenAppView() }
        }.containerBackground(for: .widget) { Look.background }.widgetURL(Look.url("training"))
    }
}

struct DayWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "day", provider: Provider()) { DayView(entry: $0) }
            .configurationDisplayName("day.name").description("day.info").supportedFamilies([.systemMedium])
    }
}
struct FoodWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "food", provider: Provider()) { FoodView(entry: $0) }
            .configurationDisplayName("food.name").description("food.info").supportedFamilies([.systemSmall, .accessoryCircular])
    }
}
struct TrainingWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "training", provider: Provider()) { TrainingView(entry: $0) }
            .configurationDisplayName("training.name").description("training.info").supportedFamilies([.systemSmall, .accessoryRectangular])
    }
}

@main
struct DrMuskelWidgets: WidgetBundle {
    var body: some Widget { DayWidget(); FoodWidget(); TrainingWidget() }
}
