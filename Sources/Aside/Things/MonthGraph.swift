import AsideCore
import Charts
import SwiftUI

/// This month as one line, with the month before as a dotted one behind it.
struct MonthGraph: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let line: MonthLine
    @State private var touched: Int?
    @State private var isDrawn = false

    private var today: Int { line.now.count }
    private var day: Int { touched.map { min(max($0, 1), today) } ?? today }
    private var longest: Int { max(line.before.count, line.first.adding(months: 1).adding(days: -1).day) }
    private var top: Double { max(number(line.spent), number(line.before.last ?? .zero), 1) * 1.06 }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            NavigationLink(value: Route.month) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(touched == nil ? "\(model.text(line.spent)) spent in \(month(line.first))" : "\(model.text(line.now[day - 1])) by \(date(line.first))")
                        .font(.heading).contentTransition(.numericText())
                    Text(note).font(.host(15, like: .subheadline)).foregroundStyle(Color.quiet)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(.rect)
            }
            .buttonStyle(PressStyle())
            .accessibilityHint("Shows the whole month")
            .padding(.horizontal, 24)
            if line.spent > .zero || (line.before.last ?? .zero) > .zero { chart.padding(.top, 10) }
        }
        .onChange(of: touched.map { _ in day }) { _, day in if day != nil { model.feel.tick() } }
    }

    private var chart: some View {
        Chart {
            ForEach(Array(line.now.enumerated()), id: \.offset) { index, total in
                AreaMark(x: .value("Day", index + 1), y: .value("Spent", number(total)), series: .value("Month", "Area"))
                    .foregroundStyle(Color.ink.opacity(0.07))
            }
            ForEach(Array(line.before.enumerated()), id: \.offset) { index, total in
                LineMark(x: .value("Day", index + 1), y: .value("Spent", number(total)), series: .value("Month", month(line.first.adding(months: -1))))
                    .foregroundStyle(Color.second).lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, dash: [0.5, 6]))
            }
            ForEach(Array(line.now.enumerated()), id: \.offset) { index, total in
                LineMark(x: .value("Day", index + 1), y: .value("Spent", number(total)), series: .value("Month", month(line.first)))
                    .foregroundStyle(Color.ink).lineStyle(StrokeStyle(lineWidth: 3.5, lineCap: .round, lineJoin: .round))
            }
            if touched != nil { RuleMark(x: .value("Day", day)).foregroundStyle(Color.second.opacity(0.6)).lineStyle(StrokeStyle(lineWidth: 1)) }
            PointMark(x: .value("Day", day), y: .value("Spent", number(line.now[day - 1])))
                .symbol { Circle().fill(Color.ink).stroke(Color.ground, lineWidth: 3).frame(width: 15, height: 15) }
        }
        .chartXScale(domain: 1...longest, range: .plotDimension(endPadding: 10))
        .chartYScale(domain: 0...top)
        .chartXAxis(.hidden)
        .chartYAxis(.hidden)
        .chartXSelection(value: $touched)
        .frame(height: 178)
        .mask(alignment: .leading) { Rectangle().scaleEffect(x: isDrawn ? 1 : 0, anchor: .leading) }
        .onAppear { withAnimation(reduceMotion ? nil : .timingCurve(0.16, 1, 0.3, 1, duration: 1.3)) { isDrawn = true } }
    }

    private var note: String {
        let earlier = line.before(onDay: day), last = line.first.adding(months: -1)
        if touched != nil { return "\(model.text(earlier)) by \(date(last))" }
        guard (line.before.last ?? .zero) > .zero else { return line.spent > .zero ? "Tap to see where it went" : "Your line starts with the first thing you spend" }
        if earlier == line.spent { return "The same as by this day in \(month(last))" }
        let gap = line.spent > earlier ? line.spent - earlier : earlier - line.spent
        return "\(model.text(gap)) \(line.spent > earlier ? "more" : "less") than by this day in \(month(last))"
    }

    private func month(_ first: LocalDay) -> String { first.noon.formatted(.dateTime.month(.wide)) }

    private func date(_ first: LocalDay) -> String {
        let length = first.adding(months: 1).adding(days: -1).day
        return LocalDay(year: first.year, month: first.month, day: min(day, length)).noon.formatted(.dateTime.day().month(.wide))
    }

    private func number(_ money: Money) -> Double { model.number(money) }
}
