import AVFoundation

/// Nimmt eine Antwort auf und hört bei Stille von selbst auf. Das Diktat von watchOS lässt sich nicht ohne „Fertig“ beenden,
/// und eine Spracherkennung für Apps gibt es auf der Uhr nicht: Den Text macht deshalb das iPhone (WatchSpeech.swift).
@MainActor
final class FoodEar {
    enum Result { case sound(Data), silence, denied, failed }
    private var busy = false
    private var enough = false

    /// Nutzer tippt: nicht auf die Pause warten
    func finish() { enough = true }

    func listen(ready: () -> Void) async -> Result {
        guard await AVAudioApplication.requestRecordPermission() else { return .denied }
        // Eine gerade abgebrochene Aufnahme gibt das Mikrofon erst frei
        while busy && !Task.isCancelled { try? await Task.sleep(nanoseconds: 50_000_000) }
        if Task.isCancelled { return .silence }
        busy = true
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("antwort-\(UUID().uuidString).m4a")
        var recorder: AVAudioRecorder?
        defer {
            recorder?.stop()
            try? FileManager.default.removeItem(at: url)
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
            busy = false
        }
        do {
            let s = AVAudioSession.sharedInstance()
            try s.setCategory(.record, mode: .default)
            try s.setActive(true)
            let r = try AVAudioRecorder(url: url, settings: [AVFormatIDKey: Int(kAudioFormatMPEG4AAC), AVSampleRateKey: 16000.0,
                                                             AVNumberOfChannelsKey: 1, AVEncoderBitRateKey: 24000])
            r.isMeteringEnabled = true
            guard r.record() else { return .failed }
            recorder = r
        } catch { return .failed }
        enough = false
        ready()
        var gate = VoiceGate(), last = Date()
        while !enough {
            try? await Task.sleep(nanoseconds: 100_000_000)
            guard !Task.isCancelled, let r = recorder, r.isRecording else { return .silence }
            r.updateMeters()
            let now = Date()
            let state = gate.feed(Double(r.averagePower(forChannel: 0)), now.timeIntervalSince(last))
            last = now
            if state == .silent { return .silence }
            if state == .done { break }
        }
        recorder?.stop()
        guard let d = try? Data(contentsOf: url), !d.isEmpty else { return .failed }
        return .sound(d)
    }
}
