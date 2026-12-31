import Foundation
import Capacitor
import HealthKit
import StoreKit
import WatchConnectivity
import WidgetKit

/// Startet das Training auf der Apple Watch (eigene Watch-App) und leitet die
/// live gespiegelten Pulswerte an die Web-App weiter.
@objc(WatchBridgePlugin)
public class WatchBridgePlugin: CAPPlugin, CAPBridgedPlugin, WCSessionDelegate {
    public let identifier = "WatchBridgePlugin"
    public let jsName = "WatchBridge"
    public let pluginMethods: [CAPPluginMethod] = [
        CAPPluginMethod(name: "isAvailable", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "start", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "stop", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "status", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "send", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "appInfo", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "foodConfig", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "foodInbox", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "foodAck", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "workoutInbox", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "workoutAck", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "widget", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "widgetLink", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "requestReview", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "scaleStart", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "scaleConnect", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "scaleWrite", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "scaleStop", returnType: CAPPluginReturnPromise)
    ]
    private let store = HKHealthStore()
    private var mirror: AnyObject?      // MirrorHandler (iOS 17+)
    fileprivate var last: [String: Any] = [:]
    fileprivate var running = false

    override public func load() {
        // Siri hat auf dem iPhone Essen eingetragen
        NotificationCenter.default.addObserver(forName: Notification.Name("SiriFoodAdded"), object: nil, queue: .main) { [weak self] _ in
            self?.notifyListeners("watchFood", data: [:])
        }
        // Auf das Widget getippt (drmuskelcoach://widget/<Ziel>)
        NotificationCenter.default.addObserver(forName: .capacitorOpenURL, object: nil, queue: .main) { [weak self] n in
            guard let self, let u = (n.object as? [String: Any])?["url"] as? URL, u.scheme == "drmuskelcoach", u.host == "widget" else { return }
            self.link = (u.lastPathComponent, Date())
            self.notifyListeners("widgetLink", data: [:])
        }
        if WCSession.isSupported() {
            WCSession.default.delegate = self
            WCSession.default.activate()
        }
        if #available(iOS 17.0, *) {
            let h = MirrorHandler(plugin: self)
            mirror = h
            store.workoutSessionMirroringStartHandler = { s in h.attach(s) }
        }
    }

    fileprivate func emit(_ data: [String: Any]) {
        DispatchQueue.main.async { self.notifyListeners("watch", data: data) }
    }

    /// Körperwaage direkt per Bluetooth: Zustand und Rohdaten kommen als Ereignis „scale“
    private lazy var scale: ScaleReader = {
        let r = ScaleReader()
        r.emit = { [weak self] d in self?.notifyListeners("scale", data: d) }
        return r
    }()

    @objc func scaleStart(_ call: CAPPluginCall) {
        DispatchQueue.main.async { self.scale.start(); call.resolve() }
    }

    @objc func scaleConnect(_ call: CAPPluginCall) {
        let id = call.getString("id") ?? "", notify = call.getArray("notify", String.self) ?? []
        DispatchQueue.main.async { call.resolve(["ok": self.scale.connect(id: id, notify: notify)]) }
    }

    @objc func scaleWrite(_ call: CAPPluginCall) {
        let hex = Array(call.getString("hex") ?? ""), to = call.getString("to") ?? ""
        let bytes = stride(from: 0, to: hex.count - 1, by: 2).compactMap { UInt8(String(hex[$0...($0 + 1)]), radix: 16) }
        DispatchQueue.main.async { call.resolve(["ok": !bytes.isEmpty && self.scale.write(Data(bytes), to: to)]) }
    }

    @objc func scaleStop(_ call: CAPPluginCall) {
        DispatchQueue.main.async { self.scale.stop(); call.resolve() }
    }

    @objc func isAvailable(_ call: CAPPluginCall) {
        var paired = false, installed = false
        if WCSession.isSupported() {
            let s = WCSession.default
            if s.activationState == .activated { paired = s.isPaired; installed = s.isWatchAppInstalled }
        }
        var mirroring = false
        if #available(iOS 17.0, *) { mirroring = true }
        call.resolve(["health": HKHealthStore.isHealthDataAvailable(), "paired": paired, "installed": installed, "mirroring": mirroring])
    }

    @objc func start(_ call: CAPPluginCall) {
        guard HKHealthStore.isHealthDataAvailable() else { call.reject("unavailable"); return }
        let c = HKWorkoutConfiguration()
        switch call.getString("type") ?? "strength" {
        case "run": c.activityType = .running; c.locationType = .outdoor
        case "walk": c.activityType = .walking; c.locationType = .outdoor
        case "bike": c.activityType = .cycling; c.locationType = .outdoor
        case "cali": c.activityType = .functionalStrengthTraining; c.locationType = .indoor
        default: c.activityType = .traditionalStrengthTraining; c.locationType = .indoor
        }
        var read: Set<HKObjectType> = []
        if let hr = HKObjectType.quantityType(forIdentifier: .heartRate) { read.insert(hr) }
        store.requestAuthorization(toShare: [HKObjectType.workoutType()], read: read) { _, _ in
            self.store.startWatchApp(with: c) { ok, err in
                if ok { self.running = true; call.resolve(["started": true]) }
                else { call.reject(err?.localizedDescription ?? "watch") }
            }
        }
    }

    /// discard: true = Training verworfen, die Uhr speichert es nicht in Health
    @objc func stop(_ call: CAPPluginCall) {
        if #available(iOS 17.0, *), let h = mirror as? MirrorHandler { h.sendEnd(discard: call.getBool("discard") ?? false) }
        running = false
        call.resolve()
    }

    /// Schickt den aktuellen Trainingsstand (Übung, Satz, Pause) an die Uhr.
    @objc func send(_ call: CAPPluginCall) {
        guard let json = call.getString("json"), let d = json.data(using: .utf8) else { call.reject("json"); return }
        if #available(iOS 17.0, *), let h = mirror as? MirrorHandler, h.session != nil { h.send(d); call.resolve(["sent": true]); return }
        call.resolve(["sent": false])
    }

    @objc func status(_ call: CAPPluginCall) {
        var o = last; o["running"] = running
        call.resolve(o)
    }

    /// Echte App-Version und „Neuerungen“ (aus appstore/metadata, beim Bauen eingetragen) für das Neuigkeiten-Fenster
    @objc func appInfo(_ call: CAPPluginCall) {
        let i = Bundle.main.infoDictionary ?? [:]
        call.resolve(["version": i["CFBundleShortVersionString"] as? String ?? "", "build": i["CFBundleVersion"] as? String ?? "",
                      "notesDe": i["MCReleaseNotesDE"] as? String ?? "", "notesEn": i["MCReleaseNotesEN"] as? String ?? ""])
    }

    /// Bittet iOS um Apples Bewertungsfenster. Ob es erscheint, entscheidet iOS und sagt es der App nicht.
    @objc func requestReview(_ call: CAPPluginCall) {
        Task { @MainActor in
            guard let scene = self.bridge?.viewController?.view.window?.windowScene else { call.reject("scene"); return }
            if #available(iOS 16.0, *) { AppStore.requestReview(in: scene) } else { SKStoreReviewController.requestReview(in: scene) }
            call.resolve()
        }
    }

    // MARK: Widget auf dem Homescreen (scripts/widget)
    private var link: (target: String, at: Date)?

    /// Stand für das Widget ablegen und es neu zeichnen lassen, wenn sich etwas geändert hat
    @objc func widget(_ call: CAPPluginCall) {
        guard let json = call.getString("json") else { call.reject("widget"); return }
        inboxQueue.async {
            if SharedStore.get("widget") != json {
                guard SharedStore.set("widget", json) else { call.reject("store"); return }
                WidgetCenter.shared.reloadAllTimelines()
            }
            call.resolve()
        }
    }
    /// Wohin das Widget führen soll. Gilt einmal und nur kurz, damit die App nicht viel später noch springt.
    @objc func widgetLink(_ call: CAPPluginCall) {
        DispatchQueue.main.async {
            let l = self.link; self.link = nil
            if let l, Date().timeIntervalSince(l.at) < 60 { call.resolve(["target": l.target]) } else { call.resolve() }
        }
    }

    // MARK: Einträge von der Uhr (Ernährung und Trainings ohne iPhone)
    // Einträge bleiben im Posteingang, bis die Web-App sie gespeichert und bestätigt hat.
    private static let foodKey = "watchFoodInbox", workoutKey = "watchWorkoutInbox"
    private let inboxQueue = DispatchQueue(label: "watch.food.inbox")
    private var foodContext: [String: Any]?

    /// Gibt der Uhr mit, was sie ohne iPhone braucht: Freischaltung, Sprache, Maximalpuls und Trainingsplan
    @objc func foodConfig(_ call: CAPPluginCall) {
        var c: [String: Any] = ["foodAllowed": call.getBool("allowed") ?? false, "lang": call.getString("lang") ?? "de", "plan": call.getString("plan") ?? ""]
        if let m = call.getDouble("mx") { c["mx"] = m }
        // Für Siri auf dem iPhone (scripts/siri/SiriFood.swift)
        UserDefaults.standard.set(c["foodAllowed"], forKey: "siriFoodAllowed")
        UserDefaults.standard.set(c["lang"], forKey: "siriLang")
        DispatchQueue.main.async { self.foodContext = c; self.pushFoodContext(); call.resolve() }
    }
    private func pushFoodContext() {
        guard let c = foodContext, WCSession.isSupported(), WCSession.default.activationState == .activated,
              WCSession.default.isWatchAppInstalled else { return }
        try? WCSession.default.updateApplicationContext(c)
    }
    /// Uhr, Siri und Widget. Das Widget legt jeden Eintrag unter einem eigenen Schlüssel ab (QuickEntry in scripts/widget).
    private func widgetEntries() -> [String: String] { SharedStore.all(prefix: "inbox.") }
    @objc func foodInbox(_ call: CAPPluginCall) {
        inboxQueue.async { call.resolve(["entries": (UserDefaults.standard.stringArray(forKey: Self.foodKey) ?? []) + self.widgetEntries().values]) }
    }
    @objc func foodAck(_ call: CAPPluginCall) {
        let done = Set((call.getArray("entries") ?? []).compactMap { $0 as? String })
        inboxQueue.async {
            let mine = self.widgetEntries().filter { done.contains($0.value) }
            for k in mine.keys { SharedStore.remove(k) }
            if !mine.isEmpty { WidgetCenter.shared.reloadAllTimelines() }
        }
        ack(call, Self.foodKey)
    }
    @objc func workoutInbox(_ call: CAPPluginCall) { inbox(call, Self.workoutKey) }
    @objc func workoutAck(_ call: CAPPluginCall) { ack(call, Self.workoutKey) }
    private func inbox(_ call: CAPPluginCall, _ key: String) {
        inboxQueue.async { call.resolve(["entries": UserDefaults.standard.stringArray(forKey: key) ?? []]) }
    }
    private func ack(_ call: CAPPluginCall, _ key: String) {
        let done = Set((call.getArray("entries") ?? []).compactMap { $0 as? String })
        inboxQueue.async {
            let rest = (UserDefaults.standard.stringArray(forKey: key) ?? []).filter { !done.contains($0) }
            UserDefaults.standard.set(rest, forKey: key)
            call.resolve()
        }
    }
    public func session(_ session: WCSession, didReceiveUserInfo userInfo: [String: Any] = [:]) {
        for (name, key, event) in [("food", Self.foodKey, "watchFood"), ("workout", Self.workoutKey, "watchWorkout")] {
            guard let s = userInfo[name] as? String else { continue }
            inboxQueue.async {
                UserDefaults.standard.set((UserDefaults.standard.stringArray(forKey: key) ?? []) + [s], forKey: key)
                DispatchQueue.main.async { self.notifyListeners(event, data: [:]) }
            }
        }
    }
    public func sessionWatchStateDidChange(_ session: WCSession) { DispatchQueue.main.async { self.pushFoodContext() } }

    /// Gesprochene Antwort von der Uhr (Ernährung) in Text umwandeln
    public func session(_ session: WCSession, didReceiveMessage message: [String: Any], replyHandler: @escaping ([String: Any]) -> Void) {
        guard let audio = message["audio"] as? Data else { replyHandler(["error": "failed"]); return }
        WatchSpeech.shared.recognize(audio, lang: message["lang"] as? String ?? "de", reply: replyHandler)
    }

    // WCSessionDelegate
    public func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {
        DispatchQueue.main.async { self.pushFoodContext() }
    }
    public func sessionDidBecomeInactive(_ session: WCSession) {}
    public func sessionDidDeactivate(_ session: WCSession) { WCSession.default.activate() }
}

