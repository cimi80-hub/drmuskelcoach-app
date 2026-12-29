import SwiftUI
import HealthKit
import WatchKit

/// Watch-App von Dr. Muskel Coach: wird vom iPhone beim Trainingsstart automatisch geöffnet,
/// misst Puls und Kalorien und spiegelt die Werte live ans iPhone.
/// Nachrichten vom iPhone (JSON): t/s/n = Übung/Unterzeile/nächste Übung, d = Satz offen, r = Pausenende (ms),
/// k = Satz-Kennung, sl = „Satz 2/4“, kg/reps/hold = Werte des Satzes, l = Sprache, mx = Maximalpuls, cmd = pause|resume.
/// Ohne iPhone in der Nähe führt `LocalWorkout` das Training (auch ein am iPhone gestartetes, sobald es nicht mehr antwortet); es liefert denselben Trainingsstand und versteht dieselben Befehle.
/// step = Gewichtsschritt der Krone in kg.
/// Nachrichten ans iPhone: hr/kcal/t oder cmd = done (k, kg, reps) | jump (i, id) | reopen (id) | rest (v: plus|skip) | pause | resume.
struct WorkoutSummary {
    let title: String
    let seconds: TimeInterval
    let kcal: Double
    let avgHr: Double
    let maxHr: Double
    let saved: Bool
    /// Training ohne iPhone: Anzahl erledigter Sätze (nil = Training vom iPhone)
    var sets: Int?
}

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
    /// Alle Übungen des Trainings (von iPhone oder Uhr) – zum Wechseln, wenn ein Gerät besetzt ist
    @Published private(set) var exercises: [ExerciseRow] = []
    @Published private(set) var exIndex = 0
    /// Gerade abgeschlossene Übung (Anzeige in der Satzpause)
    @Published private(set) var finishedTitle = ""
    @Published var restEnd: Date?
    // Satz bearbeiten (Gewicht / Wiederholungen)
    @Published var setLabel = ""
    @Published var editable = false
    @Published var hold = false
    @Published var kg: Double = 0
    @Published var reps: Double = 0
    private var kgStep = 5.0
    @Published var paused = false
    @Published var summary: WorkoutSummary?
    @Published var english: Bool
    @Published var maxHr: Double
    /// Training, das nur auf der Uhr läuft
    @Published private(set) var local: LocalWorkout?
    @Published private(set) var plan: WatchPlan?
    /// Nach einem Neustart der Uhr-App gefundenes, nicht beendetes Training
    @Published private(set) var unfinished: LocalWorkout?
    /// Letzter vollständiger Stand vom iPhone und Befehle, auf die es noch nicht geantwortet hat
    @Published private(set) var handover: Handover?
    private var waiting: [(o: [String: Any], at: Date)] = []
    private var disconnected = false
    private var lastSync = Date.distantPast
    private var setKey = ""
    private var edited = false
    private var pausedRest: TimeInterval?
    private var tick: Timer?
    private var lastBuzz = -1
    var session: HKWorkoutSession?
    var builder: HKLiveWorkoutBuilder?

    override init() {
        let d = UserDefaults.standard
        if let l = d.string(forKey: "lang") { english = l == "en" }
        else { english = !(Locale.preferredLanguages.first ?? "de").hasPrefix("de") }
        maxHr = d.double(forKey: "maxHr")
        super.init()
        if let raw = d.data(forKey: "plan") { plan = try? JSONDecoder().decode(WatchPlan.self, from: raw) }
        if let raw = d.data(forKey: "localWorkout"), let w = try? JSONDecoder().decode(LocalWorkout.self, from: raw) { unfinished = w }
    }

    func tx(_ de: String, _ en: String) -> String { english ? en : de }

    func setLanguage(_ l: String) {
        guard (l == "en") != english else { return }
        english = l == "en"
        UserDefaults.standard.set(l, forKey: "lang")
    }

    func setMaxHr(_ m: Double) {
        guard m != maxHr else { return }
        maxHr = m
        UserDefaults.standard.set(m, forKey: "maxHr")
    }

    // MARK: Training ohne iPhone
    /// Neuer Plan vom iPhone. Derselbe Text wird nur einmal übernommen, damit er neuere Werte von der Uhr nicht überschreibt.
    func setPlan(_ json: String) {
        let d = UserDefaults.standard
        guard json != d.string(forKey: "planSource") else { return }
        d.set(json, forKey: "planSource")
        storePlan(try? JSONDecoder().decode(WatchPlan.self, from: Data(json.utf8)))
    }
    private func storePlan(_ p: WatchPlan?) {
        plan = p
        UserDefaults.standard.set(p.flatMap { try? JSONEncoder().encode($0) }, forKey: "plan")
    }
    private func storeLocal() {
        guard var w = local else { UserDefaults.standard.removeObject(forKey: "localWorkout"); return }
        w.active += elapsed(at: Date()); w.saved = Date()
        UserDefaults.standard.set(try? JSONEncoder().encode(w), forKey: "localWorkout")
    }

    func startLocal(_ day: WatchPlan.Day) {
        guard let p = plan, session == nil else { return }
        begin(local: LocalWorkout(plan: p, day: day))
    }
    func resumeUnfinished() {
        guard var w = unfinished, session == nil else { return }
        w.restEnd = nil
        begin(local: w)
    }
    func saveUnfinished() {
        guard let w = unfinished else { return }
        deliver(w, seconds: w.active, end: w.saved)
        unfinished = nil
        storeLocal()
    }
    private func begin(local w: LocalWorkout) {
        let c = HKWorkoutConfiguration()
        c.activityType = w.type == "cali" ? .functionalStrengthTraining : .traditionalStrengthTraining
        c.locationType = .indoor
        guard begin(c, mirrored: false) else { return }
        unfinished = nil
        DispatchQueue.main.async {
            self.local = w
            self.title = w.t
            self.showLocal()
        }
    }
    /// Trainingsstand der Uhr anzeigen und sichern
    private func showLocal() {
        guard let w = local else { return }
        apply(w.state(english: english))
        storeLocal()
    }
    // MARK: iPhone nicht erreichbar
    /// Die Uhr macht mit dem letzten Stand vom iPhone allein weiter; offene Befehle werden nachgeholt.
    private func takeOver() {
        guard local == nil, running, let h = handover else { return }
        let open = waiting
        waiting = []
        var w = LocalWorkout(h, rest: restEnd)
        w.start = start ?? w.start
        for c in open where c.o["cmd"] as? String != "rest" { w.handle(c.o, now: c.at) }
        local = w
        showLocal()
        syncPhone()
    }
    /// Stand ans iPhone, falls es wieder da ist. Antwortet es mit demselben Stand, führt es wieder.
    private func syncPhone() {
        guard let w = local, w.live != nil, let s = session, let d = try? JSONSerialization.data(withJSONObject: w.sync()) else { return }
        lastSync = Date()
        if disconnected { s.startMirroringToCompanionDevice { ok, _ in if ok { DispatchQueue.main.async { self.disconnected = false } } } }
        s.sendToRemoteWorkoutSession(data: d) { _, _ in }
    }
    /// Trainingsstand vom iPhone
    private func receive(_ o: [String: Any]) {
        waiting = []
        disconnected = false
        if let h = Handover(o["f"]) { handover = h }
        guard let w = local else { apply(o); return }
        guard let live = w.live, let h = handover, h.live == live else { return }
        if h.matches(w) { local = nil; storeLocal(); apply(o) }
        else if Date().timeIntervalSince(lastSync) > 3 { syncPhone() }
    }
    func workoutSession(_ workoutSession: HKWorkoutSession, didDisconnectFromRemoteDeviceWithError error: Error?) {
        DispatchQueue.main.async { self.disconnected = true; self.takeOver() }
    }
    private func transfer(_ d: Data) {
        session?.sendToRemoteWorkoutSession(data: d) { ok, _ in if !ok { DispatchQueue.main.async { self.takeOver() } } }
    }

    func jump(_ x: ExerciseRow) {
        WKInterfaceDevice.current().play(.click)
        send(["cmd": "jump", "i": x.index, "id": x.id])
    }
    private func skipped(_ i: Int) -> Bool {
        let l = local?.items ?? handover?.items ?? []
        return l.indices.contains(i) && l[i].skip == true
    }
    var previousExercise: ExerciseRow? { exercises.prefix(exIndex).last { !skipped($0.index) } }
    /// Nächste offene Übung: erst weiter hinten, dann ausgelassene von vorn
    var nextExercise: ExerciseRow? {
        (Array(exercises.dropFirst(exIndex + 1)) + Array(exercises.prefix(exIndex))).first { $0.done < $0.total && !skipped($0.index) }
    }
    var exerciseDone: Bool { exercises.indices.contains(exIndex) && exercises[exIndex].done == exercises[exIndex].total }
    var allDone: Bool { exerciseDone && nextExercise == nil }
    /// Eine Übung zurück; eine laufende Satzpause endet dabei, sonst würde sie die Übung verdecken
    func back() {
        guard let x = previousExercise else { return }
        if restEnd != nil { skipRest() }
        jump(x)
    }
    func reopen() {
        guard exerciseDone else { return }
        WKInterfaceDevice.current().play(.click)
        send(["cmd": "reopen", "id": exercises[exIndex].id])
    }
    func undo() { local?.undo(); showLocal(); syncPhone() }
    private func deliver(_ w: LocalWorkout, seconds: Double, end: Date) {
        guard let json = w.result(seconds: seconds, now: end) else { return }
        Task { @MainActor in PhoneLink.shared.send("workout", json) }
        if var p = plan { p.learn(from: w); storePlan(p) }
    }
    /// watchOS hat die App während des Trainings neu gestartet: laufende Messung wieder übernehmen
    func recover() {
        store.recoverActiveWorkoutSession { s, _ in
            guard let s else { return }
            DispatchQueue.main.async {
                guard self.session == nil else { return }
                let b = s.associatedWorkoutBuilder()
                b.dataSource = HKLiveWorkoutDataSource(healthStore: self.store, workoutConfiguration: s.workoutConfiguration)
                s.delegate = self
                b.delegate = self
                self.session = s
                self.builder = b
                self.start = b.startDate
                self.title = self.tx("Krafttraining", "Strength training")
                self.paused = s.state == .paused
                self.running = true
                self.startTicker()
                if var w = self.unfinished {
                    // Der größte Teil der Zeit steckt noch in der laufenden Messung
                    w.active = max(0, w.active - b.elapsedTime(at: w.saved))
                    self.unfinished = nil
                    self.local = w
                    self.title = w.t
                    self.showLocal()
                }
            }
        }
    }

    /// Pulszone 1–5 (Anteil am geschätzten Maximalpuls 220 − Alter); nil, wenn Alter oder Puls fehlt
    var zone: Int? {
        guard maxHr > 0, hr > 0 else { return nil }
        switch hr / maxHr {
        case ..<0.6: return 1
        case ..<0.7: return 2
        case ..<0.8: return 3
        case ..<0.9: return 4
        default: return 5
        }
    }

    func requestAuth() {
        var read: Set<HKObjectType> = [HKObjectType.activitySummaryType()]
        if let t = HKObjectType.quantityType(forIdentifier: .heartRate) { read.insert(t) }
        if let t = HKObjectType.quantityType(forIdentifier: .activeEnergyBurned) { read.insert(t) }
        var share: Set<HKSampleType> = [HKObjectType.workoutType()]
        if let t = HKQuantityType.quantityType(forIdentifier: .activeEnergyBurned) { share.insert(t) }
        if let t = HKQuantityType.quantityType(forIdentifier: .heartRate) { share.insert(t) }
        store.requestAuthorization(toShare: share, read: read) { _, _ in }
    }

    @discardableResult
    func begin(_ cfg: HKWorkoutConfiguration, mirrored: Bool = true) -> Bool {
        if session != nil { return false }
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
            case .running: name = tx("Laufen", "Running")
            case .walking: name = tx("Gehen", "Walking")
            case .cycling: name = tx("Radfahren", "Cycling")
            case .functionalStrengthTraining: name = "Calisthenics"
            default: name = tx("Krafttraining", "Strength training")
            }
            let now = Date()
            s.startActivity(with: now)
            b.beginCollection(withStart: now) { _, _ in }
            if mirrored { s.startMirroringToCompanionDevice { _, _ in } }
            DispatchQueue.main.async {
                self.startTicker()
                self.title = name
                self.start = now
                self.hr = 0
                self.kcal = 0
                self.summary = nil
                self.paused = false
                self.clearSet()
                self.running = true
            }
            return true
        } catch {
            print("Workout-Start fehlgeschlagen: \(error)")
            return false
        }
    }

    func finish() { session?.end() }
    /// Am iPhone verworfen: beenden, ohne etwas zu speichern oder ans iPhone zu schicken
    private var discarding = false
    private func discard() { guard session != nil else { return }; discarding = true; finish() }
    /// An der Uhr beendet: Die Uhr speichert, auch wenn das Training am iPhone gestartet wurde
    func finishHere() { takeOver(); finish() }

    /// Aktive Trainingszeit ohne Pausen
    func elapsed(at date: Date) -> TimeInterval { builder?.elapsedTime(at: date) ?? 0 }
    /// Anzeige: zählt auch die Zeit vor einem Neustart mit
    func shownTime(at date: Date) -> TimeInterval { elapsed(at: date) + (local?.active ?? 0) }

    private func clearSet() {
        exTitle = ""; exSub = ""; exNext = ""; setLabel = ""; setKey = ""; exercises = []; exIndex = 0; finishedTitle = ""
        canDone = false; editable = false; edited = false
        restEnd = nil; pausedRest = nil
        handover = nil; waiting = []; disconnected = false
    }

    private func send(_ o: [String: Any]) {
        if local != nil { local?.handle(o); showLocal(); syncPhone(); return }
        guard let d = try? JSONSerialization.data(withJSONObject: o) else { return }
        let at = Date()
        waiting.append((o, at))
        transfer(d)
        // Keine Antwort: iPhone aus, weit weg oder im Schlaf
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) {
            if self.waiting.contains(where: { $0.at == at }) { self.takeOver() }
        }
    }

    // MARK: Pausieren / Fortsetzen
    func togglePause() {
        let toPause = !paused
        setPaused(toPause)
        if local != nil { local?.restEnd = restEnd; storeLocal(); return }
        send(["cmd": toPause ? "pause" : "resume"])
    }

    private func setPaused(_ p: Bool) {
        guard running, p != paused else { return }
        paused = p
        if p {
            if let end = restEnd { pausedRest = max(0, end.timeIntervalSinceNow) }
            restEnd = nil
            session?.pause()
        } else {
            if let left = pausedRest, left > 0 { restEnd = Date().addingTimeInterval(left) }
            pausedRest = nil
            lastBuzz = -1
            session?.resume()
        }
        WKInterfaceDevice.current().play(p ? .stop : .start)
    }

    // MARK: HKWorkoutSessionDelegate
    func workoutSession(_ workoutSession: HKWorkoutSession, didChangeTo toState: HKWorkoutSessionState, from fromState: HKWorkoutSessionState, date: Date) {
        guard toState == .ended else { return }
        let b = builder
        b?.endCollection(withEnd: date) { _, _ in
            if self.discarding {
                b?.discardWorkout()
                DispatchQueue.main.async { self.reset() }
                return
            }
            b?.finishWorkout { workout, _ in
                let bpm = HKUnit.count().unitDivided(by: .minute())
                let hrStats = b?.statistics(for: HKQuantityType(.heartRate))
                let kcalSum = b?.statistics(for: HKQuantityType(.activeEnergyBurned))?.sumQuantity()?.doubleValue(for: .kilocalorie())
                let seconds = b?.elapsedTime(at: date) ?? 0
                DispatchQueue.main.async {
                    let w = self.local, total = seconds + (w?.active ?? 0)
                    if let w { self.deliver(w, seconds: total, end: date) }
                    self.summary = WorkoutSummary(
                        title: self.title, seconds: total, kcal: kcalSum ?? self.kcal,
                        avgHr: hrStats?.averageQuantity()?.doubleValue(for: bpm) ?? 0,
                        maxHr: hrStats?.maximumQuantity()?.doubleValue(for: bpm) ?? 0,
                        saved: workout != nil, sets: w?.doneSets)
                    self.reset()
                }
            }
        }
    }
    private func reset() {
        local = nil
        storeLocal()
        discarding = false
        running = false
        paused = false
        session = nil
        builder = nil
        tick?.invalidate()
        clearSet()
    }
    func workoutSession(_ workoutSession: HKWorkoutSession, didFailWithError error: Error) {}
    func workoutSession(_ workoutSession: HKWorkoutSession, didReceiveDataFromRemoteWorkoutSession data: [Data]) {
        for d in data {
            let word = String(data: d, encoding: .utf8)
            if word == "end" { DispatchQueue.main.async { self.finish() }; continue }
            if word == "discard" { DispatchQueue.main.async { self.discard() }; continue }
            guard let o = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any] else { continue }
            DispatchQueue.main.async { self.receive(o) }
        }
    }

    private func apply(_ o: [String: Any]) {
        if let l = o["l"] as? String { setLanguage(l) }
        if let m = o["mx"] as? Double { setMaxHr(m) }
        if let c = o["cmd"] as? String {
            if c == "pause" { setPaused(true) }
            if c == "resume" { setPaused(false) }
        }
        exTitle = o["t"] as? String ?? ""
        exSub = o["s"] as? String ?? ""
        exNext = o["n"] as? String ?? ""
        let before = exercises
        exercises = (o["x"] as? [[String: Any]] ?? []).enumerated().map { i, x in
            ExerciseRow(index: i, id: x["id"] as? String ?? "", title: x["t"] as? String ?? "", done: x["d"] as? Int ?? 0, total: x["n"] as? Int ?? 0)
        }
        exIndex = o["xi"] as? Int ?? 0
        if before.map(\.done) != exercises.map(\.done) {
            finishedTitle = zip(before, exercises).first { $0.id == $1.id && $0.done < $0.total && $1.done == $1.total }?.1.title ?? ""
        }
        canDone = (o["d"] as? Bool) ?? false
        setLabel = o["sl"] as? String ?? ""
        hold = (o["hold"] as? Bool) ?? false
        let key = o["k"] as? String ?? ""
        if key != setKey { setKey = key; edited = false }
        if let k = o["kg"] as? Double, let r = o["reps"] as? Double {
            editable = true
            kgStep = o["step"] as? Double ?? 5
            if !edited { kg = k; reps = r }
        } else { editable = false }
        // Während „Pausiert“ bleibt die Restzeit eingefroren
        if paused { return }
        if let r = o["r"] as? Double, r > Date().timeIntervalSince1970 * 1000 {
            let nd = Date(timeIntervalSince1970: r / 1000)
            if restEnd == nil || abs(restEnd!.timeIntervalSince(nd)) > 1 { lastBuzz = -1 }
            restEnd = nd
        } else { restEnd = nil }
    }

    // MARK: Satz
    func changeKg(_ steps: Int) { kg = turned(kg, by: steps, step: kgStep); edited = true }
    func changeReps(_ steps: Int) { reps = min(999, max(0, reps + Double(steps))); edited = true }

    /// Satz auf der Uhr abhaken → iPhone hakt mit
    func setDone() {
        WKInterfaceDevice.current().play(.click)
        canDone = false
        var o: [String: Any] = ["cmd": "done", "k": setKey]
        if edited { o["kg"] = kg; o["reps"] = reps }
        send(o)
        // Keine Antwort vom iPhone: Knopf wieder anbieten (das iPhone zählt denselben Satz nicht doppelt)
        let key = setKey
        guard !key.isEmpty, local == nil else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 6) {
            if self.running, self.setKey == key { self.canDone = true }
        }
    }

    // MARK: Satzpause
    func extendRest() {
        guard let end = restEnd else { return }
        restEnd = end.addingTimeInterval(15)
        lastBuzz = -1
        WKInterfaceDevice.current().play(.click)
        send(["cmd": "rest", "v": "plus"])
    }
    func skipRest() {
        restEnd = nil
        WKInterfaceDevice.current().play(.click)
        send(["cmd": "rest", "v": "skip"])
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
        DispatchQueue.main.async { if self.local == nil, let d = try? JSONSerialization.data(withJSONObject: payload) { self.transfer(d) } }
    }
}

