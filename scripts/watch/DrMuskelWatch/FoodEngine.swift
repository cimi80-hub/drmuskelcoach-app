import Foundation

// Ernährung per Sprache auf der Uhr – reine Logik ohne Apple-Oberfläche, damit sie auch unter Linux testbar ist
// (siehe tools/watch-food). Suche und Mengen folgen food-engine.js der Webseite; die Daten stehen in foods.json.

struct Portion { let key: String; let grams: Double; let label: String }

struct Food {
    let id, name, en, src, cat, unit, brand: String
    let kcal, protein, carbs, fat: Double
    let tokens: [String]
    let nameCount: Double
    let first, norm: String
    let brandTokens: [String]
    let portions: [Portion]
    func portion(_ key: String) -> Portion? { portions.first { $0.key == key } }
    var defaultPortion: Portion { portion("portion") ?? portion("stk") ?? portions[0] }
}

struct Rx {
    let re: NSRegularExpression
    init(_ p: String) { re = try! NSRegularExpression(pattern: p) }
    func matches(_ s: String) -> [NSTextCheckingResult] { re.matches(in: s, range: NSRange(location: 0, length: (s as NSString).length)) }
    func test(_ s: String) -> Bool { re.firstMatch(in: s, range: NSRange(location: 0, length: (s as NSString).length)) != nil }
    func replace(_ s: String, _ with: String) -> String {
        re.stringByReplacingMatches(in: s, range: NSRange(location: 0, length: (s as NSString).length), withTemplate: with)
    }
    static func group(_ m: NSTextCheckingResult, _ i: Int, _ s: String) -> String? {
        let r = m.range(at: i); return r.location == NSNotFound ? nil : (s as NSString).substring(with: r)
    }
}

struct Amount { var grams: Double; var estimated: Bool }

struct FoodItem {
    var query: String
    var water = false
    var food: Food?
    var alternatives: [Food] = []
    var amount: Amount?
    /// Lebensmittel oder Menge fehlt noch
    var open: Bool { (!water && food == nil) || (amount?.grams ?? 0) <= 0 }
}

struct ParsedMeal { var meal: String; var items: [FoodItem]; var yesterday: Bool }

