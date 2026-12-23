import AsideCore
import Charts
import SwiftUI

struct GraphsView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var months: [SpendingMonth] = []
    @State private var trends: Trends?
    @State private var shown: LocalDay?
    @State private var group: Spending.Group?
    @State private var day: LocalDay?
    @State private var width = 0.0

    private var place: Int? { months.firstIndex { $0.first == shown } ?? months.indices.last }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if let place, width > 0 {
                    let month = months[place]
                    names
                    BigMoney(money: month.spending.total, size: 68).padding(.leading, -3).padding(.horizontal, 24).padding(.top, 2)
                    if month.spending.total > .zero {
                        Bubbles(spending: month.spending, size: CGSize(width: width, height: 372), chosen: $group)
                        detail(month, before: place > 0 ? months[place - 1] : nil).padding(.horizontal, 24)
                        DayGrid(month: month, chosen: $day).padding(.horizontal, 24).padding(.top, 34)
                        if !month.places.isEmpty { places(month.places).padding(.horizontal, 24).padding(.top, 34) }
                    } else {
                        Text("Nothing spent in \(name(month.first)).").foregroundStyle(Color.quiet).padding(.horizontal, 24).padding(.top, 14)
                    }
                } else if months.isEmpty {
                    Text("Graphs").font(.host(40, .medium, like: .largeTitle)).tracking(-1.2).padding(.horizontal, 24)
                    Text("Nothing to draw yet. Add something you spent, or sync your bank messages.").foregroundStyle(Color.quiet).padding(.horizontal, 24).padding(.top, 14)
                }
                if let trends {
                    BalanceGraph(points: trends.balance).padding(.horizontal, 24).padding(.top, 42)
                    if trends.months.contains(where: { $0.earned > .zero || $0.spent > .zero }) {
                        FlowGraph(months: trends.months[...]).padding(.horizontal, 24).padding(.top, 38)
                    }
                }
            }
            .padding(.bottom, 32)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollIndicators(.hidden)
        .screenLook()
        .onGeometryChange(for: Double.self) { $0.size.width } action: { width = $0 }
        .onChange(of: model.book, initial: true) { draw() }
        .onChange(of: model.today) { draw() }
        .onChange(of: shown) { old, _ in
            choose()
            if old != nil { model.feel.tick() }
        }
    }

    private func draw() {
        months = model.book.spendingMonths(through: model.today)
        // More than a year of bars is too thin to read.
        trends = model.book.trends(months: 12, through: model.today)
        if !months.contains(where: { $0.first == shown }) { shown = months.last?.first }
        choose()
    }

    /// Stays on the same category when the month changes, if there is one.
    private func choose() {
        guard let place else { return }
        let month = months[place], groups = month.spending.shares.map(\.group)
        if group.map(groups.contains) != true { group = groups.first }
        if let day, day.year == month.first.year, day.month == month.first.month { return }
        let isNow = place == months.count - 1
        day = isNow ? model.today : month.spending.byDay.max { ($0.value, $1.key) < ($1.value, $0.key) }?.key
    }

    private func name(_ first: LocalDay) -> String {
        first.noon.formatted(first.year == model.today.year ? .dateTime.month(.wide) : .dateTime.month(.abbreviated).year())
    }

    private var names: some View {
        let step = width * 0.6
        return ScrollView(.horizontal) {
            HStack(spacing: 0) {
                ForEach(months) { month in
                    let isOn = month.first == months[place ?? 0].first
                    Button { withAnimation(reduceMotion ? nil : .page) { shown = month.first } } label: {
                        Text(name(month.first)).font(.host(40, .medium, like: .largeTitle)).tracking(-1.2).lineLimit(1).minimumScaleFactor(0.5)
                            .foregroundStyle(isOn ? Color.ink : Color.second)
                            .frame(width: step, alignment: .leading)
                            .contentShape(.rect)
                    }
                    .accessibilityAddTraits(isOn ? .isSelected : [])
                }
            }
            .scrollTargetLayout()
        }
        .buttonStyle(PressStyle())
        .contentMargins(.leading, 24, for: .scrollContent)
        .contentMargins(.trailing, max(width - step - 24, 0), for: .scrollContent)
        .scrollTargetBehavior(.viewAligned)
        .scrollPosition(id: $shown, anchor: .leading)
        .defaultScrollAnchor(.trailing)
        .scrollIndicators(.hidden)
    }

    @ViewBuilder
    private func detail(_ month: SpendingMonth, before: SpendingMonth?) -> some View {
        if let group, let share = month.spending.shares.first(where: { $0.group == group }) {
            let part = share.amount.part(of: month.spending.total).formatted(.percent.precision(.fractionLength(0)))
            let earlier = before.map { before in "\(model.text(before.spending.shares.first { $0.group == group }?.amount ?? .zero)) in \(name(before.first))" }
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(group.name).font(.strong17)
                    Text("\(part) of \(name(month.first))").font(.host(15, like: .subheadline)).foregroundStyle(Color.quiet)
                    if let earlier { Text(earlier).font(.host(15, like: .subheadline)).foregroundStyle(Color.quiet) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Text(model.text(share.amount)).font(.title28).lineLimit(1).minimumScaleFactor(0.6).contentTransition(.numericText(value: Double(share.amount.minor)))
            }
            .accessibilityElement(children: .combine)
        }
    }

    private func places(_ places: [SpendingMonth.Place]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Who got the most").font(.heading).padding(.bottom, 4).accessibilityAddTraits(.isHeader)
            ForEach(places, id: \.name) { place in
                HStack(spacing: 14) {
                    IconTile(symbol: place.category.symbol, fill: place.category.tone.ground)
                    FactRow(place.name, note: place.count == 1 ? "Once" : "\(place.count) times", value: model.text(place.amount))
                }
                .padding(.vertical, 5)
            }
        }
    }
}

