import AsideCore
import Charts
import SwiftUI

struct GraphsView: View {
    private enum Span: Int, CaseIterable {
        case three = 3, six = 6, year = 12, all = 0
        var name: String {
            switch self {
            case .three: "3 months"
            case .six: "6 months"
            case .year: "1 year"
            case .all: "All"
            }
        }
    }

    @Environment(AppModel.self) private var model
    @State private var span = Span.six
    @State private var trends: Trends?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text("Graphs").font(.host(40, .medium, like: .largeTitle)).tracking(-1.2)
                if let trends {
                    spans.padding(.top, 14)
                    BalanceGraph(points: trends.balance).padding(.top, 28)
                    if trends.months.contains(where: { $0.earned > .zero || $0.spent > .zero }) {
                        // More than a year of bars is too thin to read.
                        FlowGraph(months: trends.months.suffix(12)).padding(.top, 38)
                    }
                    if trends.spending.total > .zero {
                        shares(trends.spending).padding(.top, 38)
                        WeekGraph(days: trends.weekdays).padding(.top, 38)
                    }
                    if !trends.places.isEmpty { places(trends.places).padding(.top, 38) }
                } else {
                    Text("Nothing to draw yet. Add something you spent, or sync your bank messages.").foregroundStyle(Color.quiet).padding(.top, 14)
                }
            }
            .padding(.horizontal, 24).padding(.bottom, 32)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollIndicators(.hidden)
        .screenLook()
        .onChange(of: model.book, initial: true) { draw() }
        .onChange(of: span) { draw() }
    }

    private func draw() { trends = model.book.trends(months: span == .all ? nil : span.rawValue, through: model.today) }

    private var spans: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(Span.allCases, id: \.self) { option in
                    Button {
                        span = option
                        model.feel.tick()
                    } label: { Chip(text: option.name, isOn: option == span) }
                        .accessibilityAddTraits(option == span ? .isSelected : [])
                }
            }
            .buttonStyle(PressStyle())
        }
        .scrollIndicators(.hidden)
        .scrollClipDisabled()
        .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
    }

    private func shares(_ spending: Spending) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Where it went").font(.heading).padding(.bottom, 4).accessibilityAddTraits(.isHeader)
            ForEach(spending.shares, id: \.group) { share in
                VStack(spacing: 0) {
                    FactRow(share.group.name, note: share.amount.part(of: spending.total).formatted(.percent.precision(.fractionLength(0))), value: model.text(share.amount))
                    GeometryReader { space in
                        Capsule().fill(Color.ink).frame(width: max(space.size.width * share.amount.part(of: spending.shares[0].amount), 4))
                    }
                    .frame(height: 6)
                    .accessibilityHidden(true)
                }
                .padding(.bottom, 8)
                .accessibilityElement(children: .combine)
            }
        }
    }

    private func places(_ places: [Trends.Place]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Who got the most").font(.heading).padding(.bottom, 4).accessibilityAddTraits(.isHeader)
            ForEach(places, id: \.name) { place in
                FactRow(place.name, note: place.count == 1 ? "Once" : "\(place.count) times", value: model.text(place.amount))
            }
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

private struct WeekGraph: View {
    @Environment(AppModel.self) private var model
    @State private var touched: String?
    /// Monday first.
    let days: [Money]

    private func name(_ place: Int, _ names: [String]) -> String { names[(place + 1) % 7] }

    private var order: [Int] {
        let start = (Calendar.current.firstWeekday + 5) % 7
        return (0..<7).map { ($0 + start) % 7 }
    }

    private var chosen: Int {
        touched.flatMap { day in order.first { name($0, Calendar.current.shortWeekdaySymbols) == day } } ?? days.indices.max { days[$0] < days[$1] } ?? 0
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            GraphHeading(
                title: "Your week", value: model.text(days[chosen]),
                note: "\(name(chosen, Calendar.current.weekdaySymbols)) on average\(touched == nil ? ", the most of any day" : "")"
            )
            Chart(order, id: \.self) { place in
                BarMark(x: .value("Day", name(place, Calendar.current.shortWeekdaySymbols)), y: .value("Spent", model.number(days[place])), width: .ratio(0.7))
                    .foregroundStyle(place == chosen ? Color.ink : Color.second).cornerRadius(4)
            }
            .chartXSelection(value: $touched)
            .chartXAxis { AxisMarks { AxisValueLabel().font(.small14).foregroundStyle(Color.quiet) } }
            .moneyAxis()
            .frame(height: 150)
        }
        .onChange(of: touched) { _, day in if day != nil { model.feel.tick() } }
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
    fileprivate func number(_ money: Money) -> Double { Double(money.minor) / Double(book.currency.minorPerMajor) }
}
