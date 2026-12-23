import AsideCore
import SwiftUI

/// The rest of the app at a glance. Every tile shows how things are now.
struct MoreTiles: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let setSalary: () -> Void
    @State private var month: MonthLine?
    @State private var isTurned = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let month { monthTile(month) }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: type.isAccessibilitySize ? 1 : 2), spacing: 10) {
                salary
                converter
                loans
                bought
            }
            if model.exchange.rates != nil { RatesCredit() }
        }
        .buttonStyle(PressStyle())
        .onChange(of: model.book, initial: true) { month = model.book.monthLine(today: model.today) }
        .onChange(of: model.today) { month = model.book.monthLine(today: model.today) }
        .task { await model.exchange.refresh() }
    }

    private func monthTile(_ line: MonthLine) -> some View {
        let most = max(line.spent, line.before.last ?? .zero), days = max(line.before.count, line.first.adding(months: 1).adding(days: -1).day)
        let heights = line.now.map { $0.part(of: most) }
        return NavigationLink(value: Route.month) {
            VStack(alignment: .leading, spacing: 2) {
                Text(line.first.noon.formatted(.dateTime.month(.wide))).font(.host(15, like: .subheadline)).foregroundStyle(Color.quiet)
                Text(model.text(line.spent)).font(.title28).contentTransition(.numericText())
            }
            .modifier(Tile(fill: .soft, alignment: .topLeading) {
                ZStack {
                    Rise(heights: heights, days: days, isFilled: true).fill(Color.ink.opacity(0.07))
                    Rise(heights: heights, days: days, isFilled: false).stroke(Color.ink, style: StrokeStyle(lineWidth: 3.5, lineCap: .round, lineJoin: .round))
                }
                .frame(height: 88).padding(.leading, -2)
            })
        }
        .accessibilityHint("Shows the whole month")
    }

    private var salary: some View {
        let next = model.book.salary?.nextDay
        return Button(action: setSalary) {
            VStack(alignment: .leading, spacing: 0) {
                Text("Salary").font(.host(15, like: .subheadline))
                Spacer(minLength: 8)
                Text(next?.countdown(from: model.today) ?? (model.book.salary == nil ? "Set it" : "Paused")).font(.host(36, .medium, like: .largeTitle)).tracking(-1.2).lineLimit(1).minimumScaleFactor(0.5)
                Text(next.map { $0.noon.formatted(.dateTime.day().month(.wide)) } ?? "When you get paid").font(.host(15, like: .subheadline))
            }
            .modifier(Tile(fill: Tone.aqua.ground))
        }
    }

    private var other: AsideCore.Currency {
        let other = model.state.otherCurrency ?? .dollar
        return other == model.book.currency ? (other == .dollar ? .birr : .dollar) : other
    }

    private var converter: some View {
        let from = isTurned ? model.book.currency : other, to = isTurned ? other : model.book.currency
        // One birr is less than a cent, so the small side starts at a round number that says something.
        let rate = model.exchange.rates?.rate(from: from, to: to) ?? 1
        let start = Money(minor: (rate < 0.01 ? 1000 : rate < 0.1 ? 100 : 1) * from.minorPerMajor)
        return NavigationLink(value: Route.converter) {
            VStack(alignment: .leading, spacing: 0) {
                Text("Converter").font(.host(15, like: .subheadline))
                Spacer(minLength: 8)
                if let result = model.exchange.rates?.convert(start, from: from, to: to) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(model.text(start, in: from)).font(.title28)
                        Text(model.text(result, in: to))
                    }
                    .id(isTurned)
                    .transition(reduceMotion ? .opacity : .push(from: .bottom))
                } else {
                    Text(model.exchange.status == .loading ? "One moment" : "Any currency").font(.strong17)
                }
            }
            .lineLimit(1).minimumScaleFactor(0.6)
            .modifier(Tile(fill: Tone.blue.ground))
        }
        .overlay(alignment: .topTrailing) {
            if model.exchange.rates != nil {
                Button {
                    withAnimation(.snappy(duration: 0.35)) { isTurned.toggle() }
                    model.feel.press()
                } label: { Image(systemName: "arrow.up.arrow.down").font(.system(size: 16, weight: .semibold)).frame(width: 48, height: 48).contentShape(.rect) }
                    .accessibilityLabel("Turn the converter around")
                    .padding(5)
            }
        }
    }

    private var loans: some View {
        let lent = model.book.openLoans(.lent), borrowed = model.book.openLoans(.borrowed)
        let shown = lent.isEmpty ? borrowed : lent, tones = [Tone.orange, .magenta, .violet]
        return NavigationLink(value: Route.loans) {
            VStack(alignment: .leading, spacing: 0) {
                Text("Loans").font(.host(15, like: .subheadline)).foregroundStyle(Color.quiet)
                Spacer(minLength: 8)
                HStack(spacing: -8) {
                    ForEach(Array((lent + borrowed).prefix(3).enumerated()), id: \.element.id) { place, loan in
                        Text(loan.person.prefix(1).uppercased()).font(.host(15, .semibold)).dynamicTypeSize(...DynamicTypeSize.xLarge)
                            .frame(width: 38, height: 38).background(tones[place].ground, in: .circle)
                            .overlay { Circle().stroke(Color.soft, lineWidth: 3) }
                    }
                }
                .accessibilityHidden(true)
                Spacer(minLength: 8)
                Text(shown.isEmpty ? "All settled" : model.text(shown.map(model.book.left).total())).font(.strong17)
                Text(shown.isEmpty ? "Nobody owes anybody" : lent.isEmpty ? "to pay back" : "to get back").font(.host(15, like: .subheadline)).foregroundStyle(Color.quiet)
            }
            .modifier(Tile(fill: .soft))
        }
    }

    private var bought: some View {
        let plans = BoughtView.bought(in: model.book)
        return NavigationLink(value: Route.bought) {
            VStack(alignment: .leading, spacing: 2) {
                Text("You bought").font(.host(15, like: .subheadline)).foregroundStyle(Color.quiet)
                Text(plans.isEmpty ? "Nothing yet" : "\(plans.count)").font(plans.isEmpty ? .strong17 : .title28)
            }
            .modifier(Tile(fill: .soft, alignment: .topLeading) {
                HStack(spacing: -14) {
                    ForEach(Array(plans.prefix(2).enumerated()), id: \.element.id) { place, plan in
                        ColourObject(name: plan.name, picture: plan.photos.first.flatMap(model.shelf.picture), level: 1)
                            .frame(width: 82, height: 82).rotationEffect(.degrees(plans.count == 1 ? 0 : place == 0 ? -9 : 8))
                    }
                }
                .frame(maxWidth: .infinity, alignment: .trailing).padding(12)
            })
        }
    }
}

