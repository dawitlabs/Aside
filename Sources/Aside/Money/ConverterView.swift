import AsideCore
import SwiftUI

struct ConverterView: View {
    private enum Side: Identifiable { case from, to; var id: Self { self } }

    @Environment(AppModel.self) private var model
    @State private var pad = AmountEntry(currency: .dollar)
    @State private var to = AsideCore.Currency.birr
    @State private var picking: Side?

    private var result: Money? { model.exchange.rates?.convert(pad.money, from: pad.currency, to: to) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            side(pad.money, pad.currency, .from)
            HStack {
                Rectangle().fill(Color.ink.opacity(0.18)).frame(height: 1.5)
                Button(action: swap) {
                    Image(systemName: "arrow.up.arrow.down").font(.system(size: 18, weight: .semibold))
                        .frame(width: 48, height: 48).background(Color.soft, in: .circle)
                }
                .buttonStyle(PressStyle())
                .accessibilityLabel("Swap the currencies")
            }
            .padding(.vertical, 8)
            side(result, to, .to)
            Spacer(minLength: 8)
            footnote
            Spacer(minLength: 8)
            AmountPad(entry: $pad)
        }
        .padding(.horizontal, 24).padding(.bottom, 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .screenLook()
        .toolbar { ToolbarItem(placement: .principal) { Text("Convert").font(.strong17) } }
        .onAppear {
            to = model.book.currency
            let other = model.state.otherCurrency ?? .dollar
            pad = pad.inCurrency(other == to ? (to == .dollar ? .birr : .dollar) : other)
            if pad.isEmpty { _ = pad.type(1) }
        }
        .task { await model.exchange.refresh() }
        .sheet(item: $picking) { side in
            CurrencyPicker(selected: side == .from ? pad.currency : to, rates: model.exchange.rates) { choose($0, for: side) }
        }
    }

    private func side(_ money: Money?, _ currency: AsideCore.Currency, _ side: Side) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Button { picking = side } label: {
                HStack(spacing: 6) {
                    Text(CurrencyPicker.name(currency))
                    Image(systemName: "chevron.down").font(.system(size: 12, weight: .semibold))
                }
                .foregroundStyle(Color.quiet)
                .frame(minHeight: 44)
                .contentShape(.rect)
            }
            .buttonStyle(PressStyle())
            .accessibilityHint("Choose another currency")
            if let money {
                BigMoney(money: money, size: 64, currency: currency)
            } else {
                Text(model.exchange.status == .loading ? "One moment" : "No rate").font(.host(64, like: .largeTitle)).tracking(-3).lineLimit(1).minimumScaleFactor(0.4).foregroundStyle(Color.quiet)
            }
        }
    }

    @ViewBuilder
    private var footnote: some View {
        VStack(alignment: .leading, spacing: 2) {
            if let rates = model.exchange.rates {
                if let rate = rates.rate(from: pad.currency, to: to) {
                    Text("1 \(pad.currency.code) = \(rate.formatted(.number.precision(.significantDigits(1...5)))) \(to.code)")
                }
                Text("Rates from \(LocalDay(rates.updatedAt, in: .current).name(from: model.today).lowercasedIfWord). Your bank may use a different one.")
                    .font(.small14).foregroundStyle(Color.quiet)
                RatesCredit()
            } else if model.exchange.status == .failed {
                Text("The rates could not be loaded. Check your internet connection.")
                Button("Try again") { Task { await model.exchange.refresh() } }.font(.strong17).frame(minHeight: 44)
            }
        }
    }

    private func swap() {
        let old = pad.currency
        withAnimation(.snappy) {
            pad = pad.inCurrency(to)
            to = old
        }
        model.feel.press()
    }

    private func choose(_ currency: AsideCore.Currency, for side: Side) {
        let isSame = currency == (side == .from ? to : pad.currency)
        guard !isSame else { return swap() }
        if side == .from { pad = pad.inCurrency(currency) } else { to = currency }
        model.remember(currency)
    }
}

private extension String {
    /// "Today" and "Yesterday" sit in the middle of a sentence here, dates stay as they are.
    var lowercasedIfWord: String { contains(where: \.isNumber) ? self : lowercased() }
}
