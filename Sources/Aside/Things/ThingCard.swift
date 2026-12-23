import AsideCore
import SwiftUI

/// A thing someone saves for. Its own colour rises in the card as money is set aside.
struct ThingCard: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .body) private var width = 176
    @State private var isFilled = false
    let plan: Plan
    let held: Money
    let place: Int

    private var status: String {
        if held >= plan.price { return "Ready to buy" }
        return plan.isInDoubt(on: model.today) ? "Still want it?" : "of \(model.text(plan.price))"
    }

    var body: some View {
        let picture = plan.photos.first.flatMap(model.shelf.picture)
        let level = isFilled ? held.part(of: plan.price) : 0
        VStack(alignment: .leading, spacing: 0) {
            Text(plan.day?.countdown(from: model.today) ?? " ").font(.small14).lineLimit(1)
            ColourObject(name: plan.name, picture: picture, level: level).frame(maxWidth: .infinity).frame(height: 112).padding(.vertical, 8)
            Text(plan.name).font(.strong17).lineLimit(1)
            Text(model.text(held)).font(.host(15, like: .subheadline)).lineLimit(1)
            Text(status).font(.host(15, like: .subheadline)).lineLimit(1).opacity(0.75)
        }
        .padding(18)
        .frame(width: min(width, 260))
        .background {
            ZStack {
                Color.soft
                SlantFill(level: level, tilt: 0).fill(Color.tint(plan.photos.first.map(model.shelf.hue) ?? Hue(name: plan.name)))
            }
        }
        .clipShape(.rect(cornerRadius: 32))
        .onAppear { withAnimation(reduceMotion ? nil : .spring(duration: 1.1, bounce: 0.18).delay(0.12 + Double(min(place, 3)) * 0.09)) { isFilled = true } }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(plan.name)
        .accessibilityValue("\(model.text(held)) of \(model.text(plan.price)) set aside\(plan.day.map { ", \($0.name(from: model.today))" } ?? "")")
    }
}
