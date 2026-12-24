import Foundation
// Test des Uhr-Trainings unter Linux: swiftc LocalWorkout.swift main.swift && ./test plan.json (Plan aus der Web-App)
var bad = 0
func ok(_ n: String, _ c: Bool, _ x: @autoclosure () -> Any = "") { if !c { bad += 1 }; print((c ? "OK   " : "FAIL ") + n + (c ? "" : "  → \(x())")) }
let t0 = Date(timeIntervalSince1970: 1_800_000_000)
typealias P = WatchPlan
func item(_ id: String, _ n: Int, kg: Double = 60, rest: Double = 90, ss: Bool = false, walk: Bool = false) -> P.Item {
    P.Item(id: id, t: id.uppercased(), target: "8–12", rest: rest, hold: false, walk: walk, ss: ss, sets: (0..<n).map { _ in P.SetValue(kg: kg, reps: 10) })
}
func plan(_ i: [P.Item]) -> P { P(type: "strength", next: 0, days: [P.Day(i: 0, name: "Tag 1", t: "Tag 1", items: i), P.Day(i: 1, name: "Tag 2", t: "Tag 2", items: [item("z", 1)])]) }
func new(_ i: [P.Item]) -> LocalWorkout { let p = plan(i); return LocalWorkout(plan: p, day: p.days[0], now: t0) }
func tick(_ w: inout LocalWorkout, _ x: [String: Any] = [:], at: Date = t0) {
    var o = x; o["cmd"] = "done"; o["k"] = w.state(english: false)["k"]; w.handle(o, now: at)
}
var w = new([item("a", 2), item("b", 1)])
var s = w.state(english: false)
ok("Startzustand", s["t"] as? String == "A" && s["sl"] as? String == "Satz 1 von 2" && s["kg"] as? Double == 60 && s["n"] as? String == "B" && s["r"] == nil, s)
let first = s["k"]
tick(&w, ["kg": 62.5, "reps": 9.0])
ok("Satz fertig mit Änderung", w.items[0].sets[0] == P.SetValue(kg: 62.5, reps: 9, done: true) && w.restEnd == t0.addingTimeInterval(90))
ok("Neues Gewicht gilt weiter, Wdh. nicht", w.items[0].sets[1].kg == 62.5 && w.items[0].sets[1].reps == 10)
w.handle(["cmd": "done", "k": first as Any], now: t0); ok("Doppelt gedrückt zählt einmal", w.doneSets == 1)
w.handle(["cmd": "rest", "v": "plus"]); ok("+15 s", w.restEnd == t0.addingTimeInterval(105))
w.handle(["cmd": "rest", "v": "skip"]); ok("Pause überspringen", w.restEnd == nil)
tick(&w); ok("Übung fertig → nächste, mit Pause", w.idx == 1 && w.restEnd != nil && w.state(english: false)["t"] as? String == "B")
w.undo(); ok("Letzter Satz zurück", w.idx == 0 && w.doneSets == 1 && w.restEnd == nil)
tick(&w); tick(&w); s = w.state(english: true)
ok("Alles fertig", w.finished && w.restEnd == nil && s["d"] as? Bool == false && (s["s"] as? String ?? "").contains("All done"), s)
w.handle(["cmd": "reopen"]); s = w.state(english: false)
ok("Fertige Übung: letzten Satz wieder öffnen", w.idx == 1 && w.doneSets == 2 && s["d"] as? Bool == true && w.lastDone == [0, 0, 0, 1], w.lastDone)
w.handle(["cmd": "reopen"]); ok("Doppelt gedrückt öffnet nur einen Satz", w.doneSets == 2)
w.handle(["cmd": "jump", "i": 0]); w.handle(["cmd": "reopen"]); ok("Zurück zur vorherigen Übung und Satz öffnen", w.idx == 0 && w.open(0) == 1 && w.doneSets == 1)
ok("Krone in 5 kg", turned(60, by: 1, step: 5) == 65 && turned(62.5, by: 1, step: 5) == 65 && turned(62.5, by: -1, step: 5) == 60 && turned(62.5, by: 2, step: 5) == 70)
ok("Krone in 2,5 kg, nie unter 0", turned(20, by: 1, step: 2.5) == 22.5 && turned(21, by: -1, step: 2.5) == 20 && turned(2.5, by: -4, step: 2.5) == 0)
var q = item("a", 1); q.step = 2.5; ok("Schritt kommt in der Anzeige an", new([q]).state(english: false)["step"] as? Double == 2.5)
w = new([item("a", 2, ss: true), item("b", 2)])
tick(&w); ok("Supersatz ohne Pause", w.idx == 1 && w.restEnd == nil)
tick(&w); ok("Supersatz zurück mit Pause", w.idx == 0 && w.restEnd != nil)
tick(&w); tick(&w); ok("Supersatz fertig", w.finished)
w = new([item("a", 1), item("b", 1), item("c", 1)])
w.jump(2); tick(&w); ok("Ausgelassene Übung kommt zurück", w.idx == 0)
w = new([item("a", 3), item("b", 2)]); tick(&w); w.jump(1); tick(&w); w.jump(0); s = w.state(english: false)
let rows = s["x"] as? [[String: Any]] ?? []
ok("Gerät besetzt: wechseln und bei Satz 2 weiter", s["sl"] as? String == "Satz 2 von 3" && s["xi"] as? Int == 0 && rows.map { $0["d"] as? Int } == [1, 1] && rows.map { $0["n"] as? Int } == [3, 2], s)
w = new([item("laufband", 1, kg: 4, walk: true), item("a", 1)])
s = w.state(english: false); ok("Laufband", s["s"] as? String == "4 km/h · 10 Min" && s["kg"] == nil, s)
tick(&w); ok("Laufband ohne Satzpause", w.idx == 1 && w.restEnd == nil)
w = new([item("a", 2), item("b", 1)]); ok("Ohne Satz kein Ergebnis", w.result(seconds: 100) == nil)
tick(&w, ["kg": 62.5]); let r = w.result(seconds: 1500, now: t0.addingTimeInterval(1500))!
let j = try JSONSerialization.jsonObject(with: Data(r.utf8)) as! [String: Any], its = j["items"] as! [[String: Any]]
ok("Ergebnis nur mit erledigten Sätzen", its.count == 1 && (its[0]["sets"] as! [Any]).count == 1 && j["mins"] as? Double == 25 && j["start"] as? Double == 1_800_000_000_000, r)
var p = plan([item("a", 2), item("b", 1)]); p.learn(from: w)
ok("Plan merkt Gewicht und nächsten Tag", p.next == 1 && p.days[0].items[0].sets[0].kg == 62.5 && p.days[0].items[0].sets[1].kg == 60 && p.days[0].items[0].sets[0].done == nil)
let raw = try JSONEncoder().encode(w); ok("Speichern und Laden", try JSONDecoder().decode(LocalWorkout.self, from: raw) == w)
// iPhone weg: Die Uhr übernimmt den Stand vom iPhone
let phone: [String: Any] = ["live": 123.0, "day": 0, "name": "Tag 1", "t": "Tag 1", "type": "strength", "idx": 0, "items": [
    ["id": "a", "t": "A", "target": "8", "rest": 90, "hold": false, "walk": false, "ss": false, "skip": false, "sets": [["kg": 60, "reps": 10, "done": true], ["kg": 62.5, "reps": 10, "done": false]]],
    ["id": "b", "t": "B", "target": "8", "rest": 60, "hold": false, "walk": false, "ss": false, "skip": true, "sets": [["kg": 20, "reps": 8, "done": false]]],
    ["id": "c", "t": "C", "target": "8", "rest": 60, "hold": false, "walk": false, "ss": false, "skip": false, "sets": [["kg": 30, "reps": 8, "done": false]]]] as [[String: Any]]]
