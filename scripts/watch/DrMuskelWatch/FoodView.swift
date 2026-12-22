import SwiftUI

enum FoodRoute: Hashable {
    case pick(String)              // Lebensmittel angetippt → Menge
    case all                       // ganze Auswahl mit Suche
    case item(Int)                 // Posten aus „Noch nicht gespeichert“
    case itemAll(Int)              // anderes Lebensmittel für diesen Posten
    case itemPick(Int, String)
    case today
    case edit(String)              // gespeicherten Eintrag ändern
}

/// Ernährung auf der Uhr: antippen, Menge mit der Krone, gespeichert. Sprechen geht auch, ist aber nie der einzige Weg.
struct FoodView: View {
    @StateObject private var store = FoodStore.shared
    @State private var path: [FoodRoute] = []
    @Environment(\.scenePhase) private var phase

    var body: some View {
        NavigationStack(path: $path) {
            root
                .navigationTitle(store.tx("Ernährung", "Nutrition"))
                .navigationDestination(for: FoodRoute.self) { destination($0) }
        }
        .onChange(of: path) { _, p in store.browsing = !p.isEmpty; if !p.isEmpty { store.hush() } }
        .onChange(of: phase) { _, p in if p == .background { store.hush() } }
        .task { _ = await store.load(); store.greet() }
    }

    @ViewBuilder private var root: some View {
        if store.allowed != true {
            ScrollView { Text(store.blockedText).font(.footnote).multilineTextAlignment(.center) }
        } else if let d = store.dialog {
            if !store.saved.isEmpty { FoodSavedView(dialog: d) }
            else if !store.pending.isEmpty { FoodPendingView(dialog: d) }
            else { FoodStartView(dialog: d) }
        } else {
            ProgressView(store.tx("Lebensmittel laden …", "Loading foods …"))
        }
    }

    @ViewBuilder private func destination(_ r: FoodRoute) -> some View {
        if let d = store.dialog {
            switch r {
            case .pick(let id):
                if let f = d.engine.food(id) {
                    FoodAmountView(title: d.label(f), unit: f.unit, kcal100: f.kcal, start: d.startGrams(f)) { g in
                        store.pick(f, g); path = []
                    } extra: { EmptyView() }
                }
            case .all: FoodListView(dialog: d) { .pick($0) }
            case .item(let i): item(d, i)
            case .itemAll(let i): FoodListView(dialog: d) { .itemPick(i, $0) }
            case .itemPick(let i, let id):
                if let f = d.engine.food(id) {
                    FoodAmountView(title: d.label(f), unit: f.unit, kcal100: f.kcal, start: d.startGrams(f)) { g in
                        store.setItem(i, food: f, grams: g); path = []
                    } extra: { EmptyView() }
                }
            case .today: FoodTodayView(dialog: d)
            case .edit(let id): FoodEditView(id: id)
            }
        }
    }

    @ViewBuilder private func item(_ d: FoodDialog, _ i: Int) -> some View {
        // Nach dem Speichern ist die Liste schon leer, während diese Ansicht noch zugeht
        if store.pending.indices.contains(i) {
            let it = store.pending[i]
            if it.water || it.food != nil {
                FoodAmountView(title: it.food.map { d.label($0) } ?? store.tx("Wasser", "Water"), unit: it.food?.unit ?? "ml", kcal100: it.food?.kcal,
                               start: it.amount?.grams ?? it.food.map { d.startGrams($0) } ?? 250) { g in
                    store.setItem(i, food: nil, grams: g); path = []
                } extra: {
                    NavigationLink(value: FoodRoute.itemAll(i)) { Text(store.tx("Anderes Lebensmittel", "Different food")) }.font(.footnote)
                    Button(role: .destructive) { path = []; store.dropItem(i) } label: { Text(store.tx("Entfernen", "Remove")) }.font(.footnote)
                }
            } else {
                FoodListView(dialog: d) { .itemPick(i, $0) }
            }
        }
    }
}

/// Zweizeiliger Knopf: Name und Menge
struct FoodRow: View {
    let title: String
    let detail: String
    var warn = false
    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(title).font(.headline).lineLimit(1).minimumScaleFactor(0.75)
            Text(detail).font(.caption2).foregroundColor(warn ? .orange : .gray).lineLimit(1)
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Zeigt, wann das Mikrofon hört. Sonst der Knopf, der das Gespräch startet.
struct FoodMicRow: View {
    @StateObject private var store = FoodStore.shared
    let title: String

