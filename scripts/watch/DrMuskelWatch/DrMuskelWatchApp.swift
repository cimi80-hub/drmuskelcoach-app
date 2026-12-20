import SwiftUI
import HealthKit
import WatchKit

/// Watch-App von Dr. Muskel Coach: wird vom iPhone beim Trainingsstart automatisch geöffnet,
/// misst Puls und Kalorien und spiegelt die Werte live ans iPhone.
final class WorkoutManager: NSObject, ObservableObject, HKWorkoutSessionDelegate, HKLiveWorkoutBuilderDelegate {
    static let shared = WorkoutManager()
    let store = HKHealthStore()
    @Published var running = false
    @Published var hr: Double = 0
    @Published var kcal: Double = 0
    @Published var start: Date?
    @Published var title = "Training"
    // Trainingsstand vom iPhone
    @Published var exTitle = ""
    @Published var exSub = ""
    @Published var exNext = ""
    @Published var canDone = false
    @Published var restEnd: Date?
    private var tick: Timer?
    private var lastBuzz = -1
    var session: HKWorkoutSession?
    var builder: HKLiveWorkoutBuilder?

    func requestAuth() {
        var read: Set<HKObjectType> = [HKObjectType.activitySummaryType()]
        if let t = HKObjectType.quantityType(forIdentifier: .heartRate) { read.insert(t) }
        if let t = HKObjectType.quantityType(forIdentifier: .activeEnergyBurned) { read.insert(t) }
        var share: Set<HKSampleType> = [HKObjectType.workoutType()]
        if let t = HKQuantityType.quantityType(forIdentifier: .activeEnergyBurned) { share.insert(t) }
        if let t = HKQuantityType.quantityType(forIdentifier: .heartRate) { share.insert(t) }
        store.requestAuthorization(toShare: share, read: read) { _, _ in }
    }

    func begin(_ cfg: HKWorkoutConfiguration) {
        if session != nil { return }
        do {
            let s = try HKWorkoutSession(healthStore: store, configuration: cfg)
            let b = s.associatedWorkoutBuilder()
            b.dataSource = HKLiveWorkoutDataSource(healthStore: store, workoutConfiguration: cfg)
            s.delegate = self
            b.delegate = self
            session = s
            builder = b
            let name: String
            switch cfg.activityType {
            case .running: name = "Laufen"
            case .walking: name = "Gehen"
            case .cycling: name = "Radfahren"
            case .functionalStrengthTraining: name = "Calisthenics"
            default: name = "Krafttraining"
            }
            let now = Date()
            s.startActivity(with: now)
            b.beginCollection(withStart: now) { _, _ in }
            s.startMirroringToCompanionDevice { _, _ in }
            DispatchQueue.main.async {
                self.startTicker()
                self.title = name
                self.start = now
                self.hr = 0
                self.kcal = 0
                self.running = true
            }
        } catch {
            print("Workout-Start fehlgeschlagen: \(error)")
        }
    }

    func finish() { session?.end() }

    // MARK: HKWorkoutSessionDelegate
    func workoutSession(_ workoutSession: HKWorkoutSession, didChangeTo toState: HKWorkoutSessionState, from fromState: HKWorkoutSessionState, date: Date) {
        guard toState == .ended else { return }
        let b = builder
        b?.endCollection(withEnd: date) { _, _ in
            b?.finishWorkout { _, _ in
                DispatchQueue.main.async {
                    self.running = false
                    self.session = nil
                    self.builder = nil
                    self.tick?.invalidate()
                    self.restEnd = nil
                    self.exTitle = ""
                    self.exSub = ""
                }
            }
        }
    }
    func workoutSession(_ workoutSession: HKWorkoutSession, didFailWithError error: Error) {}
    func workoutSession(_ workoutSession: HKWorkoutSession, didReceiveDataFromRemoteWorkoutSession data: [Data]) {
        for d in data {
            if String(data: d, encoding: .utf8) == "end" { DispatchQueue.main.async { self.finish() }; continue }
            guard let o = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any] else { continue }
            DispatchQueue.main.async {
                self.exTitle = o["t"] as? String ?? ""
                self.exSub = o["s"] as? String ?? ""
                self.exNext = o["n"] as? String ?? ""
                self.canDone = (o["d"] as? Bool) ?? false
                if let r = o["r"] as? Double, r > Date().timeIntervalSince1970 * 1000 {
                    let nd = Date(timeIntervalSince1970: r / 1000)
                    if self.restEnd == nil || abs(self.restEnd!.timeIntervalSince(nd)) > 1 { self.lastBuzz = -1 }
                    self.restEnd = nd
                } else { self.restEnd = nil }
            }
        }
    }

    /// Satz auf der Uhr abhaken → iPhone hakt mit
    func setDone() {
        WKInterfaceDevice.current().play(.click)
        canDone = false
        if let d = try? JSONSerialization.data(withJSONObject: ["cmd": "done"]) {
            session?.sendToRemoteWorkoutSession(data: d) { _, _ in }
        }
    }

    /// Pausen-Countdown: Vibration bei 3-2-1 und am Ende
    private func startTicker() {
        tick?.invalidate()
        tick = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            guard let self = self, let end = self.restEnd else { return }
            let left = Int(ceil(end.timeIntervalSinceNow))
            if left <= 0 {
                if self.lastBuzz != 0 { self.lastBuzz = 0; WKInterfaceDevice.current().play(.success)
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { WKInterfaceDevice.current().play(.start) } }
                self.restEnd = nil
            } else if left <= 3 && left != self.lastBuzz {
                self.lastBuzz = left; WKInterfaceDevice.current().play(.click)
            }
        }
    }

    // MARK: HKLiveWorkoutBuilderDelegate
    func workoutBuilderDidCollectEvent(_ workoutBuilder: HKLiveWorkoutBuilder) {}
    func workoutBuilder(_ workoutBuilder: HKLiveWorkoutBuilder, didCollectDataOf collectedTypes: Set<HKSampleType>) {
        var h = hr, k = kcal
        if let t = HKQuantityType.quantityType(forIdentifier: .heartRate), collectedTypes.contains(t),
           let q = workoutBuilder.statistics(for: t)?.mostRecentQuantity() {
            h = q.doubleValue(for: HKUnit.count().unitDivided(by: .minute()))
        }
        if let t = HKQuantityType.quantityType(forIdentifier: .activeEnergyBurned), collectedTypes.contains(t),
           let q = workoutBuilder.statistics(for: t)?.sumQuantity() {
            k = q.doubleValue(for: .kilocalorie())
        }
        DispatchQueue.main.async { self.hr = h; self.kcal = k }
        let payload: [String: Any] = ["hr": Int(h.rounded()), "kcal": Int(k.rounded()), "t": Date().timeIntervalSince1970 * 1000]
        if let d = try? JSONSerialization.data(withJSONObject: payload) {
            session?.sendToRemoteWorkoutSession(data: d) { _, _ in }
        }
    }
}