final class WatchDelegate: NSObject, WKApplicationDelegate {
    func applicationDidFinishLaunching() {
        WorkoutManager.shared.requestAuth()
        FoodShortcuts.updateAppShortcutParameters()   // Siri-Sätze anmelden
        Task { @MainActor in PhoneLink.shared.connect() }
    }
    func handleActiveWorkoutRecovery() { WorkoutManager.shared.recover() }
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

func mmss(_ x: Int) -> String { String(format: "%d:%02d", max(0, x) / 60, max(0, x) % 60) }
func clock(_ t: TimeInterval) -> String {
    let x = max(0, Int(t))
    return x >= 3600 ? String(format: "%d:%02d:%02d", x / 3600, (x / 60) % 60, x % 60) : mmss(x)
}
func number(_ v: Double, english: Bool) -> String {
    let s = v == v.rounded() ? String(Int(v)) : String(format: "%g", v)
    return english ? s : s.replacingOccurrences(of: ".", with: ",")
}
func zoneColor(_ z: Int?) -> Color {
    switch z {
    case 1: return .gray
    case 2: return .blue
    case 3: return .green
    case 4: return .orange
    case 5: return .red
    default: return .white
    }
}

struct ContentView: View {
    @EnvironmentObject var wm: WorkoutManager
    var body: some View {
        if wm.running { WorkoutView() }
        else if let s = wm.summary { SummaryView(summary: s) }
        else { StartView() }
    }
}

struct StartView: View {
    @EnvironmentObject var wm: WorkoutManager
    @State private var food = false
    @State private var days = false
    var body: some View {
        ScrollView {
            VStack(spacing: 8) {
                Text("Dr. Muskel Coach").font(.headline).foregroundColor(lime)
                if let w = wm.unfinished, w.doneSets > 0 {
                    Text(wm.tx("Training nicht beendet: ", "Unfinished workout: ") + w.t).font(.footnote).multilineTextAlignment(.center)
                    Button(wm.tx("Weitermachen", "Continue")) { wm.resumeUnfinished() }.tint(lime)
                    Button(wm.tx("Speichern & beenden", "Save & finish")) { wm.saveUnfinished() }
                } else if let p = wm.plan, let d = p.days.first(where: { $0.i == p.next }) ?? p.days.first {
                    Text(d.t).font(.footnote).multilineTextAlignment(.center)
                    Button { wm.startLocal(d) } label: { Label(wm.tx("Training starten", "Start workout"), systemImage: "play.fill") }.tint(lime)
                    if p.days.count > 1 { Button(wm.tx("Anderer Tag", "Other day")) { days = true } }
                    Text(wm.tx("Läuft komplett auf der Uhr – dein iPhone kann im Spind bleiben.", "Runs entirely on your watch – your iPhone can stay in the locker."))
                        .font(.caption2).foregroundColor(.gray).multilineTextAlignment(.center)
                } else {
                Text(wm.tx("Starte dein Training in der iPhone-App – die Uhr startet dann automatisch und misst deinen Puls.",
                           "Start your workout in the iPhone app – the watch then starts automatically and measures your heart rate."))
                    .font(.footnote).multilineTextAlignment(.center)
                }
                Button { food = true } label: { Label(wm.tx("Ernährung", "Nutrition"), systemImage: "fork.knife") }
                Button(wm.tx("Nur Puls messen", "Heart rate only")) {
                    let c = HKWorkoutConfiguration()
                    c.activityType = .traditionalStrengthTraining
                    c.locationType = .indoor
                    wm.begin(c)
                }
            }
        }
        .sheet(isPresented: $food, onDismiss: { FoodStore.shared.stop() }) { FoodView() }
        .sheet(isPresented: $days) {
            List(wm.plan?.days ?? [], id: \.i) { d in
                Button { days = false; wm.startLocal(d) } label: {
                    VStack(alignment: .leading) {
                        Text(d.t).font(.footnote)
                        Text("\(d.items.count) " + wm.tx("Übungen", "exercises")).font(.caption2).foregroundColor(.gray)
                    }
                }
            }
        }
    }
}

struct WorkoutView: View {
    @EnvironmentObject var wm: WorkoutManager
    @State private var editing = false
    @State private var askEnd = false
    @State private var list = false