    var body: some View {
        switch store.mic {
        case .listening:
            Button { store.finishListening() } label: {
                VStack(spacing: 1) {
                    Label(store.tx("Ich höre zu …", "Listening …"), systemImage: "mic.fill").font(.headline)
                    Text(store.tx("Tippen, wenn du fertig bist", "Tap when you are done")).font(.caption2)
                }.frame(maxWidth: .infinity)
            }.tint(.red)
        case .thinking:
            HStack(spacing: 8) { ProgressView().frame(width: 24, height: 24); Text(store.tx("Verstehe …", "Working …")).font(.headline) }
                .frame(maxWidth: .infinity, minHeight: 44)
        case .off:
            Button { store.talkNow() } label: { Label(title, systemImage: "mic").frame(maxWidth: .infinity) }.tint(lime)
        }
        if !store.note.isEmpty { Text(store.note).font(.caption2).foregroundColor(.orange).multilineTextAlignment(.center) }
    }
}

/// Öffnet die Eingabe von watchOS: diktieren, tippen oder schreiben
struct FoodSpeakField: View {
    @StateObject private var store = FoodStore.shared
    let title: String
    @State private var text = ""
    @State private var sent = false
    @FocusState private var typing: Bool

    var body: some View {
        TextField(title, text: $text)
            .focused($typing)
            .onChange(of: typing) { _, on in
                if on { sent = false; store.quiet(); store.setMissed(false) } else { closed() }
            }
            .onSubmit { submit() }
        // Falls watchOS die Eingabe nicht selbst abschickt
        if !text.isEmpty {
            Button { submit() } label: { Label(store.tx("Eintragen", "Add"), systemImage: "checkmark") }.tint(lime)
        }
    }

    private func submit() {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        text = ""
        if !t.isEmpty { sent = true; store.hear(t) }
    }
    /// watchOS meldet einen Ausfall des Diktats nicht. Kommt kurz nach dem Schließen kein Text, sagt es die App.
    private func closed() {
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 700_000_000)
            if !typing && !sent && text.isEmpty && !store.browsing && store.pending.isEmpty { store.setMissed(true) }
        }
    }
}

struct FoodStartView: View {
    @StateObject private var store = FoodStore.shared
    @AppStorage("foodVoice") private var aloud = true
    @AppStorage("foodAuto") private var auto = true
    let dialog: FoodDialog

    var body: some View {
        ScrollView {
            VStack(spacing: 6) {
                if store.missed {
                    Text(store.tx("Nichts angekommen", "Nothing received")).font(.headline)
                    Text(store.tx("Such es dir einfach aus:", "Just pick it here:")).font(.caption2).foregroundColor(.gray)
                } else if let r = store.reply {
                    Text(r.text).font(.footnote).foregroundColor(r.question ? lime : .white).multilineTextAlignment(.center)
                }
                FoodMicRow(title: store.missed ? store.tx("Nochmal sprechen", "Speak again") : store.tx("Sprechen", "Speak"))
                ForEach(dialog.suggestions(3), id: \.id) { f in
                    NavigationLink(value: FoodRoute.pick(f.id)) { FoodRow(title: dialog.label(f), detail: amount(f)) }
                }
                NavigationLink(value: FoodRoute.all) { Text(store.tx("Alle", "All")) }
                FoodSpeakField(title: store.tx("Diktat oder schreiben", "Dictate or write"))
                if store.question {
                    Button(role: .cancel) { store.reset() } label: { Text(store.tx("Abbrechen", "Cancel")) }.font(.footnote)
                }
                if !store.entries.isEmpty {
                    NavigationLink(value: FoodRoute.today) {
                        FoodRow(title: store.tx("Heute", "Today"), detail: "\(Int(store.entries.reduce(0) { $0 + $1.kcal }.rounded())) kcal")
                    }
                }
                Toggle(store.tx("Automatisch zuhören", "Listen automatically"), isOn: $auto).font(.footnote)
                    .onChange(of: auto) { _, on in if !on { store.quiet() } }
                Toggle(store.tx("Fragen vorlesen", "Read questions aloud"), isOn: $aloud).font(.footnote)
                    .onChange(of: aloud) { _, on in if !on { store.quiet() } }
            }
        }
    }

    private func amount(_ f: Food) -> String {
        let g = dialog.startGrams(f)
        let t = f.unit == "portion" ? number(g / 100, english: store.english) + store.tx(" Portion", " serving") : "\(Int(g.rounded())) \(f.unit)"
        return dialog.engine.last[f.id] == nil ? t : store.tx("zuletzt ", "last ") + t
    }
}

