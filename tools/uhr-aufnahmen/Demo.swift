import SwiftUI

// Nur für Werbeaufnahmen im Simulator: zeigt die echten Ansichten der Watch-App mit Beispieldaten.
// Diese Datei gehört nicht zur ausgelieferten App (siehe aufnehmen.sh).
let demoScene = ProcessInfo.processInfo.environment["SZENE"] ?? "start"
let demoEnglish = ProcessInfo.processInfo.environment["SPRACHE"] == "en"
let demoNumber = Double(ProcessInfo.processInfo.environment["WERT"] ?? "") ?? 300
var demoPath: [FoodRoute] = []
var demoSeconds: TimeInterval = 767

@main
struct DemoApp: App {
    init() {
        let d = UserDefaults.standard
        d.removePersistentDomain(forName: Bundle.main.bundleIdentifier ?? "")
        d.set(demoEnglish ? "en" : "de", forKey: "lang")
        d.set(false, forKey: "foodVoice")
        d.set(false, forKey: "foodAuto")   // sonst hört die Ernährung beim Öffnen von selbst zu
        d.set(true, forKey: "foodAllowed")
    }
    var body: some Scene { WindowGroup { DemoView().environmentObject(WorkoutManager.shared) } }
}

struct DemoView: View {
    @EnvironmentObject var wm: WorkoutManager
    @State private var ready = false
    @State private var sheet = false

    var body: some View {
        Group { if ready { ContentView() } else { Color.black } }
            .sheet(isPresented: $sheet) { content }
            .task { await prepare() }
    }

    @ViewBuilder private var content: some View {
        switch demoScene {
        case "gewicht": SetEditor()
        case "liste": ExerciseList()
        default: FoodView()
        }
    }

    @MainActor private func prepare() async {
        let raw = try! Data(contentsOf: Bundle.main.url(forResource: "plan", withExtension: "json")!)
        let all = try! JSONDecoder().decode([String: WatchPlan].self, from: raw)
        let plan = all[demoEnglish ? "en" : "de"]!
        wm.setMaxHr(191)
        wm.setPlan(String(data: try! JSONEncoder().encode(plan), encoding: .utf8)!)
        if demoScene.hasPrefix("essen") { await food(); ready = true; sheet = true; return }
        if demoScene != "start" { workout(plan) }
        ready = true
        sheet = ["gewicht", "liste"].contains(demoScene)
    }

    @MainActor private func workout(_ plan: WatchPlan) {
        if demoScene == "fertig" {
            wm.summary = WorkoutSummary(title: plan.days[1].t, seconds: 3422, kcal: 386, avgHr: 124, maxHr: 158, saved: true, sets: 25)
            return
        }
        var w = LocalWorkout(plan: plan, day: plan.days[1])
        func done(_ i: Int, _ sets: ClosedRange<Int>) { for s in sets { w.items[i].sets[s].done = true } }
        done(0, 0...0); done(1, 0...0)
        w.idx = 1
        wm.hr = 138; wm.kcal = 92
        if demoScene == "pause" { done(1, 1...1); w.restEnd = Date().addingTimeInterval(demoNumber); wm.hr = 146; wm.kcal = 101; demoSeconds = 812 }
        if demoScene == "satz2" { done(1, 1...1); wm.hr = 121; wm.kcal = 108; demoSeconds = 932 }
        if demoScene == "zurueck" { done(1, 1...(w.items[1].sets.count - 1)) }
        if demoScene == "alles-fertig" { for i in w.items.indices { done(i, 0...(w.items[i].sets.count - 1)) }; w.idx = w.items.count - 1 }
        if demoScene == "satz-lang" { w.items[1].t = demoEnglish ? "Glute kickback on the cable machine (standing)" : "Seitliches Gehen mit Miniband (Lateral Walks)" }
        wm.local = w
        wm.title = w.t
        wm.running = true
        wm.apply(w.state(english: demoEnglish))
        if demoScene == "gewicht" { wm.kg = demoNumber }
    }

    @MainActor private func food() async {
        let s = FoodStore.shared
        guard let d = await s.load() else { return }
        func id(_ n: String) -> Food { d.engine.common.first { $0.label == n }!.food }
        let rice = id("Reis gekocht"), skyr = id("Skyr"), banana = id("Banane"), chicken = id("Hähnchenbrust gegrillt")
        if demoScene == "essen-heute" { for (f, g) in [(skyr, 150.0), (banana, 120), (chicken, 200), (rice, 300)] { s.pick(f, g) }; s.reset(); demoPath = [.today] }
        d.engine.usage = [rice.id: 9, skyr.id: 7, banana.id: 5]
        d.engine.last = [rice.id: 250, skyr.id: 150, banana.id: 120]
        if demoScene == "essen-menge" { d.engine.last[rice.id] = demoNumber; demoPath = [.pick(rice.id)] }
        if demoScene == "essen-gespeichert" { s.pick(rice, demoNumber) }
    }
}
