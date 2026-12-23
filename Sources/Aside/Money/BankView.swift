import AsideCore
import SwiftUI

/// What the bank messages say, next to what Aside counts.
struct BankView: View {
    @Environment(AppModel.self) private var model
    @State private var guide: BankGuide.Kind?
    @State private var editing: Move?
    @State private var answer: String?

    var body: some View {
        let banks = model.state.banks, moves = model.state.bankMoves.prefix(20)
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if banks.accounts.isEmpty {
                    Text("Bank messages").font(.host(40, .medium, like: .largeTitle)).tracking(-1.2)
                    Text("Your bank texts you when money moves. Your iPhone can pass those messages to Aside. Aside logs them by itself, and your balance is what your bank says it is.").foregroundStyle(Color.quiet).padding(.top, 14)
                } else {
                    Text("In your banks").foregroundStyle(Color.quiet)
                    BigMoney(money: banks.total, size: 64)
                    Text("Your balance follows your banks. What you type yourself counts until the next message.").foregroundStyle(Color.quiet).padding(.top, 4).padding(.bottom, 20)
                    ForEach(banks.accounts) { account in
                        Menu {
                            Button("Stop counting this account", systemImage: "trash", role: .destructive) { model.forgetAccount(account.id) }
                        } label: {
                            FactRow(account.id, note: account.day.name(from: model.today), value: model.text(account.balance))
                        }
                    }
                }
                if #available(iOS 26, *) {
                    Button { guide = .old } label: { FactRow("Bring in old messages", note: importNote, value: "Open") }.padding(.top, 14)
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
        .onAppear { guide = ScreenCheck.sheet.flatMap(BankGuide.Kind.init) }
        #endif
        .sheet(item: $guide) { BankGuide(kind: $0).sheetLook() }
        .sheet(item: $editing) { SpendView(editing: $0).sheetLook() }
    }

    private var importNote: String {
        if model.isReadingBank { return "Reading them now" }
        if model.couldNotSync { return "The shortcut didn’t run. Open this to get it again." }
        guard let last = model.lastSync else { return "See what you spent before Aside" }
        guard last.messages > 0 else { return "The shortcut found no messages with ETB or ብር" }
        return "Messages read: \(last.messages). New entries: \(last.entries)."
    }

    private func actions(isNew: Bool) -> some View {
        VStack(spacing: 10) {
            if !isNew { SyncButton { Text("Sync now") }.buttonStyle(MainButton()) }
            Button(isNew ? "Set it up" : "How to set it up") { guide = .new }.buttonStyle(MainButton(isSoft: !isNew))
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

/// Finding messages from a shortcut needs iOS 26.
struct SyncButton<Label: View>: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openURL) private var openURL
    @ViewBuilder let label: Label

    var body: some View {
        if #available(iOS 26, *) {
            Button { if let link = AppModel.syncLink { openURL(link) } } label: { label }
                .disabled(model.isReadingBank)
                .accessibilityLabel("Sync with your bank messages")
        }
    }
}

struct BankGuide: View {
    enum Kind: String, Identifiable { case new, old; var id: Self { self } }

    @Environment(\.openURL) private var openURL
    let kind: Kind

    private var link: URL? {
        switch kind {
        case .new: URL(string: "https://www.icloud.com/shortcuts/ece605d213dc4122be97495788b02229")
        case .old: URL(string: "https://www.icloud.com/shortcuts/31fffbfcea9d4a4580defd89923167bb")
        }
    }

    private var steps: [(title: String, text: String)] {
        let start = [
            ("Get the shortcut", "Tap the button below, then add the shortcut in Apple’s Shortcuts app."),
            ("Check the folder", "Open the shortcut in Shortcuts. Its last step should save to Bank messages. If it doesn’t, tap the folder there and choose On My iPhone, then Aside, then Bank messages."),
        ]
        if kind == .old {
            return start + [("Sync", "Come back here, tap Sync now and allow what it asks for. Many messages can take a while.")]
        }
        // Since iOS 27 a shared shortcut brings its automation along. Before that, each person has to make it.
        if #available(iOS 27, *) {
            return start + [("Check that it is on", "Open Aside Bank Message in Shortcuts. Automation should be on for both messages, and Confirm Before Run should be off.")]
        }
        return start + [("Make it run by itself", "In Shortcuts, tap Automation, then the plus, then Message. Under Message Contains type ETB. Choose Run Immediately, then Next, then Aside Bank Message.")]
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text(kind == .new ? "Set it up once" : "Your old messages").font(.host(40, .medium, like: .largeTitle)).tracking(-1.2)
                Text(kind == .new ? "Apps can’t read messages on iPhone, so Apple’s Shortcuts app passes them on." : "Aside adds what your bank texted you before you started. Your balance becomes what the newest message says.")
                    .foregroundStyle(Color.quiet).padding(.top, 10).padding(.bottom, 12)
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
                if kind == .new, #unavailable(iOS 27) { Text("If your bank writes in Amharic, make a second automation with ብር instead of ETB.").foregroundStyle(Color.quiet).padding(.top, 12) }
                Text("The messages stay on this iPhone, and Aside deletes its copy after reading.").foregroundStyle(Color.quiet).padding(.top, 12)
                if kind == .new { Text("Aside can’t tell a fake bank message from a real one. Check with your bank before you trust a payment.").padding(.top, 12) }
            }
            .padding(.horizontal, 24).padding(.top, 34).padding(.bottom, 20)
        }
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 10) {
                Button("Get the shortcut") { if let link { openURL(link) } }.buttonStyle(MainButton())
                if kind == .old { SyncButton { Text("Sync now") }.buttonStyle(MainButton(isSoft: true)) }
            }
            .padding(.horizontal, 24).padding(.vertical, 8).background(Color.ground)
        }
        .presentationDetents([.large])
    }
}
