import AsideCore
import PhotosUI
import SwiftUI

/// Makes a plan, or changes one, as a sentence with parts you can tap.
struct PlanView: View {
    enum Field: String, Identifiable, CaseIterable { case name, price, day, reason; var id: Self { self } }

    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let editing: Plan?
    @State private var name = ""
    @State private var price = Money.zero
    @State private var day: LocalDay?
    @State private var reason = ""
    @State private var photos: [Photo] = []
    @State private var setAside = Money.zero
    @State private var topsUp = false

    @State private var field: Field?
    @State private var finished: Field?
    @State private var hasSeenDay = false
    @State private var picks: [PhotosPickerItem] = []
    @State private var picksPhotos = false
    @State private var isReading = false
    @State private var objectFrame: CGRect?
    @State private var isLifted = true
    @State private var pour = Pour()
    @State private var problem: String?
    @State private var setsAsideByHand = false

    private let artHeight: CGFloat = 310

    init(editing: Plan? = nil) {
        self.editing = editing
        guard let editing else { return }
        _name = State(initialValue: editing.name)
        _price = State(initialValue: editing.price)
        _day = State(initialValue: editing.day)
        _reason = State(initialValue: editing.reason)
        _photos = State(initialValue: editing.photos)
        _hasSeenDay = State(initialValue: true)
    }

    private var held: Money { pour.amount ?? (editing.map { model.book.balances.setAside(for: $0.id) } ?? setAside) }

