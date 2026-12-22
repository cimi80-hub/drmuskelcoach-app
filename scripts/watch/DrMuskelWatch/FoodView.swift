import SwiftUI

struct FoodView: View {
    @StateObject private var store = FoodStore.shared
    @AppStorage("foodVoice") private var aloud = true
    @State private var text = ""
    @FocusState private var typing: Bool

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 8) {
                    if store.allowed != true {
                        Text(store.blockedText).font(.footnote).multilineTextAlignment(.center)
                    } else if store.dialog == nil {
                        ProgressView(store.tx("Lebensmittel laden …", "Loading foods …"))
                    } else {
                        conversation
                        today
                        Toggle(store.tx("Fragen vorlesen", "Read questions aloud"), isOn: $aloud).font(.footnote)
                            .onChange(of: aloud) { _, on in if !on { store.quiet() } }
                    }
                }
            }
            .navigationTitle(store.tx("Ernährung", "Nutrition"))
            .navigationDestination(for: String.self) { FoodEditView(id: $0) }
        }
        .task { _ = await store.load(); store.greet() }
    }

    @ViewBuilder private var conversation: some View {
        if !store.heard.isEmpty {
            Text("„\(store.heard)“").font(.caption2).foregroundColor(.gray).lineLimit(2).multilineTextAlignment(.center)
        }
        if let r = store.reply {
            Text(r.text).font(r.question ? .headline : .footnote).foregroundColor(r.question ? lime : .white).multilineTextAlignment(.center)
            if r.question {
                Text(store.tx("Noch nicht gespeichert", "Not saved yet")).font(.caption2).foregroundColor(.orange)
            }
        } else {
            Text(store.tx("Was hast du gegessen? Zum Beispiel: Reis gekocht 300 Gramm und Hähnchenbrust 150 Gramm",
                          "What did you eat? For example: cooked rice 300 grams and chicken breast 150 grams")).font(.footnote).multilineTextAlignment(.center)
        }
        // Antippen öffnet die Eingabe von watchOS: diktieren, tippen oder schreiben
        TextField(store.question ? store.tx("🎙 Antworten", "🎙 Answer") : store.tx("🎙 Sprechen / tippen", "🎙 Speak / type"), text: $text)
            .focused($typing)
            .onChange(of: typing) { _, on in if on { store.quiet() } }
            .onSubmit { submit() }
        Text(store.tx("Nach dem Sprechen oben rechts „Fertig“ tippen", "Tap “Done” at the top right after speaking"))
            .font(.caption2).foregroundColor(.gray).multilineTextAlignment(.center)
        // Ohne Diktat: watchOS meldet der App nicht, wenn es ausfällt, deshalb steht die Auswahl immer da
        if !store.question, let d = store.dialog {
            NavigationLink(store.tx("Ohne Sprechen auswählen", "Choose without speaking")) {
                List(d.suggestions(), id: \.id) { f in AlternativeRow(food: f, selected: false) { store.begin(f) } }
            }.font(.footnote)
        }
        // Falls watchOS die Eingabe nicht selbst abschickt
        if !text.isEmpty {
            Button { submit() } label: { Label(store.tx("Eintragen", "Add"), systemImage: "checkmark") }.tint(lime)
        }
        if store.question {
            if let it = store.dialog?.current, let f = it.food {
                HStack(spacing: 6) {
                    ForEach(quick(f), id: \.key) { p in
                        Button(f.unit == "portion" ? store.tx("1 Portion", "1 serving") : "\(Int(p.grams)) \(f.unit)") {
                            store.hear(f.unit == "portion" ? "1 Portion" : "\(Int(p.grams)) \(f.unit)")
                        }.font(.footnote)
                    }
                }
                if it.alternatives.count > 1 {
                    NavigationLink(store.tx("Anderes Lebensmittel", "Different food")) {
                        List(it.alternatives, id: \.id) { a in AlternativeRow(food: a, selected: a.id == f.id) { store.choose(a) } }
                    }.font(.footnote)
                }
            }
            Button(role: .cancel) { store.stop() } label: { Text(store.tx("Abbrechen", "Cancel")) }.font(.footnote)
        }
    }

    private func submit() {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        text = ""
        if !t.isEmpty { store.hear(t) }
    }

    private func quick(_ f: Food) -> [Portion] {
        var seen = Set<Double>()
        return [f.portion("stk"), f.portion("portion"), f.defaultPortion].compactMap { $0 }.filter { seen.insert($0.grams).inserted }
    }

    @ViewBuilder private var today: some View {
        if !store.entries.isEmpty, let d = store.dialog {
            HStack {
                Text(store.tx("Heute per Uhr", "Today via watch")).foregroundColor(.gray)
                Spacer()
                Text("\(Int(store.entries.reduce(0) { $0 + $1.kcal })) kcal").foregroundColor(.orange)
            }.font(.caption2).padding(.top, 6)
            ForEach(store.entries) { e in
                NavigationLink(value: e.id) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(d.entryTitle(e)).font(.footnote).lineLimit(2)
                        Text(d.amountText(e) + (e.water ? "" : " · \(Int(e.kcal.rounded())) kcal")).font(.caption2).foregroundColor(.gray)
                    }.frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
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
    @FocusState private var focused: Bool
    @State private var crown = 0.0
    @State private var grams: Double?
    let id: String

    var body: some View {
        if let e = store.entries.first(where: { $0.id == id }), let d = store.dialog {
            let step = e.unit == "portion" ? 50.0 : 5.0
            let g = grams ?? e.grams
            ScrollView {
                VStack(spacing: 8) {
                    Text(d.entryTitle(e)).font(.headline).multilineTextAlignment(.center)
                    VStack(spacing: 0) {
                        Text(e.unit == "portion" ? number(g / 100, english: store.english) : "\(Int(g.rounded())) \(e.unit)")
                            .font(.system(size: 32, weight: .bold, design: .rounded)).monospacedDigit()
                        Text(e.water ? store.tx("Krone drehen", "Turn the crown") : "\(Int((e.kcal100 * g / 100).rounded())) kcal").font(.caption2).foregroundColor(.gray)
                    }
                    .frame(maxWidth: .infinity, minHeight: 64)
                    .background(RoundedRectangle(cornerRadius: 10).fill(Color.white.opacity(0.1)))
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(focused ? lime : .clear, lineWidth: 2))
                    .focusable().focused($focused)
                    .digitalCrownRotation($crown, from: -100000, through: 100000, by: 1, sensitivity: .medium, isContinuous: false, isHapticFeedbackEnabled: true)
                    .onTapGesture { focused = true }
                    .onChange(of: crown) { old, new in
                        let n = new.rounded() - old.rounded()
                        if n != 0 { grams = min(5000, max(step, ((grams ?? e.grams) / step).rounded() * step + n * step)) }
                    }
                    Button(store.tx("Speichern", "Save")) {
                        if let v = grams, v != e.grams { d.setGrams(id, v) }
                        dismiss()
                    }.tint(lime)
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
            .onAppear { focused = true }
        }
    }
}