/// Alle Lebensmittel: häufige zuerst, darüber die Suche
struct FoodListView: View {
    @StateObject private var store = FoodStore.shared
    let dialog: FoodDialog
    let route: (String) -> FoodRoute
    @State private var query = ""
    @State private var found: [Food] = []

    var body: some View {
        List {
            TextField(store.tx("Suchen", "Search"), text: $query)
                .onChange(of: query) { _, q in found = q.isEmpty ? [] : dialog.engine.resolve(q) }
            if !query.isEmpty && found.isEmpty {
                Text(store.tx("Nichts gefunden", "Nothing found")).font(.footnote).foregroundColor(.gray)
            }
            ForEach(query.isEmpty ? dialog.suggestions() : found, id: \.id) { f in
                NavigationLink(value: route(f.id)) {
                    FoodRow(title: dialog.label(f), detail: "\(Int(f.kcal)) kcal / " + (f.unit == "portion" ? store.tx("Portion", "serving") : "100 \(f.unit)"))
                }
            }
        }
        .navigationTitle(store.tx("Alle", "All"))
    }
}

/// Menge mit der Krone einstellen
struct FoodAmountView<Extra: View>: View {
    @StateObject private var store = FoodStore.shared
    @FocusState private var focused: Bool
    @State private var crown = 0.0
    @State private var grams: Double?
    let title: String
    let unit: String
    let kcal100: Double?
    let start: Double
    let save: (Double) -> Void
    @ViewBuilder let extra: () -> Extra

    private var step: Double { unit == "portion" ? 50 : unit == "ml" ? 10 : 5 }
    private var value: Double { grams ?? start }

    var body: some View {
        ScrollView {
            VStack(spacing: 6) {
                Text(title).font(.headline).lineLimit(2).minimumScaleFactor(0.8).multilineTextAlignment(.center)
                VStack(spacing: 0) {
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text(unit == "portion" ? number(value / 100, english: store.english) : "\(Int(value.rounded()))")
                            .font(.system(size: 44, weight: .bold, design: .rounded)).monospacedDigit()
                        Text(unit == "portion" ? store.tx("Port.", "serv.") : unit).font(.title3)
                    }
                    if let k = kcal100 { Text("\(Int((k * value / 100).rounded())) kcal").font(.footnote).foregroundColor(.gray) }
                    Text(store.tx("Krone drehen", "Turn the crown")).font(.caption2).foregroundColor(.gray)
                }
                .frame(maxWidth: .infinity)
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(focused ? lime : .clear, lineWidth: 2))
                .focusable().focused($focused)
                .digitalCrownRotation($crown, from: -100000, through: 100000, by: 1, sensitivity: .medium, isContinuous: false, isHapticFeedbackEnabled: true)
                .onTapGesture { focused = true }
                .onChange(of: crown) { old, new in
                    let n = new.rounded() - old.rounded()
                    if n != 0 { grams = min(5000, max(step, (value / step).rounded() * step + n * step)) }
                }
                Button { save(value) } label: { Text(store.tx("Speichern", "Save")).bold() }.buttonStyle(.borderedProminent).tint(lime).foregroundColor(.black)
                extra()
            }
        }
        .onAppear { focused = true }
    }
}

/// Bestätigung nach dem Speichern
struct FoodSavedView: View {
    @StateObject private var store = FoodStore.shared
    let dialog: FoodDialog

    var body: some View {
        ScrollView {
            VStack(spacing: 6) {
                Image(systemName: "checkmark.circle.fill").font(.system(size: 46)).foregroundColor(lime)
                Text(store.tx("Gespeichert", "Saved")).font(.title3).bold()
                ForEach(store.saved) { e in
                    Text(dialog.label(e.fid, dialog.entryTitle(e)) + ", " + dialog.amountText(e)).font(.footnote).foregroundColor(.gray).multilineTextAlignment(.center)
                }
                if store.saved.contains(where: { !$0.water }) {
                    Text("\(Int(store.saved.reduce(0) { $0 + $1.kcal }.rounded())) kcal").font(.footnote).foregroundColor(.gray)
                }
                Button { store.reset() } label: { Text(store.tx("Weiter", "Continue")) }.tint(lime)
                Button { store.undo() } label: { Text(store.tx("Rückgängig", "Undo")) }
            }
        }
    }
}

/// Nach dem Sprechen: alles Verstandene, solange noch etwas fehlt
struct FoodPendingView: View {
    @StateObject private var store = FoodStore.shared
    let dialog: FoodDialog

