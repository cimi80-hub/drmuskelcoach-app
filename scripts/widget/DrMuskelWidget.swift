import SwiftUI
import WidgetKit

struct Entry: TimelineEntry { var date: Date; var state: DayState? }

struct Provider: TimelineProvider {
    /// Beispiel für die Widget-Auswahl, solange es noch keine eigenen Daten gibt
    static var sample: WidgetData {
        let de = Locale.preferredLanguages.first?.hasPrefix("de") ?? true, today = DayState.key(Date())
        return WidgetData(loc: de ? "de" : "en",
            t: de ? ["day": "Dein Tag", "due": "Heute dran", "left": "kcal übrig", "protein": "g Eiweiß", "go_training": "Training", "go_food": "Essen", "go_coach": "Coach", "go_voice": "Sprache", "go_search": "Suchen"]
                  : ["day": "Your day", "due": "Up today", "left": "kcal left", "protein": "g protein", "go_training": "Workout", "go_food": "Food", "go_coach": "Coach", "go_voice": "Voice", "go_search": "Search"],
            food: .init(day: today, kcal: 1240, p: 96, goalKcal: 2150, goalP: 156),
            training: .init(name: de ? "Brust & Trizeps" : "Chest & triceps", info: de ? "6 Übungen" : "6 exercises", dates: [today],
                            week: DayState.key(DayState.monday(Date())), weekText: de ? "2 von 3 Trainings" : "2 of 3 workouts", weekEmpty: ""),
            quick: [.init(fid: "1", name: "Skyr", amount: "250 g", grams: 250, unit: "g", kcal100: 63, p100: 11),
                    .init(fid: "2", name: de ? "Banane" : "Banana", amount: "120 g", grams: 120, unit: "g", kcal100: 93, p100: 1),
                    .init(fid: "3", name: de ? "Haferflocken" : "Rolled oats", amount: "60 g", grams: 60, unit: "g", kcal100: 370, p100: 13),
                    .init(fid: "4", name: de ? "Hähnchenbrust" : "Chicken breast", amount: "150 g", grams: 150, unit: "g", kcal100: 110, p100: 23)])
    }
    func placeholder(in context: Context) -> Entry { Entry(date: Date(), state: DayState(Self.sample, on: Date())) }
    func getSnapshot(in context: Context, completion: @escaping (Entry) -> Void) {
        let d = WidgetData.load() ?? (context.isPreview ? Self.sample : nil)
        completion(Entry(date: Date(), state: d.map { DayState($0, on: Date(), pending: context.isPreview ? [] : QuickEntry.all()) }))
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<Entry>) -> Void) {
        let now = Date()
        guard let d = WidgetData.load() else { completion(Timeline(entries: [Entry(date: now, state: nil)], policy: .never)); return }
        let pending = QuickEntry.all(), midnight = DayState.calendar.startOfDay(for: now)
        let days = [now] + (1...7).compactMap { DayState.calendar.date(byAdding: .day, value: $0, to: midnight) }
        completion(Timeline(entries: days.map { Entry(date: $0, state: DayState(d, on: $0, pending: pending)) }, policy: .atEnd))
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
    @Environment(\.widgetRenderingMode) private var mode
    @Environment(\.widgetFamily) private var family
    var body: some View {
        Group {
            if family == .accessoryCircular { FoodCircular(s: entry.state) }
            else if let s = entry.state { if family == .systemMedium { FoodMedium(s: s, fullColor: mode == .fullColor) } else { FoodSmall(s: s) } } else { OpenAppView() }
        }.containerBackground(for: .widget) { Look.background }.widgetURL(Look.url("today"))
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
            .configurationDisplayName("food.name").description("food.info").supportedFamilies([.systemMedium, .systemSmall, .accessoryCircular])
    }
}
struct TrainingWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "training", provider: Provider()) { TrainingView(entry: $0) }
            .configurationDisplayName("training.name").description("training.info").supportedFamilies([.systemSmall, .accessoryRectangular])
    }
}

/// Mikrofon für den Sperrbildschirm: öffnet die App direkt beim Zuhören
struct VoiceWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "voice", provider: Provider()) { _ in
            ZStack { AccessoryWidgetBackground(); Image(systemName: "mic.fill").font(.title2).widgetAccentable() }
                .accessibilityLabel(Text("voice.name")).containerBackground(for: .widget) { Color.clear }.widgetURL(Look.url("voice"))
        }
        .configurationDisplayName("voice.name").description("voice.info").supportedFamilies([.accessoryCircular])
    }
}

@main
struct DrMuskelWidgets: WidgetBundle {
    var body: some Widget { DayWidget(); FoodWidget(); TrainingWidget(); VoiceWidget() }
}
