import AsideCore
import SwiftUI

struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var phase
    @State private var picksCurrency = false
    @State private var fixesBalance = false
    @State private var isRefused = false
    @State private var setsSalary = false
    @State private var opensBackup = false
    @State private var backup: URL?
    @State private var isPacking = false
    @State private var backupProblem: String?
    @State private var pickedCurrency: AsideCore.Currency?
    @State private var nextCurrency: AsideCore.Currency?
    @State private var problem: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text("More").font(.host(40, .medium, like: .largeTitle)).tracking(-1.2).padding(.bottom, 14)
                NavigationLink(value: Route.month) { FactRow(model.today.noon.formatted(.dateTime.month(.wide)), note: "Everything that moved, limits and repeats", value: "Open") }
                NavigationLink(value: Route.loans) { FactRow("Loans", note: "What you lent and borrowed", value: "Open") }
                NavigationLink(value: Route.converter) { FactRow("Currency converter", value: "Open") }
                NavigationLink(value: Route.bought) { FactRow("Things you bought", value: "\(BoughtView.bought(in: model.book).count)") }
                Text("Settings").font(.heading).padding(.top, 26).padding(.bottom, 4).accessibilityAddTraits(.isHeader)
                Button { setsSalary = true } label: { FactRow("Salary", note: salaryNote, value: model.book.salary.map { model.text($0.amount) } ?? "Set") }
                Toggle("Notifications", isOn: Binding(get: { model.state.notices.isOn }, set: { on in model.updateNotices { $0.isOn = on } }))
                    .tint(Color(uiColor: .systemGreen))
                    .frame(minHeight: 52)
                if model.state.notices.isOn {
                    DatePicker("Time of day", selection: time, displayedComponents: .hourAndMinute).frame(minHeight: 52)
                    if isRefused { refused }
                }
                Toggle("Lock with Face ID", isOn: Binding(get: { model.state.asksForFace ?? false }, set: { on in Task { if await !model.lockWithFace(on) { model.feel.refuse() } } }))
                    .tint(Color(uiColor: .systemGreen))
                    .frame(minHeight: 52)
                if !model.readsBank { Button { fixesBalance = true } label: { FactRow("Fix my balance", note: "If it doesn’t match what you really have", value: model.text(model.free)) } }
                Button { picksCurrency = true } label: { FactRow("Currency", value: CurrencyPicker.name(model.book.currency)) }
                if let problem { Text(problem).font(.host(15, .medium, like: .subheadline)).padding(.bottom, 8) }
                Button(action: pack) { FactRow("Save a backup", note: "One file with your money and photos. Anyone who has it can read it.", value: isPacking ? "One moment" : "Save") }.disabled(isPacking)
                Button { opensBackup = true } label: { FactRow("Open a backup", value: "Choose") }
                if let backupProblem { Text(backupProblem).font(.host(15, .medium, like: .subheadline)).padding(.bottom, 8) }
                Text("Your money and photos stay on this iPhone, and in its backup. Aside has no account and no ads. It goes online only to get exchange rates, and never sends your amounts.")
                    .foregroundStyle(Color.quiet).padding(.top, 24)
            }
            .buttonStyle(PressStyle())
            .padding(.horizontal, 24).padding(.bottom, 32)
        }
        .screenLook()
        .task(id: phase) { isRefused = await model.notificationsRefused() }
        .opensBackup(isPresented: $opensBackup)
        .fileMover(isPresented: Binding(get: { backup != nil }, set: { if !$0 { backup = nil } }), file: backup) { result in
            if case .failure = result { backupProblem = "The backup was not saved. Try another place." } else { model.feel.settle() }
        }
        .sheet(isPresented: $picksCurrency, onDismiss: askAboutCurrency) {
            CurrencyPicker(selected: model.book.currency) { currency in
                pickedCurrency = currency
            }
        }
        .sheet(isPresented: $setsSalary) { SalarySheet().sheetLook() }
        .confirmationDialog("Change to \(nextCurrency.map(CurrencyPicker.name) ?? "")?", isPresented: Binding(get: { nextCurrency != nil }, set: { if !$0 { nextCurrency = nil } }), titleVisibility: .visible, presenting: nextCurrency) { currency in
            Button("Change") {
                problem = model.change { book throws(BookProblem) in try book.use(currency) }?.message(model.format)
            }
        } message: { currency in
            Text("Your numbers stay the same and only the currency changes. \(model.text(model.free)) becomes \(model.text(model.free, in: currency)).")
        }
        .sheet(isPresented: $fixesBalance) {
            AmountSheet(title: "What do you really have free?", note: "Leave out money that is already set aside.", action: "Fix it", start: model.free, currency: model.book.currency) { amount in
                model.change { book throws(BookProblem) in _ = try book.correctFree(to: model.entry(amount, reason: "Balance fixed")) }
                model.feel.settle()
            }
        }
    }

    /// Waits for the picker to close, because iOS drops a question asked while a sheet is still leaving.
    private func askAboutCurrency() {
        if pickedCurrency != model.book.currency { nextCurrency = pickedCurrency }
        pickedCurrency = nil
    }

    private var salaryNote: String? {
        model.book.salary.map { $0.nextDay.map { "Next: \($0.name(from: model.today))" } ?? "Paused" }
    }

    private func pack() {
        isPacking = true
        backupProblem = nil
        Task {
            do { backup = try await model.makeBackup() } catch { backupProblem = "The backup could not be made. Check that your iPhone has free space." }
            isPacking = false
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
    var rates: Rates?
    let onPick: (AsideCore.Currency) -> Void
    @State private var search = ""

    private static let first = ["ETB", "USD", "EUR", "GBP"].compactMap(AsideCore.Currency.init(code:))

    static func name(_ currency: AsideCore.Currency) -> String {
        Locale.current.localizedString(forCurrencyCode: currency.code) ?? currency.code
    }

    private var found: [AsideCore.Currency] {
        let all = Locale.commonISOCurrencyCodes.compactMap(AsideCore.Currency.init(code:)).filter { rates?.has($0) ?? true }
        guard !search.isEmpty else {
            let rest = all.filter { !Self.first.contains($0) }.sorted { Self.name($0) < Self.name($1) }
            return Self.first.filter(all.contains) + rest
        }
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
