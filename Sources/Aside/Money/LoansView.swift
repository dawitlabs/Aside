import AsideCore
import SwiftUI

struct LoansView: View {
    @Environment(AppModel.self) private var model
    @State private var isAdding = false
    @State private var paying: Loan?
    @State private var deleting: Loan?

    var body: some View {
        let lent = model.book.openLoans(.lent), borrowed = model.book.openLoans(.borrowed)
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text("Lent and borrowed").font(.host(40, .medium, like: .largeTitle)).tracking(-1.2)
                if lent.isEmpty, borrowed.isEmpty {
                    Text("Nobody owes anybody. Add money you lend or borrow, and Aside reminds you on the day.").foregroundStyle(Color.quiet).padding(.top, 14)
                }
                group("Coming back to you", lent)
                group("You have to pay back", borrowed)
            }
            .padding(.horizontal, 24).padding(.bottom, 24)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .safeAreaInset(edge: .bottom) {
            Button("Add") { isAdding = true }.buttonStyle(MainButton()).padding(.horizontal, 24).padding(.vertical, 8).background(Color.ground)
        }
        .screenLook()
        #if DEBUG
        .onAppear { isAdding = ScreenCheck.sheet == "add" }
        #endif
        .sheet(isPresented: $isAdding) { LoanForm().sheetLook() }
        .sheet(item: $paying) { loan in
            let left = model.book.left(of: loan)
            AmountSheet(title: loan.direction == .lent ? "\(loan.person) paid you" : "You paid \(loan.person)", note: "\(model.text(left)) is still open." + (loan.direction == .lent ? "" : " Your balance stays the same."), action: "Done", start: left, most: left, currency: model.book.currency) { amount in
                let problem = model.change { book throws(BookProblem) in _ = try book.payBack(model.entry(amount), for: loan.id) }
                if problem == nil { model.feel.settle() } else { model.feel.refuse() }
            }
        }
        .confirmationDialog("Delete this loan?", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }), titleVisibility: .visible, presenting: deleting) { loan in
            Button("Delete", role: .destructive) { model.change { book throws(BookProblem) in try book.removeLoan(loan.id) } }
        } message: { loan in Text(loan.direction == .lent ? "Your balance changes as if it never happened." : "Your balance stays the same.") }
    }

    @ViewBuilder
    private func group(_ title: String, _ loans: [Loan]) -> some View {
        if !loans.isEmpty {
            Text(title).foregroundStyle(Color.quiet).padding(.top, 26)
            BigMoney(money: loans.map(model.book.left).total(), size: 52)
            ForEach(loans) { loan in
                Menu {
                    Button("Paid back", systemImage: "checkmark") { paying = loan }
                    Button(loan.direction == .lent ? "It won’t come back" : "I don’t have to pay it back", systemImage: "xmark") {
                        model.change { book throws(BookProblem) in try book.forgive(loan.id) }
                    }
                    Button("Delete", systemImage: "trash", role: .destructive) { deleting = loan }
                } label: {
                    FactRow(loan.person, note: note(loan), value: model.text(model.book.left(of: loan)))
                }
            }
        }
    }

    private func note(_ loan: Loan) -> String? {
        let day = loan.day.map { $0 < model.today ? "was due \($0.name(from: model.today))" : "due \($0.name(from: model.today))" }
        let parts = [loan.reason.isEmpty ? nil : loan.reason, day].compactMap(\.self)
        let note = parts.joined(separator: ", ")
        return note.isEmpty ? nil : note.prefix(1).uppercased() + note.dropFirst()
    }
}

private struct LoanForm: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var direction = Loan.Direction.lent
    @State private var person = ""
    @State private var reason = ""
    @State private var amount = Money.zero
    @State private var hasDay = false
    @State private var day = Date.now
    @State private var typesAmount = false
    @State private var problem: String?
    @FocusState private var isNaming: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                ForEach([Loan.Direction.lent, .borrowed], id: \.self) { option in
                    Button {
                        direction = option
                        model.feel.tick()
                    } label: { Chip(text: option == .lent ? "I lent" : "I borrowed", isOn: option == direction) }
                        .accessibilityAddTraits(option == direction ? .isSelected : [])
                }
            }
            .buttonStyle(PressStyle())
            field(direction == .lent ? "To whom?" : "From whom?", text: $person).focused($isNaming).padding(.top, 14)
            field("What for? You can leave this empty", text: $reason)
            Button { typesAmount = true } label: { FactRow("How much", value: amount > .zero ? model.text(amount) : "Choose") }.buttonStyle(PressStyle())
            Toggle("Remind me on a day", isOn: $hasDay.animation(.snappy)).tint(Color(uiColor: .systemGreen)).frame(minHeight: 52)
            if hasDay { DatePicker("Paid back by", selection: $day, in: model.today.noon..., displayedComponents: .date).frame(minHeight: 52) }
            if let problem { Text(problem).font(.strong17).padding(.top, 8) }
            Spacer(minLength: 12)
            Button("Save", action: save).buttonStyle(MainButton())
        }
        .padding(.horizontal, 24).padding(.top, 30).padding(.bottom, 10)
        .presentationDetents([.height(500), .large])
        .onAppear { day = model.today.adding(days: 14).noon }
        .sheet(isPresented: $typesAmount) {
            AmountSheet(title: direction == .lent ? "How much did you lend?" : "How much did you borrow?", note: direction == .lent ? "It leaves your balance until it comes back." : "Your balance stays the same. Aside remembers what you owe.", action: "Done", start: amount, currency: model.book.currency, takesAnyCurrency: true) { amount = $0 }
        }
    }

    private func field(_ prompt: String, text: Binding<String>) -> some View {
        VStack(spacing: 0) {
            TextField(prompt, text: text).font(.host(19)).submitLabel(.done).frame(minHeight: 52)
            Rectangle().fill(Color.ink.opacity(0.18)).frame(height: 1)
        }
    }

    private func save() {
        let loan = Loan(
            direction: direction, person: person, reason: reason.trimmingCharacters(in: .whitespacesAndNewlines),
            day: hasDay ? LocalDay(day, in: .current) : nil, createdOn: model.today
        )
        let trouble = model.change { book throws(BookProblem) in _ = try book.add(loan, of: model.entry(amount)) }
        if let trouble {
            problem = trouble == .nameMissing ? "Type a name first." : trouble.message(model.format)
            if trouble == .nameMissing { isNaming = true }
            return model.feel.refuse()
        }
        model.feel.settle()
        dismiss()
        if hasDay { model.askForNotices() }
    }
}
