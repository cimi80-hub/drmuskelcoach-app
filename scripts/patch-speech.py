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
# Störgeräusche (z. B. Fernseher) unterdrücken: Apples Sprach-Verarbeitung (Echo- und Rauschunterdrückung) einschalten
s=s.replace('try audioSession.setMode(AVAudioSession.Mode.default)','try audioSession.setMode(AVAudioSession.Mode.voiceChat)',1)
old='''            let inputNode: AVAudioInputNode = self.audioEngine!.inputNode
            let format: AVAudioFormat = inputNode.outputFormat(forBus: 0)'''
assert old in s
s=s.replace(old,'''            let inputNode: AVAudioInputNode = self.audioEngine!.inputNode
            if #available(iOS 13.0, *) { try? inputNode.setVoiceProcessingEnabled(true) }
            let format: AVAudioFormat = inputNode.outputFormat(forBus: 0)''',1)
s=s.replace('self.recognitionRequest?.shouldReportPartialResults = partialResults','self.recognitionRequest?.shouldReportPartialResults = partialResults\n            self.recognitionRequest?.taskHint = .dictation',1)
open(p,'w').write(s); print('Spracherkennung gepatcht', n, s.count('mcRestoreAudio()'))
