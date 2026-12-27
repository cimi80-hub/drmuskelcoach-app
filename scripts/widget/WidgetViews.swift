import SwiftUI
import WidgetKit

enum Look {
    static let green = Color(red: 0.776, green: 1, blue: 0.239), orange = Color(red: 1, green: 0.478, blue: 0.271)
    static let muted = Color(red: 0.604, green: 0.639, blue: 0.659), track = Color(red: 0.169, green: 0.188, blue: 0.204)
    static let dark = Color(red: 0.063, green: 0.078, blue: 0.039)
    static let background = LinearGradient(colors: [Color(red: 0.106, green: 0.133, blue: 0.071), Color(red: 0.067, green: 0.078, blue: 0.086)],
                                           startPoint: .topLeading, endPoint: .center)
    static func title(_ size: CGFloat) -> Font { .system(size: size, weight: .bold).width(.condensed) }
    static func url(_ target: String) -> URL { URL(string: "drmuskelcoach://widget/\(target)")! }
}

struct Logo: View {
    var body: some View {
        image.frame(width: 22, height: 22).clipShape(RoundedRectangle(cornerRadius: 6)).accessibilityHidden(true)
    }
    @ViewBuilder private var image: some View {
        if #available(iOS 18.0, *) { Image("Logo").resizable().widgetAccentedRenderingMode(.fullColor) } else { Image("Logo").resizable() }
    }
}

/// Noch nie Daten bekommen: Die App muss einmal geöffnet werden.
struct OpenAppView: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Logo()
            Text("open").font(.footnote.weight(.semibold)).foregroundStyle(.white).minimumScaleFactor(0.7)
            Spacer(minLength: 0)
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct Ring: View {
    var value: Double
    var body: some View {
        ZStack {
            Circle().stroke(Look.track, lineWidth: 9)
            Circle().trim(from: 0, to: min(1, max(0, value))).stroke(Look.green, style: StrokeStyle(lineWidth: 9, lineCap: .round))
                .rotationEffect(.degrees(-90)).widgetAccentable()
        }.padding(4.5)
    }
}

struct FoodSmall: View {
    var s: DayState
    var showProtein = true
    var body: some View {
        if let f = s.data.food {
            let left = f.goalKcal - s.kcal
            VStack(spacing: 8) {
                ZStack {
                    Ring(value: s.kcal / max(1, f.goalKcal))
                    VStack(spacing: 0) {
                        Text(s.number(abs(left))).font(Look.title(26)).foregroundStyle(.white)
                        Text(s.data.text(left < 0 ? "over" : "left")).font(.system(size: 10.5)).foregroundStyle(Look.muted)
                    }.lineLimit(1).minimumScaleFactor(0.6).padding(.horizontal, 15)
                }.aspectRatio(1, contentMode: .fit)
                if showProtein { (Text(s.number(s.protein)).bold().foregroundColor(.white)
                    + Text(" / \(s.number(f.goalP)) \(s.data.text("protein"))").foregroundColor(Look.muted))
                    .font(.system(size: 12)).lineLimit(1).minimumScaleFactor(0.7) }
            }.frame(maxWidth: .infinity, maxHeight: .infinity).accessibilityElement(children: .combine)
        } else { FoodOff(s: s) }
    }
}

struct FoodOff: View {
    var s: DayState
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Logo()
            Text(s.data.text("foodOff")).font(.footnote.weight(.semibold)).foregroundStyle(.white).minimumScaleFactor(0.7)
            Spacer(minLength: 0)
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Überschrift, Name und Zusatz des Trainings – gleich für alle Größen
struct TrainingLines {
    var head: String, title: String, sub: String
    init(_ s: DayState) {
        let t = s.data.text
        switch s.training {
        case .none: (head, title, sub) = (t("today"), t("noPlan"), "")
        case let .today(name, info): (head, title, sub) = (t("due"), name, info)
        case let .done(name): (head, title, sub) = (t("today"), name, "✓ " + t("done"))
        case let .rest(next): (head, title, sub) = (t("today"), t("rest"), next ?? "")
        }
    }
}

struct TrainingSmall: View {
    var s: DayState
    var body: some View {
        let l = TrainingLines(s)
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 7) { Logo(); Text(l.head).font(.system(size: 12, weight: .bold)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.7) }
            Text(l.title).font(Look.title(24)).foregroundStyle(.white).lineLimit(3).minimumScaleFactor(0.6).padding(.top, 10).widgetAccentable()
            Spacer(minLength: 4)
            Text(l.sub).font(.system(size: 12)).foregroundStyle(Look.muted).lineLimit(2).minimumScaleFactor(0.8)
        }.frame(maxWidth: .infinity, alignment: .leading).accessibilityElement(children: .combine)
    }
}

struct Bar: View {
    var value: Double, goal: Double, unit: String, color: Color, s: DayState
    var body: some View {
        VStack(spacing: 4) {
            HStack(spacing: 4) {
                Text(s.number(value)).bold().foregroundStyle(.white)
                Spacer(minLength: 2)
                Text("\(s.number(goal)) \(unit)").foregroundStyle(Look.muted)
            }.font(.system(size: 12)).lineLimit(1).minimumScaleFactor(0.6)
            GeometryReader { g in
                Capsule().fill(Look.track)
                Capsule().fill(color).frame(width: g.size.width * min(1, max(0, value / max(1, goal)))).widgetAccentable()
            }.frame(height: 6)
        }
    }
}

