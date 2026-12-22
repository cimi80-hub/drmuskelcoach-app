import AppIntents

/// „Hey Siri, Ernährung in Muskel Coach“ – Siri fragt nach Essen und fehlenden Mengen und speichert.
/// Siri entscheidet selbst, ob gesprochen oder nur angezeigt wird (Siri-Einstellungen, Lautlos-Modus).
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
        let store = FoodStore.shared
        PhoneLink.shared.connect()
        guard store.allowed == true else { return .result(dialog: IntentDialog(stringLiteral: store.blockedText)) }
        guard let d = await store.load() else {
            return .result(dialog: IntentDialog(stringLiteral: store.tx("Die Lebensmittel konnten nicht geladen werden.", "The foods could not be loaded.")))
        }
        d.cancel()
        d.review = false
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

struct FoodShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: LogFoodIntent(),
                    phrases: ["Ernährung in \(.applicationName)", "Ernährung \(.applicationName)", "\(.applicationName) Ernährung",
                              "Essen eintragen in \(.applicationName)", "Mahlzeit eintragen in \(.applicationName)",
                              "Ernährung mit \(.applicationName)", "Essen in \(.applicationName)", "Essen mit \(.applicationName)", "\(.applicationName) Essen"],
                    shortTitle: "Ernährung", systemImageName: "fork.knife")
    }
}
