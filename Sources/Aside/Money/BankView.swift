import AsideCore
import SwiftUI

/// What the bank messages say, next to what Aside counts.
struct BankView: View {
    private struct Line: Identifiable {
        let move: Move
        let startsDay: Bool
        var id: Move.ID { move.id }
    }

    @Environment(AppModel.self) private var model
    @State private var guide: BankGuide.Kind?
    @State private var editing: Move?
    @State private var showsSkipped = false
    @State private var showsAll = false
    @State private var answer: String?
    @State private var front: BankAccount.ID?
    @State private var lines: [Line] = []

    var body: some View {
        let banks = model.state.banks
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                if banks.accounts.isEmpty {
                    Text("Bank messages").font(.host(40, .medium, like: .largeTitle)).tracking(-1.2)
                    Text("Your bank texts you when money moves. Your iPhone can pass those messages to Aside. Aside logs them by itself, and your balance is what your bank says it is.").foregroundStyle(Color.quiet).padding(.top, 14)
                    Button("Set it up") { guide = .new }.buttonStyle(MainButton()).padding(.top, 18)
                } else {
                    header(banks.total)
                    BankCards(accounts: banks.accounts, front: $front).padding(.horizontal, -8).padding(.top, 20)
                }
                tools.padding(.horizontal, -24).padding(.top, 14)
                if let note = answer ?? importNote { Text(note).font(.host(15, like: .subheadline)).foregroundStyle(Color.quiet).padding(.top, 10) }
                if !lines.isEmpty || !banks.accounts.isEmpty { heading(banks.accounts) }
                if lines.isEmpty, !banks.accounts.isEmpty { Text("No entries from this bank yet.").foregroundStyle(Color.quiet).padding(.top, 8) }
                ForEach(lines) { line in
                    VStack(alignment: .leading, spacing: 0) {
                        if line.startsDay {
                            Text(line.move.day.name(from: model.today)).font(.host(15, like: .subheadline)).foregroundStyle(Color.quiet).padding(.top, 14).padding(.bottom, 2)
                        }
                        Button { editing = line.move } label: { MoveRow(move: line.move, showsPlan: true, hasSymbol: true) }.accessibilityHint("Edit")
                    }
                }
            }
            .buttonStyle(PressStyle())
            .padding(.horizontal, 24).padding(.bottom, 24)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollIndicators(.hidden)
        .screenLook()
        .onChange(of: model.state, initial: true) { withAnimation(.snappy) { refresh() } }
        .onChange(of: front) { refresh() }
        .onChange(of: showsAll) { refresh() }
        #if DEBUG
        .onAppear { guide = ScreenCheck.sheet.flatMap(BankGuide.Kind.init) }
        #endif
        .sheet(item: $guide) { BankGuide(kind: $0).sheetLook() }
        .sheet(item: $editing) { SpendView(editing: $0).sheetLook() }
        .sheet(isPresented: $showsSkipped) { SkippedView(messages: model.lastSync?.skipped ?? []).sheetLook() }
    }

    private func refresh() {
        let accounts = model.state.banks.accounts
        if !accounts.contains(where: { $0.id == front }) { front = accounts.first?.id }
        var last: LocalDay?
        lines = model.state.bankMoves(of: showsAll ? nil : front).map { move in
            defer { last = move.day }
            return Line(move: move, startsDay: move.day != last)
        }
    }

    private func header(_ total: Money) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 0) {
                Text("In your banks").foregroundStyle(Color.quiet)
                BigMoney(money: total, size: 58).padding(.leading, -2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            SyncButton {
                Group {
                    if model.isReadingBank { ProgressView() } else { Image(systemName: "arrow.clockwise").font(.system(size: 19, weight: .medium)) }
                }
                .frame(width: 48, height: 48).background(Color.soft, in: .circle)
            }
        }
    }

    private func heading(_ accounts: [BankAccount]) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(showsAll || accounts.isEmpty ? "From every bank" : "From \(accounts.first { $0.id == front }?.bank ?? "your bank")")
                .font(.heading).accessibilityAddTraits(.isHeader)
            Spacer()
            if accounts.count > 1 {
                Button(showsAll ? "Show one" : "Show all") {
                    showsAll.toggle()
                    model.feel.tick()
                }
                .foregroundStyle(Color.quiet).frame(minHeight: 44)
            }
        }
        .padding(.top, 20)
    }

    private var tools: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                PasteButton(payloadType: String.self) { @Sendable texts in Task { @MainActor in paste(texts) } }
                    .labelStyle(.titleAndIcon)
                    .buttonBorderShape(.capsule)
                    .controlSize(.large)
                    .tint(Color.ink)
                    .accessibilityHint("Logs a bank message you copied")
                if let skipped = model.lastSync?.skipped, !skipped.isEmpty { tool("Not logged: \(skipped.count)", "questionmark.circle") { showsSkipped = true } }
                if #available(iOS 26, *) { tool("Old messages", "clock.arrow.circlepath") { guide = .old } }
                tool("New messages", "message") { guide = .new }
            }
            .padding(.horizontal, 24)
        }
        .scrollIndicators(.hidden)
    }

    private func tool(_ name: String, _ symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(name, systemImage: symbol).font(.host(16, .medium)).padding(.horizontal, 16).frame(minHeight: 50).background(Color.soft, in: .capsule)
        }
    }

    private var importNote: String? {
        if model.isReadingBank { return "Reading them now" }
        if model.couldNotSync { return "The shortcut didn’t run. Open Old messages to get it again." }
        guard let last = model.lastSync else { return nil }
        guard let first = last.first, let newest = last.last else { return "The shortcut found no messages with ETB or ብር" }
        let days = first == newest ? first.name(from: model.today) : "\(date(first)) to \(date(newest))"
        return "\(last.messages) messages found, \(days). New entries: \(last.made.count)."
    }

    private func date(_ day: LocalDay) -> String { day.noon.formatted(.dateTime.day().month(.abbreviated).year()) }

    private func paste(_ texts: [String]) {
        let before = model.state.banks
        let messages = texts.flatMap { IncomingMessage.all(in: $0, today: model.today) }
        let made = model.take(messages)
        if !made.isEmpty {
            answer = nil
            model.feel.settle()
        } else if messages.allSatisfy({ BankReader.read($0.text, today: model.today) == .nothing }) {
            answer = "Aside sees no money that moved in this message."
            model.feel.refuse()
        } else if before == model.state.banks {
            answer = "Aside has already read this message."
            model.feel.refuse()
        } else {
            answer = "Nothing new to log. Aside already counts this."
        }
    }
}

private struct SkippedView: View {
    @Environment(AppModel.self) private var model
    let messages: [IncomingMessage]

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                Text("Not logged").font(.host(40, .medium, like: .largeTitle)).tracking(-1.2)
                Text("Aside saw an amount here, but no money that moved. Adverts and failed payments belong here. A real payment does not: that bank writes in a way Aside doesn’t know yet.")
                    .foregroundStyle(Color.quiet).padding(.top, 10).padding(.bottom, 12)
                ForEach(Array(messages.reversed().enumerated()), id: \.offset) { _, message in
                    VStack(alignment: .leading, spacing: 4) {
                        if let day = message.day { Text(day.name(from: model.today)).font(.small14).foregroundStyle(Color.quiet) }
                        Text(message.text).textSelection(.enabled)
                    }
                    .padding(.vertical, 12)
                    .accessibilityElement(children: .combine)
                }
            }
            .padding(.horizontal, 24).padding(.top, 34).padding(.bottom, 24)
        }
        .presentationDetents([.large])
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
