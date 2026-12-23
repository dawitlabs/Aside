import AsideCore
import SwiftUI

/// Lets an amount be typed in any currency and shows what it is in the book's own.
struct CurrencyChoice: View {
    @Environment(AppModel.self) private var model
    @Binding var pad: AmountEntry
    @State private var isPicking = false

    private var isForeign: Bool { pad.currency != model.book.currency }

    var body: some View {
        HStack(spacing: 12) {
            Button { isPicking = true } label: {
                HStack(spacing: 6) {
                    Text(pad.currency.code)
                    Image(systemName: "chevron.down").font(.system(size: 12, weight: .semibold))
                }
                .font(.host(16, .medium))
                .padding(.horizontal, 15)
                .frame(minHeight: 44)
                .background(Color.soft, in: .capsule)
            }
            .buttonStyle(PressStyle())
            .accessibilityLabel("Currency, \(CurrencyPicker.name(pad.currency))")
            if isForeign {
                VStack(alignment: .leading, spacing: 1) {
                    Text(worth).contentTransition(.numericText()).fixedSize(horizontal: false, vertical: true)
                    RatesCredit()
                }
            }
        }
        .sheet(isPresented: $isPicking) {
            CurrencyPicker(selected: pad.currency, rates: model.exchange.rates) { currency in
                pad = pad.inCurrency(currency)
                model.remember(currency)
                Task { await model.exchange.refresh() }
            }
        }
        .task { if isForeign { await model.exchange.refresh() } }
    }

    private var worth: String {
        if let money = model.inBook(pad) { return "About \(model.text(money))" }
        if model.exchange.status == .loading { return "Getting today’s rate" }
        return model.exchange.rates == nil ? "Go online once to get the rates" : "No rate for this currency"
    }
}

/// The rates are free to use as long as this link is shown with them.
struct RatesCredit: View {
    var body: some View {
        if let provider = Exchange.provider {
            Link("Rates By Exchange Rate API", destination: provider).font(.small14).foregroundStyle(Color.quiet)
        }
    }
}

extension AmountEntry {
    /// The same digits in another currency, without cents it does not have.
    func inCurrency(_ other: AsideCore.Currency) -> AmountEntry {
        var next = AmountEntry(currency: other)
        for digit in whole.compactMap(\.wholeNumberValue) { _ = next.type(digit) }
        if let fraction, next.point() { for digit in fraction.compactMap(\.wholeNumberValue) { _ = next.type(digit) } }
        return next
    }
}
