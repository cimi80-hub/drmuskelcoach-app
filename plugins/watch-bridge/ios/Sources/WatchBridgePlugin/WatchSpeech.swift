import Foundation
import Speech
import UIKit

/// Macht aus einer kurzen Aufnahme der Uhr Text. Nur auf dem iPhone selbst (requiresOnDeviceRecognition):
/// Die Aufnahme geht an keinen Server und wird sofort wieder gelöscht.
final class WatchSpeech {
    static let shared = WatchSpeech()
    private var task: SFSpeechRecognitionTask?
    private var recognizer: SFSpeechRecognizer?
    private var asking = false
    private static let words = [
        "de": ["Reis gekocht", "Hähnchenbrust", "Hähnchenbrust gegrillt", "Putenbrust", "Skyr", "Magerquark", "Hüttenkäse", "Haferflocken", "Nudeln", "Kartoffeln", "Süßkartoffel",
               "Rinderhack", "Lachs", "Thunfisch", "Ei", "Eier", "Vollkornbrot", "Brötchen", "Banane", "Apfel", "Mandeln", "Erdnussbutter", "Proteinshake", "Döner", "Gramm", "Milliliter",
               "Portion", "roh", "gekocht", "Korrektur", "Abbrechen", "Fertig"],
        "en": ["cooked rice", "chicken breast", "turkey breast", "skyr", "low-fat quark", "cottage cheese", "oats", "pasta", "potatoes", "sweet potato", "ground beef", "salmon", "tuna",
               "eggs", "banana", "almonds", "peanut butter", "protein shake", "grams", "millilitres", "serving", "cancel"],
    ]

    /// Antwort an die Uhr: „text“ (leer = nichts verstanden) oder „error“: auth, device, busy, failed
    func recognize(_ audio: Data, lang: String, reply: @escaping ([String: Any]) -> Void) {
        DispatchQueue.main.async {
            switch SFSpeechRecognizer.authorizationStatus() {
            case .authorized: self.run(audio, lang == "en" ? "en" : "de", reply)
            case .notDetermined: self.askWhenActive(); reply(["error": "auth"])
            default: reply(["error": "auth"])
            }
        }
    }

    /// Die Erlaubnis kann nur gefragt werden, wenn die App auf dem iPhone offen ist
    private func askWhenActive() {
        if UIApplication.shared.applicationState == .active { SFSpeechRecognizer.requestAuthorization { _ in }; return }
        if asking { return }
        asking = true
        var token: NSObjectProtocol?
        token = NotificationCenter.default.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { _ in
            if let t = token { NotificationCenter.default.removeObserver(t) }
            token = nil
            self.asking = false
            SFSpeechRecognizer.requestAuthorization { _ in }
        }
    }

    private func run(_ audio: Data, _ lang: String, _ reply: @escaping ([String: Any]) -> Void) {
        guard let r = SFSpeechRecognizer(locale: Locale(identifier: lang == "en" ? "en-US" : "de-DE")), r.supportsOnDeviceRecognition else { reply(["error": "device"]); return }
        guard r.isAvailable else { reply(["error": "busy"]); return }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("uhr-\(UUID().uuidString).m4a")
        do { try audio.write(to: url, options: .completeFileProtectionUntilFirstUserAuthentication) } catch { reply(["error": "failed"]); return }

        task?.cancel()
        recognizer = r
        var open = true
        var background = UIBackgroundTaskIdentifier.invalid
        let finish: ([String: Any]) -> Void = { answer in
            DispatchQueue.main.async {
                guard open else { return }
                open = false
                try? FileManager.default.removeItem(at: url)
                reply(answer)
                if background != .invalid { UIApplication.shared.endBackgroundTask(background); background = .invalid }
            }
        }
        background = UIApplication.shared.beginBackgroundTask(withName: "Uhr-Spracherkennung") { finish(["error": "failed"]) }

        let q = SFSpeechURLRecognitionRequest(url: url)
        q.requiresOnDeviceRecognition = true
        q.shouldReportPartialResults = false
        q.taskHint = .dictation
        q.contextualStrings = Self.words[lang] ?? []
        task = r.recognitionTask(with: q) { result, error in
            if let t = result, t.isFinal { finish(["text": t.bestTranscription.formattedString]) }
            else if let e = error as NSError? {
                // 1110: keine Sprache in der Aufnahme
                finish(e.code == 1110 ? ["text": ""] : ["error": "failed"])
            }
        }
    }
}