    var body: some View {
        VStack(spacing: 0) {
            top
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    art.frame(height: artHeight).frame(maxWidth: .infinity)
                    sentence.padding(.top, 22)
                    if let problem { Text(problem).font(.strong17).padding(.top, 14).transition(.opacity) }
                    if editing == nil { extras.padding(.top, 20) }
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 16)
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollIndicators(.hidden)
            Button(action: save) { Text(saveTitle).contentTransition(.numericText(value: Double(held.minor))) }
                .buttonStyle(MainButton())
                .disabled(isReading)
                .padding(.horizontal, 24).padding(.vertical, 8)
        }
        .background(Color.ground.ignoresSafeArea())
        .photosPicker(isPresented: $picksPhotos, selection: $picks, maxSelectionCount: 6, selectionBehavior: .ordered, matching: .images)
        .onChange(of: picks) { _, items in if !items.isEmpty { Task { await read(items) } } }
        .sheet(item: $field, onDismiss: moveOn) { editor($0) }
    }

    private var top: some View {
        HStack {
            Button { dismiss() } label: { Image(systemName: "xmark").frame(width: 44, height: 44).contentShape(.rect) }
                .accessibilityLabel("Close")
            Spacer()
            if !photos.isEmpty {
                Button { picksPhotos = true } label: { Image(systemName: "camera").frame(width: 44, height: 44).contentShape(.rect) }.accessibilityLabel("Change photos")
            }
        }
        .font(.system(size: 20, weight: .medium))
        .padding(.horizontal, 14)
    }

    @ViewBuilder
    private var art: some View {
        if let photo = photos.first {
            LiftStage(
                name: name, photo: model.shelf.original(photo), picture: model.shelf.picture(photo),
                objectFrame: objectFrame, isLifted: isLifted, level: price > .zero ? held.part(of: price) : 0, tilt: pour.tilt
            )
            .contentShape(.rect)
            .highPriorityGesture(drag, including: editing == nil && price > .zero ? .all : .subviews)
        } else {
            Button { picksPhotos = true } label: {
                VStack(spacing: 12) {
                    if isReading { ProgressView() } else { Image(systemName: "photo.badge.plus").font(.system(size: 34, weight: .regular)) }
                    Text(isReading ? "Finding it in your photo" : "Choose photos of it").font(.host(17, .medium))
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color.soft, in: .rect(cornerRadius: 36))
            }
            .buttonStyle(PressStyle())
            .disabled(isReading)
        }
    }

    private var sentence: some View {
        var text = part(name, or: "What is it", .name)
        text += joint(" for ") + part(price > .zero ? model.text(price) : "", or: "how much", .price)
        if let day { text += joint(", by ") + part(day.name(from: model.today), or: "", .day) } else { text += joint(", ") + part("", or: "no day yet", .day) }
        text += joint(", because ") + part(reason, or: "why", .reason) + joint(reason.last.map { ".!?".contains($0) } == true ? "" : ".")
        return Text(text)
            .font(.sentence).tracking(-0.5).lineSpacing(5)
            .environment(\.openURL, OpenURLAction { url in
                field = Field(rawValue: url.host() ?? "")
                model.feel.press()
                return .handled
            })
    }

    private func part(_ value: String, or empty: String, _ field: Field) -> AttributedString {
        var text = AttributedString(value.isEmpty ? empty : value)
        text.link = URL(string: "aside://\(field.rawValue)")
        text.foregroundColor = value.isEmpty ? .quiet : .ink
        text.underlineStyle = value.isEmpty ? Text.LineStyle(pattern: .dot) : .single
        return text
    }

    private func joint(_ words: String) -> AttributedString {
        var text = AttributedString(words)
        text.foregroundColor = .quiet
        return text
    }

    @ViewBuilder
    private var extras: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let suggestion {
                Button {
                    withAnimation(.snappy) { topsUp.toggle() }
                    model.feel.tick()
                } label: {
                    Chip(text: "\(model.text(suggestion)) every \(topUpStart.noon.formatted(.dateTime.weekday(.wide)))", isOn: topsUp)
                }
                .buttonStyle(PressStyle())
                .accessibilityAddTraits(topsUp ? .isSelected : [])
            }
            if price > .zero {
                if photos.isEmpty {
                    Button("Set money aside now") { setsAsideByHand = true }.font(.strong17).frame(minHeight: 44)
                } else {
                    Text("Drag up on it to set money aside now.").foregroundStyle(Color.quiet)
                        .accessibilityAction(named: "Set money aside now") { setsAsideByHand = true }
                }
            }
        }
        .sheet(isPresented: $setsAsideByHand) {
            AmountSheet(title: "Set aside now", note: "\(model.text(model.free)) is free.", action: "Set aside", start: setAside, most: min(price, max(model.free, .zero)), currency: model.book.currency) { setAside = $0 }
        }
    }

    private var topUpStart: LocalDay { model.today.adding(days: 7) }

    private var draft: Plan {
        Plan(name: name, price: price, reason: reason, day: day, photos: photos, createdOn: model.today)
    }

    /// Tried out on a copy, so the amount already takes today's money into account.
    private var suggestion: Money? {
        guard day != nil, price > .zero else { return nil }
        var trial = model.book
        var plan = draft
        if plan.name.isEmpty { plan.name = "-" }
        if plan.reason.isEmpty { plan.reason = "-" }
        guard (try? trial.add(plan)) != nil else { return nil }
        if held > .zero { _ = try? trial.setAside(model.entry(held), for: plan.id) }
        return trial.suggestedTopUp(for: plan, every: .weekly, from: topUpStart)
    }

    private var saveTitle: String {
        if editing != nil { return "Save" }
        return held > .zero ? "Plan it with \(model.text(held))" : "Plan it"
    }

    @ViewBuilder
    private func editor(_ field: Field) -> some View {
        switch field {
        case .name:
            TextSheet(title: "What do you want?", prompt: "Running shoes", text: name) { name = $0; done(.name) }
        case .price:
            AmountSheet(title: "What does it cost?", note: "A good guess is fine.", action: "Done", start: price, currency: model.book.currency, takesAnyCurrency: true) {
                price = $0
                setAside = min(setAside, $0)
                done(.price)
            }
        case .day:
            DaySheet(day: day, first: model.today) { day = $0; hasSeenDay = true; done(.day) }
        case .reason:
            TextSheet(title: "Why do you want it?", prompt: "My old pair has worn through", text: reason) { reason = $0; done(.reason) }
        }
    }

    private func done(_ field: Field) {
        finished = field
        problem = nil
        model.feel.press()
    }

    /// A new plan asks for the next empty part by itself.
    private func moveOn() {
        guard editing == nil, finished != nil else { return }
        finished = nil
        field = Field.allCases.first { field in
            switch field {
            case .name: name.isEmpty
            case .price: price == .zero
            case .day: !hasSeenDay
            case .reason: reason.isEmpty
            }
        }
    }

    private var drag: some Gesture {
        DragGesture(minimumDistance: 8, coordinateSpace: .global)
            .onChanged { value in
                if pour.amount == nil { pour.begin(held: setAside, price: price, free: model.free - setAside, currency: model.book.currency) }
                pour.move(by: value.translation.height, speed: value.velocity.height, height: artHeight, feel: model.feel, stays: reduceMotion)
            }
            .onEnded { _ in
                if let amount = pour.amount { setAside = amount }
                pour.end()
                model.feel.settle()
            }
    }

    private func read(_ items: [PhotosPickerItem]) async {
        isReading = true
        defer { isReading = false; picks = [] }
        var added: [Photo] = []
        var firstFrame: CGRect?
        for item in items {
            guard let data = try? await item.loadTransferable(type: Data.self), let lifted = try? await PhotoLifter.lift(data) else { continue }
            guard let photo = try? await model.shelf.add(lifted) else { continue }
            if added.isEmpty { firstFrame = lifted.objectFrame }
            added.append(photo)
        }
        guard !added.isEmpty else {
            problem = "Those photos could not be opened. Try another one."
            return model.feel.refuse()
        }
        objectFrame = firstFrame
        isLifted = false
        photos = added
        try? await Task.sleep(for: .milliseconds(450))
        if firstFrame != nil { model.feel.settle() }
        withAnimation(reduceMotion ? .easeOut(duration: 0.3) : .spring(duration: 1.0, bounce: 0.18)) { isLifted = true }
        if editing == nil, name.isEmpty {
            try? await Task.sleep(for: .milliseconds(1100))
            if field == nil { field = .name }
        }
    }

    private func save() {
        let plan = editing.map { old in
            var plan = old
            (plan.name, plan.price, plan.day, plan.reason, plan.photos) = (name, price, day, reason, photos)
            return plan
        } ?? draft
        var move: Move?
        let trouble = model.change { book throws(BookProblem) in
            guard editing == nil else { return try book.change(plan) }
            let amount = topsUp ? suggestion : nil
            try book.add(plan)
            if setAside > .zero { move = try book.setAside(model.entry(setAside), for: plan.id) }
            if let amount { try book.add(Schedule(kind: .topUp(plan: plan.id), amount: amount, reason: "", cadence: .weekly, start: topUpStart)) }
        }
        if let trouble {
            withAnimation { problem = trouble.message(model.format) }
            return model.feel.refuse()
        }
        if editing == nil { model.shownThing = plan.id }
        model.feel.settle()
        dismiss()
        if let move { model.announce(move) }
    }
}

