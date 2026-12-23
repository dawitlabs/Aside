import AsideCore
import SwiftUI

struct HomeView: View {
    private enum Sheet: String, Identifiable { case spend, salary, pace, split; var id: Self { self } }
    private enum Axis { case pages, money }

    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var textSize
    let zoom: Namespace.ID
    @State private var pour = Pour()
    @State private var axis: Axis?
    @State private var pull: CGFloat = 0
    @State private var isPlanning = false
    @State private var sheet: Sheet?

    private var plans: [Plan] { model.openPlans }
    private var index: Int { plans.firstIndex { $0.id == model.shownThing } ?? 0 }
    private var shown: Plan? { plans.indices.contains(index) ? plans[index] : nil }

    private var free: Money {
        guard let amount = pour.amount, let shown else { return model.free }
        return model.free - (amount - model.book.balances.setAside(for: shown.id))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            if plans.isEmpty { empty } else { pages }
            footer
        }
        .screenLook()
        .toolbar(.hidden, for: .navigationBar)
        #if DEBUG
        .task {
            guard let name = ScreenCheck.sheet else { return }
            try? await Task.sleep(for: .seconds(1))
            sheet = Sheet(rawValue: name)
            isPlanning = name == "plan"
        }
        #endif
        .fullScreenCover(isPresented: $isPlanning) { PlanView().sheetLook() }
        .sheet(item: $sheet) { sheet in
            Group {
                switch sheet {
                case .spend: SpendView()
                case .salary: SalarySheet()
                case .pace: PaceSheet()
                case .split: SplitSheet()
                }
            }
            .sheetLook()
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Free to spend").foregroundStyle(Color.quiet)
                Spacer()
                if model.readsBank, !model.needsBank { SyncButton { Image(systemName: "arrow.clockwise").font(.system(size: 19)).frame(width: 44, height: 44).contentShape(.rect) } }
                NavigationLink(value: Route.settings) {
                    Image(systemName: "gearshape").font(.system(size: 20)).frame(width: 44, height: 44).contentShape(.rect)
                }
                .accessibilityLabel("Settings")
                .padding(.trailing, -10)
            }
            BigMoney(money: free)
                .padding(.leading, -3)
                .accessibilityLabel("\(model.text(free)) free to spend")
            if model.needsBank {
                NavigationLink(value: Route.bank) { Text("Connect your bank to see your balance").font(.strong17).frame(minHeight: 44).contentShape(.rect) }.buttonStyle(PressStyle())
            }
            let line = line
            Button { sheet = line.opens } label: {
                Text(line.text).foregroundStyle(line.opens == .split ? Color.ink : Color.quiet).font(line.opens == .split ? .strong17 : .body17).contentTransition(.numericText()).frame(minHeight: 44).contentShape(.rect)
            }
            .buttonStyle(PressStyle())
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    Button { sheet = .spend } label: { Chip(text: "I spent", isOn: false) }
                    NavigationLink(value: Route.month) {
                        Chip(text: model.today.noon.formatted(.dateTime.month(.wide)), isOn: false)
                    }
                    NavigationLink(value: Route.graphs) { Chip(text: "Graphs", isOn: false) }
                    if model.readsBank { NavigationLink(value: Route.bank) { Chip(text: "Bank", isOn: false) } }
                    NavigationLink(value: Route.converter) { Chip(text: "Convert", isOn: false) }
                    NavigationLink(value: Route.loans) { Chip(text: "Loans", isOn: false) }
                }
                .buttonStyle(PressStyle())
            }
            .scrollIndicators(.hidden)
            .scrollClipDisabled()
            .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
            .padding(.top, 4)
        }
        .padding(.horizontal, 24)
        .padding(.top, 4)
    }

    private var line: (text: String, opens: Sheet) {
        guard model.book.salary != nil else { return ("Set your salary date", .salary) }
        if model.salaryToShare != nil { return ("Your salary is in. Share it out", .split) }
        guard let pace = model.book.pace(today: model.today) else { return ("Salary is paused", .salary) }
        let until = pace.days == 1 ? "salary tomorrow" : "salary in \(pace.days) days"
        if pace.isShort { return ("\(model.text(-pace.available)) short, \(until)", .pace) }
        if pace.leftToday < .zero { return ("\(model.text(-pace.leftToday)) over today, \(until)", .pace) }
        return ("\(model.text(pace.leftToday)) left today, \(until)", .pace)
    }

    private var pages: some View {
        GeometryReader { space in
            let width = space.size.width
            let art = max(space.size.height - (textSize.isAccessibilitySize ? 210 : 118), 80)
            HStack(spacing: 0) {
                ForEach(Array(plans.enumerated()), id: \.element.id) { place, plan in
                    ZStack { if abs(place - index) <= 1 { slide(plan, height: art) } }
                        .frame(width: width, height: space.size.height, alignment: .bottom)
                }
            }
            .offset(x: -width * CGFloat(index) + pull)
            .frame(width: width, alignment: .leading)
            .contentShape(.rect)
            .highPriorityGesture(drag(width: width, height: art))
        }
        .clipped()
        .animation(reduceMotion ? .easeOut(duration: 0.2) : .page, value: index)
    }

    private func slide(_ plan: Plan, height: CGFloat) -> some View {
        let held = heldNow(plan)
        let isReady = held >= plan.price
        return Button { model.path.append(.thing(plan.id)) } label: {
            VStack(spacing: 18) {
                ColourObject(
                    name: plan.name, picture: plan.photos.first.flatMap(model.shelf.picture),
                    level: held.part(of: plan.price), tilt: plan.id == shown?.id ? pour.tilt : 0
                )
                .scaleEffect(plan.id == shown?.id ? pour.size : 1)
                .padding(.horizontal, 28)
                .frame(maxWidth: .infinity)
                .frame(height: height)
                .zoomSource(plan.id, in: zoom)
                let caption = textSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout(alignment: .lastTextBaseline))
                caption {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(plan.name).font(.host(30, .medium, like: .title)).tracking(-0.6).lineLimit(2)
                        Text("\(model.text(held)) of \(model.text(plan.price))")
                            .foregroundStyle(Color.quiet)
                            .contentTransition(.numericText(value: Double(held.minor)))
                    }
                    if !textSize.isAccessibilitySize { Spacer() }
                    Text(isReady ? "Ready to buy" : plan.isInDoubt(on: model.today) ? "Still want it?" : plan.day?.countdown(from: model.today) ?? "No day yet")
                        .foregroundStyle(isReady ? Color.ink : Color.quiet)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 24)
                .padding(.bottom, 8)
            }
        }
        .buttonStyle(StillStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(plan.name)
        .accessibilityValue("\(model.text(held)) of \(model.text(plan.price)) set aside")
        .accessibilityHint("Opens it. Swipe up or down to move money.")
        .accessibilityAddTraits(.isButton)
        .accessibilityAdjustableAction { direction in step(plan, up: direction == .increment) }
    }

    private var empty: some View {
        VStack(alignment: .leading, spacing: 10) {
            Spacer()
            Button { isPlanning = true } label: { Circle().fill(Color.soft).frame(maxWidth: 230).frame(maxWidth: .infinity) }
                .buttonStyle(PressStyle())
                .accessibilityHidden(true)
            Spacer()
            Text("What do you want next?").font(.title28)
            Text("Add a photo and a price. It starts grey, and gets its colour as you set money aside.")
                .foregroundStyle(Color.quiet)
        }
        .padding(.horizontal, 24)
        .padding(.bottom, 12)
        .frame(maxHeight: .infinity)
    }

    private var footer: some View {
        HStack(spacing: 12) {
            ScrollViewReader { reader in
                ScrollView(.horizontal) {
                    HStack(spacing: 2) { ForEach(plans) { thumb($0) } }
                }
                .scrollIndicators(.hidden)
                .onChange(of: model.shownThing) { _, id in withAnimation(.page) { reader.scrollTo(id) } }
            }
            .frame(height: 50)
            RoundButton(symbol: "plus", label: "Plan something new") { isPlanning = true }
        }
        .padding(.leading, 18).padding(.trailing, 24)
        .padding(.top, 8).padding(.bottom, 10)
    }

    private func thumb(_ plan: Plan) -> some View {
        let isShown = plan.id == shown?.id
        return Button {
            model.shownThing = plan.id
            model.feel.tick()
        } label: {
            ColourObject(name: plan.name, picture: plan.photos.first.flatMap(model.shelf.picture), level: isShown ? 1 : 0)
                .padding(7)
                .frame(width: 48, height: 48)
                .animation(.easeOut(duration: 0.3), value: isShown)
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel(plan.name)
        .accessibilityAddTraits(isShown ? .isSelected : [])
    }

    private func drag(width: CGFloat, height: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 8, coordinateSpace: .global)
            .onChanged { value in
                if axis == nil { begin(value) }
                switch axis {
                case .pages:
                    let isAtEnd = (index == 0 && value.translation.width > 0) || (index == plans.count - 1 && value.translation.width < 0)
                    pull = value.translation.width * (isAtEnd ? 0.3 : 1)
                case .money:
                    pour.move(by: value.translation.height, speed: value.velocity.height, height: height, feel: model.feel, stays: reduceMotion)
                case nil: break
                }
            }
            .onEnded { value in
                switch axis {
                case .pages: turn(value, width: width)
                case .money:
                    if let amount = pour.amount, let shown {
                        let wasFull = model.book.balances.setAside(for: shown.id) == shown.price
                        model.hold(amount, for: shown)
                        if amount == shown.price, !wasFull, !reduceMotion { pour.jump() }
                    }
                    pour.end()
                case nil: break
                }
                axis = nil
            }
    }

    private func begin(_ value: DragGesture.Value) {
        let isSideways = abs(value.translation.width) > abs(value.translation.height)
        axis = isSideways ? .pages : .money
        guard !isSideways, let shown else { return }
        let held = model.book.balances.setAside(for: shown.id)
        pour.begin(held: held, price: shown.price, free: model.free, currency: model.book.currency)
    }

    private func turn(_ value: DragGesture.Value, width: CGFloat) {
        let landing = value.predictedEndTranslation.width
        let step = landing < -width * 0.4 ? 1 : landing > width * 0.4 ? -1 : 0
        let next = min(max(index + step, 0), plans.count - 1)
        if next != index { model.feel.tick() }
        withAnimation(reduceMotion ? .easeOut(duration: 0.2) : .page) {
            model.shownThing = plans[next].id
            pull = 0
        }
    }

    private func step(_ plan: Plan, up: Bool) {
        let held = model.book.balances.setAside(for: plan.id)
        let notch = Money(minor: model.book.currency.notch(for: plan.price).minor * 5)
        let most = held + min(max(plan.price - held, .zero), max(model.free, .zero))
        model.hold(up ? min(held + notch, most) : max(held - notch, .zero), for: plan)
    }

    private func heldNow(_ plan: Plan) -> Money {
        if plan.id == shown?.id, let amount = pour.amount { return amount }
        return model.book.balances.setAside(for: plan.id)
    }
}

/// The object must not shrink under a finger that is about to drag it.
private struct StillStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { configuration.label.contentShape(.rect) }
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
