"""Spracherkennungs-Plugin: nach dem Zuhören die Audio-Sitzung wieder auf Wiedergabe stellen,
sonst bleibt das iPhone im Aufnahme-Modus und die Coach-Stimme ist stumm."""
import glob, sys
fs=glob.glob('node_modules/@capacitor-community/speech-recognition/ios/Sources/*/SpeechRecognition.swift')
if not fs: print('Plugin nicht gefunden'); sys.exit(0)
p=fs[0]; s=open(p).read()
if 'mcRestoreAudio' in s: print('schon gepatcht'); sys.exit(0)
helper='''
    private func mcRestoreAudio() {
        let s = AVAudioSession.sharedInstance()
        try? s.setActive(false, options: .notifyOthersOnDeactivation)
        try? s.setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
        try? s.setActive(true)
    }

    @objc func stop(_ call: CAPPluginCall) {'''
assert '    @objc func stop(_ call: CAPPluginCall) {' in s
s=s.replace('    @objc func stop(_ call: CAPPluginCall) {',helper,1)
old='''            if let engine = self.audioEngine, engine.isRunning {
                engine.stop()
                self.recognitionRequest?.endAudio()
                self.notifyListeners("listeningState", data: ["status": "stopped"])
            }
            call.resolve()'''
assert old in s
s=s.replace(old,'''            if let engine = self.audioEngine, engine.isRunning {
                engine.stop()
                engine.inputNode.removeTap(onBus: 0)
                self.recognitionRequest?.endAudio()
                self.notifyListeners("listeningState", data: ["status": "stopped"])
            }
            self.recognitionTask?.cancel()
            self.recognitionTask = nil
            self.recognitionRequest = nil
            self.mcRestoreAudio()
            call.resolve()''',1)
n=s.count('self.notifyListeners("listeningState", data: ["status": "stopped"])\n                        self.recognitionTask = nil')
s=s.replace('self.notifyListeners("listeningState", data: ["status": "stopped"])\n                        self.recognitionTask = nil','self.notifyListeners("listeningState", data: ["status": "stopped"])\n                        self.mcRestoreAudio()\n                        self.recognitionTask = nil')
s=s.replace('                    self.notifyListeners("listeningState", data: ["status": "stopped"])\n                    call.reject(error!.localizedDescription)','                    self.notifyListeners("listeningState", data: ["status": "stopped"])\n                    self.mcRestoreAudio()\n                    call.reject(error!.localizedDescription)')
# Kein Voice Processing (Rauschunterdrückung) am inputNode: damit blieb die Spracheingabe in der iPhone-App taub, in der Web-App ging sie
s=s.replace('self.recognitionRequest?.shouldReportPartialResults = partialResults','self.recognitionRequest?.shouldReportPartialResults = partialResults\n            self.recognitionRequest?.taskHint = .dictation',1)

def tausch(alt, neu):
    global s
    assert s.count(alt)==1, (s.count(alt), alt[:90])
    s=s.replace(alt, neu)
# Auf dem iPhone selbst erkennen, wenn die Sprache geladen ist – wie bei der Uhr, ohne Server
tausch('.taskHint = .dictation', '''.taskHint = .dictation
            if self.speechRecognizer?.supportsOnDeviceRecognition == true { self.recognitionRequest?.requiresOnDeviceRecognition = true }
            let mcRequest = self.recognitionRequest
            let mcEngine = self.audioEngine
            self.mcPeak = 0; self.mcBuffers = 0; self.mcRestarts = 0; self.mcError = ""
            if self.speechRecognizer?.isAvailable != true { self.mcError = "recognizer-unavailable" }''')
# Späte Rückmeldungen einer beendeten Aufnahme dürfen die nächste nicht abbrechen; Fehler melden statt verschlucken
tausch('resultHandler: { (result, error) in\n', '''resultHandler: { (result, error) in
                guard let mcRequest = mcRequest, self.recognitionRequest === mcRequest else { return }
                if let e = error as NSError? { self.mcError = "\\(e.domain) \\(e.code)"; self.mcReport() }
''')
tausch('''            inputNode.installTap(onBus: 0, bufferSize: 1024, format: format) { (buffer: AVAudioPCMBuffer, _: AVAudioTime) in
                self.recognitionRequest?.append(buffer)
            }
''', '''            inputNode.installTap(onBus: 0, bufferSize: 1024, format: format) { (buffer: AVAudioPCMBuffer, _: AVAudioTime) in
                self.mcAppend(buffer, mcRequest)
            }
            // Stellt die Webansicht den Ton um, hält iOS die Aufnahme still an: dann höchstens zweimal neu starten
            if let o = self.mcObserver { NotificationCenter.default.removeObserver(o) }
            self.mcObserver = NotificationCenter.default.addObserver(forName: .AVAudioEngineConfigurationChange, object: mcEngine, queue: .main) { [weak self] _ in
                guard let self = self, let engine = mcEngine, let request = mcRequest, self.recognitionRequest === request, !engine.isRunning, self.mcRestarts < 2 else { return }
                self.mcRestarts += 1
                engine.inputNode.removeTap(onBus: 0)
                try? audioSession.setCategory(.playAndRecord, mode: .default, options: .defaultToSpeaker)
                try? audioSession.setActive(true)
                let f = engine.inputNode.outputFormat(forBus: 0)
                guard f.sampleRate > 0, f.channelCount > 0 else { self.mcError = "no-input"; return }
                engine.inputNode.installTap(onBus: 0, bufferSize: 1024, format: f) { (buffer: AVAudioPCMBuffer, _: AVAudioTime) in self.mcAppend(buffer, request) }
                engine.prepare()
                do { try engine.start() } catch { self.mcError = "restart-failed" }
            }
''')
tausch('    private func mcRestoreAudio() {', '''    private var mcPeak: Float = 0
    private var mcBuffers = 0
    private var mcRestarts = 0
    private var mcError = ""
    private var mcObserver: NSObjectProtocol?

    private func mcAppend(_ buffer: AVAudioPCMBuffer, _ request: SFSpeechAudioBufferRecognitionRequest?) {
        request?.append(buffer)
        mcBuffers += 1
        if let d = buffer.floatChannelData?[0] { for i in stride(from: 0, to: Int(buffer.frameLength), by: 8) { mcPeak = max(mcPeak, abs(d[i])) } }
    }

    /// Messwerte zur letzten Aufnahme für die Webseite (kein Ton, kein Text): kam Ton an, gab es einen Fehler?
    private func mcReport() {
        notifyListeners("mcDiag", data: ["peak": mcPeak, "buffers": mcBuffers, "restarts": mcRestarts, "error": mcError])
    }

    private func mcRestoreAudio() {''')
tausch('''        DispatchQueue.global(qos: DispatchQoS.QoSClass.default).async {
            if let engine''', '''        DispatchQueue.global(qos: DispatchQoS.QoSClass.default).async {
            self.mcReport()
            if let engine''')
open(p,'w').write(s); print('Spracherkennung gepatcht', n, s.count('mcRestoreAudio()'))
