import AsideCore
import SwiftUI

struct StartView: View {
    @Environment(AppModel.self) private var model
    @State private var pad = AmountEntry(currency: .birr)
    @State private var picksCurrency = false
    @State private var opensBackup = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(model.readsBank ? "Your balance comes from your bank" : "How much money do you have right now?").font(.title28).padding(.top, 36)
            Text(model.readsBank ? "Your bank texts you when money moves. Aside reads the balance from those messages, so you never type it." : "Aside keeps track of it from here. Your money stays on this iPhone.")
                .foregroundStyle(Color.quiet).padding(.top, 10)
            Spacer(minLength: 12)
            if !model.readsBank { BigMoney(money: pad.money, size: 88) }
            HStack(spacing: 8) {
                Button { picksCurrency = true } label: { Chip(text: currencyName, isOn: false) }
                Button { opensBackup = true } label: { Chip(text: "Open a backup", isOn: false) }
            }
            .buttonStyle(PressStyle())
            .padding(.top, 14)
            if model.readsBank {
                Button("Connect my bank") {
                    model.start(with: .zero)
                    model.path = [.bank]
                }
                .buttonStyle(MainButton()).padding(.top, 24)
                Button("Later") { model.start(with: .zero) }.buttonStyle(MainButton(isSoft: true)).padding(.top, 10)
            } else {
                Spacer(minLength: 12)
                AmountPad(entry: $pad)
                Button("Start") { model.start(with: pad.money) }.buttonStyle(MainButton()).padding(.top, 10)
            }
        }
        .padding(.horizontal, 24).padding(.bottom, 12)
        .opensBackup(isPresented: $opensBackup)
        .sheet(isPresented: $picksCurrency) {
            CurrencyPicker(selected: model.book.currency) { currency in
                model.change { book throws(BookProblem) in try book.use(currency) }
                pad = AmountEntry(currency: currency)
            }
        }
    }

    private var currencyName: String { CurrencyPicker.name(model.book.currency) }
}
