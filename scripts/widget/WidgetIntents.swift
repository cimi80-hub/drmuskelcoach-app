import AppIntents
import Foundation

/// Ein Tipp im Widget trägt das Lebensmittel ein. Die App übernimmt es beim nächsten Öffnen ins Tagebuch.
struct QuickAddIntent: AppIntent {
    static var title: LocalizedStringResource = "food.add"
    static var isDiscoverable = false
    @Parameter(title: "food.name") var food: String

    init() {}
    init(_ q: WidgetData.Quick) { food = (try? JSONEncoder().encode(q)).flatMap { String(data: $0, encoding: .utf8) } ?? "" }

    func perform() async throws -> some IntentResult {
        if let q = try? JSONDecoder().decode(WidgetData.Quick.self, from: Data(food.utf8)) { QuickEntry(q).save() }
        return .result()
    }
}

/// Nimmt den letzten Eintrag aus dem Widget zurück, solange die App ihn noch nicht übernommen hat.
struct UndoIntent: AppIntent {
    static var title: LocalizedStringResource = "food.undo"
    static var isDiscoverable = false
    func perform() async throws -> some IntentResult {
        QuickEntry.all().last?.remove()
        return .result()
    }
}
