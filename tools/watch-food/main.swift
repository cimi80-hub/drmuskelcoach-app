import Foundation
// Test der Uhr-Ernährung unter Linux: swiftc FoodEngine.swift main.swift && ./test <foods.json> <fixtures.json>
let args = CommandLine.arguments
let t0 = Date()
let engine = try FoodEngine(data: Data(contentsOf: URL(fileURLWithPath: args[1])))
print("geladen in \(Int(Date().timeIntervalSince(t0) * 1000)) ms, \(engine.foods.count) Lebensmittel")
var bad = 0
func ok(_ n: String, _ c: Bool, _ x: @autoclosure () -> String = "") { if !c { bad += 1 }; print((c ? "OK   " : "FAIL ") + n + (c ? "" : "  → " + x())) }

let fx = try JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: args[2]))) as! [[Any]]
for f in fx {
    let q = f[0] as! String, want = f[1] as! [String], got = engine.search(q, limit: 3).map { $0.id }
    ok("Suche wie Webseite: \(q)", got.first == want.first, "\(got) statt \(want)")
}

func dialog(_ english: Bool = false) -> FoodDialog {
    engine.usage = [:]; engine.last = [:]
    let d = FoodDialog(engine: engine); d.english = english
    d.now = { Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 22, hour: 12, minute: 30))! }
    return d
}
func talk(_ name: String, _ says: [String], english: Bool = false, _ check: (FoodDialog, [DialogReply]) -> Bool) {
    let d = dialog(english), r = says.map { d.handle($0) }
    ok(name, check(d, r), zip(says, r).map { "\n      „\($0)“ → \($1.text)" }.joined() + "\n      " + d.entries.map { "\($0.name) \($0.grams) \($0.meal)" }.joined(separator: " | "))
    if CommandLine.arguments.contains("-v") { for (a, b) in zip(says, r) { print("        „\(a)“ → \(b.text)") } }
}
func has(_ e: DiaryEntry, _ n: String, _ g: Double) -> Bool { FoodEngine.norm(e.name).contains(n) && abs(e.grams - g) < 0.5 }

