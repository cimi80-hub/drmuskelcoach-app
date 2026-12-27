import Foundation

/// Trainingsplan vom iPhone: liegt auf der Uhr, damit das Training auch ohne iPhone in der Nähe läuft.
struct WatchPlan: Codable, Equatable {
    struct SetValue: Codable, Equatable { var kg: Double; var reps: Double; var done: Bool? }
    struct Item: Codable, Equatable {
        var id: String
        var t: String            // Name in der Sprache der App
        var target: String
        var rest: Double         // Satzpause in Sekunden
        var hold: Bool           // Sekunden statt Wiederholungen
        var walk: Bool           // Laufband: kg = km/h, reps = Minuten
        var ss: Bool             // Supersatz mit der nächsten Übung
        var skip: Bool?          // am iPhone übersprungen
        var step: Double?        // Gewichtsschritt der Krone in kg (Hanteln 2,5, sonst 5)
        var sets: [SetValue]
    }
    struct Day: Codable, Equatable { var i: Int; var name: String; var t: String; var items: [Item] }
    var type: String             // strength | cali
    var next: Int                // Kennung (i) des nächsten Trainingstags
    var days: [Day]
}

/// Vollständiger Stand eines am iPhone gestarteten Trainings: Damit macht die Uhr allein weiter, wenn das iPhone nicht antwortet.
struct Handover: Codable, Equatable {
    var live: Double             // Kennung des Trainings am iPhone
    var day: Int
    var name: String
    var t: String
    var type: String
    var idx: Int
    var items: [WatchPlan.Item]
    init?(_ o: Any?) {
        guard let o, JSONSerialization.isValidJSONObject(o), let raw = try? JSONSerialization.data(withJSONObject: o),
              let h = try? JSONDecoder().decode(Handover.self, from: raw), h.items.indices.contains(h.idx) else { return nil }
        self = h
    }
    func matches(_ w: LocalWorkout) -> Bool {
        func plain(_ l: [WatchPlan.Item]) -> [[Double]] { l.map { i in [i.skip == true ? 1 : 0] + i.sets.flatMap { [$0.kg, $0.reps, $0.done == true ? 1 : 0] } } }
        return live == w.live && idx == w.idx && items.map(\.id) == w.items.map(\.id) && plain(items) == plain(w.items)
    }
}

/// Ein Training, das nur auf der Uhr läuft. Regeln wie am iPhone: Satzpause je Übung, Supersatz ohne Pause.
/// `state` hat dasselbe Format wie der Trainingsstand vom iPhone, `handle` versteht dieselben Befehle.
struct LocalWorkout: Codable, Equatable {
    var id: String
    var day: Int
    var name: String
    var t: String                // Name in der Sprache der App
    var type: String
    var start: Date
    var idx = 0
    var items: [WatchPlan.Item]
    var restEnd: Date?
    var lastDone: [Int] = []     // zuletzt abgehakt: Übung, Satz, Übung …
    var active: Double = 0       // Trainingszeit vor einem Neustart der Uhr-App
    var saved = Date()
    var live: Double?            // vom iPhone übernommen: dessen Kennung

    init(plan: WatchPlan, day d: WatchPlan.Day, now: Date = Date()) {
        id = UUID().uuidString; day = d.i; name = d.name; t = d.t; type = plan.type; start = now; items = d.items; saved = now
    }

    init(_ h: Handover, rest: Date?, now: Date = Date()) {
        id = UUID().uuidString; day = h.day; name = h.name; t = h.t; type = h.type; start = now; items = h.items; saved = now
        idx = h.idx; restEnd = rest; live = h.live
    }

    var doneSets: Int { items.reduce(0) { $0 + $1.sets.filter { $0.done == true }.count } }
    var allSets: Int { items.reduce(0) { $0 + $1.sets.count } }
    var finished: Bool { items.indices.allSatisfy { complete($0) } }
    func open(_ i: Int) -> Int? { items.indices.contains(i) && items[i].skip != true ? items[i].sets.firstIndex { $0.done != true } : nil }
    func complete(_ i: Int) -> Bool { open(i) == nil }
    /// Nächste offene Übung: erst weiter hinten, dann ausgelassene von vorn
    private func nextOpen(after i: Int) -> Int? {
        (Array(items.indices.dropFirst(i + 1)) + Array(items.indices.prefix(i))).first { !complete($0) }
    }
    private func key(_ i: Int) -> String { "\(idx):\(items[idx].id):\(i)" }

    func state(english: Bool) -> [String: Any] {
        func num(_ v: Double) -> String { let s = v == v.rounded() ? String(Int(v)) : String(format: "%g", v); return english ? s : s.replacingOccurrences(of: ".", with: ",") }
        guard items.indices.contains(idx) else { return [:] }
        let it = items[idx], set = english ? "Set" : "Satz"
        var o: [String: Any] = ["t": it.t, "d": false, "k": "", "xi": idx]
        o["x"] = items.map { x -> [String: Any] in ["id": x.id, "t": x.t, "d": x.sets.filter { $0.done == true }.count, "n": x.sets.count] }
        if let r = restEnd { o["r"] = r.timeIntervalSince1970 * 1000 }
        if let n = nextOpen(after: idx) { o["n"] = items[n].t }
        guard let i = open(idx) else {
            o["s"] = finished ? (english ? "All done 🏁" : "Alles geschafft 🏁") : (english ? "Exercise done ✓" : "Übung fertig ✓")
            return o
        }
        let s = it.sets[i]
        o["d"] = true; o["k"] = key(i); o["hold"] = it.hold
        if it.walk { o["s"] = "\(num(s.kg)) km/h · \(num(s.reps)) \(english ? "min" : "Min")" }
        else { o["sl"] = "\(set) \(i + 1) \(english ? "of" : "von") \(it.sets.count)"; o["kg"] = s.kg; o["reps"] = s.reps; o["step"] = it.step }
        return o
    }

