import AsideCore
import SwiftUI

struct ThingView: View {
    private enum Sheet: Identifiable { case exact, putBack, buy, topUp; var id: Self { self } }

    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let id: Plan.ID
    @State private var pour = Pour()
    @State private var sheet: Sheet?
    @State private var isEditing = false
    @State private var asksToLetGo = false
    @State private var isLeaving = false

    private let artHeight: CGFloat = 300

    var body: some View {
        Group {
            if let plan = model.book.plan(id) { content(plan) } else { Color.clear }
        }
        .screenLook()
    }

    private func content(_ plan: Plan) -> some View {
        let held = pour.amount ?? model.book.balances.setAside(for: id)
        return ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                object(plan, held: held)
                Text(plan.reason).font(.sentence).tracking(-0.5).padding(.top, 20)
                if plan.isInDoubt(on: model.today) { doubt(plan) }
                facts(plan, held: held).padding(.top, 14)
                photos(plan)
                history
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 24)
        }
        .scrollIndicators(.hidden)
        .safeAreaInset(edge: .bottom) { if plan.isOpen { actions(plan, held: held) } }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                if plan.isOpen {
                    Menu("More", systemImage: "ellipsis") {
                        Button("Edit", systemImage: "pencil") { isEditing = true }
                        Button("Let it go", systemImage: "arrow.uturn.backward", role: .destructive) { asksToLetGo = true }
                    }
                }
            }
        }
        .fullScreenCover(isPresented: $isEditing) { PlanView(editing: plan).sheetLook() }
        .sheet(item: $sheet) { sheet in self.sheet(sheet, plan: plan, held: held) }
        .confirmationDialog("Let \(plan.name) go?", isPresented: $asksToLetGo, titleVisibility: .visible) {
            Button("Let it go", role: .destructive) { letGo(plan) }
        } message: {
            Text(held > .zero ? "\(model.text(held)) goes back to your balance." : "Nothing is set aside for it.")
        }
    }

    private func object(_ plan: Plan, held: Money) -> some View {
        let isBought = !plan.isOpen
        return ColourObject(
            name: plan.name, picture: plan.photos.first.flatMap(model.shelf.picture),
            level: isBought || isLeaving ? 1 : held.part(of: plan.price), tilt: pour.tilt
        )
        .frame(maxWidth: .infinity)
        .frame(height: artHeight)
        .scaleEffect(isLeaving && !reduceMotion ? 1.08 : pour.size)
        .contentShape(.rect)
        .highPriorityGesture(drag(plan), including: plan.isOpen ? .all : .subviews)
        .accessibilityHidden(true)
    }

    private func doubt(_ plan: Plan) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("That was your reason. Do you still want it?").foregroundStyle(Color.quiet)
            HStack(spacing: 8) {
                Button {
                    withAnimation(.snappy) { _ = model.change { book throws(BookProblem) in try book.keep(id, on: model.today) } }
                    model.feel.settle()
                } label: { Chip(text: "Yes, I do", isOn: true) }
                Button { asksToLetGo = true } label: { Chip(text: "Not anymore", isOn: false) }
            }
            .buttonStyle(PressStyle())
        }
        .padding(.top, 14)
        .transition(.opacity)
    }

    private func facts(_ plan: Plan, held: Money) -> some View {
        let outlook = model.book.outlook(for: plan, today: model.today)
        let topUp = model.book.schedules.first { $0.plan == id }
        return VStack(spacing: 0) {
            Button { sheet = .exact } label: {
                FactRow(title: plan.name) {
                    Text("\(model.text(held)) of \(model.text(plan.price))")
                        .contentTransition(.numericText(value: Double(held.minor)))
                }
            }
            .disabled(!plan.isOpen)
            .accessibilityHint("Type an exact amount")
            switch plan.status {
            case .bought(let day): FactRow("Bought", value: day.name(from: model.today))
            case .letGo(let day): FactRow("Let go", value: day.name(from: model.today))
            case .open:
                Button { isEditing = true } label: { FactRow("Buy it", value: plan.day?.name(from: model.today) ?? "No day yet") }
                Button { sheet = .topUp } label: {
                    if let topUp {
                        FactRow(topUp.rhythm, note: note(outlook, plan: plan), value: model.text(topUp.amount))
                    } else {
                        FactRow("Set some aside regularly", value: "Choose")
                    }
                }
            }
        }
        .buttonStyle(PressStyle())
    }

    private func note(_ outlook: Outlook, plan: Plan) -> String? {
        if outlook.remaining == .zero { return "Fully set aside" }
        if outlook.missingOnDay > .zero { return "\(model.text(outlook.missingOnDay)) short on the day" }
        return outlook.readyOn.map { "Ready \($0.name(from: model.today))" }
    }

    @ViewBuilder
    private func photos(_ plan: Plan) -> some View {
        if !plan.photos.isEmpty {
            ScrollView(.horizontal) {
                HStack(spacing: 10) {
                    ForEach(plan.photos) { photo in
                        if let image = model.shelf.original(photo) {
                            Image(uiImage: image).resizable().scaledToFill()
                                .frame(width: 132, height: 168).clipShape(.rect(cornerRadius: 22))
                                .accessibilityLabel("Photo of \(plan.name)")
                        }
                    }
                }
            }
            .scrollIndicators(.hidden)
            .scrollClipDisabled()
            .padding(.vertical, 16)
        }
    }

    @ViewBuilder
    private var history: some View {
        let moves = model.book.moves(of: id).reversed()
        if !moves.isEmpty {
            Text("What moved").font(.heading).padding(.top, 14)
            ForEach(Array(moves)) { MoveRow(move: $0, showsPlan: false) }
        }
    }

    private func actions(_ plan: Plan, held: Money) -> some View {
        HStack(spacing: 10) {
            Button("Put it back") { sheet = .putBack }.buttonStyle(MainButton(isSoft: true)).disabled(held == .zero)
            Button("Buy it") { sheet = .buy }.buttonStyle(MainButton())
        }
        .disabled(isLeaving)
        .padding(.horizontal, 24).padding(.top, 10).padding(.bottom, 8)
        .background(Color.ground)
    }

    @ViewBuilder
    private func sheet(_ sheet: Sheet, plan: Plan, held: Money) -> some View {
        let currency = model.book.currency
        switch sheet {
        case .exact:
            let most = held + min(max(plan.price - held, .zero), max(model.free, .zero))
            AmountSheet(title: "Set aside for \(plan.name)", note: "\(model.text(model.free)) is free.", action: "Set aside", start: held, most: most, currency: currency) {
                model.hold($0, for: plan)
            }
        case .putBack:
            AmountSheet(title: "Put back", note: "\(model.text(held)) is set aside for \(plan.name).", action: "Put it back", start: held, most: held, currency: currency) {
                model.hold(held - $0, for: plan)
            }
        case .buy:
            AmountSheet(title: "What did it cost?", note: buyNote(plan, held: held), action: "I bought it", start: plan.price, currency: currency, takesAnyCurrency: true) { buy(plan, for: $0) }
        case .topUp:
            ScheduleSheet(plan: plan).sheetLook()
        }
    }

    private func buyNote(_ plan: Plan, held: Money) -> String {
        guard held < plan.price else { return "\(model.text(held)) is ready. Anything left over goes back to your balance." }
        return "\(model.text(held)) is set aside. The rest comes from your balance."
    }

    private func drag(_ plan: Plan) -> some Gesture {
        DragGesture(minimumDistance: 8, coordinateSpace: .global)
            .onChanged { value in
                if pour.amount == nil {
                    pour.begin(held: model.book.balances.setAside(for: id), price: plan.price, free: model.free, currency: model.book.currency)
                }
                pour.move(by: value.translation.height, speed: value.velocity.height, height: artHeight, feel: model.feel, stays: reduceMotion)
            }
            .onEnded { _ in
                if let amount = pour.amount {
                    let wasFull = model.book.balances.setAside(for: id) == plan.price
                    model.hold(amount, for: plan)
                    if amount == plan.price, !wasFull, !reduceMotion { pour.jump() }
                }
                pour.end()
            }
    }

    private func buy(_ plan: Plan, for paid: Money) {
        var move: Move?
        let problem = model.change { book throws(BookProblem) in move = try book.buy(id, paying: model.entry(paid)) }
        guard problem == nil, let move else { return model.feel.refuse() }
        withAnimation(.spring(duration: 0.7, bounce: 0.35)) { isLeaving = true }
        model.feel.complete()
        Task {
            try? await Task.sleep(for: .seconds(1.1))
            leave()
            model.announce(move)
        }
    }

    private func letGo(_ plan: Plan) {
        var move: Move?
        model.change { book throws(BookProblem) in move = try book.letGo(id, day: model.today, at: .now) }
        model.feel.settle()
        leave()
        if let move { model.announce(move) }
    }

    private func leave() {
        model.path.removeAll()
        model.shownThing = model.openPlans.first?.id
    }
}