let h = Handover(phone)!
w = LocalWorkout(h, rest: nil, now: t0); s = w.state(english: false)
ok("Übernahme: gleicher Satz", s["k"] as? String == "0:a:1" && s["sl"] as? String == "Satz 2 von 2" && s["kg"] as? Double == 62.5 && h.matches(w), s)
w.handle(["cmd": "done", "k": "0:a:1"], now: t0)
ok("Übernahme: nächste Übung, Übersprungenes bleibt weg", w.idx == 2 && w.restEnd == t0.addingTimeInterval(90) && !h.matches(w), w.idx)
w.handle(["cmd": "jump", "i": 1]); ok("Übersprungene Übung wieder aufnehmen", w.idx == 1 && w.open(1) == 0)
let y = w.sync(); ok("Abgleich fürs iPhone", JSONSerialization.isValidJSONObject(y) && (y["items"] as! [[String: Any]]).count == 3 && y["live"] as? Double == 123, y)
ok("Ergebnis kennt das iPhone-Training", w.result(seconds: 60)!.contains("\"live\":123"))
ok("Kaputter Stand wird abgelehnt", Handover(["live": 1]) == nil && Handover(nil) == nil)
if CommandLine.arguments.count > 1 {
    let web = try JSONDecoder().decode(WatchPlan.self, from: Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1])))
    var x = LocalWorkout(plan: web, day: web.days.first { $0.i == web.next }!, now: t0)
    var n = 0; while !x.finished && n < 500 { tick(&x); n += 1 }
    ok("Echter Plan aus der Web-App läuft durch", x.finished && n == x.allSets, "\(n)/\(x.allSets)")
    print(x.result(seconds: 3600, now: t0.addingTimeInterval(3600))!)
}
print(bad == 0 ? "ALLES OK" : "\(bad) FEHLER"); exit(bad == 0 ? 0 : 1)