/// Every day of a month. The more was spent, the stronger the square.
private struct DayGrid: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var scheme
    let month: SpendingMonth
    @Binding var chosen: LocalDay?

    private var length: Int { month.first.adding(months: 1).adding(days: -1).day }

    var body: some View {
        let calendar = Calendar.current, most = month.spending.byDay.values.max() ?? .zero
        let lead = (calendar.component(.weekday, from: month.first.noon) - calendar.firstWeekday + 7) % 7
        VStack(alignment: .leading, spacing: 0) {
            Text("Day by day").font(.heading).accessibilityAddTraits(.isHeader)
            if let chosen {
                Text("\(model.text(month.spending.byDay[chosen] ?? .zero)) on \(chosen.noon.formatted(.dateTime.day().month(.wide)))")
                    .font(.host(15, like: .subheadline)).foregroundStyle(Color.quiet).contentTransition(.numericText())
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 7), spacing: 6) {
                ForEach(0..<7, id: \.self) { place in
                    Text(calendar.veryShortWeekdaySymbols[(place + calendar.firstWeekday - 1) % 7]).foregroundStyle(Color.quiet).accessibilityHidden(true)
                }
                ForEach(0..<lead, id: \.self) { place in Color.clear.id("before \(place)") }
                ForEach(1...length, id: \.self) { number in
                    square(LocalDay(year: month.first.year, month: month.first.month, day: number), most: most).id("day \(number)")
                }
            }
            .font(.small14)
            .dynamicTypeSize(...DynamicTypeSize.xxLarge)
            .padding(.top, 14)
        }
    }

    @ViewBuilder
    private func square(_ day: LocalDay, most: Money) -> some View {
        let spent = month.spending.byDay[day] ?? .zero, part = spent.part(of: most)
        if day > model.today {
            Text("\(day.day)").foregroundStyle(Color.second).frame(maxWidth: .infinity).aspectRatio(1, contentMode: .fit).accessibilityHidden(true)
        } else {
            Button {
                withAnimation(.snappy(duration: 0.25)) { chosen = day }
                model.feel.tick(level: part)
            } label: {
                RoundedRectangle(cornerRadius: 14).fill(Color.soft)
                    .overlay { RoundedRectangle(cornerRadius: 14).fill(Color.ink.opacity(part * 0.9)) }
                    .overlay { Text("\(day.day)").foregroundStyle(part * 0.9 > (scheme == .dark ? 0.38 : 0.5) ? Color.ground : Color.ink) }
                    .aspectRatio(1, contentMode: .fit)
                    .padding(day == chosen ? 3 : 0)
                    .overlay { if day == chosen { RoundedRectangle(cornerRadius: 16).strokeBorder(Color.ink, lineWidth: 2) } }
            }
            .buttonStyle(PressStyle())
            .accessibilityLabel(day.name(from: model.today))
            .accessibilityValue(model.text(spent))
            .accessibilityAddTraits(day == chosen ? .isSelected : [])
        }
    }
}

/// The numbers sit above the drawing and change while a finger moves over it, so nothing covers the lines.
private struct GraphHeading: View {
    let title: String
    let value: String
    let note: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.heading).accessibilityAddTraits(.isHeader)
            Text(value).font(.title28).lineLimit(1).minimumScaleFactor(0.6)
            Text(note).font(.small14).foregroundStyle(Color.quiet)
        }
        .padding(.bottom, 14)
    }
}

private struct BalanceGraph: View {
    @Environment(AppModel.self) private var model
    @State private var touched: Date?
    let points: [Trends.Point]

    private var chosen: Trends.Point? { touched.flatMap { date in points.last { $0.day.noon <= date } ?? points.first } }

