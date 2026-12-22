import Foundation
import WatchConnectivity

/// Verbindung zum iPhone. Einträge gehen über transferUserInfo: Sie kommen auch an, wenn das iPhone erst später wieder in der Nähe ist.
@MainActor
final class PhoneLink: NSObject {
    static let shared = PhoneLink()
    private let defaults = UserDefaults.standard
    private var outbox: [[String: String]]

    override init() {
        outbox = UserDefaults.standard.array(forKey: "outbox") as? [[String: String]] ?? []
        super.init()
    }

    func connect() {
        guard WCSession.isSupported() else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    /// kind: „food“ oder „workout“
    func send(_ kind: String, _ json: String) {
        outbox.append([kind: json])
        defaults.set(outbox, forKey: "outbox")
        flush()
    }

    fileprivate func flush() {
        guard WCSession.isSupported(), WCSession.default.activationState == .activated, !outbox.isEmpty else { return }
        for o in outbox { WCSession.default.transferUserInfo(o) }
        outbox = []
        defaults.set(outbox, forKey: "outbox")
    }

    fileprivate func apply(_ c: Context) {
        if let l = c.lang { WorkoutManager.shared.setLanguage(l) }
        if let m = c.maxHr { WorkoutManager.shared.setMaxHr(m) }
        if let a = c.food { FoodStore.shared.setAllowed(a) }
        if let p = c.plan { WorkoutManager.shared.setPlan(p) }
    }
}

private struct Context: Sendable {
    let lang: String?, maxHr: Double?, food: Bool?, plan: String?
    init(_ c: [String: Any]) {
        lang = c["lang"] as? String; maxHr = c["mx"] as? Double; food = c["foodAllowed"] as? Bool; plan = c["plan"] as? String
    }
}

extension PhoneLink: WCSessionDelegate {
    nonisolated func session(_ session: WCSession, activationDidCompleteWith state: WCSessionActivationState, error: Error?) {
        let c = Context(session.receivedApplicationContext)
        Task { @MainActor in self.apply(c); self.flush() }
    }
    nonisolated func session(_ session: WCSession, didReceiveApplicationContext ctx: [String: Any]) {
        let c = Context(ctx)
        Task { @MainActor in self.apply(c) }
    }
}
