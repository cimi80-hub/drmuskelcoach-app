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

    /// Text aus dem Eingabefeld von watchOS
    func hear(_ text: String) {
        hush()
        heard = text
        guard let r = step({ $0.handle(text) }) else { return }
        if r.question && handsFree { talk(r.text) } else { speak(r.text) }
    }

    // MARK: Gespräch ohne Tippen: fragen, zuhören, nachfragen, speichern
    enum Mic { case off, listening, thinking }
    @Published private(set) var mic = Mic.off
    /// Warum das Zuhören nicht geht; Antippen und Eingabefeld bleiben
    @Published private(set) var note = ""
    private let ear = FoodEar()
    private var talking: Task<Void, Never>?
    private var micWorks = true
    private var handsFree: Bool { micWorks && defaults.object(forKey: "foodAuto") as? Bool ?? true }

    /// Knopf „Sprechen“: auch nach einem Problem neu versuchen
    func talkNow() { micWorks = true; talk(nil) }
    func finishListening() { ear.finish() }

    private func talk(_ question: String?) {
        hush()
        note = ""; missed = false
        talking = Task { await conversation(question) }
    }

    private func conversation(_ first: String?) async {
        var say = first, misses = 0
        while !Task.isCancelled {
            if let s = say, voiceOn { await voice.sayAndWait(s, english: english) }
            if Task.isCancelled { return }
            let got = await ear.listen { mic = .listening; WKInterfaceDevice.current().play(.start) }
            if Task.isCancelled { return }
            var text = ""
            switch got {
            case .sound(let d):
                mic = .thinking
                WKInterfaceDevice.current().play(.stop)
                let answer = await PhoneLink.shared.transcribe(d, lang: english ? "en" : "de")
                if Task.isCancelled { return }
                switch answer {
                case .text(let t): text = t.trimmingCharacters(in: .whitespacesAndNewlines)
                case .problem(let p): stopTalking(problem(p)); return
                }
            case .silence: stopTalking(""); missed = pending.isEmpty; return
            case .denied: stopTalking(tx("Mikrofon ist aus. Erlaube es auf der Uhr unter Einstellungen > Datenschutz.", "Microphone is off. Allow it on the watch under Settings > Privacy.")); return
            case .failed: stopTalking(tx("Das Mikrofon ist gerade nicht frei.", "The microphone is busy right now.")); return
            }
            mic = .off
            if text.isEmpty {
                misses += 1
                if misses > 1 { missed = pending.isEmpty; return }
                say = tx("Das habe ich nicht verstanden. Bitte noch einmal.", "I didn't catch that. Please say it again.")
                continue
            }
            heard = text
            guard let r = step({ $0.handle(text) }) else { return }
            if r.retry {
                misses += 1
                if misses > 1 { speak(r.text); return }
            } else if !r.question { speak(r.text); return }
            else { misses = 0 }
            say = r.text
        }
    }
    private func stopTalking(_ why: String) { mic = .off; note = why; if !why.isEmpty { micWorks = false } }
    private func problem(_ p: String) -> String {
        switch p {
        case "auth": return tx("Öffne kurz die iPhone-App und erlaube die Spracherkennung.", "Open the iPhone app and allow speech recognition.")
        case "device": return tx("Dein iPhone hat für diese Sprache noch keine Offline-Erkennung.", "Your iPhone has no offline recognition for this language yet.")
        case "weg": return tx("Zum Zuhören muss dein iPhone in der Nähe sein.", "Your iPhone needs to be nearby for listening.")
        default: return tx("Das iPhone konnte die Aufnahme nicht erkennen.", "The iPhone could not recognise the recording.")
        }
    }
    /// Zuhören und Vorlesen sofort beenden, etwa weil etwas angetippt wurde
    func hush() { talking?.cancel(); talking = nil; ear.finish(); voice.stop(); mic = .off }

    /// Angetippt: mit dieser Menge speichern
    func pick(_ f: Food, _ grams: Double) { hush(); heard = ""; step { $0.addPicked(f, grams) } }
    func setItem(_ i: Int, food: Food?, grams: Double) { hush(); step { $0.setItem(i, food: food, grams: grams) } }
    func dropItem(_ i: Int) { hush(); step { $0.dropItem(i) } }
    func undo() {
        dialog?.undo()
        reset()
        reply = DialogReply(text: tx("Rückgängig gemacht.", "Undone."), question: false)
        WKInterfaceDevice.current().play(.click)
    }
    /// Zurück zur Auswahl
    func reset() { hush(); note = ""; dialog?.cancel(); reply = nil; heard = ""; pending = []; saved = []; missed = false }
    func stop() { reset() }
    /// Nutzer ist gerade in einer Unteransicht (Menge, Alle, Heute)
    var browsing = false
    func setMissed(_ m: Bool) { if missed != m { missed = m } }

    /// Ein Schritt im Dialog. Vorgelesen wird nur nach dem Sprechen; beim Antippen reichen Vibration und Anzeige
    @discardableResult
    private func step(_ act: (FoodDialog) -> DialogReply) -> DialogReply? {
        guard allowed == true, let d = dialog else { return nil }
        d.english = english
        d.review = true
        let r = act(d)
        reply = r
        missed = false
        pending = d.current == nil ? [] : d.queue
        saved = r.question ? [] : d.entries.filter { d.savedIds.contains($0.id) }
        WKInterfaceDevice.current().play(r.question ? .notification : .success)
        return r
    }
    private var voiceOn: Bool { defaults.object(forKey: "foodVoice") as? Bool ?? true }
    private func speak(_ t: String) { if voiceOn { voice.say(t, english: english) } }
    /// Beim Öffnen der Ernährung: fragen und gleich zuhören
    func greet() {
        guard allowed == true, dialog != nil, reply == nil else { return }
        let q = tx("Was hast du gegessen?", "What did you eat?")
        if handsFree { talk(q) } else { speak(q) }
    }
    func quiet() { hush() }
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
    /// Vorlesen und warten, bis der Satz zu Ende ist
    func sayAndWait(_ text: String, english: Bool) async {
        say(text, english: english)
        await next?.value
        try? await Task.sleep(nanoseconds: 200_000_000)
        var n = 0
        while synth.isSpeaking && n < 200 && !Task.isCancelled { try? await Task.sleep(nanoseconds: 100_000_000); n += 1 }
        // Ton ist erst nach release() frei für das Mikrofon
        if !Task.isCancelled { try? await Task.sleep(nanoseconds: 300_000_000) }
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