private struct Tile<Art: View>: ViewModifier {
    let fill: Color
    let alignment: Alignment
    let art: Art

    init(fill: Color, alignment: Alignment = .leading, @ViewBuilder art: () -> Art) {
        self.fill = fill
        self.alignment = alignment
        self.art = art()
    }

    func body(content: Content) -> some View {
        content
            .padding(18)
            .frame(maxWidth: .infinity, minHeight: 168, maxHeight: .infinity, alignment: alignment)
            .background(alignment: .bottom) { art }
            .background(fill)
            .clipShape(.rect(cornerRadius: 32))
            .contentShape(.rect(cornerRadius: 32))
    }
}

extension Tile where Art == EmptyView {
    init(fill: Color) { self.init(fill: fill) { EmptyView() } }
}

/// The running total of a month, from the first day to today.
nonisolated private struct Rise: Shape {
    let heights: [Double]
    let days: Int
    let isFilled: Bool

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let step = rect.width / Double(max(days - 1, 1)), room = rect.height - 8
        let points = heights.enumerated().map { CGPoint(x: rect.minX + Double($0.offset) * step, y: rect.maxY - 3 - $0.element * room) }
        guard let last = points.last else { return path }
        path.addLines(points)
        if isFilled {
            path.addLine(to: CGPoint(x: last.x, y: rect.maxY))
            path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
            path.closeSubpath()
        }
        return path
    }
}