talk("Beispiel: Reis, dann Menge", ["Ich habe Reis gekocht", "300 g"]) { d, r in r[0].question && r[0].text.contains("Wie viel Gramm") && !r[1].question && d.entries.count == 1 && has(d.entries[0], "reis gekocht", 300) && d.entries[0].meal == "mittag" }
talk("Alles in einem Satz", ["Reis gekocht 300 Gramm und Hähnchenbrust 150 Gramm"]) { d, r in d.entries.count == 2 && has(d.entries[0], "reis gekocht", 300) && has(d.entries[1], "haehnchen brust", 150) }
talk("Diktat ohne Komma", ["Reis gekocht 300 g Hähnchenbrust 150 g"]) { d, _ in d.entries.count == 2 && has(d.entries[0], "reis", 300) && has(d.entries[1], "haehnchen", 150) }
talk("Menge vorn ohne Komma", ["300 g Reis 150 g Hähnchenbrust"]) { d, _ in d.entries.count == 2 && has(d.entries[0], "gekocht", 300) && has(d.entries[1], "haehnchen", 150) }
talk("Zwei Rückfragen", ["Reis und Hähnchenbrust", "300", "150 Gramm."]) { d, r in r[0].question && r[1].question && !r[2].question && d.entries.count == 2 && has(d.entries[0], "gekocht", 300) && has(d.entries[1], "haehnchen", 150) }
talk("Nur eine Menge fehlt", ["Reis 300 g und Hähnchenbrust", "zweihundertfünfzig Gramm"]) { d, _ in has(d.entries[0], "reis", 300) && has(d.entries[1], "haehnchen", 250) }
talk("Zahl ohne Einheit = Gramm", ["Reis gekocht 300"]) { d, _ in has(d.entries[0], "reis", 300) }
talk("Reis ohne Angabe = gekocht", ["Reis 200 g"]) { d, _ in has(d.entries[0], "gekocht", 200) }
talk("Antwort mit roh", ["Reis", "100 Gramm roh"]) { d, _ in has(d.entries[0], "roh", 100) }
talk("Nudeln = gekocht", ["Nudeln 250 g"]) { d, _ in has(d.entries[0], "gekocht", 250) }
talk("Anderes Lebensmittel als Antwort", ["Reis", "Nein, Kartoffeln", "250 g"]) { d, r in r[1].question && has(d.entries[0], "kartoffel", 250) }
talk("Stückzahl", ["zwei Eier und eine Banane"]) { d, _ in d.entries.count == 2 && has(d.entries[0], "ei", 110) && has(d.entries[1], "banane", 120) && d.entries[0].estimated }
talk("Glas Milch", ["ein Glas Milch"]) { d, _ in has(d.entries[0], "milch", 200) }
talk("Snack", ["Snack 30 g Mandeln"]) { d, _ in has(d.entries[0], "mandel", 30) && d.entries[0].meal == "snack" }
talk("Frühstück", ["Zum Frühstück 80 g Haferflocken"]) { d, _ in has(d.entries[0], "hafer", 80) && d.entries[0].meal == "fruehstueck" }
talk("Gestern", ["Gestern 200 g Skyr"]) { d, _ in d.entries[0].date == "2026-12-21" }
talk("Kommazahl", ["0,5 Liter Milch"]) { d, _ in has(d.entries[0], "milch", 500) }
talk("Wasser", ["Wasser", "500 ml"]) { d, r in r[0].question && d.entries[0].water && d.entries[0].grams == 500 }
talk("Korrektur Menge", ["Reis gekocht 300 g und Hähnchenbrust 150 g", "Korrektur Reis 250 Gramm"]) { d, _ in d.entries.count == 2 && has(d.entries[0], "reis gekocht", 250) && has(d.entries[1], "haehnchen", 150) && d.entries[0].rev == 2 }
talk("Korrektur nur Zahl", ["Reis 300 g", "Nein, 200 Gramm"]) { d, _ in d.entries.count == 1 && has(d.entries[0], "reis", 200) }
talk("Korrektur in zwei Schritten", ["Reis 300 g", "Korrigieren", "Reis 180 Gramm"]) { d, r in r[1].question && has(d.entries[0], "reis", 180) }
talk("Korrektur Lebensmittel", ["Reis 300 g", "Falsch, Kartoffeln"]) { d, _ in d.entries.count == 1 && has(d.entries[0], "kartoffel", 300) }
talk("Korrektur roh", ["Reis 100 g", "Korrektur Reis roh"]) { d, _ in d.entries.count == 1 && has(d.entries[0], "roh", 100) }
talk("Löschen gezielt", ["Reis 300 g und Hähnchenbrust 150 g", "Lösche Reis"]) { d, _ in d.entries.count == 1 && has(d.entries[0], "haehnchen", 150) }
talk("Rückgängig", ["Reis 300 g", "Rückgängig"]) { d, _ in d.entries.isEmpty }
talk("Abbrechen speichert nichts", ["Reis", "Abbrechen"]) { d, r in d.entries.isEmpty && !r[1].question }
talk("Unbekannt, dann richtig", ["Xqzwvkk 100 g", "Reis 100 g"]) { d, r in r[0].question && d.entries.count == 1 && has(d.entries[0], "reis", 100) }
talk("Unverständliche Antwort endet", ["Reis", "hmm", "hmm", "hmm"]) { d, r in !r[3].question && d.entries.isEmpty }
talk("Englisch", ["cooked rice and 150 grams chicken breast", "300 grams"], english: true) { d, r in r[0].text.contains("how many grams") && !r[0].text.contains("Brown") && has(d.entries[0], "reis", 300) && has(d.entries[1], "haehnchen", 150) }
talk("Rohreis ist poliert", ["Reis roh 80 g"]) { d, _ in d.entries[0].fid == "bls:C352000" }
talk("Käse", ["50 g Käse"]) { d, _ in has(d.entries[0], "gouda", 50) }
talk("Linsen gekocht", ["Linsen 200 g"]) { d, _ in has(d.entries[0], "gekocht", 200) }
talk("Drei Sachen gemischt", ["Zum Mittagessen Nudeln 250 Gramm, Hackfleisch und ein Glas Orangensaft", "125 Gramm"]) { d, r in r[0].question && !r[1].question && d.entries.count == 3 && has(d.entries[1], "hackfleisch", 125) }
talk("Protein Shake", ["Protein Shake", "30"]) { d, r in r[0].text.contains("Pulver") && d.entries.count == 1 && d.entries[0].fid.hasPrefix("off:") }
talk("Hänchen falsch geschrieben", ["Hänchen Brust 150 Gramm"]) { d, _ in has(d.entries[0], "haehnchen brust", 150) }
talk("Leer", [""]) { d, r in !r[0].question && d.entries.isEmpty }

