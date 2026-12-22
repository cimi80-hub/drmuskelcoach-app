import SwiftUI
import WatchKit
import AVFoundation

/// Hält Tagebuch und Gespräch auf der Uhr, liest Fragen vor und schickt Einträge ans iPhone.
@MainActor
final class FoodStore: NSObject, ObservableObject {
    static let shared = FoodStore()
    @Published private(set) var dialog: FoodDialog?
    @Published private(set) var reply: DialogReply?
    /// Zuletzt verstandener Text – so sieht man, ob das Diktat richtig lag
    @Published private(set) var heard = ""
    /// Verstandene Posten, solange noch etwas fehlt (dann ist nichts davon gespeichert)
    @Published private(set) var pending: [FoodItem] = []
    /// Gerade gespeichert: zeigt die Bestätigung mit „Rückgängig“
    @Published private(set) var saved: [DiaryEntry] = []
    /// Eingabe wurde ohne Text geschlossen, etwa weil das Diktat ausgefallen ist
    @Published private(set) var missed = false
    @Published private(set) var entries: [DiaryEntry] = []
    /// nil = das iPhone hat noch nichts gemeldet; false = Lite-Version (Ernährung gehört zur Vollversion)
    @Published private(set) var allowed: Bool?
    private let defaults = UserDefaults.standard
    private let voice = Voice()
    private var loading: Task<FoodDialog?, Never>?

    override init() {
        allowed = UserDefaults.standard.object(forKey: "foodAllowed") as? Bool
        super.init()
    }

    var english: Bool { WorkoutManager.shared.english }
    func tx(_ de: String, _ en: String) -> String { english ? en : de }
    var blockedText: String {
        allowed == false ? tx("Ernährung gehört zur Vollversion. Du kannst sie in der iPhone-App freischalten.", "Nutrition is part of the full version. You can unlock it in the iPhone app.")
            : tx("Öffne einmal die iPhone-App, danach ist die Ernährung hier bereit.", "Open the iPhone app once, then nutrition is ready here.")
    }

    func setAllowed(_ a: Bool) { allowed = a; defaults.set(a, forKey: "foodAllowed") }

    /// Lebensmittel laden (einmalig, im Hintergrund)
    func load() async -> FoodDialog? {
        if let d = dialog { d.english = english; return d }
        if loading == nil {
            loading = Task {
                let engine = await Task.detached(priority: .userInitiated) { () -> FoodEngine? in
                    guard let u = Bundle.main.url(forResource: "foods", withExtension: "json"), let data = try? Data(contentsOf: u) else { return nil }
                    guard let e = try? FoodEngine(data: data) else { return nil }
                    _ = e.common
                    return e
                }.value
                guard let engine else { return nil }
                engine.usage = defaults.dictionary(forKey: "foodUsage") as? [String: Int] ?? [:]
                engine.last = defaults.dictionary(forKey: "foodLast") as? [String: Double] ?? [:]
                let d = FoodDialog(engine: engine)
                if let raw = defaults.data(forKey: "foodEntries"), let list = try? JSONDecoder().decode([DiaryEntry].self, from: raw) { d.entries = list }
                d.onChange = { [weak self] e in MainActor.assumeIsolated { self?.changed(e) } }
                return d
            }
        }
        let d = await loading?.value
        d?.english = english
        dialog = d
        refresh()
        return d
    }

    private var today: String { FoodDialog.dateKey(Date()) }
    func refresh() {
        guard let d = dialog else { return }
        let from = FoodDialog.dateKey(Date().addingTimeInterval(-86400))
        d.entries.removeAll { $0.date < from }
        entries = d.entries.filter { $0.date == today }.reversed()
    }

    private func changed(_ e: DiaryEntry) {
        guard let d = dialog else { return }
        refresh()
        if let raw = try? JSONEncoder().encode(d.entries) { defaults.set(raw, forKey: "foodEntries") }
        defaults.set(d.engine.usage, forKey: "foodUsage")
        defaults.set(d.engine.last, forKey: "foodLast")
        if let raw = try? JSONEncoder().encode(e), let s = String(data: raw, encoding: .utf8) {
            PhoneLink.shared.send("food", s)
        }
    }

