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
        CAPPluginMethod(name: "send", returnType: CAPPluginReturnPromise)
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

    // WCSessionDelegate (nur für „gekoppelt / installiert“)
    public func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {}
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
