import AsideCore
import SwiftUI

/// Regular top-ups for one plan.
struct ScheduleSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let plan: Plan
    @State private var cadence = Cadence.weekly
    @State private var amount = Money.zero
    @State private var start = Date.now
    @State private var typesAmount = false
    @State private var hasTyped = false

    private var current: Schedule? { model.book.schedules.first { $0.plan == plan.id } }
    private var startDay: LocalDay { LocalDay(start, in: .current) }
    private var suggested: Money? { model.book.suggestedTopUp(for: plan, every: cadence, from: startDay) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Set some aside regularly").font(.title28)
            Text("If your balance is too low on the day, nothing moves and Aside tells you.")
                .foregroundStyle(Color.quiet).padding(.top, 6)
            HStack(spacing: 8) {
                ForEach(Cadence.allCases, id: \.self) { option in
                    Button {
                        cadence = option
                        model.feel.tick()
                    } label: { Chip(text: option.name, isOn: option == cadence) }
                        .accessibilityAddTraits(option == cadence ? .isSelected : [])
                }
            }
            .buttonStyle(PressStyle())
            .padding(.vertical, 18)
            Button { typesAmount = true } label: { FactRow("Each time", value: amount > .zero ? model.text(amount) : "Choose") }
                .buttonStyle(PressStyle())
            DatePicker("From", selection: $start, in: model.today.noon..., displayedComponents: .date).frame(minHeight: 52)
            Spacer(minLength: 12)
            HStack(spacing: 10) {
                if let current { Button("Stop") { stop(current) }.buttonStyle(MainButton(isSoft: true)) }
                Button("Save", action: save).buttonStyle(MainButton()).disabled(amount == .zero)
            }
        }
        .padding(.horizontal, 24).padding(.top, 30).padding(.bottom, 10)
        .presentationDetents([.height(430), .large])
        .onAppear(perform: fill)
        .onChange(of: cadence) { suggest() }
        .onChange(of: startDay) { suggest() }
        .sheet(isPresented: $typesAmount) {
            AmountSheet(title: "Each time", note: suggested.map { "\(model.text($0)) gets you there in time." } ?? "Choose any amount.", action: "Done", start: amount, currency: model.book.currency) {
                amount = $0
                hasTyped = true
            }
        }
    }

    private func fill() {
        guard let current else {
            start = model.today.adding(days: 7).noon
            return suggest()
        }
        hasTyped = true
        cadence = current.cadence
        amount = current.amount
        start = max(current.nextDay ?? model.today, model.today).noon
    }

    private func suggest() {
        if !hasTyped { amount = suggested ?? amount }
    }

    private func save() {
        let next = Schedule(kind: .topUp(plan: plan.id), amount: amount, reason: "", cadence: cadence, start: startDay)
        model.change { book throws(BookProblem) in
            if let current { try book.removeSchedule(current.id) }
            try book.add(next)
        }
        model.feel.settle()
        dismiss()
        model.wake()
    }

    private func stop(_ schedule: Schedule) {
        model.change { book throws(BookProblem) in try book.removeSchedule(schedule.id) }
        model.feel.settle()
        dismiss()
    }
}

extension Cadence {
    var name: String {
        switch self {
        case .weekly: "Weekly"
        case .everyTwoWeeks: "Two weeks"
        case .monthly: "Monthly"
        }
    }
}
