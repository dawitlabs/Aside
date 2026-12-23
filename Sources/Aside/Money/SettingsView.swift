import AsideCore
import SwiftUI

struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var phase
    @State private var picksCurrency = false
    @State private var fixesBalance = false
    @State private var isRefused = false
    @State private var problem: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text("Settings").font(.host(40, .medium, like: .largeTitle)).tracking(-1.2).padding(.bottom, 14)
                Toggle("Notifications", isOn: Binding(get: { model.state.notices.isOn }, set: { on in model.updateNotices { $0.isOn = on } }))
                    .tint(Color(uiColor: .systemGreen))
                    .frame(minHeight: 52)
                if model.state.notices.isOn {
                    DatePicker("Time of day", selection: time, displayedComponents: .hourAndMinute).frame(minHeight: 52)
                    if isRefused { refused }
                }
                Button { fixesBalance = true } label: { FactRow("Fix my balance", note: "If it doesn’t match what you really have", value: model.text(model.free)) }
                Button { picksCurrency = true } label: { FactRow("Currency", value: CurrencyPicker.name(model.book.currency)) }
                if let problem { Text(problem).font(.host(15, .medium, like: .subheadline)).padding(.bottom, 8) }
                NavigationLink(value: Route.bought) { FactRow("Things you bought", value: "\(BoughtView.bought(in: model.book).count)") }
                Text("Your money and photos stay on this iPhone. Aside has no account, no ads and no server. Your iPhone backup includes them.")
                    .foregroundStyle(Color.quiet).padding(.top, 24)
            }
            .buttonStyle(PressStyle())
            .padding(.horizontal, 24).padding(.bottom, 32)
        }
        .screenLook()
        .task(id: phase) { isRefused = await model.notificationsRefused() }
        .sheet(isPresented: $picksCurrency) {
            CurrencyPicker(selected: model.book.currency) { currency in
                problem = model.change { book throws(BookProblem) in try book.use(currency) }?.message(model.format)
            }
        }
        .sheet(isPresented: $fixesBalance) {
            AmountSheet(title: "What do you really have free?", note: "Leave out money that is already set aside.", action: "Fix it", start: model.free, currency: model.book.currency) { amount in
                model.change { book throws(BookProblem) in _ = try book.correctFree(to: model.entry(amount, reason: "Balance fixed")) }
                model.feel.settle()
            }
        }
    }

    private var refused: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Notifications are off for Aside in iPhone Settings, so it can’t tell you when money moves.").foregroundStyle(Color.quiet)
            Button("Open iPhone Settings") {
                if let url = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(url) }
            }
            .font(.strong17).frame(minHeight: 44)
        }
    }

    private var time: Binding<Date> {
        Binding {
            model.today.date(hour: model.state.notices.hour, minute: model.state.notices.minute, in: .current)
        } set: { date in
            let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
            model.updateNotices { ($0.hour, $0.minute) = (parts.hour ?? 9, parts.minute ?? 0) }
        }
    }
}

struct BoughtView: View {
    @Environment(AppModel.self) private var model

    static func bought(in book: Book) -> [Plan] {
        book.plans.filter { if case .bought = $0.status { true } else { false } }.reversed()
    }

    var body: some View {
        let plans = Self.bought(in: model.book)
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text("Things you bought").font(.host(40, .medium, like: .largeTitle)).tracking(-1.2).padding(.bottom, 20)
                if plans.isEmpty { Text("Nothing yet. When you buy something you planned, it comes here in full colour.").foregroundStyle(Color.quiet) }
                LazyVGrid(columns: [GridItem(spacing: 20), GridItem()], alignment: .leading, spacing: 28) {
                    ForEach(plans) { plan in
                        NavigationLink(value: Route.thing(plan.id)) {
                            VStack(alignment: .leading, spacing: 8) {
                                ColourObject(name: plan.name, picture: plan.photos.first.flatMap(model.shelf.picture), level: 1)
                                    .frame(maxWidth: .infinity).frame(height: 150)
                                Text(plan.name).font(.host(17, .medium))
                                Text(paid(plan)).foregroundStyle(Color.quiet)
                            }
                        }
                        .buttonStyle(PressStyle())
                    }
                }
            }
            .padding(.horizontal, 24).padding(.bottom, 32)
        }
        .screenLook()
    }

    private func paid(_ plan: Plan) -> String {
        let purchase = model.book.moves(of: plan.id).first { if case .purchase = $0.kind { true } else { false } }
        return model.text(purchase?.amount ?? plan.price)
    }
}

struct CurrencyPicker: View {
    @Environment(\.dismiss) private var dismiss
    let selected: AsideCore.Currency
    let onPick: (AsideCore.Currency) -> Void
    @State private var search = ""

    static func name(_ currency: AsideCore.Currency) -> String {
        Locale.current.localizedString(forCurrencyCode: currency.code) ?? currency.code
    }

    private var found: [AsideCore.Currency] {
        let all = Locale.commonISOCurrencyCodes.compactMap(AsideCore.Currency.init(code:))
        guard !search.isEmpty else { return all.sorted { Self.name($0) < Self.name($1) } }
        return all.filter { Self.name($0).localizedStandardContains(search) || $0.code.localizedStandardContains(search) }
    }

    var body: some View {
        NavigationStack {
            List(found, id: \.self) { currency in
                Button {
                    onPick(currency)
                    dismiss()
                } label: {
                    HStack {
                        Text(Self.name(currency)).frame(maxWidth: .infinity, alignment: .leading)
                        Text(currency.code).foregroundStyle(Color.quiet)
                        if currency == selected { Image(systemName: "checkmark").accessibilityLabel("Chosen") }
                    }
                    .frame(minHeight: 44)
                }
                .listRowBackground(Color.clear)
            }
            .listStyle(.plain)
            .overlay { if found.isEmpty { Text("No currency called “\(search)”.").foregroundStyle(Color.quiet) } }
            .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .always))
            .navigationTitle("Currency")
            .navigationBarTitleDisplayMode(.inline)
        }
        .sheetLook()
    }
}