final class FoodEngine {
    let foods: [Food]
    private(set) var byId: [String: Int] = [:]
    private var vocabKeys: [String] = []
    private var vocabBytes: [[UInt8]] = []
    private var vocab: [[Int]] = []
    private var cache: [String: [(Int, Double)]] = [:]
    private let syn: [(Rx, String)]
    private let prefer: [String: String]
    private let stop: Set<String>
    private let num: [String: Double]
    private let states: [String]
    private let generic: [String: Double]
    private let amountRx: Rx
    private let unitOnlyRx: Rx
    private let fillerRx: Rx
    private let splitRx = Rx(#",|;|\bve\b|\bile\b|\bund\b|\bsowie\b|\bplus\b|\bdazu\b|\bdanach\b|\bdann\b|\bausserdem\b|\band\b"#)
    private let sizeRx = Rx(#"\b(klein|kleine|kleinen|kleiner|kleines|mittel|mittlere|mittleren|mittlerer|mittleres|gross|grosse|grossen|grosser|grosses|small|medium|large)\b"#)
    private let dryRx = Rx("^(tiefgefroren|getrocknet|konserve|pulver|mariniert|trockenprodukt|instantpulver|beikost)$")
    private let articleRx = Rx("^(ein|eine|einen|einem|einer|a|an)$")
    private let waterRx = Rx("^(wasser|leitungswasser|trinkwasser|water)$")
    /// Wie oft ein Lebensmittel eingetragen wurde – häufige Treffer rücken nach vorn
    var usage: [String: Int] = [:]
    /// Zuletzt eingetragene Menge je Lebensmittel
    var last: [String: Double] = [:]

    init(data: Data) throws {
        guard let o = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let rows = o["rows"] as? [[Any]] else { throw CocoaError(.fileReadCorruptFile) }
        func d(_ v: Any) -> Double { (v as? NSNumber)?.doubleValue ?? 0 }
        func s(_ v: Any) -> String { v as? String ?? "" }
        func words(_ v: Any) -> [String] { s(v).split(separator: " ").map(String.init) }
        foods = rows.map { r in
            Food(id: s(r[0]), name: s(r[1]), en: s(r[2]), src: s(r[3]), cat: s(r[4]), unit: s(r[5]), brand: s(r[6]),
                 kcal: d(r[7]), protein: d(r[8]), carbs: d(r[9]), fat: d(r[10]),
                 tokens: words(r[11]), nameCount: d(r[12]), first: s(r[13]), norm: s(r[14]), brandTokens: words(r[15]),
                 portions: (r[16] as? [[Any]] ?? []).map { Portion(key: s($0[0]), grams: d($0[1]), label: s($0[2])) })
        }
        syn = (o["syn"] as? [[String]] ?? []).map { (Rx($0[0]), $0[1]) }
        prefer = o["prefer"] as? [String: String] ?? [:]
        stop = Set(o["stop"] as? [String] ?? [])
        num = (o["num"] as? [String: Any] ?? [:]).mapValues { d($0) }
        states = o["states"] as? [String] ?? []
        generic = (o["generic"] as? [String: Any] ?? [:]).mapValues { d($0) }
        let unit = s(o["unitRe"] ?? "")
        let numbers = "(\\d+(?:[.,]\\d+)?|" + num.keys.sorted { $0.count > $1.count }.joined(separator: "|") + ")"
        amountRx = Rx("(?:^|\\s)" + numbers + "\\s*" + unit + "?(?=\\s|$)")
        unitOnlyRx = Rx("(?:^|\\s)" + unit + "(?=\\s|$)")
        fillerRx = Rx(s(o["filler"] ?? ""))
        var ix: [String: Int] = [:]
        for (i, f) in foods.enumerated() {
            byId[f.id] = i
            for t in f.tokens {
                if let k = ix[t] { vocab[k].append(i) } else { ix[t] = vocabKeys.count; vocabKeys.append(t); vocabBytes.append(Array(t.utf8)); vocab.append([i]) }
            }
        }
    }

    func food(_ id: String) -> Food? { byId[id].map { foods[$0] } }
    /// Gängige Lebensmittel für die Auswahl. Einmal suchen, am besten gleich nach dem Laden im Hintergrund.
    private(set) lazy var common: [(label: String, food: Food)] = [
        "Reis gekocht", "Hähnchenbrust gegrillt", "Skyr", "Haferflocken", "Ei", "Banane", "Nudeln gekocht", "Kartoffeln", "Magerquark", "Vollkornbrot", "Apfel", "Mandeln",
        "Milch", "Joghurt", "Gouda", "Lachs", "Putenbrust", "Brokkoli", "Tomaten", "Gurke", "Avocado", "Erdnussbutter", "Kaffee",
    ].compactMap { w in resolve(w).first.map { (w, $0) } }

    // MARK: Text
    static func norm(_ s: String) -> String {
        var out = ""
        let low = s.replacingOccurrences(of: "İ", with: "i").replacingOccurrences(of: "I", with: "i").lowercased()
        for u in low.decomposedUmlauts.unicodeScalars {
            switch u {
            case "a"..."z", "0"..."9", ",", ".", "%": out.unicodeScalars.append(u)
            case "\u{0300}"..."\u{036f}": continue
            default: out.append(" ")
            }
        }
        return out.split(separator: " ").joined(separator: " ")
    }
    static func stem(_ t: String) -> String {
        if t.count > 5 && t.hasSuffix("en") { return String(t.dropLast(2)) }
        if t.count > 4, let l = t.last, "nes".contains(l) { return String(t.dropLast()) }
        return t
    }
    private func expand(_ q: String) -> String {
        var n = FoodEngine.norm(q)
        for (re, rep) in syn { n = re.replace(n, rep) }
        return n.trimmingCharacters(in: .whitespaces)
    }
    static func lev(_ a: ArraySlice<UInt8>, _ b: ArraySlice<UInt8>, _ maxD: Int) -> Int {
        let a = Array(a), b = Array(b)
        if abs(a.count - b.count) > maxD { return maxD + 1 }
        if a.isEmpty || b.isEmpty { return max(a.count, b.count) }
        var pp: [Int] = [], prev = Array(0...b.count)
        for i in 1...a.count {
            var cur = [i]; cur.reserveCapacity(b.count + 1); var best = i
            for j in 1...b.count {
                var v = min(prev[j] + 1, cur[j - 1] + 1, prev[j - 1] + (a[i - 1] == b[j - 1] ? 0 : 1))
                if i > 1 && j > 1 && a[i - 1] == b[j - 2] && a[i - 2] == b[j - 1] { v = min(v, pp[j - 2] + 1) }
                cur.append(v); best = min(best, v)
            }
            if best > maxD { return maxD + 1 }
            pp = prev; prev = cur
        }
        return prev[b.count]
    }

    // MARK: Suche
    private func tokenScores(_ q: String) -> [(Int, Double)] {
        if let c = cache[q] { return c }
        let qs = FoodEngine.stem(q), qb = Array(q.utf8), sb = Array(qs.utf8)
        var out: [(Int, Double)] = [], hit = Set<Int>(), strong = 0
        for (k, t) in vocabBytes.enumerated() {
            var s = 0.0
            if t == qb || t == sb { s = 3 }
            else if sb.count >= 3 && t.starts(with: sb) { s = 2.2 - min(0.6, Double(t.count - sb.count) * 0.04) }
            else if sb.count >= 5 && FoodEngine.contains(t, sb) { s = 1.5 }
            if s > 0 { out.append((k, s)); hit.insert(k); if s >= 2 { strong += 1 } }
        }
        if (strong == 0 && qb.count >= 4) || (strong < 4 && qb.count >= 6) {
            let maxD = qb.count >= 7 ? 2 : 1
            for (k, t) in vocabBytes.enumerated() where !hit.contains(k) {
                if abs(t.count - qb.count) <= maxD && FoodEngine.lev(qb[...], t[...], maxD) <= maxD { out.append((k, 1.2)) }
                else if qb.count >= 5 && t.count > qb.count && t[0] == qb[0] && FoodEngine.lev(qb[...], t[..<qb.count], 1) <= 1 { out.append((k, 1.0)) }
            }
        }
        if cache.count > 60 { cache.removeAll() }
        cache[q] = out
        return out
    }
    private static func contains(_ t: [UInt8], _ q: [UInt8]) -> Bool {
        guard t.count >= q.count else { return false }
        for i in 0...(t.count - q.count) where t[i] == q[0] && t[i..<(i + q.count)].elementsEqual(q) { return true }
        return false
    }

    func search(_ query: String, limit: Int = 12) -> [Food] {
        let qt = expand(query).components(separatedBy: CharacterSet(charactersIn: " ,.%")).filter { !$0.isEmpty && !stop.contains($0) }
        if qt.isEmpty { return [] }
        let full = FoodEngine.norm(query)
        let hasState = qt.contains { states.contains($0) || states.contains(FoodEngine.stem($0)) }
        var cand: [Int] = [], seenCand = Set<Int>()
        let per: [[Int: (Double, Int)]] = qt.map { q in
            var fm: [Int: (Double, Int)] = [:]
            for (k, s) in tokenScores(q) { for f in vocab[k] {
                if let c = fm[f], c.0 >= s { continue }
                fm[f] = (s, k)
                if seenCand.insert(f).inserted { cand.append(f) }
            } }
            return fm
        }
        let allowMiss = qt.count >= 3 ? 1 : 0
        var res: [(Int, Double, Int)] = []
        for (order, i) in cand.enumerated() {
            let f = foods[i]
            var sum = 0.0, miss = 0, firstHit = 0.0
            for (p, m) in per.enumerated() {
                guard let h = m[i] else { miss += 1; continue }
                sum += h.0
                if p == 0 && !f.first.isEmpty && (vocabKeys[h.1].hasPrefix(f.first) || vocabKeys[h.1] == FoodEngine.stem(f.first)) { firstHit = 0.6 }
            }
            if miss > allowMiss { continue }
            var score = sum + firstHit - 0.07 * f.nameCount
            if f.norm == full { score += 1.5 }
            if !hasState {
                if f.tokens.contains("roh") { score += 0.3 }
                if f.tokens.contains(where: { dryRx.test($0) }) { score -= 0.5 }
            }
            let brandHit = f.brandTokens.contains { b in qt.contains { $0.count > 2 && b.hasPrefix(FoodEngine.stem($0)) } }
            switch f.src {
            case "est": score += 0.2
            case "tr": score += 0.15
            case "chain": score += brandHit ? 0.5 : -0.8
            case "off": score -= brandHit ? 0 : 1
            default: break
            }
            if f.cat == "X" || f.cat == "Y" { score -= 0.25 }
            if let u = usage[f.id] { score += min(1, 0.2 * log2(1 + Double(u))) }
            res.append((i, score, order))
        }
        res.sort { $0.1 != $1.1 ? $0.1 > $1.1 : $0.2 < $1.2 }
        var seen = Set<String>(), out: [Food] = []
        for r in res {
            let f = foods[r.0]
            if !seen.insert("\(f.norm)|\(f.brand)|\(Int(f.kcal.rounded()))|\(Int((f.protein * 2).rounded()))").inserted { continue }
            out.append(f); if out.count >= limit { break }
        }
        return out
    }

    func hasState(_ q: String) -> Bool { let n = " " + FoodEngine.norm(q); return states.contains { n.contains(" " + $0) } }

    /// Beste Treffer; bei Reis, Nudeln, Hülsenfrüchten ohne Angabe „roh/gekocht“ gilt gekocht (so landet es meist auf dem Teller)
    func resolve(_ query: String) -> [Food] {
        var found = search(query)
        func lead(_ f: Food) { found.removeAll { $0.id == f.id }; found.insert(f, at: 0) }
        // Name stimmt genau („cooked rice“ → „Reis gekocht“) oder allgemeines Wort mit fester Wahl
        let whole = expand(query)
        if let f = found.first(where: { FoodEngine.norm($0.name) == whole }) { lead(f) }
        if let id = prefer[FoodEngine.norm(query)], let f = food(id) { lead(f); return found }
        if let f = found.first, case let name = FoodEngine.norm(f.name), !hasState(query), "CEHG".contains(f.cat), f.tokens.contains("roh") || f.tokens.contains("reif"),
           ["reis", "teigwaren", "quinoa", "couscous", "bulgur", "linse", "bohne", "kichererbse", "hirse", "nudeln"].contains(where: { name.contains($0) }) {
            if let i = search(query + " gekocht").first(where: { c in c.tokens.contains("gekocht") && (c.first == f.first || found.contains { $0.id == c.id }) }) { lead(i) }
        }
        return found
    }

    // MARK: Mengen
    private func unitKey(_ u: String?) -> String? {
        guard let u = u, !u.isEmpty else { return nil }
        let map: [(String, String)] = [("^(kg|kilo|kilogramm)$", "kg"), ("^(g|gr|gramm|grams?)$", "g"), ("^(ml|milliliter)$", "ml"), ("^cl$", "cl"), ("^(l|liter|litre)$", "l"),
            ("^(stueck|stk|pieces?|adet|tane)$", "stk"), ("^(scheiben?|slices?|dilim)$", "scheibe"), ("^(el|essloeffel|kasik)$", "el"), ("^(tl|teeloeffel)$", "tl"),
            ("^(portion|porsiyon)", "portion"), ("^(schuessel|kase)", "schuessel"), ("^(tabak|teller)$", "teller"), ("^(bardak|glas|glaeser)$", "glas"),
            ("^(tassen?|cups?)$", "tasse"), ("^becher$", "becher"), ("^dosen?$", "dose"), ("^flaschen?$", "flasche"), ("^handvoll$", "handvoll"),
            ("^kugeln?$", "kugel"), ("^riegel$", "riegel"), ("^schalen?$", "schale"), ("^(packung|tuete)", "packung")]
        return map.first { Rx($0.0).test(u) }?.1
    }

    /// Menge in g/ml. nil = unklar, bitte nachfragen.
    private func amount(_ f: Food?, qty: Double?, unit: String?, size: String?, article: Bool) -> Amount? {
        if qty == nil && unit == nil && size == nil { return nil }
        let q = qty ?? 1
        if f?.unit == "portion" { return ["g", "kg", "ml", "l", "cl"].contains(unit ?? "") ? nil : Amount(grams: q * 100, estimated: false) }
        switch unit {
        case "g", "ml": return Amount(grams: q, estimated: false)
        case "kg", "l": return Amount(grams: q * 1000, estimated: false)
        case "cl": return Amount(grams: q * 10, estimated: false)
        case "packung": return nil
        default: break
        }
        guard let f = f else { // Wasser
            if let u = unit, let g = generic[u] { return Amount(grams: q * (u == "glas" ? 250 : g), estimated: true) }
            return q >= 15 ? Amount(grams: q, estimated: false) : nil
        }
        if let s = size {
            let k = s.hasPrefix("klein") || s == "small" ? "klein" : s.hasPrefix("mitt") || s == "medium" ? "mittel" : "gross"
            if let p = f.portion(k) { return Amount(grams: q * p.grams, estimated: true) }
            guard f.portion("stk") != nil || unit != nil else { return nil }
            return Amount(grams: q * (f.portion("stk") ?? f.defaultPortion).grams * (k == "klein" ? 0.75 : k == "mittel" ? 1 : 1.35), estimated: true)
        }
        if let u = unit, u != "stk", u != "portion" {
            guard let g = f.portion(u)?.grams ?? generic[u] else { return nil }
            return Amount(grams: q * g, estimated: true)
        }
        if unit == "portion" { return Amount(grams: q * f.defaultPortion.grams, estimated: true) }
        if unit == nil && q >= 15 { return Amount(grams: q, estimated: false) } // „Reis 300“ = Gramm
        if let p = f.portion("stk") { return Amount(grams: q * p.grams, estimated: true) }
        if f.src == "chain" || unit == "stk" { return Amount(grams: q * f.defaultPortion.grams, estimated: f.src != "chain") }
        return nil // „ein Reis“, „2 Quark“ → nachfragen
    }

    private static let units: [String: Int] = ["ein": 1, "eins": 1, "zwei": 2, "drei": 3, "vier": 4, "fuenf": 5, "sechs": 6, "sieben": 7, "acht": 8, "neun": 9]
    private static let small: [String: Int] = ["zehn": 10, "elf": 11, "zwoelf": 12, "dreizehn": 13, "vierzehn": 14, "fuenfzehn": 15, "sechzehn": 16, "siebzehn": 17, "achtzehn": 18, "neunzehn": 19,
        "zwanzig": 20, "dreissig": 30, "vierzig": 40, "fuenfzig": 50, "sechzig": 60, "siebzig": 70, "achtzig": 80, "neunzig": 90]
    /// „dreihundert“, „zweihundertfünfzig“, „fünfundzwanzig“
    static func number(_ w: String) -> Int? {
        if let r = w.range(of: "hundert") {
            let a = String(w[..<r.lowerBound]), b = String(w[r.upperBound...])
            guard let h = a.isEmpty ? 1 : units[a] else { return nil }
            if b.isEmpty { return h * 100 }
            let rest = b.hasPrefix("und") ? String(b.dropFirst(3)) : b
            return number(rest).map { h * 100 + $0 }
        }
        if let v = small[w] ?? units[w] { return v }
        if let r = w.range(of: "und"), let a = units[String(w[..<r.lowerBound])], let b = small[String(w[r.upperBound...])], b % 10 == 0 { return a + b }
        return nil
    }
    private func prepare(_ text: String) -> String {
        var n = Rx(#"(\d),(\d)"#).replace(FoodEngine.norm(text), "$1.$2")
        n = Rx(#"\.(?!\d)"#).replace(n, " ")
        return n.split(separator: " ").map { w -> String in
            let s = String(w)
            if num[s] == nil, s.count > 6, let v = FoodEngine.number(s) { return String(v) }
            return s
        }.joined(separator: " ")
    }

    private struct Found { var qty: Double?; var unit: String?; var size: String?; var article = false; var rest: String }
    private func extract(_ seg: String) -> Found {
        var s = " " + seg + " ", r = Found(rest: "")
        if let m = amountRx.matches(s).first, let raw = Rx.group(m, 1, s) {
            r.qty = num[raw] ?? Double(raw.replacingOccurrences(of: ",", with: "."))
            r.unit = unitKey(Rx.group(m, 2, s))
            r.article = r.unit == nil && articleRx.test(raw)
            s = (s as NSString).replacingCharacters(in: m.range, with: " ")
        } else if let m = unitOnlyRx.matches(s).first {
            r.unit = unitKey(Rx.group(m, 1, s)); r.qty = 1
            s = (s as NSString).replacingCharacters(in: m.range, with: " ")
        }
        if let m = sizeRx.matches(s).first { r.size = Rx.group(m, 1, s); s = sizeRx.replace(s, " ") }
        r.rest = s
        return r
    }

    /// Diktat kommt oft ohne Komma: „Reis gekocht 300 g Hähnchenbrust 150 g“ an den Mengen trennen
    private func splitAmounts(_ seg: String) -> [String] {
        let s = " " + seg.trimmingCharacters(in: .whitespaces) + " ", ns = s as NSString
        let ms = amountRx.matches(s).filter { m in
            guard let raw = Rx.group(m, 1, s) else { return false }
            return !(articleRx.test(raw) && Rx.group(m, 2, s) == nil)
        }
        if ms.count < 2 { return [seg] }
        let before = ms[0].range.location == 0
        var cuts = [0]
        for m in before ? Array(ms.dropFirst()) : Array(ms.dropLast()) { cuts.append(before ? m.range.location : m.range.location + m.range.length) }
        cuts.append(ns.length)
        return (0..<(cuts.count - 1)).map { ns.substring(with: NSRange(location: cuts[$0], length: cuts[$0 + 1] - cuts[$0])) }
    }

    static func meal(_ n: String, hour: Double) -> String {
        if Rx("fruehstueck|breakfast|morgens").test(n) { return "fruehstueck" }
        if Rx("mittag|lunch").test(n) { return "mittag" }
        if Rx("abend|dinner").test(n) { return "abend" }
        if Rx("snack|zwischendurch|nachmittag").test(n) { return "snack" }
        return hour < 10.5 ? "fruehstueck" : hour < 15 ? "mittag" : hour < 17.5 ? "snack" : "abend"
    }

    func parse(_ text: String, hour: Double) -> ParsedMeal {
        let n = prepare(text)
        var out = ParsedMeal(meal: FoodEngine.meal(n, hour: hour), items: [], yesterday: Rx(#"\bgestern\b|\byesterday\b"#).test(n))
        let parts = splitRx.replace(n, "\u{1}").components(separatedBy: "\u{1}").flatMap(splitAmounts)
        for p in parts {
            let e = extract(p)
            var s = fillerRx.replace(e.rest, " ")
            s = Rx(#"\b(von|vom|mit dem|mit der|of)\b(?=\s)"#).replace(s, " ")
            s = s.components(separatedBy: CharacterSet(charactersIn: " .,")).filter { !$0.isEmpty }.joined(separator: " ")
            s = Rx(#"^((der|die|das|den|dem|ein|eine|einen|einem|einer|mit)\s+)+"#).replace(s, "")
            let words = s.split(separator: " ").map(String.init)
            if s.count < 2 || words.allSatisfy({ stop.contains($0) }) { continue }
            if waterRx.test(s) {
                out.items.append(FoodItem(query: s, water: true, amount: amount(nil, qty: e.qty, unit: e.unit, size: e.size, article: e.article)))
                continue
            }
            var found = resolve(s), qty = e.qty
            if let q = qty, q > 1, e.unit == nil { // „9 McNuggets“ steckt schon im Produktnamen
                let c = search("\(Int(q)) \(s)").filter { $0.norm.hasPrefix("\(Int(q)) ") }
                if !c.isEmpty { found = c + found.filter { f in !c.contains { $0.id == f.id } }; qty = 1 }
            }
            out.items.append(FoodItem(query: s, food: found.first, alternatives: Array(found.prefix(6)),
                                      amount: found.first.flatMap { amount($0, qty: qty, unit: e.unit, size: e.size, article: e.article) }))
        }
        return out
    }

    /// Antwort auf „Wie viel Gramm?“ – ändert Menge, roh/gekocht oder das Lebensmittel selbst
    func answer(_ text: String, for item: inout FoodItem) {
        let e = extract(prepare(text))
        let rest = Rx(#"\b(nein|doch|sondern|falsch|no|das|waren|war|es|sind|ist|nur|genau|gramm|bitte)\b"#).replace(fillerRx.replace(e.rest, " "), " ")
            .split(separator: " ").joined(separator: " ")
        if !item.water && !rest.isEmpty {
            let state = states.first { (" " + rest + " ").contains(" " + $0 + " ") }
            let onlyState = state != nil && rest == state
            let base = states.reduce(item.query) { Rx("\\b\($1)\\b").replace($0, " ") }
            let found = resolve(onlyState ? base.trimmingCharacters(in: .whitespaces) + " " + state! : rest)
            if let f = found.first {
                if !onlyState { item.query = rest }
                item.food = f; item.alternatives = Array(found.prefix(6))
            }
        }
        var qty = e.qty
        if let q = qty, q < 15, e.unit == nil, let f = item.food, f.unit != "portion", f.portion("stk") == nil { // „2“ = 2 Portionen
            qty = nil
            item.amount = Amount(grams: q * f.defaultPortion.grams, estimated: true)
            return
        }
        if qty == nil && e.unit == nil && e.size == nil { return }
        item.amount = amount(item.food, qty: qty, unit: e.unit, size: e.size, article: e.article)
    }

    func shares(_ a: String, with b: String) -> Bool {
        func set(_ s: String) -> Set<String> {
            Set((FoodEngine.norm(s) + " " + expand(s)).components(separatedBy: CharacterSet(charactersIn: " ,.%")).filter { $0.count > 2 && !stop.contains($0) && !states.contains($0) }.map(FoodEngine.stem))
        }
        return !set(a).isDisjoint(with: set(b))
    }
}

private extension String {
    var decomposedUmlauts: String {
        replacingOccurrences(of: "ı", with: "i").precomposedStringWithCanonicalMapping
            .replacingOccurrences(of: "ä", with: "ae").replacingOccurrences(of: "ö", with: "oe")
            .replacingOccurrences(of: "ü", with: "ue").replacingOccurrences(of: "ß", with: "ss")
            .decomposedStringWithCanonicalMapping
    }
}

// MARK: - Tagebuch und Dialog

struct DiaryEntry: Codable, Identifiable, Equatable {
    var id: String          // bleibt bei Korrekturen gleich, damit das iPhone den Eintrag wiederfindet
    var rev = 1
    var water = false
    var fid = ""
    var name = ""
    var en = ""
    var query = ""
    var unit = "g"
    var kcal100 = 0.0
    var protein100 = 0.0
    var grams = 0.0
    var estimated = false
    var meal = "snack"
    var date = ""
    var ts = 0.0
    var alternatives: [String] = []
    var deleted = false
    var kcal: Double { kcal100 * grams / 100 }
    var protein: Double { protein100 * grams / 100 }
}

struct DialogReply: Equatable {
    var text: String
    var question: Bool
    /// Nichts erkannt: im Gespräch darf die Uhr noch einmal zuhören
    var retry = false
}

/// Führt das Gespräch: Mahlzeit verstehen → fehlende Mengen nachfragen → speichern → korrigieren/löschen.
/// Dieselbe Logik nutzen die Uhr-Ansicht und Siri.
final class FoodDialog {
    enum Mode { case idle, amount, unknown, correct }
    let engine: FoodEngine
    var english = false
    var entries: [DiaryEntry] = []
    /// wird bei jedem neuen, geänderten oder gelöschten Eintrag aufgerufen
    var onChange: (DiaryEntry) -> Void = { _ in }
    var now: () -> Date = { Date() }
    private(set) var mode = Mode.idle
    private(set) var queue: [FoodItem] = []
    private var saved: [String] = []
    private var meal = "snack", date = "", misses = 0
    /// true (Uhr-App): erst speichern, wenn alle Mengen da sind. Siri speichert jeden fertigen Posten sofort.
    var review = false
    /// Einträge der letzten Speicherung, für „Rückgängig“
    private(set) var savedIds: [String] = []
    private var before: (usage: [String: Int], last: [String: Double]) = ([:], [:])
    /// Posten, nach dem gerade gefragt wird; sind alle vollständig, der erste
    private var at: Int { queue.firstIndex { $0.open } ?? 0 }

    init(engine: FoodEngine) { self.engine = engine }

    var current: FoodItem? { (mode == .amount || mode == .unknown) && !queue.isEmpty ? queue[at] : nil }
    func tx(_ de: String, _ en: String) -> String { english ? en : de }
    func cancel() { mode = .idle; queue = []; saved = []; misses = 0 }

    static func dateKey(_ d: Date) -> String {
        let c = Calendar(identifier: .gregorian).dateComponents([.year, .month, .day], from: d)
        return String(format: "%04d-%02d-%02d", c.year!, c.month!, c.day!)
    }

    func handle(_ text: String) -> DialogReply {
        savedIds = []
        let n = FoodEngine.norm(text)
        if n.isEmpty { return mode == .idle ? DialogReply(text: tx("Ich habe nichts verstanden.", "I didn't catch that."), question: false, retry: true) : next() }
        if review && mode != .idle && n == "fertig" { queue.removeAll { $0.open }; return next() }
        if mode != .idle && Rx(#"^(abbrechen|abbruch|stopp?|cancel|fertig|nichts|ende)$"#).test(n) { queue = []; return next() }
        if mode == .amount || mode == .unknown {
            if Rx(#"^(ueberspringen|weglassen|skip|loeschen)$"#).test(n) { queue.remove(at: at); misses = 0; return next() }
            return mode == .amount ? answered(text) : retried(text)
        }
        if mode == .correct { mode = .idle; return correct(text) }
        if let m = Rx(#"^(?:bitte )?(?:loesche?n?|entfernen?|rueckgaengig|delete|remove|undo)\b(.*)$"#).matches(n).first { return delete(Rx.group(m, 1, n) ?? "") }
        if let m = Rx(#"^(?:bitte )?(?:korrektur|korrigieren?|aendern?|aendere|nein|falsch|stimmt nicht|correct|change|no|wrong)\b(.*)$"#).matches(n).first {
            let r = (Rx.group(m, 1, n) ?? "").trimmingCharacters(in: .whitespaces)
            if r.isEmpty { mode = .correct; return DialogReply(text: tx("Was soll ich ändern? Zum Beispiel: Reis 250 Gramm.", "What should I change? For example: rice 250 grams."), question: true) }
            return correct(r)
        }
        let p = parse(text)
        if p.items.isEmpty { return DialogReply(text: tx("Kein Lebensmittel erkannt. Sag zum Beispiel: Reis gekocht 300 Gramm.", "No food recognised. Say for example: cooked rice 300 grams."), question: false, retry: true) }
        meal = p.meal
        date = FoodDialog.dateKey(p.yesterday ? Calendar.current.date(byAdding: .day, value: -1, to: now())! : now())
        queue = p.items; saved = []; misses = 0
        return next()
    }

    private func parse(_ text: String) -> ParsedMeal {
        let c = Calendar.current.dateComponents([.hour, .minute], from: now())
        return engine.parse(text, hour: Double(c.hour ?? 12) + Double(c.minute ?? 0) / 60)
    }

    /// Fertige Posten speichern, beim ersten unklaren nachfragen
    private func next() -> DialogReply {
        if saved.isEmpty { before = (engine.usage, engine.last) }
        while !queue.isEmpty {
            let it = review ? queue[at] : queue[0]
            if !it.water && it.food == nil {
                mode = .unknown
                return DialogReply(text: tx("„\(it.query)“ kenne ich nicht. Sag es bitte anders.", "I don't know “\(it.query)”. Please say it differently."), question: true)
            }
            guard let a = it.amount, a.grams > 0 else {
                mode = .amount
                return DialogReply(text: question(it), question: true)
            }
            let e = add(it, a)
            saved.append(describe(e)); savedIds.append(e.id)
            queue.removeFirst()
        }
        let s = saved; cancel()
        if s.isEmpty { return DialogReply(text: tx("Nichts gespeichert.", "Nothing saved."), question: false) }
        return DialogReply(text: tx("Gespeichert: ", "Saved: ") + s.joined(separator: ", ") + ".", question: false)
    }

    func title(_ f: Food) -> String { FoodDialog.short(english && !f.en.isEmpty ? f.en : f.name) }
    static func short(_ s: String) -> String {
        let t = Rx(#"\s*\([^)]*\)"#).replace(s.components(separatedBy: " · ").last ?? s, "")
        return t.count > 48 ? (t.components(separatedBy: ",").first ?? t) : t
    }
    private func question(_ it: FoodItem) -> String {
        guard let f = it.food else { return tx("Wasser: Wie viel Milliliter?", "Water: how many millilitres?") }
        switch f.unit {
        case "ml": return title(f) + tx(": Wie viel Milliliter?", ": how many millilitres?")
        case "portion": return title(f) + tx(": Wie viele Portionen?", ": how many servings?")
        default: return title(f) + tx(": Wie viel Gramm?", ": how many grams?")
        }
    }
    func amountText(_ e: DiaryEntry) -> String {
        if e.unit == "portion" { let v = e.grams / 100; return "\(v == v.rounded() ? String(Int(v)) : String(format: "%.1f", v)) " + tx("Port.", "serv.") }
        return (e.estimated ? tx("etwa ", "about ") : "") + "\(Int(e.grams.rounded())) \(e.unit)"
    }
    func entryTitle(_ e: DiaryEntry) -> String { FoodDialog.short(english && !e.en.isEmpty ? e.en : e.name) }
    private func describe(_ e: DiaryEntry) -> String {
        amountText(e) + " " + entryTitle(e) + (e.water ? "" : " (\(Int(e.kcal.rounded())) kcal)")
    }

    private func answered(_ text: String) -> DialogReply {
        let i = at, old = queue[i].food?.id
        engine.answer(text, for: &queue[i])
        if queue[i].amount == nil && queue[i].food?.id == old {
            misses += 1
            if misses >= 3 { queue.remove(at: i); misses = 0 }
        } else { misses = 0 }
        return next()
    }
    private func retried(_ text: String) -> DialogReply {
        let i = at, p = parse(text)
        if p.items.contains(where: { $0.food != nil || $0.water }) { queue.replaceSubrange(i...i, with: p.items); misses = 0 }
        else { misses += 1; if misses >= 2 { queue.remove(at: i); misses = 0 } }
        return next()
    }

    // MARK: Einträge
    private func fill(_ e: inout DiaryEntry, _ f: Food) {
        e.water = false; e.fid = f.id; e.name = f.name; e.en = f.en; e.unit = f.unit; e.kcal100 = f.kcal; e.protein100 = f.protein
    }
    private func add(_ it: FoodItem, _ a: Amount) -> DiaryEntry {
        var e = DiaryEntry(id: UUID().uuidString)
        if let f = it.food { fill(&e, f); engine.usage[f.id, default: 0] += 1; engine.last[f.id] = a.grams }
        else { e.water = true; e.unit = "ml"; e.name = "Wasser"; e.en = "Water" }
        e.query = it.query; e.grams = a.grams; e.estimated = a.estimated; e.meal = meal; e.date = date
        e.ts = now().timeIntervalSince1970 * 1000; e.alternatives = it.alternatives.map { $0.id }
        entries.append(e); onChange(e)
        return e
    }
    func update(_ id: String, _ change: (inout DiaryEntry) -> Void) {
        guard let i = entries.firstIndex(where: { $0.id == id }) else { return }
        var e = entries[i]; change(&e); e.rev += 1
        if e.deleted { entries.remove(at: i) } else { entries[i] = e; if !e.water { engine.last[e.fid] = e.grams } }
        onChange(e)
    }
    func setGrams(_ id: String, _ g: Double) { update(id) { $0.grams = g; $0.estimated = false } }
    func setFood(_ id: String, _ fid: String) { if let f = engine.food(fid) { update(id) { self.fill(&$0, f) } } }
    func remove(_ id: String) { update(id) { $0.deleted = true } }
    func choose(_ f: Food) -> DialogReply { if mode == .amount { queue[at].food = f }; return next() }

    // MARK: Antippen statt sprechen
    /// Lebensmittel zum Antippen: die am häufigsten eingetragenen zuerst (bei Gleichstand das jüngste), dann gängige
    func suggestions(_ limit: Int = 40) -> [Food] {
        var recent: [String: Int] = [:]
        for (i, e) in entries.enumerated() { recent[e.fid] = i }
        let ids = engine.usage.filter { $0.value > 0 }.keys.sorted { a, b in
            let na = engine.usage[a] ?? 0, nb = engine.usage[b] ?? 0
            if na != nb { return na > nb }
            let ra = recent[a] ?? -1, rb = recent[b] ?? -1
            return ra != rb ? ra > rb : a < b
        }
        let used: [Food] = ids.compactMap { engine.food($0) }
        var seen = Set<String>()
        return Array((used + engine.common.map { $0.food }).filter { seen.insert($0.id).inserted }.prefix(limit))
    }
    /// Kurzer Name für Knöpfe und Listen
    func label(_ id: String, _ fallback: String) -> String {
        english ? fallback : engine.common.first { $0.food.id == id }?.label ?? fallback
    }
    func label(_ f: Food) -> String { label(f.id, title(f)) }
    /// Menge, die beim Antippen schon dasteht
    func startGrams(_ f: Food) -> Double { engine.last[f.id] ?? (f.unit == "portion" ? 100 : f.defaultPortion.grams) }

    /// Angetipptes Lebensmittel mit Menge direkt speichern
    func addPicked(_ f: Food, _ grams: Double) -> DialogReply {
        cancel(); savedIds = []
        meal = parse("").meal
        date = FoodDialog.dateKey(now())
        queue = [FoodItem(query: f.name, food: f, alternatives: [f], amount: Amount(grams: grams, estimated: false))]
        return next()
    }
    /// Posten aus der Liste „Noch nicht gespeichert“ ändern; sind alle vollständig, wird gespeichert
    func setItem(_ i: Int, food: Food? = nil, grams: Double) -> DialogReply {
        guard queue.indices.contains(i) else { return next() }
        if let f = food { queue[i].food = f; queue[i].water = false }
        queue[i].amount = Amount(grams: grams, estimated: false)
        return next()
    }
    func dropItem(_ i: Int) -> DialogReply {
        if queue.indices.contains(i) { queue.remove(at: i) }
        return next()
    }
    /// Letzte Speicherung zurücknehmen, auch in „zuletzt“ und „häufig“
    func undo() {
        guard !savedIds.isEmpty else { return }
        engine.usage = before.usage; engine.last = before.last
        let ids = savedIds; savedIds = []
        ids.forEach(remove)
    }

    private func find(_ q: String) -> DiaryEntry? { entries.last { engine.shares(q, with: $0.query + " " + $0.name) } }

    private func delete(_ q: String) -> DialogReply {
        let rest = Rx(#"\b(den|die|das|letzten?|letztes|eintrag|the|last|entry|bitte|alles)\b"#).replace(q, " ").split(separator: " ").joined(separator: " ")
        guard let e = rest.isEmpty ? entries.last : find(rest) else { return DialogReply(text: tx("Dazu finde ich keinen Eintrag.", "I can't find that entry."), question: false) }
        remove(e.id)
        return DialogReply(text: tx("Gelöscht: ", "Deleted: ") + entryTitle(e) + ".", question: false)
    }
    private func correct(_ text: String) -> DialogReply {
        guard let last = entries.last else { return DialogReply(text: tx("Es gibt noch keinen Eintrag zum Ändern.", "There is no entry to change yet."), question: false) }
        var target = last
        if let it = parse(text).items.first {
            if it.water { target = entries.last { $0.water } ?? last }
            else if let e = find(it.query) {
                target = e
                // „Reis roh“ → Zustand wechseln; sonst bleibt das Lebensmittel und nur die Menge ändert sich
                if engine.hasState(it.query), let f = it.food { setFood(e.id, f.id) }
            } else if let f = it.food { setFood(last.id, f.id) }
            else { return DialogReply(text: tx("Das kenne ich nicht. Es bleibt alles wie es ist.", "I don't know that. Nothing changed."), question: false) }
            if let a = it.amount { update(target.id) { $0.grams = a.grams; $0.estimated = a.estimated } }
        } else {
            var it = FoodItem(query: last.query, water: last.water, food: engine.food(last.fid))
            engine.answer(text, for: &it)
            guard let a = it.amount else { return DialogReply(text: tx("Die Menge habe ich nicht verstanden.", "I didn't catch the amount."), question: false) }
            update(last.id) { $0.grams = a.grams; $0.estimated = a.estimated }
        }
        let e = entries.first { $0.id == target.id } ?? target
        return DialogReply(text: tx("Geändert: ", "Changed: ") + describe(e) + ".", question: false)
    }
}
