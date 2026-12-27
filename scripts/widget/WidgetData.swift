import Foundation

/// Was die Web-App ans Widget gibt (widget.js im Repo drmuskelcoach). Alle Texte kommen fertig in der Sprache der App mit.
struct WidgetData: Decodable {
    struct Food: Decodable { var day: String; var kcal: Double; var p: Double; var goalKcal: Double; var goalP: Double }
    /// Oft gegessen: lässt sich im Widget mit einem Tipp eintragen
    struct Quick: Codable, Hashable { var fid: String; var name: String; var amount: String; var grams: Double; var unit: String; var kcal100: Double; var p100: Double }
    struct Training: Decodable {
        /// Das nächste Training bleibt dran, bis es in der App erledigt ist – auch wenn ein Termin ausfällt.
        var name: String; var info: String
        var dates: [String]
        var doneDay: String?; var doneName: String?
        var week: String; var weekText: String; var weekEmpty: String
    }
    var loc: String
    var t: [String: String]
    var food: Food?
    var training: Training?
    var quick: [Quick]?

    static let group = "group.com.drmuskelcoach.app"
    static func load() -> WidgetData? {
        guard let s = UserDefaults(suiteName: group)?.string(forKey: "widget"), let d = s.data(using: .utf8) else { return nil }
        return try? JSONDecoder().decode(WidgetData.self, from: d)
    }
    func text(_ k: String) -> String { t[k] ?? "" }
}

/// Der Stand für einen bestimmten Tag: Um Mitternacht beginnt die Ernährung bei null und der Plan rückt weiter.
struct DayState {
    enum Training { case none, today(String, String), done(String), rest(next: String?) }
    var data: WidgetData
    var kcal = 0.0, protein = 0.0
    var training = Training.none
    var week = ""
    /// Im Widget eingetragen, von der App noch nicht abgeholt
    var pending: [QuickEntry] = []

    init(_ data: WidgetData, on date: Date, pending all: [QuickEntry] = []) {
        self.data = data
        let key = Self.key(date)
        if let f = data.food, f.day == key { kcal = f.kcal; protein = f.p }
        pending = all.filter { $0.date == key }
        for e in pending { kcal += e.kcal100 * e.grams / 100; protein += e.protein100 * e.grams / 100 }
        guard let tr = data.training else { return }
        week = tr.week == Self.key(Self.monday(date)) ? tr.weekText : tr.weekEmpty
        if tr.doneDay == key { training = .done(tr.doneName ?? tr.name) }
        else if tr.dates.contains(key) { training = .today(tr.name, tr.info) }
        else {
            let next = tr.dates.first { $0 > key }.flatMap(Self.parse).map { d -> String in
                let f = DateFormatter(); f.locale = Locale(identifier: data.loc); f.dateFormat = "EEE"
                return "\(f.string(from: d)): \(tr.name)"
            }
            training = .rest(next: next)
        }
    }

    static var calendar: Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = .current; return c }
    private static var formatter: DateFormatter {
        let f = DateFormatter(); f.calendar = calendar; f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd"; return f
    }
    static func key(_ d: Date) -> String { formatter.string(from: d) }
    static func parse(_ s: String) -> Date? { formatter.date(from: s) }
    static func monday(_ d: Date) -> Date {
        let day = calendar.startOfDay(for: d), back = (calendar.component(.weekday, from: day) + 5) % 7
        return calendar.date(byAdding: .day, value: -back, to: day) ?? day
    }
    func number(_ v: Double) -> String {
        let f = NumberFormatter(); f.locale = Locale(identifier: data.loc); f.numberStyle = .decimal; f.maximumFractionDigits = 0; f.usesGroupingSeparator = true
        return f.string(from: NSNumber(value: v.rounded())) ?? "\(Int(v))"
    }
}

/// Eintrag aus dem Widget, gleiches Format wie die Einträge der Uhr (syncWatch in food-engine.js).
/// Jeder Eintrag hat einen eigenen Schlüssel, damit App und Widget sich beim Schreiben nicht in die Quere kommen.
struct QuickEntry: Codable {
    var id: String, rev = 1, fid: String, name: String, unit: String, kcal100: Double, protein100: Double, grams: Double
    var meal: String, date: String, ts: Double
    static let prefix = "inbox."

    init(_ q: WidgetData.Quick, at now: Date = Date()) {
        id = "w" + UUID().uuidString; fid = q.fid; name = q.name; unit = q.unit; kcal100 = q.kcal100; protein100 = q.p100; grams = q.grams
        meal = Self.meal(now); date = DayState.key(now); ts = (now.timeIntervalSince1970 * 1000).rounded()
    }
    /// Gleiche Tageszeiten wie detectMeal in food-engine.js
    static func meal(_ now: Date) -> String {
        let c = DayState.calendar.dateComponents([.hour, .minute], from: now), h = Double(c.hour ?? 12) + Double(c.minute ?? 0) / 60
        return h < 10.5 ? "fruehstueck" : h < 15 ? "mittag" : h < 17.5 ? "snack" : "abend"
    }

    static func all(_ d: UserDefaults? = UserDefaults(suiteName: WidgetData.group)) -> [QuickEntry] {
        (d?.dictionaryRepresentation() ?? [:]).filter { $0.key.hasPrefix(prefix) }
            .compactMap { ($0.value as? String)?.data(using: .utf8) }.compactMap { try? JSONDecoder().decode(QuickEntry.self, from: $0) }.sorted { $0.ts < $1.ts }
    }
    func save(_ d: UserDefaults? = UserDefaults(suiteName: WidgetData.group)) {
        guard let raw = try? JSONEncoder().encode(self), let s = String(data: raw, encoding: .utf8) else { return }
        d?.set(s, forKey: Self.prefix + id)
    }
    func remove(_ d: UserDefaults? = UserDefaults(suiteName: WidgetData.group)) { d?.removeObject(forKey: Self.prefix + id) }
}