    private var note: String {
        if let chosen { return chosen.day.name(from: model.today) }
        guard let first = points.first, let last = points.last else { return "" }
        let since = first.day.name(from: model.today)
        if first.total == last.total { return "The same as \(since)" }
        return "\(model.text(last.total > first.total ? last.total - first.total : first.total - last.total)) \(last.total > first.total ? "more" : "less") than \(since)"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            GraphHeading(title: "All your money", value: model.text((chosen ?? points.last)?.total ?? .zero), note: note)
            Chart {
                ForEach(points, id: \.day) { point in
                    AreaMark(x: .value("Day", point.day.noon), y: .value("Money", model.number(point.total)))
                        .foregroundStyle(Color.ink.opacity(0.08))
                    LineMark(x: .value("Day", point.day.noon), y: .value("Money", model.number(point.total)))
                        .foregroundStyle(Color.ink).lineStyle(StrokeStyle(lineWidth: 2, lineJoin: .round))
                }
                .interpolationMethod(.stepEnd)
                if let chosen {
                    RuleMark(x: .value("Day", chosen.day.noon)).foregroundStyle(Color.second).lineStyle(StrokeStyle(lineWidth: 1))
                    PointMark(x: .value("Day", chosen.day.noon), y: .value("Money", model.number(chosen.total))).foregroundStyle(Color.ink).symbolSize(90)
                }
            }
            .chartXSelection(value: $touched)
            .chartXAxis { AxisMarks(values: .automatic(desiredCount: 4)) { AxisValueLabel().font(.small14).foregroundStyle(Color.quiet) } }
            .moneyAxis()
            .frame(height: 190)
        }
        .onChange(of: chosen?.day) { _, day in if day != nil { model.feel.tick() } }
    }
}

private struct FlowGraph: View {
    @Environment(AppModel.self) private var model
    @State private var touched: String?
    let months: ArraySlice<Trends.Month>

    private var chosen: Trends.Month? { touched.flatMap { name in months.first { key($0) == name } } ?? months.last }

    /// A year at most, so no name comes twice.
    private func key(_ month: Trends.Month) -> String { month.first.noon.formatted(.dateTime.month(.abbreviated)) }

    private var note: String {
        guard let chosen else { return "" }
        let name = chosen.first.noon.formatted(.dateTime.month(.wide).year())
        return "\(name): \(model.text(chosen.earned)) in, \(model.text(chosen.spent)) out"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            GraphHeading(title: "In and out", value: chosen.map { balance($0) } ?? "", note: note)
            Chart(months, id: \.first) { month in
                let isQuiet = touched != nil && chosen != month
                BarMark(x: .value("Month", key(month)), y: .value("In", model.number(month.earned)), width: .ratio(0.86))
                    .position(by: .value("Way", "In")).foregroundStyle(Color.second.opacity(isQuiet ? 0.4 : 1)).cornerRadius(4)
                BarMark(x: .value("Month", key(month)), y: .value("Out", model.number(month.spent)), width: .ratio(0.86))
                    .position(by: .value("Way", "Out")).foregroundStyle(Color.ink.opacity(isQuiet ? 0.4 : 1)).cornerRadius(4)
            }
            .chartXSelection(value: $touched)
            .chartXAxis {
                AxisMarks { value in
                    AxisValueLabel { if let name = value.as(String.self) { Text(months.count > 7 ? String(name.prefix(1)) : name).font(.small14).foregroundStyle(Color.quiet) } }
                }
            }
            .moneyAxis()
            .chartLegend(.hidden)
            .frame(height: 190)
            HStack(spacing: 18) {
                legend("In", Color.second)
                legend("Out", Color.ink)
            }
            .padding(.top, 10)
            .accessibilityHidden(true)
        }
        .onChange(of: touched) { _, name in if name != nil { model.feel.tick() } }
    }

    private func balance(_ month: Trends.Month) -> String {
        let left = month.earned - month.spent
        return left < .zero ? "\(model.text(-left)) more out" : "\(model.text(left)) more in"
    }

    private func legend(_ name: String, _ colour: Color) -> some View {
        HStack(spacing: 7) {
            RoundedRectangle(cornerRadius: 3).fill(colour).frame(width: 12, height: 12)
            Text(name).font(.small14)
        }
    }
}

extension View {
    fileprivate func moneyAxis() -> some View {
        chartYAxis {
            AxisMarks(values: .automatic(desiredCount: 3)) { value in
                AxisGridLine().foregroundStyle(Color.ink.opacity(0.1))
                AxisValueLabel { if let amount = value.as(Double.self) { Text(amount.formatted(.number.notation(.compactName))).font(.small14).foregroundStyle(Color.quiet) } }
            }
        }
    }
}

extension AppModel {
    /// Only for drawing. Money itself is never counted in fractions.
    func number(_ money: Money) -> Double { Double(money.minor) / Double(book.currency.minorPerMajor) }
}