    mutating func handle(_ o: [String: Any], now: Date = Date()) {
        switch o["cmd"] as? String {
        case "done": done(o, now)
        case "jump": if let i = o["i"] as? Int { jump(i) }
        case "reopen": reopen()
        case "rest":
            if o["v"] as? String == "plus", let r = restEnd { restEnd = r.addingTimeInterval(15) } else { restEnd = nil }
        default: break
        }
    }

    private mutating func done(_ o: [String: Any], _ now: Date) {
        guard items.indices.contains(idx), let i = open(idx), o["k"] as? String == key(i) else { return }
        let old = items[idx].sets[i]
        if let k = o["kg"] as? Double { items[idx].sets[i].kg = max(0, k) }
        if let r = o["reps"] as? Double { items[idx].sets[i].reps = max(0, r) }
        // Geändertes Gewicht gilt auch für die nächsten Sätze, die vorher dasselbe Gewicht hatten
        let kg = items[idx].sets[i].kg
        if kg != old.kg { for j in items[idx].sets.indices where j > i && items[idx].sets[j].kg == old.kg { items[idx].sets[j].kg = kg } }
        items[idx].sets[i].done = true
        lastDone += [idx, i]
        let it = items[idx]
        restEnd = it.walk ? nil : now.addingTimeInterval(it.rest)
        if it.ss, !it.walk, idx + 1 < items.count, !complete(idx + 1) { idx += 1; restEnd = nil }
        else if idx > 0, items[idx - 1].ss, !complete(idx - 1) { idx -= 1 }
        else if complete(idx), let n = nextOpen(after: idx) { idx = n }
        if finished { restEnd = nil }
    }

    /// Andere Übung wählen (Gerät belegt) – die ausgelassene kommt später wieder dran
    mutating func jump(_ i: Int) { if items.indices.contains(i) { idx = i; if items[i].skip == true { items[i].skip = false } } }

    /// Letzten Satz der gewählten, schon fertigen Übung wieder öffnen (aus Versehen abgehakt)
    private mutating func reopen() {
        guard items.indices.contains(idx), complete(idx), let s = items[idx].sets.lastIndex(where: { $0.done == true }) else { return }
        items[idx].sets[s].done = false
        restEnd = nil
        if let p = stride(from: lastDone.count - 2, through: 0, by: -2).first(where: { lastDone[$0] == idx && lastDone[$0 + 1] == s }) { lastDone.removeSubrange(p...p + 1) }
    }

    /// Letzten Satz wieder öffnen
    mutating func undo() {
        guard lastDone.count >= 2 else { return }
        let s = lastDone.removeLast(), e = lastDone.removeLast()
        items[e].sets[s].done = false
        idx = e; restEnd = nil
    }

    /// Stand fürs iPhone, sobald es wieder da ist
    func sync() -> [String: Any] {
        ["cmd": "sync", "live": live ?? 0, "idx": idx, "r": (restEnd?.timeIntervalSince1970 ?? 0) * 1000,
         "items": items.map { i -> [String: Any] in ["id": i.id, "skip": i.skip == true, "sets": i.sets.map { ["kg": $0.kg, "reps": $0.reps, "done": $0.done == true] as [String: Any] }] }]
    }

    /// Ergebnis fürs iPhone; nil, wenn kein Satz abgehakt wurde
    func result(seconds: Double, now: Date = Date()) -> String? {
        guard doneSets > 0 else { return nil }
        let list: [[String: Any]] = items.compactMap { it in
            let d = it.sets.filter { $0.done == true }
            return d.isEmpty ? nil : ["id": it.id, "target": it.target, "sets": d.map { ["kg": $0.kg, "reps": $0.reps] }]
        }
        var o: [String: Any] = ["id": id, "day": day, "name": name, "start": (start.timeIntervalSince1970 * 1000).rounded(),
                                "end": (now.timeIntervalSince1970 * 1000).rounded(), "mins": max(1, (seconds / 60).rounded()), "items": list]
        if let live { o["live"] = live }
        guard let raw = try? JSONSerialization.data(withJSONObject: o, options: [.sortedKeys]) else { return nil }
        return String(data: raw, encoding: .utf8)
    }
}

/// Gewicht mit der Krone: immer auf den nächsten glatten Schritt, z. B. 62,5 → 65 oder 60 bei 5 kg
func turned(_ kg: Double, by steps: Int, step: Double) -> Double {
    let n = kg / step
    return min(999, max(0, ((steps > 0 ? n.rounded(.down) : n.rounded(.up)) + Double(steps)) * step))
}

extension WatchPlan {
    /// Nach dem Training: neue Gewichte merken und den nächsten Tag vorschlagen, bis das iPhone einen neuen Plan schickt
    mutating func learn(from w: LocalWorkout) {
        guard w.doneSets > 0, let d = days.firstIndex(where: { $0.i == w.day }) else { return }
        for it in w.items {
            guard let k = days[d].items.firstIndex(where: { $0.id == it.id }) else { continue }
            for (j, s) in it.sets.enumerated() where s.done == true && days[d].items[k].sets.indices.contains(j) {
                days[d].items[k].sets[j] = SetValue(kg: s.kg, reps: s.reps)
            }
        }
        next = days[(d + 1) % days.count].i
    }
}
