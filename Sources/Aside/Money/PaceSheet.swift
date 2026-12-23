import AsideCore
import SwiftUI

/// Shows how the amount for each day was worked out.
struct PaceSheet: View {
    @Environment(AppModel.self) private var model
    @State private var setsSalary = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let pace = model.book.pace(today: model.today) { content(pace) }
            Spacer(minLength: 12)
            Button("Change my salary") { setsSalary = true }.buttonStyle(MainButton(isSoft: true))
        }
        .padding(.horizontal, 24).padding(.top, 30).padding(.bottom, 10)
        .presentationDetents([.height(560), .large])
        .sheet(isPresented: $setsSalary) { SalarySheet().sheetLook() }
    }

    @ViewBuilder
    private func content(_ pace: Pace) -> some View {
        let day = pace.payday.name(from: model.today)
        Text(pace.isShort ? "Short before your salary" : pace.leftToday < .zero ? "Over for today" : "Left for today").foregroundStyle(Color.quiet)
        BigMoney(money: pace.isShort ? -pace.available : pace.leftToday < .zero ? -pace.leftToday : pace.leftToday, size: 64)
        VStack(spacing: 0) {
            FactRow("Free to spend", value: model.text(pace.free))
            if pace.bills > .zero { FactRow("Bills before \(day)", value: model.text(-pace.bills)) }
            if pace.savings > .zero { FactRow("Going to your plans", value: model.text(-pace.savings)) }
            if pace.owed > .zero { FactRow("To pay back", value: model.text(-pace.owed)) }
            FactRow("Days until \(day)", value: "\(pace.days)")
            FactRow("For each day", value: model.text(pace.perDay))
            if pace.spentToday > .zero { FactRow("Spent today", value: model.text(pace.spentToday)) }
        }
        .padding(.top, 10)
    }
}
