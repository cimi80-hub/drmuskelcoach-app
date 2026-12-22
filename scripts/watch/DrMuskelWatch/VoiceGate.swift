import Foundation

/// Erkennt am Pegel, ob gesprochen wird und wann der Satz zu Ende ist. Reine Logik, unter Linux testbar (tools/watch-food).
struct VoiceGate {
    enum State { case waiting, speaking, done, silent }
    /// Pause, nach der ein Satz als beendet gilt („Reis … gekocht“ soll nicht abreißen)
    var pause = 1.4
    /// So lange wird auf das erste Wort gewartet
    var patience = 6.0
    /// Längste Aufnahme; hält die Tondatei klein genug für die Übertragung ans iPhone
    var longest = 12.0

    private(set) var state = State.waiting
    private var time = 0.0, loud = 0.0, quiet = 0.0
    private var floor = -35.0, low = 0.0, high = -160.0

    /// Pegel in dBFS (0 = voll ausgesteuert) für die letzten `dt` Sekunden
    mutating func feed(_ level: Double, _ dt: Double) -> State {
        guard state == .waiting || state == .speaking else { return state }
        let l = max(-90, min(0, level))
        time += dt
        low = min(low, l); high = max(high, l)
        // Grundgeräusch: fällt sofort, steigt langsam; höchstens -35, damit sofortiges Sprechen nicht als Geräusch gilt
        if state == .waiting { floor = min(-35, l < floor ? l : floor + 3 * dt) }
        let on = max(-48, floor + 10)
        if l >= on { loud += dt; quiet = 0 } else if l < on - 3 { quiet += dt; if state == .waiting { loud = 0 } }
        if state == .waiting && loud >= 0.2 { state = .speaking }
        if state == .speaking && quiet >= pause { state = .done }
        else if state == .speaking && time >= longest { state = .done }
        else if state == .waiting && time >= patience { state = high - low >= 20 ? .done : .silent } // leise gesprochen: lieber erkennen lassen
        return state
    }
}