struct DayMedium: View {
    var s: DayState
    var fullColor = true
    var body: some View {
        let l = TrainingLines(s)
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 7) {
                Logo()
                Text(s.data.text("day")).font(.system(size: 12, weight: .bold)).foregroundStyle(.white)
                Spacer(minLength: 4)
                Text(s.week).font(.system(size: 12, weight: .semibold)).foregroundStyle(Look.muted)
            }.lineLimit(1).minimumScaleFactor(0.7)
            Spacer(minLength: 4)
            HStack(alignment: .center, spacing: 14) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(l.head).font(.system(size: 11.5)).foregroundStyle(Look.muted)
                    Text(l.title).font(Look.title(21)).foregroundStyle(.white).minimumScaleFactor(0.6)
                    Text(l.sub).font(.system(size: 12)).foregroundStyle(Look.muted).minimumScaleFactor(0.7)
                }.lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                if let f = s.data.food {
                    VStack(spacing: 7) {
                        Bar(value: s.kcal, goal: f.goalKcal, unit: "kcal", color: Look.green, s: s)
                        Bar(value: s.protein, goal: f.goalP, unit: s.data.text("protein"), color: Look.orange, s: s)
                    }.frame(maxWidth: .infinity)
                }
            }
            Spacer(minLength: 4)
            HStack(spacing: 6) {
                LinkButton(s: s, target: "training"); LinkButton(s: s, target: "food"); LinkButton(s: s, target: "coach")
                LinkButton(s: s, target: "voice", icon: "mic.fill", filled: fullColor)
            }
        }
    }
}

/// Knopf, der die App an der richtigen Stelle öffnet
struct LinkButton: View {
    var s: DayState, target: String, icon: String? = nil, filled = false
    var body: some View {
        Link(destination: Look.url(target)) {
            HStack(spacing: 3) {
                if let icon { Image(systemName: icon).font(.system(size: 12)) }
                Text(s.data.text("go_" + target)).font(.system(size: 12, weight: .bold)).lineLimit(1).minimumScaleFactor(0.65)
            }
            .foregroundStyle(filled ? Look.dark : .white).padding(.horizontal, 5).frame(maxWidth: .infinity).frame(height: 32)
            .background(RoundedRectangle(cornerRadius: 11).fill(filled ? AnyShapeStyle(Look.green) : AnyShapeStyle(.white.opacity(0.12))))
        }
    }
}

/// Foodtracker: oft Gegessenes mit einem Tipp eintragen (ohne App), sprechen oder suchen (öffnet die App dort)
struct FoodMedium: View {
    var s: DayState
    var fullColor = true
    var body: some View {
        if s.data.food == nil { FoodOff(s: s) } else {
            let quick = Array((s.data.quick ?? []).prefix(4))
            HStack(spacing: 12) {
                VStack(spacing: 6) {
                    FoodSmall(s: s, showProtein: s.pending.isEmpty)
                    if !s.pending.isEmpty {
                        Button(intent: UndoIntent()) {
                            Label(s.data.text("undo"), systemImage: "arrow.uturn.backward").font(.system(size: 11, weight: .bold)).lineLimit(1).minimumScaleFactor(0.6)
                                .foregroundStyle(.white).padding(.horizontal, 6).frame(maxWidth: .infinity).frame(height: 26).background(Capsule().fill(.white.opacity(0.12)))
                        }.buttonStyle(.plain)
                    }
                }.frame(width: 96)
                VStack(spacing: 6) {
                    HStack(spacing: 6) {
                        LinkButton(s: s, target: "voice", icon: "mic.fill", filled: fullColor)
                        LinkButton(s: s, target: "search", icon: "magnifyingglass")
                    }
                    if quick.isEmpty {
                        Text(s.data.text("quickHint")).font(.system(size: 12)).foregroundStyle(Look.muted).minimumScaleFactor(0.7).frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else {
                        ForEach(0..<2, id: \.self) { row in
                            HStack(spacing: 6) { ForEach(quick.dropFirst(row * 2).prefix(2), id: \.self) { chip($0) } }
                        }
                        if quick.count < 3 { Spacer(minLength: 0) }
                    }
                }
            }
        }
    }
    private func chip(_ q: WidgetData.Quick) -> some View {
        let n = s.pending.filter { $0.fid == q.fid }.count
        return Button(intent: QuickAddIntent(q)) {
            VStack(alignment: .leading, spacing: 1) {
                Text(q.name).font(.system(size: 11.5, weight: .bold)).foregroundStyle(.white)
                Text(n > 0 ? "✓ \(n)×  \(q.amount)" : "+ \(q.amount) · \(s.number(q.kcal100 * q.grams / 100)) kcal")
                    .font(.system(size: 10)).foregroundStyle(n > 0 ? Look.green : Look.muted).minimumScaleFactor(0.7)
            }.lineLimit(1).padding(.horizontal, 8).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 11).fill(.white.opacity(0.08)))
        }.buttonStyle(.plain)
    }
}

struct FoodCircular: View {
    var s: DayState?
    var body: some View {
        if let s, let f = s.data.food {
            Gauge(value: min(1, max(0, s.kcal / max(1, f.goalKcal)))) { Text("kcal") } currentValueLabel: {
                Text(s.number(abs(f.goalKcal - s.kcal))).minimumScaleFactor(0.5)
            }.gaugeStyle(.accessoryCircular)
        } else {
            ZStack { AccessoryWidgetBackground(); Image(systemName: "fork.knife") }
        }
    }
}

struct TrainingRectangular: View {
    var s: DayState?
    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            if let s {
                let l = TrainingLines(s)
                Text(l.head).font(.headline).widgetAccentable()
                Text(l.title)
                Text(l.sub).foregroundStyle(.secondary)
            } else { Text("open").font(.caption).lineLimit(3) }
        }.lineLimit(1).minimumScaleFactor(0.8).frame(maxWidth: .infinity, alignment: .leading)
    }
}