    var body: some View {
        NavigationStack {
        TimelineView(.periodic(from: .now, by: 1)) { ctx in
            ScrollView {
                VStack(spacing: 3) {
                    if wm.paused {
                        Text(wm.tx("PAUSIERT", "PAUSED")).font(.headline).foregroundColor(.yellow)
                        Button { wm.togglePause() } label: { Label(wm.tx("Fortsetzen", "Resume"), systemImage: "play.fill") }.tint(lime)
                    } else if let end = wm.restEnd, end > ctx.date {
                        rest(end, now: ctx.date)
                    } else {
                        exercise
                    }
                    metrics(ctx.date)
                    if !wm.paused {
                        if !wm.exNext.isEmpty && wm.restEnd == nil {
                            Text(wm.tx("Danach: ", "Next: ") + wm.exNext).font(.caption2).foregroundColor(.gray).lineLimit(1)
                        }
                    }
                    HStack(spacing: 6) {
                        if !wm.paused {
                            Button { wm.togglePause() } label: { Image(systemName: "pause.fill") }
                                .tint(.yellow).accessibilityLabel(wm.tx("Training pausieren", "Pause workout"))
                        }
                        if wm.exercises.isEmpty {
                            Button(role: .destructive) { askEnd = true } label: { Image(systemName: "xmark") }
                                .tint(.red).accessibilityLabel(wm.tx("Beenden", "End"))
                        } else if wm.paused || !wm.allDone {
                            Button { askEnd = true } label: { Label(wm.tx("Fertig", "Finish"), systemImage: "trophy.fill").lineLimit(1).minimumScaleFactor(0.6) }
                                .tint(lime).accessibilityLabel(wm.tx("Training beenden", "End workout"))
                        }
                    }.padding(.top, 6)
                    if !wm.exercises.isEmpty, !wm.paused {
                        Button { list = true } label: { Label(wm.tx("Übung wechseln", "Switch exercise"), systemImage: "list.bullet") }.font(.footnote)
                    }
                }.padding(.bottom, 20).padding(.top, -8)   // Platz, den die Leiste mit dem Zurück-Pfeil kostet
            }
            // Fest am unteren Rand: ohne Scrollen erreichbar, auf jeder Uhrgröße
            .safeAreaInset(edge: .bottom, spacing: 4) {
                if !wm.paused {
                    if wm.allDone { bottomButton(wm.tx("Training fertig", "Finish workout"), "trophy.fill") { askEnd = true } }
                    else if (wm.restEnd ?? .distantPast) <= ctx.date {
                        if wm.canDone { bottomButton(wm.tx("Satz fertig", "Set done"), "checkmark") { wm.setDone() } }
                        else if wm.exerciseDone, let n = wm.nextExercise { bottomButton(wm.tx("Weiter", "Next"), "chevron.right") { wm.jump(n) } }
                    }
                }
            }
            .ignoresSafeArea(edges: .bottom)   // der Streifen unter dem Knopf wird für Gewicht und Puls gebraucht
        }
        .toolbar {
            if !wm.paused, wm.previousExercise != nil {
                ToolbarItem(placement: .topBarLeading) {
                    Button { wm.back() } label: { Image(systemName: "chevron.left") }
                        .accessibilityLabel(wm.tx("Zurück zur vorherigen Übung", "Back to previous exercise"))
                }
            }
        }
        }
        .sheet(isPresented: $editing) { SetEditor() }
        .sheet(isPresented: $list) { ExerciseList() }
        .confirmationDialog(wm.local != nil || wm.handover != nil ? wm.tx("Training beenden?", "End workout?") : wm.tx("Messung beenden?", "End tracking?"), isPresented: $askEnd, titleVisibility: .visible) {
            Button(wm.allDone ? wm.tx("Fertig 🏆", "Finish 🏆") : wm.tx("Beenden", "End"), role: wm.allDone ? nil : .destructive) { wm.finishHere() }
            Button(wm.tx("Weiter trainieren", "Keep going"), role: .cancel) {}
        } message: {
            if wm.local != nil || wm.handover != nil {
                Text(wm.exercises.contains { $0.done > 0 } ? wm.tx("Deine fertigen Sätze werden gespeichert.", "Your completed sets will be saved.")
                     : wm.tx("Noch kein Satz abgehakt – im Verlauf wird nichts gespeichert.", "No set ticked off yet – nothing will be saved to your history."))
            } else {
            Text(wm.tx("Die Uhr hört auf zu messen.", "The watch stops tracking."))
            }
        }
    }

