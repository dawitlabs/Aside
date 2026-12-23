import AsideCore
import SwiftUI

struct MonthView: View {
    @Environment(AppModel.self) private var model
    @State private var monthsBack = 0
    @State private var editing: Move?

    private var first: LocalDay { LocalDay(year: model.today.year, month: model.today.month, day: 1).adding(months: -monthsBack) }
    private var last: LocalDay { first.adding(months: 1).adding(days: -1) }

    var body: some View {
        let spending = model.book.spending(from: first, through: last)
        let moves = model.book.moves.filter { $0.day >= first && $0.day <= last }
            .sorted { ($0.day, $0.loggedAt) > ($1.day, $1.loggedAt) }
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                BigMoney(money: spending.total, size: 64)
                Text(comparison(spending.total)).foregroundStyle(Color.quiet).padding(.top, 4)
                bars(spending).padding(.vertical, 26)
                if !spending.shares.isEmpty {
                    heading("Where it went")
                    ForEach(spending.shares, id: \.group) { FactRow($0.group.name, value: model.text($0.amount)) }
                }
                if monthsBack == 0 { repeats }
                heading("Everything that moved")
                if moves.isEmpty { Text("Nothing moved this month.").foregroundStyle(Color.quiet).frame(minHeight: 52) }
                ForEach(moves) { move in row(move) }
            }
            .padding(.horizontal, 24).padding(.bottom, 32)
        }
        .scrollIndicators(.hidden)
        .screenLook()
        .toolbar {
            ToolbarItem(placement: .principal) { Text(title).font(.strong17) }
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button("Earlier month", systemImage: "chevron.left") { turn(1) }
                Button("Later month", systemImage: "chevron.right") { turn(-1) }.disabled(monthsBack == 0)
            }
        }
        .sheet(item: $editing) { SpendView(editing: $0).sheetLook() }
    }

    private var title: String {
        first.year == model.today.year
            ? first.noon.formatted(.dateTime.month(.wide)) : first.noon.formatted(.dateTime.month(.abbreviated).year())
    }

    private func turn(_ step: Int) {
        withAnimation(.snappy) { monthsBack = max(monthsBack + step, 0) }
        model.feel.tick()
    }

    private func heading(_ text: String) -> some View {
        Text(text).font(.heading).padding(.top, 26).padding(.bottom, 4).accessibilityAddTraits(.isHeader)
    }

    /// Compares the same number of days, so an unfinished month is not flattered.
    private func comparison(_ total: Money) -> String {
        guard monthsBack == 0 else { return "spent" }
        let earlier = model.book.spending(from: first.adding(months: -1), through: model.today.adding(months: -1)).total
        let month = first.adding(months: -1).noon.formatted(.dateTime.month(.wide))
        guard earlier > .zero else { return "spent so far" }
        if total == earlier { return "spent so far. The same as by this day in \(month)." }
        return "spent so far. \(model.text(total > earlier ? total - earlier : earlier - total)) \(total > earlier ? "more" : "less") than by this day in \(month)."
    }

    private func bars(_ spending: Spending) -> some View {
        let days = (0..<last.day).map { first.adding(days: $0) }
        let most = max(spending.byDay.values.max() ?? .zero, Money(minor: 1))
        return HStack(alignment: .bottom, spacing: 3) {
            ForEach(days, id: \.self) { day in
                let part = (spending.byDay[day] ?? .zero).part(of: most)
                RoundedRectangle(cornerRadius: 3)
                    .fill(Color.ink.opacity(part > 0.6 ? 1 : part > 0 ? 0.45 : 0.14))
                    .frame(height: max(120 * part, 3))
                    .frame(maxWidth: .infinity)
                    .accessibilityLabel(day.name(from: model.today))
                    .accessibilityValue(model.text(spending.byDay[day] ?? .zero))
                    .accessibilityHidden(part == 0)
            }
        }
        .frame(height: 120, alignment: .bottom)
    }

    @ViewBuilder
    private var repeats: some View {
        if !model.book.schedules.isEmpty {
            heading("On repeat")
            ForEach(model.book.schedules) { schedule in
                Menu {
                    if schedule.isPaused {
                        Button("Carry on") { model.change { book throws(BookProblem) in try book.resume(schedule.id, from: model.today) }; model.wake() }
                    } else {
                        Button("Pause") { model.change { book throws(BookProblem) in try book.pause(schedule.id) } }
                    }
                    Button("Stop", role: .destructive) { model.change { book throws(BookProblem) in try book.removeSchedule(schedule.id) } }
                } label: {
                    FactRow(name(schedule), note: note(schedule), value: amount(schedule))
                }
            }
        }
    }

    private func name(_ schedule: Schedule) -> String { schedule.plan.flatMap(model.book.plan)?.name ?? schedule.reason }

    private func note(_ schedule: Schedule) -> String {
        guard let next = schedule.nextDay else { return "Paused" }
        return "\(schedule.rhythm), next \(next.name(from: model.today))"
    }

    private func amount(_ schedule: Schedule) -> String {
        switch schedule.kind {
        case .income: "+\(model.text(schedule.amount))"
        case .expense: model.text(-schedule.amount)
        case .topUp: "\(model.text(schedule.amount)) aside"
        }
    }

    @ViewBuilder
    private func row(_ move: Move) -> some View {
        switch move.kind {
        case .income, .expense:
            Button { editing = move } label: { MoveRow(move: move, showsPlan: true) }.buttonStyle(PressStyle()).accessibilityHint("Edit")
        case .setAside, .putBack, .purchase, .correction: MoveRow(move: move, showsPlan: true)
        }
    }
}

struct MoveRow: View {
    @Environment(AppModel.self) private var model
    let move: Move
    let showsPlan: Bool

    var body: some View { FactRow(title, note: note, value: amount) }

    private var plan: String { showsPlan ? move.plan.flatMap(model.book.plan).map { " \($0.name)" } ?? "" : "" }

    private var title: String {
        switch move.kind {
        case .income, .expense: move.reason
        case .setAside: showsPlan ? "Set aside for\(plan)" : "Set aside"
        case .putBack: showsPlan ? "Back from\(plan)" : "Put back"
        case .purchase: "Bought\(plan)"
        case .correction: move.reason
        }
    }

    private var note: String {
        var parts = [move.day.name(from: model.today)]
        if case .expense(let category) = move.kind { parts.insert(category.name, at: 0) }
        if let original = move.original { parts.append(model.text(original.amount, in: original.currency)) }
        return parts.joined(separator: ", ")
    }

    private var amount: String {
        switch move.kind {
        case .income, .putBack: "+\(model.text(move.amount))"
        case .correction: move.amount > .zero ? "+\(model.text(move.amount))" : model.text(move.amount)
        case .expense, .setAside, .purchase: model.text(-move.amount)
        }
    }
}
