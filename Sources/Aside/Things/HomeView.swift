import AsideCore
import SwiftUI

struct HomeView: View {
    private enum Sheet: String, Identifiable { case salary, pace, split; var id: Self { self } }

    @Environment(AppModel.self) private var model
    let zoom: Namespace.ID
    let planSomething: () -> Void
    @State private var sheet: Sheet?
    @State private var editing: Move?
    @State private var month: MonthLine?
    @State private var latest: [Move] = []

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                header.padding(.horizontal, 24)
                if let month { MonthGraph(line: month).padding(.top, 22) }
                things.padding(.top, 30)
                if !latest.isEmpty { entries.padding(.horizontal, 24).padding(.top, 30) }
            }
            .padding(.bottom, 24)
        }
        .scrollIndicators(.hidden)
        .screenLook()
        .onChange(of: model.book, initial: true) { refresh() }
        .onChange(of: model.today) { refresh() }
        #if DEBUG
        .task {
            guard let name = ScreenCheck.sheet else { return }
            try? await Task.sleep(for: .seconds(1))
            sheet = Sheet(rawValue: name)
        }
        #endif
        .sheet(item: $editing) { SpendView(editing: $0).sheetLook() }
        .sheet(item: $sheet) { sheet in
            Group {
                switch sheet {
                case .salary: SalarySheet()
                case .pace: PaceSheet()
                case .split: SplitSheet()
                }
            }
            .sheetLook()
        }
    }

    /// Thousands of entries are only gone through again when one of them changes.
    private func refresh() {
        month = model.book.monthLine(today: model.today)
        latest = model.book.latest(12, through: model.today)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Free to spend").foregroundStyle(Color.quiet)
                Spacer()
                if model.readsBank, !model.needsBank {
                    SyncButton {
                        Group {
                            if model.isReadingBank { ProgressView() } else { Image(systemName: "arrow.clockwise").font(.system(size: 19)) }
                        }
                        .frame(width: 44, height: 44).contentShape(.rect)
                    }
                    .padding(.trailing, -10)
                }
            }
            .frame(minHeight: 44)
            BigMoney(money: model.free, size: 72)
                .padding(.leading, -3).padding(.top, -6)
                .accessibilityLabel("\(model.text(model.free)) free to spend")
            if model.needsBank {
                Button { model.tab = .bank } label: { Text("Connect your bank to see your balance").font(.strong17).frame(minHeight: 44).contentShape(.rect) }.buttonStyle(PressStyle())
            }
            let line = line
            Button { sheet = line.opens } label: {
                (Text(line.strong).fontWeight(.semibold).foregroundStyle(Color.ink) + Text(line.rest).foregroundStyle(Color.quiet))
                    .contentTransition(.numericText()).multilineTextAlignment(.leading).frame(minHeight: 44).contentShape(.rect)
            }
            .buttonStyle(PressStyle())
        }
    }

    private var line: (strong: String, rest: String, opens: Sheet) {
        guard model.book.salary != nil else { return ("", "Set your salary date", .salary) }
        if model.salaryToShare != nil { return ("Your salary is in. Share it out", "", .split) }
        guard let pace = model.book.pace(today: model.today) else { return ("", "Salary is paused", .salary) }
        let until = pace.days == 1 ? ", salary tomorrow" : ", salary in \(pace.days) days"
        if pace.isShort { return ("\(model.text(-pace.available)) short", until, .pace) }
        if pace.leftToday < .zero { return ("\(model.text(-pace.leftToday)) over today", until, .pace) }
        return ("\(model.text(pace.leftToday)) left today", until, .pace)
    }

    private var things: some View {
        let balances = model.book.balances
        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text("Set aside").font(.heading).accessibilityAddTraits(.isHeader)
                Spacer()
                if balances.setAside > .zero { Text(model.text(balances.setAside)).foregroundStyle(Color.quiet) }
            }
            .padding(.horizontal, 24)
            if model.openPlans.isEmpty {
                Button(action: planSomething) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("What do you want next?").font(.title28)
                        Text("Add a photo and a price. It starts grey, and gets its colour as you set money aside.").foregroundStyle(Color.quiet)
                    }
                    .multilineTextAlignment(.leading)
                    .padding(22)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.soft, in: .rect(cornerRadius: 32))
                }
                .buttonStyle(PressStyle())
                .padding(.horizontal, 24)
            } else {
                ScrollView(.horizontal) {
                    HStack(spacing: 12) {
                        ForEach(Array(model.openPlans.enumerated()), id: \.element.id) { place, plan in
                            NavigationLink(value: Route.thing(plan.id)) { ThingCard(plan: plan, held: balances.setAside(for: plan.id), place: place) }
                                .buttonStyle(PressStyle())
                                .zoomSource(plan.id, in: zoom)
                        }
                    }
                    .scrollTargetLayout()
                }
                .contentMargins(.horizontal, 24, for: .scrollContent)
                .scrollTargetBehavior(.viewAligned)
                .scrollIndicators(.hidden)
            }
        }
    }

    private var entries: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Latest").font(.heading).accessibilityAddTraits(.isHeader)
            ForEach(Array(latest.enumerated()), id: \.element.id) { place, move in
                if place == 0 || latest[place - 1].day != move.day {
                    Text(move.day.name(from: model.today)).font(.host(15, like: .subheadline)).foregroundStyle(Color.quiet).padding(.top, 14).padding(.bottom, 2)
                }
                switch move.kind {
                case .income, .expense: Button { editing = move } label: { MoveRow(move: move, showsPlan: true, hasSymbol: true) }.buttonStyle(PressStyle()).accessibilityHint("Edit")
                default: MoveRow(move: move, showsPlan: true, hasSymbol: true)
                }
            }
            NavigationLink(value: Route.month) { Text("See everything").font(.strong17).frame(minHeight: 52).contentShape(.rect) }.buttonStyle(PressStyle())
        }
    }
}

extension Money {
    func part(of whole: Money) -> Double { whole > .zero ? min(max(Double(minor) / Double(whole.minor), 0), 1) : 0 }
}

extension Plan {
    /// Time to ask whether it is still wanted. Not right before it is bought.
    func isInDoubt(on today: LocalDay) -> Bool {
        isOpen && askAgainOn <= today && (day.map { today.days(until: $0) > 1 } ?? true)
    }
}