    private func bottomButton(_ title: String, _ icon: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: icon).lineLimit(1).minimumScaleFactor(0.7).padding(.horizontal, 8)
                .font(.system(size: 17, weight: .semibold, design: .rounded)).foregroundColor(.black)
                .frame(maxWidth: .infinity, minHeight: 38)
                .background(Capsule().fill(lime))
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 12).padding(.bottom, 8)   // Abstand zu den runden Ecken, auch auf der Ultra
        .background(Color.black)
    }

    @ViewBuilder private func rest(_ end: Date, now: Date) -> some View {
        if wm.finishedTitle.isEmpty {
            Text(wm.tx("SATZPAUSE", "REST")).font(.caption).foregroundColor(.gray)
        } else {
            Text(wm.finishedTitle + wm.tx(" fertig ✓", " done ✓")).font(.caption).foregroundColor(lime).lineLimit(2).multilineTextAlignment(.center)
        }
        Text(mmss(Int(ceil(end.timeIntervalSince(now))))).font(.system(size: 42, weight: .bold, design: .rounded)).monospacedDigit().foregroundColor(lime)
        HStack(spacing: 6) {
            Button("+15 s") { wm.extendRest() }
            Button { wm.skipRest() } label: { Image(systemName: "forward.fill") }
                .tint(lime).accessibilityLabel(wm.tx("Pause überspringen", "Skip rest"))
        }
        if !wm.exTitle.isEmpty {
            Text(wm.tx("Gleich: ", "Up next: ") + wm.exTitle).font(.footnote).lineLimit(2).multilineTextAlignment(.center)
        }
        setLine
    }

    /// „Übung 1 von 5“
    @ViewBuilder private var position: some View {
        if wm.exercises.count > 1 {
            HStack(spacing: 4) {
            if wm.local != nil { Image(systemName: "applewatch").font(.caption2).foregroundColor(lime).accessibilityLabel(wm.tx("Läuft auf der Uhr", "Running on the watch")) }
            Text(wm.tx("Übung \(wm.exIndex + 1) von \(wm.exercises.count)", "Exercise \(wm.exIndex + 1) of \(wm.exercises.count)")).font(.caption2).foregroundColor(.gray)
            }
        }
    }

    /// Übung, Gewicht, Puls und „Satz fertig“ sollen ohne Scrollen zusammen passen, auch auf 40 mm.
    @ViewBuilder private var exercise: some View {
        if wm.editable, !wm.setLabel.isEmpty {
            HStack(spacing: 4) {
                if wm.local != nil { Image(systemName: "applewatch").foregroundColor(lime).accessibilityLabel(wm.tx("Läuft auf der Uhr", "Running on the watch")) }
                Text(shortPosition).foregroundColor(.gray).lineLimit(1).minimumScaleFactor(0.7)
            }.font(.caption2)
        } else {
            position
        }
        exerciseName(wm.exTitle.isEmpty ? wm.title : wm.exTitle)
        if wm.editable { setButton } else { setLine }
        if wm.exerciseDone {
            Button { wm.reopen() } label: {
                Label(wm.tx("Satz wieder öffnen", "Reopen last set"), systemImage: "arrow.uturn.backward")
                    .font(.footnote).lineLimit(1).minimumScaleFactor(0.7)
                    .frame(maxWidth: .infinity, minHeight: 32)
                    .background(Capsule().fill(Color.white.opacity(0.2)))
            }
            .buttonStyle(.plain)
        }
    }

    /// „Übung 2/9 · Satz 2/4“
    private var shortPosition: String {
        let set = wm.setLabel.replacingOccurrences(of: wm.tx(" von ", " of "), with: "/")
        guard wm.exercises.count > 1 else { return set }
        return wm.tx("Übung", "Exercise") + " \(wm.exIndex + 1)/\(wm.exercises.count) · " + set
    }

    /// Kurze Namen groß in einer Zeile, längere kleiner, sehr lange in zwei Zeilen.
    private func exerciseName(_ name: String) -> some View {
        ViewThatFits(in: .horizontal) {
            Text(name).font(.headline).lineLimit(1)
            Text(name).font(.system(size: 13, weight: .semibold)).lineLimit(1)
            Text(name).font(.system(size: 13, weight: .semibold)).lineLimit(2).multilineTextAlignment(.center)
        }.foregroundColor(lime)
    }

    @ViewBuilder private var setLine: some View {
        if wm.editable {
            if !wm.setLabel.isEmpty { Text(wm.setLabel).font(.caption).foregroundColor(.gray) }
            setButton
        } else if !wm.exSub.isEmpty {
            Text(wm.exSub).font(.system(size: 17, weight: .semibold, design: .rounded)).multilineTextAlignment(.center)
        }
    }

    private var setButton: some View {
        Button { editing = true } label: {
            HStack(spacing: 6) {
                Text(setText).font(.system(size: 19, weight: .semibold, design: .rounded)).lineLimit(1).minimumScaleFactor(0.7)
                Image(systemName: "pencil").font(.caption)
            }
            .frame(maxWidth: .infinity, minHeight: 36)
            .background(Capsule().fill(Color.white.opacity(0.2)))
        }
        .buttonStyle(.plain)
        .accessibilityHint(wm.tx("Gewicht und Wiederholungen ändern", "Change weight and reps"))
    }

    private var setText: String {
        let r = number(wm.reps, english: wm.english) + (wm.hold ? " s" : "")
        if wm.kg > 0 { return "\(number(wm.kg, english: wm.english)) kg × \(r)" }
        return wm.hold ? r : r + wm.tx(" Wdh.", " reps")
    }

    @ViewBuilder private func metrics(_ now: Date) -> some View {
        HStack(spacing: 10) {
            HStack(spacing: 2) {
                Image(systemName: "heart.fill").foregroundColor(.red).font(.caption)
                Text(wm.hr > 0 ? "\(Int(wm.hr))" : "--").font(.system(size: 22, weight: .bold, design: .rounded)).monospacedDigit()
                    .foregroundColor(zoneColor(wm.zone))
            }
            Text(clock(wm.shownTime(at: now))).font(.system(size: 18, weight: .medium, design: .rounded)).monospacedDigit().foregroundColor(.gray)
        }
        HStack(spacing: 8) {
            if let z = wm.zone { Text("Zone \(z)").foregroundColor(zoneColor(z)) }
            Text("\(Int(wm.kcal)) kcal").foregroundColor(.orange)
        }.font(.footnote)
    }
}