do {
    let d = dialog(), list = d.suggestions(), rice = list[0]
    if args.contains("-v") { print("        " + list.map { "\(d.label($0)) = \($0.name) \(Int(d.startGrams($0)))" }.joined(separator: " | ")) }
    ok("Auswahl zum Antippen", list.count >= 20 && Set(list.map { $0.id }).count == list.count && FoodEngine.norm(rice.name) == "reis gekocht", list.map { $0.name }.joined(separator: " | "))
    ok("Kurzer Name", d.label(rice) == "Reis gekocht" && list.contains { d.label($0) == "Skyr" })
    ok("Erste Menge = Portion", d.startGrams(rice) == 200)
    let r = d.addPicked(rice, 300)
    ok("Antippen speichert sofort", !r.question && r.text.hasPrefix("Gespeichert") && d.entries.count == 1 && has(d.entries[0], "reis gekocht", 300) && d.entries[0].meal == "mittag" && !d.entries[0].estimated && d.savedIds == [d.entries[0].id], r.text)
    ok("Letzte Menge gemerkt", d.startGrams(rice) == 300)
    let banana = list.first { FoodEngine.norm($0.name).contains("banane") }!
    _ = d.addPicked(banana, 120)
    ok("Gleich oft: jüngstes zuerst", d.suggestions().first?.id == banana.id)
    _ = d.addPicked(rice, 250)
    ok("Häufigstes zuerst", d.suggestions().first?.id == rice.id && d.suggestions().count == list.count)
    var gone: [DiaryEntry] = []; d.onChange = { gone.append($0) }
    d.undo()
    ok("Rückgängig nimmt nur das Letzte zurück", d.entries.count == 2 && gone.count == 1 && gone[0].deleted && gone[0].rev == 2 && d.startGrams(rice) == 300 && d.engine.usage[rice.id] == 1)
    d.undo()
    ok("Zweimal Rückgängig löscht nicht mehr", d.entries.count == 2)
    d.setGrams(d.entries[0].id, 280)
    ok("Korrektur zählt als letzte Menge", d.startGrams(rice) == 280)
}
func reviewed(_ name: String, _ check: (FoodDialog) -> Bool) {
    let d = dialog(); d.review = true
    ok(name, check(d), d.queue.map { "\($0.query) \($0.amount?.grams ?? 0)" }.joined(separator: " | ") + " / " + d.entries.map { "\($0.name) \($0.grams)" }.joined(separator: " | "))
}
reviewed("Liste: nichts speichern, solange eine Menge fehlt") { d in
    let r = d.handle("Reis 300 g und Hähnchenbrust")
    guard r.question, d.entries.isEmpty, d.queue.count == 2, d.current?.query.contains("brust") == true else { return false }
    let s = d.setItem(1, grams: 150)
    return !s.question && d.queue.isEmpty && d.savedIds.count == 2 && has(d.entries[0], "reis", 300) && has(d.entries[1], "haehnchen", 150)
}
reviewed("Liste: Menge auch per Sprache") { d in
    _ = d.handle("Reis 300 g und Hähnchenbrust und Skyr 150 g"); let s = d.handle("180 Gramm")
    return !s.question && d.entries.count == 3 && has(d.entries[1], "haehnchen", 180)
}
reviewed("Liste: alles in einem Satz speichert sofort") { d in !d.handle("Reis 300 g und Hähnchenbrust 150 g").question && d.entries.count == 2 && d.savedIds.count == 2 }
reviewed("Liste: Posten entfernen") { d in _ = d.handle("Reis 300 g und Hähnchenbrust"); return !d.dropItem(1).question && d.entries.count == 1 }
reviewed("Liste: Abbrechen speichert nichts") { d in _ = d.handle("Reis 300 g und Hähnchenbrust"); return !d.handle("Abbrechen").question && d.entries.isEmpty && d.queue.isEmpty }
reviewed("Liste: „Fertig“ speichert das Vollständige") { d in _ = d.handle("Reis 300 g und Hähnchenbrust"); return !d.handle("Fertig").question && d.entries.count == 1 && has(d.entries[0], "reis", 300) }
reviewed("Liste: Unbekanntes durch Antippen ersetzen") { d in
    guard d.handle("Xqzwvkk 100 g und Reis 200 g").question, d.queue[0].food == nil, d.entries.isEmpty else { return false }
    return !d.setItem(0, food: d.suggestions()[0], grams: 100).question && d.entries.count == 2
}
reviewed("Liste: Wasser ohne Menge") { d in d.handle("Wasser und Reis 200 g").question && !d.setItem(0, grams: 250).question && d.entries.contains { $0.water && $0.grams == 250 } }
reviewed("Liste: Rückgängig nimmt alle zurück") { d in _ = d.handle("Reis 300 g und Hähnchenbrust 150 g"); d.undo(); return d.entries.isEmpty }

