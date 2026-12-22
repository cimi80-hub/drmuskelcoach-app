import AppIntents
import Foundation

/// „Hey Siri, Ernährung in Dr. Muskel Coach“ auf dem iPhone. Gleiche Erkennung wie auf der Uhr (FoodEngine);
/// die Einträge gehen in denselben Posteingang wie die von der Uhr und landen beim Öffnen der App im Tagebuch.
@available(iOS 17.0, *)
@MainActor
final class SiriFood {
    static let shared = SiriFood()
    private let defaults = UserDefaults.standard
    private var dialog: FoodDialog?

    private var english: Bool { defaults.string(forKey: "siriLang") == "en" }
    func tx(_ de: String, _ en: String) -> String { english ? en : de }

    /// nil = freigeschaltet; sonst der Grund, warum es gerade nicht geht. Freischaltung und Sprache meldet das Watch-Plugin.
    var blocked: String? {
        switch defaults.object(forKey: "siriFoodAllowed") as? Bool {
        case true?: return nil
        case false?: return tx("Ernährung gehört zur Vollversion. Du kannst sie in der App freischalten.", "Nutrition is part of the full version. You can unlock it in the app.")
        case nil: return tx("Öffne einmal die App, danach ist die Ernährung mit Siri bereit.", "Open the app once, then nutrition is ready with Siri.")
        }
    }

    func load() async -> FoodDialog? {
        if let d = dialog { d.english = english; return d }
        let engine = await Task.detached(priority: .userInitiated) { () -> FoodEngine? in
            guard let u = Bundle.main.url(forResource: "foods", withExtension: "json"), let data = try? Data(contentsOf: u) else { return nil }
            return try? FoodEngine(data: data)
        }.value
        guard let engine else { return nil }
        engine.usage = defaults.dictionary(forKey: "siriFoodUsage") as? [String: Int] ?? [:]
        let d = FoodDialog(engine: engine)
        d.english = english
        if let raw = defaults.data(forKey: "siriFoodEntries"), let list = try? JSONDecoder().decode([DiaryEntry].self, from: raw) {
            let from = FoodDialog.dateKey(Date().addingTimeInterval(-86400))
            d.entries = list.filter { $0.date >= from }
        }
        d.onChange = { [weak self] e in MainActor.assumeIsolated { self?.changed(e) } }
        dialog = d
        return d
    }

    private func changed(_ e: DiaryEntry) {
        guard let d = dialog else { return }
        if let raw = try? JSONEncoder().encode(d.entries) { defaults.set(raw, forKey: "siriFoodEntries") }
        defaults.set(d.engine.usage, forKey: "siriFoodUsage")
        guard let raw = try? JSONEncoder().encode(e), let s = String(data: raw, encoding: .utf8) else { return }
        defaults.set((defaults.stringArray(forKey: "watchFoodInbox") ?? []) + [s], forKey: "watchFoodInbox")
        NotificationCenter.default.post(name: Notification.Name("SiriFoodAdded"), object: nil)
    }
}

@available(iOS 17.0, *)
struct LogFoodIntent: AppIntent {
    static var title: LocalizedStringResource = "Ernährung eintragen"
    static var description = IntentDescription("Mahlzeit oder Snack per Sprache speichern")
    static var openAppWhenRun = false

    @Parameter(title: "Essen", requestValueDialog: "Was hast du gegessen?")
    var meal: String

    @Parameter(title: "Antwort")
    var answer: String?

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let store = SiriFood.shared
        if let why = store.blocked { return .result(dialog: IntentDialog(stringLiteral: why)) }
        guard let d = await store.load() else {
            return .result(dialog: IntentDialog(stringLiteral: store.tx("Die Lebensmittel konnten nicht geladen werden.", "The foods could not be loaded.")))
        }
        d.cancel()
        var r = d.handle(meal)
        var turns = 0
        while r.question && turns < 12 {
            let a: String? = try await $answer.requestValue(IntentDialog(stringLiteral: r.text))
            r = d.handle(a ?? "")
            turns += 1
        }
        d.cancel()
        return .result(dialog: IntentDialog(stringLiteral: r.text))
    }
}

@available(iOS 17.0, *)
struct FoodShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: LogFoodIntent(),
                    phrases: ["Ernährung in \(.applicationName)", "Ernährung \(.applicationName)", "\(.applicationName) Ernährung",
                              "Essen eintragen in \(.applicationName)", "Mahlzeit eintragen in \(.applicationName)",
                              "Ernährung mit \(.applicationName)", "Essen in \(.applicationName)", "Essen mit \(.applicationName)", "\(.applicationName) Essen"],
                    shortTitle: "Ernährung", systemImageName: "fork.knife")
    }
}
