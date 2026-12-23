import AsideCore
import SwiftUI

struct SalarySheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var amount = Money.zero
    @State private var dayOfMonth = 30
    @State private var typesAmount = false

    private var next: LocalDay { model.today.adding(days: 1).next(dayOfMonth: dayOfMonth) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Your salary").font(.title28)
            Text("Aside adds it to your balance every month and tells you.").foregroundStyle(Color.quiet).padding(.top, 6)
            Button { typesAmount = true } label: { FactRow("How much", value: amount > .zero ? model.text(amount) : "Choose") }
                .buttonStyle(PressStyle())
                .padding(.top, 14)
            HStack {
                Text("Day of the month")
                Spacer()
                Picker("Day of the month", selection: $dayOfMonth) {
                    ForEach(1...30, id: \.self) { Text("\($0)").tag($0) }
                    Text("Last day").tag(31)
                }
                .pickerStyle(.wheel)
                .frame(width: 130, height: 120)
                .clipped()
            }
            Text("Next one: \(next.name(from: model.today)). If you were paid today, count that in your balance.")
                .font(.small14).foregroundStyle(Color.quiet)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 12)
            HStack(spacing: 10) {
                if let salary = model.book.salary { Button("Remove") { remove(salary) }.buttonStyle(MainButton(isSoft: true)) }
                Button("Save", action: save).buttonStyle(MainButton()).disabled(amount == .zero)
            }
        }
        .padding(.horizontal, 24).padding(.top, 30).padding(.bottom, 10)
        .presentationDetents([.height(460), .large])
        .onAppear {
            guard let salary = model.book.salary else { return }
            amount = salary.amount
            dayOfMonth = salary.start.day
        }
        .onChange(of: dayOfMonth) { model.feel.tick() }
        .sheet(isPresented: $typesAmount) {
            AmountSheet(title: "How much do you get?", note: "What arrives each month, after tax.", action: "Done", start: amount, currency: model.book.currency, takesAnyCurrency: true) { amount = $0 }
        }
    }

    private func save() {
        let problem = model.change { book throws(BookProblem) in
            try book.setSalary(amount, reason: "Salary", dayOfMonth: dayOfMonth, after: model.today)
        }
        guard problem == nil else { return model.feel.refuse() }
        model.feel.settle()
        dismiss()
    }

    private func remove(_ salary: Schedule) {
        model.change { book throws(BookProblem) in try book.removeSchedule(salary.id) }
        model.feel.settle()
        dismiss()
    }
}
