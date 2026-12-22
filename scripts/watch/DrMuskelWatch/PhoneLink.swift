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

    enum Heard { case text(String), problem(String) }
    /// Aufnahme ans iPhone schicken und den Text zurückbekommen. „problem“: weg, auth, device, busy, failed
    func transcribe(_ audio: Data, lang: String) async -> Heard {
        guard WCSession.isSupported(), WCSession.default.activationState == .activated, WCSession.default.isReachable else { return .problem("weg") }
        return await withCheckedContinuation { c in
            let once = Once(c)
            WCSession.default.sendMessage(["audio": audio, "lang": lang], replyHandler: { r in
                if let t = r["text"] as? String { once.finish(.text(t)) } else { once.finish(.problem(r["error"] as? String ?? "failed")) }
            }, errorHandler: { _ in once.finish(.problem("weg")) })
            DispatchQueue.global().asyncAfter(deadline: .now() + 15) { once.finish(.problem("weg")) }
        }
    }
    /// Antwort, Fehler und Zeitlimit können sich überholen; nur das Erste zählt
    private final class Once: @unchecked Sendable {
        private let lock = NSLock()
        private var c: CheckedContinuation<Heard, Never>?
        init(_ c: CheckedContinuation<Heard, Never>) { self.c = c }
        func finish(_ h: Heard) {
            lock.lock(); let x = c; c = nil; lock.unlock()
            x?.resume(returning: h)
        }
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