/// Gewicht und Wiederholungen mit der Krone ändern: Feld antippen, dann drehen.
struct SetEditor: View {
    enum Field { case kg, reps }
    @EnvironmentObject var wm: WorkoutManager
    @Environment(\.dismiss) private var dismiss
    @FocusState private var focus: Field?
    @State private var kgCrown = 0.0
    @State private var repsCrown = 0.0

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 6) {
                tile(.kg, number(wm.kg, english: wm.english), "kg", $kgCrown)
                    .onChange(of: kgCrown) { old, new in
                        let n = Int(new.rounded()) - Int(old.rounded())
                        if n != 0 { wm.changeKg(n) }
                    }
                tile(.reps, number(wm.reps, english: wm.english), wm.hold ? wm.tx("Sek.", "sec") : wm.tx("Wdh.", "reps"), $repsCrown)
                    .onChange(of: repsCrown) { old, new in
                        let n = Int(new.rounded()) - Int(old.rounded())
                        if n != 0 { wm.changeReps(n) }
                    }
            }
            Text(wm.tx("Antippen, dann Krone drehen", "Tap, then turn the crown")).font(.caption2).foregroundColor(.gray)
            Button(wm.tx("Fertig", "Done")) { dismiss() }.tint(lime)
        }
        .onAppear { focus = .kg }
    }

    private func tile(_ f: Field, _ value: String, _ unit: String, _ crown: Binding<Double>) -> some View {
        VStack(spacing: 0) {
            Text(value).font(.system(size: 30, weight: .bold, design: .rounded)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.5)
            Text(unit).font(.caption2).foregroundColor(.gray)
        }
        .frame(maxWidth: .infinity, minHeight: 60)
        .background(RoundedRectangle(cornerRadius: 10).fill(Color.white.opacity(0.1)))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(focus == f ? lime : .clear, lineWidth: 2))
        .focusable()
        .focused($focus, equals: f)
        .digitalCrownRotation(crown, from: -100000, through: 100000, by: 1, sensitivity: f == .kg ? .low : .medium, isContinuous: false, isHapticFeedbackEnabled: true)
        .onTapGesture { focus = f }
    }
}

