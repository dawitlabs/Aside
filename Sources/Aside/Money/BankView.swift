import AsideCore
import SwiftUI

/// What the bank messages say, next to what Aside counts.
struct BankView: View {
    @Environment(AppModel.self) private var model
    @State private var showsGuide = false
    @State private var asksToMatch = false
    @State private var editing: Move?
    @State private var answer: String?

    var body: some View {
        let banks = model.state.banks, moves = model.state.bankMoves.prefix(20)
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if banks.accounts.isEmpty {
                    Text("Bank messages").font(.host(40, .medium, like: .largeTitle)).tracking(-1.2)
                    Text("Your bank texts you when money moves. Your iPhone can pass those messages to Aside, and Aside logs them by itself.").foregroundStyle(Color.quiet).padding(.top, 14)
                } else {
                    Text("In your banks").foregroundStyle(Color.quiet)
                    BigMoney(money: banks.total, size: 64)
                    difference(banks.total)
                    ForEach(banks.accounts) { account in
                        Menu {
                            Button("Stop counting this account", systemImage: "trash", role: .destructive) { model.forgetAccount(account.id) }
                        } label: {
                            FactRow(account.id, note: account.day.name(from: model.today), value: model.text(account.balance))
                        }
                    }
                }
                if !moves.isEmpty {
                    Text("From your messages").font(.heading).padding(.top, 26).padding(.bottom, 4).accessibilityAddTraits(.isHeader)
                    ForEach(moves) { move in Button { editing = move } label: { MoveRow(move: move, showsPlan: true) }.accessibilityHint("Edit") }
                }
                if let answer { Text(answer).font(.host(15, .medium, like: .subheadline)).padding(.top, 20) }
            }
            .buttonStyle(PressStyle())
            .padding(.horizontal, 24).padding(.bottom, 24)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .safeAreaInset(edge: .bottom) { actions(isNew: banks.accounts.isEmpty) }
        .screenLook()
        #if DEBUG
        .onAppear { showsGuide = ScreenCheck.sheet == "guide" }
        #endif
        .sheet(isPresented: $showsGuide) { BankGuide().sheetLook() }
        .sheet(item: $editing) { SpendView(editing: $0).sheetLook() }
        .confirmationDialog("Make Aside match your banks?", isPresented: $asksToMatch, titleVisibility: .visible) {
            Button("Match") {
                let problem = model.matchBanks()
                answer = problem?.message(model.format)
                if problem == nil { model.feel.settle() } else { model.feel.refuse() }
            }
        } message: { Text("Aside will count \(model.text(banks.total)) in total. Money set aside stays set aside. Cash in your hand is not in your banks, so it is left out.") }
    }

    @ViewBuilder
    private func difference(_ total: Money) -> some View {
        let counted = model.book.balances.total
        let gap = counted > total ? counted - total : total - counted
        VStack(alignment: .leading, spacing: 14) {
            Text(gap == .zero ? "The same as Aside counts." : "Aside counts \(model.text(counted)). That is \(model.text(gap)) \(counted > total ? "more" : "less").").foregroundStyle(Color.quiet)
            if gap != .zero { Button { asksToMatch = true } label: { Chip(text: "Match my banks", isOn: false) } }
        }
        .padding(.top, 4).padding(.bottom, 20)
    }

    private func actions(isNew: Bool) -> some View {
        VStack(spacing: 10) {
            Button(isNew ? "Set it up" : "How to set it up") { showsGuide = true }.buttonStyle(MainButton(isSoft: !isNew))
            PasteButton(payloadType: String.self) { @Sendable texts in Task { @MainActor in paste(texts) } }
                .labelStyle(.titleAndIcon)
                .buttonBorderShape(.capsule)
                .tint(Color.ink)
                .accessibilityHint("Logs a bank message you copied")
        }
        .padding(.horizontal, 24).padding(.vertical, 8)
        .frame(maxWidth: .infinity)
        .background(Color.ground)
    }

    private func paste(_ texts: [String]) {
        let before = model.state.banks
        let made = model.take(texts.flatMap { IncomingMessage.all(in: $0, today: model.today) })
        if !made.isEmpty {
            answer = nil
            model.feel.settle()
        } else if before == model.state.banks {
            answer = "Aside has already read this message."
            model.feel.refuse()
        } else {
            answer = "Nothing new to log. Either no money moved in this message, or Aside already counts it."
        }
    }
}

struct BankGuide: View {
    @Environment(\.openURL) private var openURL
    private let steps: [(title: String, text: String)] = [
        ("Make an automation", "In Shortcuts, tap Automation, then the plus, then Message."),
        ("Choose the messages", "Under Message Contains, type ETB. That covers every bank. Choose Run Immediately, then Next."),
        ("Add the Text action", "Start with a new blank automation and add Text. Type ###, add Current Date, start a new line, then add Shortcut Input."),
        ("Save it for Aside", "Add Append to Text File. For the folder choose On My iPhone, Aside, Bank messages. For the file path type messages.txt."),
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text("Set it up once").font(.host(40, .medium, like: .largeTitle)).tracking(-1.2)
                Text("Apps can’t read messages on iPhone, so Apple’s Shortcuts app passes them on. It takes about two minutes.").foregroundStyle(Color.quiet).padding(.top, 10).padding(.bottom, 12)
                ForEach(Array(steps.enumerated()), id: \.offset) { place, step in
                    HStack(alignment: .firstTextBaseline, spacing: 16) {
                        Text("\(place + 1)").font(.title28).frame(width: 24, alignment: .leading)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(step.title).font(.strong17)
                            Text(step.text).foregroundStyle(Color.quiet)
                        }
                    }
                    .padding(.vertical, 12)
                    .accessibilityElement(children: .combine)
                }
                Text("If your bank writes in Amharic, make a second one with ብር instead of ETB.").foregroundStyle(Color.quiet).padding(.top, 12)
                Text("The messages stay on this iPhone, and Aside deletes them after reading.").foregroundStyle(Color.quiet).padding(.top, 12)
                Text("Aside can’t tell a fake bank message from a real one. Check with your bank before you trust a payment.").padding(.top, 12)
            }
            .padding(.horizontal, 24).padding(.top, 34).padding(.bottom, 20)
        }
        .safeAreaInset(edge: .bottom) {
            Button("Open Shortcuts") { if let url = URL(string: "shortcuts://") { openURL(url) } }
                .buttonStyle(MainButton()).padding(.horizontal, 24).padding(.vertical, 8).background(Color.ground)
        }
        .presentationDetents([.large])
    }
}