private struct TextSheet: View {
    @Environment(\.dismiss) private var dismiss
    let title: String
    let prompt: String
    @State var text: String
    let onDone: (String) -> Void
    @FocusState private var isTyping: Bool

    private var trimmed: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text(title).font(.title28)
            TextField(prompt, text: $text, axis: .vertical)
                .font(.sentence)
                .lineLimit(1...4)
                .focused($isTyping)
                .submitLabel(.done)
                .onChange(of: text) { _, value in
                    guard value.contains("\n") else { return }
                    text = value.replacing("\n", with: "")
                    finish()
                }
                .accessibilityLabel(title)
            Spacer(minLength: 0)
            Button("Done", action: finish).buttonStyle(MainButton()).disabled(trimmed.isEmpty)
        }
        .padding(.horizontal, 24).padding(.top, 30).padding(.bottom, 10)
        .sheetLook()
        .presentationDetents([.height(330)])
        .onAppear { isTyping = true }
    }

    private func finish() {
        guard !trimmed.isEmpty else { return }
        onDone(trimmed)
        dismiss()
    }
}

private struct DaySheet: View {
    @Environment(\.dismiss) private var dismiss
    let first: LocalDay
    let onDone: (LocalDay?) -> Void
    @State private var date: Date

    init(day: LocalDay?, first: LocalDay, onDone: @escaping (LocalDay?) -> Void) {
        self.first = first
        self.onDone = onDone
        _date = State(initialValue: (day ?? first.adding(days: 30)).noon)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("When will you buy it?").font(.title28)
            DatePicker("Day", selection: $date, in: min(first.noon, date)..., displayedComponents: .date)
                .datePickerStyle(.graphical)
                .labelsHidden()
            HStack(spacing: 10) {
                Button("No day yet") { finish(nil) }.buttonStyle(MainButton(isSoft: true))
                Button("Done") { finish(LocalDay(date, in: .current)) }.buttonStyle(MainButton())
            }
        }
        .padding(.horizontal, 24).padding(.top, 30).padding(.bottom, 8)
        .sheetLook()
        .presentationDetents([.height(560), .large])
    }

    private func finish(_ day: LocalDay?) {
        onDone(day)
        dismiss()
    }
}