    // MARK: Gespräch in der Uhr-App
    var question: Bool { reply?.question ?? false }

    func hear(_ text: String) {
        heard = text
        run(aloud: true) { $0.handle(text) }
    }
    /// Angetippt: mit dieser Menge speichern
    func pick(_ f: Food, _ grams: Double) { heard = ""; run { $0.addPicked(f, grams) } }
    func setItem(_ i: Int, food: Food?, grams: Double) { run { $0.setItem(i, food: food, grams: grams) } }
    func dropItem(_ i: Int) { run { $0.dropItem(i) } }
    func undo() {
        dialog?.undo()
        reset()
        reply = DialogReply(text: tx("Rückgängig gemacht.", "Undone."), question: false)
        WKInterfaceDevice.current().play(.click)
    }
    /// Zurück zur Auswahl
    func reset() { voice.stop(); dialog?.cancel(); reply = nil; heard = ""; pending = []; saved = []; missed = false }
    func stop() { reset() }
    /// Nutzer ist gerade in einer Unteransicht (Menge, Alle, Heute)
    var browsing = false
    func setMissed(_ m: Bool) { if missed != m { missed = m } }

    /// Vorgelesen wird nur nach dem Sprechen; beim Antippen reichen Vibration und Anzeige
    private func run(aloud: Bool = false, _ step: (FoodDialog) -> DialogReply) {
        voice.stop()
        guard allowed == true, let d = dialog else { return }
        d.english = english
        d.review = true
        let r = step(d)
        reply = r
        missed = false
        pending = d.current == nil ? [] : d.queue
        saved = r.question ? [] : d.entries.filter { d.savedIds.contains($0.id) }
        WKInterfaceDevice.current().play(r.question ? .notification : .success)
        if aloud { speak(r.text) }
    }
    private func speak(_ t: String) {
        if defaults.object(forKey: "foodVoice") as? Bool ?? true { voice.say(t, english: english) }
    }
    /// Beim Öffnen der Ernährung
    func greet() { if allowed == true, dialog != nil, reply == nil { speak(tx("Was hast du gegessen?", "What did you eat?")) } }
    func quiet() { voice.stop() }
}

/// Liest Texte vor, auch im Lautlos-Modus: Abschalten geht über „Fragen vorlesen“. Der Text steht immer auch auf dem Display.
@MainActor
final class Voice: NSObject, AVSpeechSynthesizerDelegate {
    private let synth = AVSpeechSynthesizer()
    private var next: Task<Void, Never>?
    override init() { super.init(); synth.delegate = self }

    func say(_ text: String, english: Bool) {
        stop()
        let u = AVSpeechUtterance(string: text.replacingOccurrences(of: " kcal", with: english ? " calories" : " Kalorien"))
        u.voice = AVSpeechSynthesisVoice(language: english ? "en-US" : "de-DE")
        next = Task {
            // Das Diktat gibt den Ton erst kurz nach dem Schließen frei
            try? await Task.sleep(nanoseconds: 600_000_000)
            for _ in 0..<4 where !Task.isCancelled {
                do {
                    let s = AVAudioSession.sharedInstance()
                    try s.setCategory(.playback, mode: .voicePrompt, options: .duckOthers)
                    try s.setActive(true)
                    break
                } catch { try? await Task.sleep(nanoseconds: 400_000_000) }
            }
            if !Task.isCancelled { synth.speak(u) }
        }
    }
    func stop() {
        next?.cancel()
        next = nil
        if synth.isSpeaking { synth.stopSpeaking(at: .immediate) }
    }
    /// Musik wieder in normaler Lautstärke
    private func release() {
        if !synth.isSpeaking { try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation) }
    }
    nonisolated func speechSynthesizer(_ s: AVSpeechSynthesizer, didFinish u: AVSpeechUtterance) { Task { @MainActor in self.release() } }
    nonisolated func speechSynthesizer(_ s: AVSpeechSynthesizer, didCancel u: AVSpeechUtterance) { Task { @MainActor in self.release() } }
}