final class WatchDelegate: NSObject, WKApplicationDelegate {
    func applicationDidFinishLaunching() { WorkoutManager.shared.requestAuth() }
    func handle(_ workoutConfiguration: HKWorkoutConfiguration) { WorkoutManager.shared.begin(workoutConfiguration) }
}

@main
struct DrMuskelWatchApp: App {
    @WKApplicationDelegateAdaptor(WatchDelegate.self) var delegate
    var body: some Scene {
        WindowGroup { ContentView().environmentObject(WorkoutManager.shared) }
    }
}

let lime = Color(red: 0.78, green: 1.0, blue: 0.24)

struct ContentView: View {
    @EnvironmentObject var wm: WorkoutManager
    var body: some View {
        if wm.running {
            TimelineView(.periodic(from: .now, by: 1)) { ctx in
                ScrollView {
                    VStack(spacing: 4) {
                        if let end = wm.restEnd, end > ctx.date {
                            Text("PAUSE").font(.caption).foregroundColor(.gray)
                            Text(mmss(Int(ceil(end.timeIntervalSince(ctx.date))))).font(.system(size: 44, weight: .bold, design: .rounded)).monospacedDigit().foregroundColor(lime)
                            if !wm.exTitle.isEmpty { Text("Gleich: \(wm.exTitle)").font(.footnote).lineLimit(2).multilineTextAlignment(.center) }
                            if !wm.exSub.isEmpty { Text(wm.exSub).font(.caption2).foregroundColor(.gray) }
                        } else if !wm.exTitle.isEmpty {
                            Text(wm.exTitle).font(.headline).foregroundColor(lime).lineLimit(2).multilineTextAlignment(.center)
                            if !wm.exSub.isEmpty { Text(wm.exSub).font(.system(size: 17, weight: .semibold, design: .rounded)) }
                        } else {
                            Text(wm.title).font(.headline).foregroundColor(lime)
                        }
                        HStack(spacing: 10) {
                            HStack(spacing: 2) {
                                Image(systemName: "heart.fill").foregroundColor(.red).font(.caption)
                                Text(wm.hr > 0 ? "\(Int(wm.hr))" : "--").font(.system(size: 26, weight: .bold, design: .rounded)).monospacedDigit()
                            }
                            Text(elapsed(ctx.date)).font(.system(size: 18, weight: .medium, design: .rounded)).monospacedDigit().foregroundColor(.gray)
                        }
                        Text("\(Int(wm.kcal)) kcal").font(.footnote).foregroundColor(.orange)
                        if wm.canDone && (wm.restEnd == nil || wm.restEnd! <= ctx.date) {
                            Button { wm.setDone() } label: { Label("Satz fertig", systemImage: "checkmark") }
                                .tint(lime)
                        }
                        if !wm.exNext.isEmpty && wm.restEnd == nil { Text("Danach: \(wm.exNext)").font(.caption2).foregroundColor(.gray).lineLimit(1) }
                        Button(role: .destructive) { wm.finish() } label: { Text("Beenden") }.padding(.top, 6)
                    }
                }
            }
        } else {
            ScrollView {
                VStack(spacing: 8) {
                    Text("Dr. Muskel Coach").font(.headline).foregroundColor(lime)
                    Text("Starte dein Training in der iPhone-App – die Uhr startet dann automatisch und misst deinen Puls.")
                        .font(.footnote).multilineTextAlignment(.center)
                    Button("Krafttraining starten") {
                        let c = HKWorkoutConfiguration()
                        c.activityType = .traditionalStrengthTraining
                        c.locationType = .indoor
                        wm.begin(c)
                    }.tint(lime)
                }
            }
        }
    }
    func mmss(_ x: Int) -> String { String(format: "%d:%02d", max(0, x) / 60, max(0, x) % 60) }
    func elapsed(_ d: Date) -> String {
        guard let s = wm.start else { return "0:00" }
        let x = max(0, Int(d.timeIntervalSince(s)))
        return x >= 3600 ? String(format: "%d:%02d:%02d", x / 3600, (x / 60) % 60, x % 60) : String(format: "%d:%02d", x / 60, x % 60)
    }
}
