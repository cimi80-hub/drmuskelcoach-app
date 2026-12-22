import SwiftUI
import WatchKit
import WatchConnectivity
import AVFoundation

/// Hält Tagebuch und Gespräch auf der Uhr, liest Fragen vor und schickt Einträge ans iPhone.
/// Die Übertragung läuft über transferUserInfo: Sie kommt auch an, wenn das iPhone gerade nicht erreichbar ist.
@MainActor
final class FoodStore: NSObject, ObservableObject {
    static let shared = FoodStore()
    @Published private(set) var dialog: FoodDialog?
    @Published private(set) var reply: DialogReply?
    @Published private(set) var entries: [DiaryEntry] = []
    /// nil = das iPhone hat noch nichts gemeldet; false = Lite-Version (Ernährung gehört zur Vollversion)
    @Published private(set) var allowed: Bool?
    private let defaults = UserDefaults.standard
    private let voice = Voice()
    private var loading: Task<FoodDialog?, Never>?
    private var outbox: [String]

    override init() {
        outbox = UserDefaults.standard.stringArray(forKey: "foodOutbox") ?? []
        allowed = UserDefaults.standard.object(forKey: "foodAllowed") as? Bool
        super.init()
    }

    var english: Bool { WorkoutManager.shared.english }
    func tx(_ de: String, _ en: String) -> String { english ? en : de }
    var blockedText: String {
        allowed == false ? tx("Ernährung gehört zur Vollversion. Du kannst sie in der iPhone-App freischalten.", "Nutrition is part of the full version. You can unlock it in the iPhone app.")
            : tx("Öffne einmal die iPhone-App, danach ist die Ernährung hier bereit.", "Open the iPhone app once, then nutrition is ready here.")
    }

    func connect() {
        guard WCSession.isSupported() else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    /// Lebensmittel laden (einmalig, im Hintergrund)
    func load() async -> FoodDialog? {
        if let d = dialog { d.english = english; return d }
        if loading == nil {
            loading = Task {
                let engine = await Task.detached(priority: .userInitiated) { () -> FoodEngine? in
                    guard let u = Bundle.main.url(forResource: "foods", withExtension: "json"), let data = try? Data(contentsOf: u) else { return nil }
                    return try? FoodEngine(data: data)
                }.value
                guard let engine else { return nil }
                engine.usage = defaults.dictionary(forKey: "foodUsage") as? [String: Int] ?? [:]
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
        if let raw = try? JSONEncoder().encode(e), let s = String(data: raw, encoding: .utf8) {
            outbox.append(s)
            defaults.set(outbox, forKey: "foodOutbox")
            flush()
        }
    }

    private func flush() {
        guard WCSession.isSupported(), WCSession.default.activationState == .activated, !outbox.isEmpty else { return }
        for s in outbox { WCSession.default.transferUserInfo(["food": s]) }
        outbox = []
        defaults.set(outbox, forKey: "foodOutbox")
    }

    // MARK: Gespräch in der Uhr-App
    var question: Bool { reply?.question ?? false }

    func hear(_ text: String) {
        guard allowed == true, let d = dialog else { return }
        d.english = english
        respond(d.handle(text))
    }
    func choose(_ f: Food) { if let d = dialog { respond(d.choose(f)) } }
    func stop() { voice.stop(); dialog?.cancel(); reply = nil }

    private func respond(_ r: DialogReply) {
        reply = r
        WKInterfaceDevice.current().play(r.question ? .notification : .success)
        let aloud = defaults.object(forKey: "foodVoice") as? Bool ?? true
        if aloud { voice.say(r.text, english: english) { [weak self] in if r.question { self?.listen(after: r) } } }
        else if r.question { Task { try? await Task.sleep(nanoseconds: 1_200_000_000); listen(after: r) } }
    }

    /// Diktat direkt nach der Frage öffnen
    private func listen(after r: DialogReply) {
        guard reply == r, question, WKApplication.shared().applicationState == .active else { return }
        WKApplication.shared().visibleInterfaceController?.presentTextInputController(withSuggestions: nil, allowedInputMode: .plain) { [weak self] res in
            guard let s = res?.first as? String, !s.isEmpty else { return }
            Task { @MainActor in self?.hear(s) }
        }
    }
}

extension FoodStore: WCSessionDelegate {
    nonisolated func session(_ session: WCSession, activationDidCompleteWith state: WCSessionActivationState, error: Error?) {
        let c = session.receivedApplicationContext["foodAllowed"] as? Bool
        let l = session.receivedApplicationContext["lang"] as? String
        Task { @MainActor in self.apply(c, l); self.flush() }
    }
    nonisolated func session(_ session: WCSession, didReceiveApplicationContext ctx: [String: Any]) {
        let c = ctx["foodAllowed"] as? Bool, l = ctx["lang"] as? String
        Task { @MainActor in self.apply(c, l) }
    }
    private func apply(_ c: Bool?, _ lang: String?) {
        if let c { allowed = c; defaults.set(c, forKey: "foodAllowed") }
        if let lang { WorkoutManager.shared.setLanguage(lang) }
    }
}

/// Liest Texte vor. „ambient“ richtet sich nach dem Lautlos-Modus; der Text steht immer auch auf dem Display.
@MainActor
final class Voice: NSObject, AVSpeechSynthesizerDelegate {
    private let synth = AVSpeechSynthesizer()
    private var done: (() -> Void)?
    override init() { super.init(); synth.delegate = self }

    func say(_ text: String, english: Bool, then: @escaping () -> Void) {
        stop()
        try? AVAudioSession.sharedInstance().setCategory(.ambient)
        done = then
        let u = AVSpeechUtterance(string: text.replacingOccurrences(of: " kcal", with: english ? " calories" : " Kalorien"))
        u.voice = AVSpeechSynthesisVoice(language: english ? "en-US" : "de-DE")
        synth.speak(u)
    }
    func stop() { done = nil; synth.stopSpeaking(at: .immediate) }
    nonisolated func speechSynthesizer(_ s: AVSpeechSynthesizer, didFinish u: AVSpeechUtterance) {
        Task { @MainActor in let d = self.done; self.done = nil; d?() }
    }
}