    var body: some View {
        ScrollView {
            VStack(spacing: 6) {
                if !store.heard.isEmpty {
                    Text(store.tx("Verstanden: ", "Heard: ") + "„\(store.heard)“").font(.caption2).foregroundColor(.gray).lineLimit(3).multilineTextAlignment(.center)
                }
                if let r = store.reply { Text(r.text).font(.headline).foregroundColor(lime).multilineTextAlignment(.center) }
                FoodMicRow(title: store.tx("Menge sprechen", "Speak amount"))
                Text(store.tx("Noch nicht gespeichert", "Not saved yet")).font(.footnote).foregroundColor(.orange)
                ForEach(store.pending.indices, id: \.self) { i in
                    NavigationLink(value: FoodRoute.item(i)) { row(store.pending[i]) }
                }
                FoodSpeakField(title: store.tx("Diktat oder schreiben", "Dictate or write"))
                Button(role: .cancel) { store.reset() } label: { Text(store.tx("Abbrechen", "Cancel")) }.font(.footnote)
            }
        }
    }

    private func row(_ it: FoodItem) -> FoodRow {
        if it.food == nil && !it.water {
            return FoodRow(title: it.query, detail: store.tx("Nicht erkannt, antippen", "Not recognised, tap"), warn: true)
        }
        let name = it.food.map { dialog.label($0) } ?? store.tx("Wasser", "Water")
        guard let a = it.amount, a.grams > 0 else { return FoodRow(title: name, detail: store.tx("Menge fehlt, antippen", "Amount missing, tap"), warn: true) }
        let unit = it.food?.unit ?? "ml"
        return FoodRow(title: name, detail: unit == "portion" ? number(a.grams / 100, english: store.english) + store.tx(" Portion", " serving") : "\(Int(a.grams.rounded())) \(unit)")
    }
}

struct FoodTodayView: View {
    @StateObject private var store = FoodStore.shared
    let dialog: FoodDialog

    var body: some View {
        List {
            Text("\(Int(store.entries.reduce(0) { $0 + $1.kcal }.rounded())) kcal").font(.title3).bold().frame(maxWidth: .infinity).listRowBackground(Color.clear)
            ForEach(store.entries) { e in
                NavigationLink(value: FoodRoute.edit(e.id)) {
                    FoodRow(title: dialog.label(e.fid, dialog.entryTitle(e)), detail: dialog.amountText(e) + (e.water ? "" : ", \(Int(e.kcal.rounded())) kcal"))
                }
            }
        }
        .navigationTitle(store.tx("Heute per Uhr", "Today via watch"))
    }
}

struct AlternativeRow: View {
    @Environment(\.dismiss) private var dismiss
    let food: Food
    let selected: Bool
    let pick: () -> Void
    var body: some View {
        Button { pick(); dismiss() } label: {
            HStack {
                VStack(alignment: .leading) {
                    Text(FoodStore.shared.dialog?.title(food) ?? food.name).font(.footnote)
                    Text("\(Int(food.kcal)) kcal / 100 \(food.unit == "portion" ? "%" : food.unit)").font(.caption2).foregroundColor(.gray)
                }
                Spacer()
                if selected { Image(systemName: "checkmark").foregroundColor(lime) }
            }
        }
    }
}

/// Eintrag korrigieren: Menge mit der Krone, anderes Lebensmittel wählen oder löschen
struct FoodEditView: View {
    @StateObject private var store = FoodStore.shared
    @Environment(\.dismiss) private var dismiss
    let id: String

    var body: some View {
        if let e = store.entries.first(where: { $0.id == id }), let d = store.dialog {
            FoodAmountView(title: d.label(e.fid, d.entryTitle(e)), unit: e.unit, kcal100: e.water ? nil : e.kcal100, start: e.grams) { g in
                if g != e.grams { d.setGrams(id, g) }
                dismiss()
            } extra: {
                if e.alternatives.count > 1 {
                    NavigationLink(store.tx("Anderes Lebensmittel", "Different food")) {
                        List(e.alternatives.compactMap { d.engine.food($0) }, id: \.id) { a in
                            AlternativeRow(food: a, selected: a.id == e.fid) { d.setFood(id, a.id) }
                        }
                    }.font(.footnote)
                }
                Button(role: .destructive) { d.remove(id); dismiss() } label: { Label(store.tx("Löschen", "Delete"), systemImage: "trash") }
            }
        }
    }
}
