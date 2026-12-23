import AsideCore
import SwiftUI

/// The accounts as a stack. The one that was tapped comes to the front.
struct BankCards: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .body) private var unit = 1.0
    let accounts: [BankAccount]
    @Binding var front: BankAccount.ID?

    private var peek: Double { (accounts.count > 4 ? 52 : 64) * min(unit, 1.5) }
    private var tall: Double { 196 * min(unit, 1.5) }

    var body: some View {
        let behind = accounts.filter { $0.id != front }
        ZStack(alignment: .top) {
            ForEach(Array(accounts.enumerated()), id: \.element.id) { place, account in
                let isFront = account.id == front, level = isFront ? behind.count : behind.firstIndex(of: account) ?? 0
                card(account, tone: .bank(place), isFront: isFront)
                    .scaleEffect(max(1 - Double(behind.count - level) * 0.03, 0.86), anchor: .top)
                    .offset(y: Double(level) * peek)
                    .zIndex(Double(level))
            }
        }
        .frame(height: tall + Double(behind.count) * peek, alignment: .top)
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }

    private func card(_ account: BankAccount, tone: Tone, isFront: Bool) -> some View {
        Button {
            guard !isFront else { return }
            withAnimation(reduceMotion ? .easeOut(duration: 0.2) : .spring(duration: 0.55, bounce: 0.24)) { front = account.id }
            model.feel.settle()
        } label: {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Text(account.bank).font(.strong17)
                    Spacer()
                    Text(model.text(account.balance)).opacity(isFront ? 0 : 1)
                }
                Spacer(minLength: 0)
                Text(model.text(account.balance)).font(.host(38, .medium, like: .largeTitle)).tracking(-1.2).minimumScaleFactor(0.5)
                    .contentTransition(.numericText(value: Double(account.balance.minor))).opacity(isFront ? 1 : 0)
                HStack {
                    Text(account.day.name(from: model.today))
                    Spacer()
                    Text(account.digits ?? "")
                }
                .font(.host(15, like: .subheadline))
                .opacity(isFront ? 0.8 : 0)
            }
            .lineLimit(1)
            .padding(.horizontal, 22).padding(.vertical, 20)
            .frame(height: tall)
            .background(tone.ground, in: .rect(cornerRadius: 32))
            .shadow(color: .black.opacity(0.16), radius: 12, y: -5)
        }
        .buttonStyle(PressStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(account.id)
        .accessibilityValue("\(model.text(account.balance)), \(account.day.name(from: model.today))")
        .accessibilityAddTraits(isFront ? [.isButton, .isSelected] : .isButton)
        .overlay(alignment: .topTrailing) {
            if isFront {
                Menu {
                    Button("Stop counting this account", systemImage: "trash", role: .destructive) { model.forgetAccount(account.id) }
                } label: {
                    Image(systemName: "ellipsis").font(.system(size: 18, weight: .semibold)).frame(width: 52, height: 52).contentShape(.rect)
                }
                .accessibilityLabel("More for \(account.id)")
                .padding(6)
                .transition(.opacity)
            }
        }
    }
}
