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
                }
            }
        }
    }
    func workoutSession(_ workoutSession: HKWorkoutSession, didFailWithError error: Error) {}
    func workoutSession(_ workoutSession: HKWorkoutSession, didReceiveDataFromRemoteWorkoutSession data: [Data]) {
        for d in data where String(data: d, encoding: .utf8) == "end" {
            DispatchQueue.main.async { self.finish() }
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
                VStack(spacing: 4) {
                    Text(wm.title).font(.headline).foregroundColor(lime)
                    Text(elapsed(ctx.date)).font(.system(size: 30, weight: .semibold, design: .rounded)).monospacedDigit()
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Image(systemName: "heart.fill").foregroundColor(.red)
                        Text(wm.hr > 0 ? "\(Int(wm.hr))" : "--").font(.system(size: 36, weight: .bold, design: .rounded)).monospacedDigit()
                        Text("bpm").font(.caption2).foregroundColor(.gray)
                    }
                    Text("\(Int(wm.kcal)) kcal").font(.title3).foregroundColor(.orange)
                    Button(role: .destructive) { wm.finish() } label: { Text("Beenden") }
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
    func elapsed(_ d: Date) -> String {
        guard let s = wm.start else { return "0:00" }
        let x = max(0, Int(d.timeIntervalSince(s)))
        return x >= 3600 ? String(format: "%d:%02d:%02d", x / 3600, (x / 60) % 60, x % 60) : String(format: "%d:%02d", x / 60, x % 60)
    }
}