// Ende bei Stille: Pegel alle 0,1 s als (dB, Sekunden)
func gate(_ parts: [(Double, Double)]) -> (VoiceGate.State, Double) {
    var g = VoiceGate(), t = 0.0
    for (level, seconds) in parts {
        for i in 0..<Int((seconds * 10).rounded()) {
            t += 0.1
            let s = g.feed(level + (i % 2 == 0 ? 1 : -1), 0.1)
            if s == .done || s == .silent { return (s, t) }
        }
    }
    return (g.state, t)
}
func heard(_ name: String, _ parts: [(Double, Double)], _ want: VoiceGate.State, _ from: Double, _ to: Double) {
    let r = gate(parts); ok("Zuhören: " + name, r.0 == want && r.1 >= from && r.1 <= to, "\(r)")
}
heard("Wort, dann Stille", [(-60, 0.8), (-22, 0.9), (-60, 5)], .done, 3.0, 3.4)
heard("kurze Denkpause reißt nicht ab", [(-60, 0.5), (-22, 0.6), (-60, 1.0), (-22, 0.8), (-60, 5)], .done, 4.2, 4.6)
heard("sofort losgesprochen", [(-22, 1.0), (-58, 5)], .done, 2.3, 2.7)
heard("lautes Studio", [(-38, 1.0), (-18, 1.0), (-38, 5)], .done, 3.3, 3.7)
heard("niemand spricht", [(-60, 10)], .silent, 5.9, 6.2)
heard("niemand spricht im lauten Studio", [(-38, 10)], .silent, 5.9, 6.2)
heard("Klopfer zählt nicht", [(-60, 1), (-45, 0.1), (-60, 9)], .silent, 5.9, 6.2)
heard("hört nach 12 Sekunden auf", [(-60, 0.5), (-22, 30)], .done, 11.9, 12.2)
ok("Nicht erkannt: noch einmal zuhören", { let d = dialog(); return d.handle("").retry && !d.handle("Reis 300 g").retry }())

let t1 = Date(); _ = engine.search("gebratene Zucchinischeiben mit Knoblauch"); print("Suche: \(Int(Date().timeIntervalSince(t1) * 1000)) ms")
print(bad == 0 ? "ALLES OK" : "\(bad) FEHLER"); exit(bad == 0 ? 0 : 1)