@available(iOS 17.0, *)
final class MirrorHandler: NSObject, HKWorkoutSessionDelegate {
    weak var plugin: WatchBridgePlugin?
    var session: HKWorkoutSession?
    init(plugin: WatchBridgePlugin) { self.plugin = plugin }

    func attach(_ s: HKWorkoutSession) {
        session = s
        s.delegate = self
        plugin?.running = true
        plugin?.emit(["state": "running"])
    }
    func send(_ d: Data) { session?.sendToRemoteWorkoutSession(data: d) { _, _ in } }
    /// „end“ kommt immer hinterher: Eine ältere Uhr-App kennt „discard“ nicht und liefe sonst weiter
    func sendEnd(discard: Bool) {
        guard let s = session else { return }
        let end = { s.sendToRemoteWorkoutSession(data: Data("end".utf8)) { _, _ in } }
        if discard { s.sendToRemoteWorkoutSession(data: Data("discard".utf8)) { _, _ in end() } } else { end() }
    }
    func workoutSession(_ workoutSession: HKWorkoutSession, didChangeTo toState: HKWorkoutSessionState, from fromState: HKWorkoutSessionState, date: Date) {
        if toState == .ended || toState == .stopped {
            session = nil
            plugin?.running = false
            plugin?.emit(["state": "ended"])
        }
    }
    func workoutSession(_ workoutSession: HKWorkoutSession, didFailWithError error: Error) {
        plugin?.emit(["state": "error", "error": error.localizedDescription])
    }
    func workoutSession(_ workoutSession: HKWorkoutSession, didReceiveDataFromRemoteWorkoutSession data: [Data]) {
        for d in data {
            if var o = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any] {
                o["state"] = "running"
                plugin?.last = o
                plugin?.emit(o)
            }
        }
    }
    func workoutSession(_ workoutSession: HKWorkoutSession, didDisconnectFromRemoteDeviceWithError error: Error?) {
        plugin?.emit(["state": "disconnected"])
    }
}
