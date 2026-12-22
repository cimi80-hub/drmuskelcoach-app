import Foundation
import Capacitor
import HealthKit
import WatchConnectivity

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
        CAPPluginMethod(name: "foodAck", returnType: CAPPluginReturnPromise)
    ]
    private let store = HKHealthStore()
    private var mirror: AnyObject?      // MirrorHandler (iOS 17+)
    fileprivate var last: [String: Any] = [:]
    fileprivate var running = false

    override public func load() {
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

    @objc func stop(_ call: CAPPluginCall) {
        if #available(iOS 17.0, *), let h = mirror as? MirrorHandler { h.sendEnd() }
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

    // MARK: Ernährung von der Uhr
    // Einträge bleiben im Posteingang, bis die Web-App sie gespeichert und bestätigt hat.
    private static let inboxKey = "watchFoodInbox"
    private let inboxQueue = DispatchQueue(label: "watch.food.inbox")
    private var foodContext: [String: Any]?

    /// Sagt der Uhr, ob Ernährung freigeschaltet ist, und die Sprache
    @objc func foodConfig(_ call: CAPPluginCall) {
        let c: [String: Any] = ["foodAllowed": call.getBool("allowed") ?? false, "lang": call.getString("lang") ?? "de"]
        DispatchQueue.main.async { self.foodContext = c; self.pushFoodContext(); call.resolve() }
    }
    private func pushFoodContext() {
        guard let c = foodContext, WCSession.isSupported(), WCSession.default.activationState == .activated,
              WCSession.default.isWatchAppInstalled else { return }
        try? WCSession.default.updateApplicationContext(c)
    }
    @objc func foodInbox(_ call: CAPPluginCall) {
        inboxQueue.async { call.resolve(["entries": UserDefaults.standard.stringArray(forKey: Self.inboxKey) ?? []]) }
    }
    @objc func foodAck(_ call: CAPPluginCall) {
        let done = Set((call.getArray("entries") ?? []).compactMap { $0 as? String })
        inboxQueue.async {
            let rest = (UserDefaults.standard.stringArray(forKey: Self.inboxKey) ?? []).filter { !done.contains($0) }
            UserDefaults.standard.set(rest, forKey: Self.inboxKey)
            call.resolve()
        }
    }
    public func session(_ session: WCSession, didReceiveUserInfo userInfo: [String: Any] = [:]) {
        guard let s = userInfo["food"] as? String else { return }
        inboxQueue.async {
            UserDefaults.standard.set((UserDefaults.standard.stringArray(forKey: Self.inboxKey) ?? []) + [s], forKey: Self.inboxKey)
            DispatchQueue.main.async { self.notifyListeners("watchFood", data: [:]) }
        }
    }
    public func sessionWatchStateDidChange(_ session: WCSession) { DispatchQueue.main.async { self.pushFoodContext() } }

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
    func sendEnd() {
        guard let s = session, let d = "end".data(using: .utf8) else { return }
        s.sendToRemoteWorkoutSession(data: d) { _, _ in }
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
