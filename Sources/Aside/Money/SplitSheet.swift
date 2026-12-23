import AsideCore
import SwiftUI

/// On payday, suggests how much each planned thing could get.
struct SplitSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var parts: [SplitPart] = []
    @State private var editing: SplitPart?

    private var total: Money { parts.map(\.amount).total() }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Your salary is in").font(.title28)
            Text("Give some to the things you want. Tap an amount to change it.").foregroundStyle(Color.quiet).padding(.top, 6)
            ScrollView {
                VStack(spacing: 4) { ForEach(parts) { part in row(part) } }.padding(.vertical, 14)
            }
            .scrollBounceBehavior(.basedOnSize)
            FactRow("Still free after this", value: model.text(model.free - total))
            HStack(spacing: 10) {
                Button("Not this time") { finish([]) }.buttonStyle(MainButton(isSoft: true))
                Button("Set aside") { finish(parts) }.buttonStyle(MainButton()).disabled(total == .zero)
            }
        }
        .padding(.horizontal, 24).padding(.top, 30).padding(.bottom, 10)
        .presentationDetents([.medium, .large])
        .onAppear(perform: fill)
        .sheet(item: $editing) { part in
            if let plan = model.book.plan(part.plan) {
                AmountSheet(title: "For \(plan.name)", note: "\(model.text(remaining(plan))) to go.", action: "Done", start: part.amount, most: most(part, plan), currency: model.book.currency) { amount in
                    guard let index = parts.firstIndex(where: { $0.id == part.id }) else { return }
                    withAnimation(.slosh) { parts[index].amount = amount }
                }
            }
        }
    }

    @ViewBuilder
    private func row(_ part: SplitPart) -> some View {
        if let plan = model.book.plan(part.plan) {
            Button { editing = part } label: {
                HStack(spacing: 14) {
                    ColourObject(name: plan.name, picture: plan.photos.first.flatMap(model.shelf.picture), level: (model.book.balances.setAside(for: plan.id) + part.amount).part(of: plan.price))
                        .frame(width: 58, height: 58)
                    Text(plan.name).frame(maxWidth: .infinity, alignment: .leading)
                    Text(part.amount > .zero ? model.text(part.amount) : "Nothing").foregroundStyle(part.amount > .zero ? Color.ink : Color.quiet)
                }
                .frame(minHeight: 70)
                .contentShape(.rect)
            }
            .buttonStyle(PressStyle())
        }
    }

    private func remaining(_ plan: Plan) -> Money { plan.price - model.book.balances.setAside(for: plan.id) }

    private func most(_ part: SplitPart, _ plan: Plan) -> Money { min(remaining(plan), max(model.free - (total - part.amount), .zero)) }

    private func fill() {
        let suggested = model.book.suggestedSplit(today: model.today)
        let others = model.openPlans.filter { plan in remaining(plan) > .zero && !suggested.contains { $0.plan == plan.id } }
        withAnimation(.slosh.delay(0.25)) { parts = suggested + others.map { SplitPart(plan: $0.id, amount: .zero) } }
    }

    private func finish(_ parts: [SplitPart]) {
        guard model.shareSalary(parts) else { return model.feel.refuse() }
        if parts.isEmpty { model.feel.press() } else { model.feel.complete() }
        dismiss()
    }
}