struct ExerciseRow: Equatable {
    let index: Int, id: String, title: String, done: Int, total: Int
}

/// Übungen des Trainings: andere Übung wählen (Gerät belegt) oder letzten Satz zurücknehmen
struct ExerciseList: View {
    @EnvironmentObject var wm: WorkoutManager
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        List {
            ForEach(wm.exercises, id: \.index) { x in
                Button { wm.jump(x); dismiss() } label: {
                    HStack {
                        VStack(alignment: .leading) {
                            Text(x.title).font(.footnote).foregroundColor(x.index == wm.exIndex ? lime : .white)
                            Text("\(x.done)/\(x.total) " + wm.tx("Sätze", "sets")).font(.caption2).foregroundColor(.gray)
                        }
                        Spacer()
                        if x.done == x.total { Image(systemName: "checkmark").foregroundColor(lime) }
                    }
                }
            }
            if let w = wm.local, w.doneSets > 0 {
                Button { wm.undo(); dismiss() } label: { Label(wm.tx("Letzten Satz zurück", "Undo last set"), systemImage: "arrow.uturn.backward") }
            }
        }
    }
}

struct SummaryView: View {
    @EnvironmentObject var wm: WorkoutManager
    let summary: WorkoutSummary
    var body: some View {
        ScrollView {
            VStack(spacing: 6) {
                Text(wm.tx("Geschafft! 💪", "Well done! 💪")).font(.headline).foregroundColor(lime)
                Text(summary.title).font(.caption).foregroundColor(.gray)
                row(wm.tx("Dauer", "Duration"), clock(summary.seconds), .white)
                if let n = summary.sets { row(wm.tx("Sätze", "Sets"), "\(n)", lime) }
                row(wm.tx("Kalorien", "Calories"), "\(Int(summary.kcal.rounded())) kcal", .orange)
                if summary.avgHr > 0 { row(wm.tx("Ø Puls", "Avg HR"), "\(Int(summary.avgHr.rounded()))", .red) }
                if summary.maxHr > 0 { row(wm.tx("Max. Puls", "Max HR"), "\(Int(summary.maxHr.rounded()))", .red) }
                Text(summary.saved ? wm.tx("In Apple Health gespeichert", "Saved to Apple Health")
                                   : wm.tx("Nicht in Apple Health gespeichert – bitte Freigabe prüfen", "Not saved to Apple Health – please check permissions"))
                    .font(.caption2).foregroundColor(.gray).multilineTextAlignment(.center)
                if let n = summary.sets, n > 0 {
                    Text(wm.tx("Steht im Verlauf, sobald du die iPhone-App öffnest", "Appears in your history once you open the iPhone app"))
                        .font(.caption2).foregroundColor(.gray).multilineTextAlignment(.center)
                }
                Button(wm.tx("Fertig", "Done")) { wm.summary = nil }.tint(lime).padding(.top, 4)
            }
        }
    }
    private func row(_ name: String, _ value: String, _ color: Color) -> some View {
        HStack {
            Text(name).font(.footnote)
            Spacer()
            Text(value).font(.system(size: 18, weight: .bold, design: .rounded)).monospacedDigit().foregroundColor(color)
        }
    }
}
