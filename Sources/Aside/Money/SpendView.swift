import AsideCore
import PhotosUI
import SwiftUI

/// Logs money that went out or came in, once or on repeat. Also edits an entry that is already there.
struct SpendView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    private let editing: Move?
    @State private var pad = AmountEntry(currency: .birr)
    @State private var isIncome = false
    @State private var reason = ""
    @State private var category = AsideCore.Category.eatingOut
    @State private var day: Date = .now
    @State private var cadence: Cadence?
    @State private var photos: [Photo] = []
    @State private var picks: [PhotosPickerItem] = []
    @State private var picksPhotos = false
    @State private var scans = false
    @State private var isReading = false
    @State private var problem: String?
    @State private var asksToDelete = false
    @FocusState private var isTyping: Bool

    init(editing: Move? = nil) {
        self.editing = editing
        guard let editing else { return }
        _reason = State(initialValue: editing.reason)
        _day = State(initialValue: editing.day.noon)
        _photos = State(initialValue: editing.photos)
        if case .expense(let category) = editing.kind { _category = State(initialValue: category) } else { _isIncome = State(initialValue: true) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            direction
            Spacer(minLength: 6)
            BigMoney(money: pad.money, size: 76, currency: pad.currency)
            CurrencyChoice(pad: $pad).padding(.top, 6)
            why
            Text(problem ?? limitText ?? " ").font(.host(15, .medium, like: .subheadline)).foregroundStyle(problem == nil ? Color.quiet : Color.ink).padding(.top, 6).accessibilityHidden(problem == nil && limitText == nil)
            Spacer(minLength: 6)
            if !isIncome { categories }
            options.padding(.vertical, 8)
            AmountPad(entry: $pad)
            Button(editing == nil ? "Log it" : "Save", action: save).buttonStyle(MainButton()).padding(.top, 8)
        }
        .padding(.horizontal, 24).padding(.top, 26).padding(.bottom, 8)
        .ignoresSafeArea(.keyboard, edges: .bottom)
        .onAppear { pad = AmountEntry(editing?.amount ?? .zero, currency: model.book.currency) }
        .fullScreenCover(isPresented: $scans) {
            ReceiptCamera { image in
                scans = false
                if let image { Task { await read(image) } }
            }
            .ignoresSafeArea()
        }
        .photosPicker(isPresented: $picksPhotos, selection: $picks, maxSelectionCount: 4, matching: .images)
        .onChange(of: picks) { _, items in if !items.isEmpty { Task { await read(items) } } }
        .confirmationDialog("Delete this?", isPresented: $asksToDelete, titleVisibility: .visible) {
            Button("Delete", role: .destructive, action: delete)
        } message: { Text("Your balance changes as if it never happened.") }
    }

    private var direction: some View {
        HStack(spacing: 8) {
            if editing == nil {
                ForEach([false, true], id: \.self) { income in
                    Button {
                        withAnimation(.snappy) { isIncome = income }
                        model.feel.tick()
                    } label: { Chip(text: income ? "Came in" : "I spent", isOn: isIncome == income) }
                        .accessibilityAddTraits(isIncome == income ? .isSelected : [])
                }
            } else {
                Text(isIncome ? "Came in" : "I spent").font(.title28)
            }
            Spacer()
            if editing != nil {
                Button { asksToDelete = true } label: { Image(systemName: "trash").font(.system(size: 20)).frame(width: 44, height: 44).contentShape(.rect) }
                    .accessibilityLabel("Delete")
            }
        }
        .buttonStyle(PressStyle())
    }

    private var why: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                TextField(isIncome ? "Where from?" : "What was it for?", text: $reason)
                    .font(.host(19))
                    .focused($isTyping)
                    .submitLabel(.done)
                    .frame(minHeight: 50)
                if !isIncome, ReceiptCamera.isSupported {
                    Button { scans = true } label: {
                        Group { if isReading { ProgressView() } else { Image(systemName: "doc.text.viewfinder").font(.system(size: 21)) } }
                            .frame(width: 44, height: 48).contentShape(.rect)
                    }
                    .disabled(isReading)
                    .accessibilityLabel("Scan a receipt")
                }
                Button { picksPhotos = true } label: {
                    if let photo = photos.first, let image = model.shelf.original(photo) {
                        Image(uiImage: image).resizable().scaledToFill().frame(width: 40, height: 40).clipShape(.rect(cornerRadius: 10)).frame(width: 48, height: 48)
                    } else {
                        Image(systemName: "camera").font(.system(size: 21)).frame(width: 48, height: 48).contentShape(.rect)
                    }
                }
                .accessibilityLabel(photos.isEmpty ? "Add photos" : "Change photos")
            }
            Rectangle().fill(Color.ink.opacity(0.3)).frame(height: 1.5)
        }
    }

    private var categories: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(AsideCore.Category.allCases, id: \.self) { option in
                    Button {
                        category = option
                        model.feel.tick()
                    } label: { Chip(text: option.name, isOn: option == category) }
                        .accessibilityAddTraits(option == category ? .isSelected : [])
                }
            }
            .buttonStyle(PressStyle())
        }
        .scrollIndicators(.hidden)
        .scrollClipDisabled()
    }

    private var options: some View {
        HStack {
            DatePicker("Day", selection: $day, displayedComponents: .date).labelsHidden()
            Spacer()
            if editing == nil {
                Picker("Repeats", selection: $cadence) {
                    Text("Just once").tag(Cadence?.none)
                    ForEach(Cadence.allCases, id: \.self) { Text($0.repeats).tag(Cadence?.some($0)) }
                }
            }
        }
        .frame(minHeight: 44)
    }

    private func read(_ items: [PhotosPickerItem]) async {
        var added: [Photo] = []
        for item in items {
            guard let data = try? await item.loadTransferable(type: Data.self), let lifted = try? await PhotoLifter.lift(data, findsObject: false) else { continue }
            if let photo = try? await model.shelf.add(lifted) { added.append(photo) }
        }
        picks = []
        if added.isEmpty { fail("Those photos could not be opened.") } else { photos = added }
    }

    private var limitText: String? {
        guard !isIncome, let status = model.book.limitStatus(category, in: LocalDay(day, in: .current)) else { return nil }
        return status.isOver ? "\(model.text(-status.left)) over your limit this month" : "\(model.text(status.left)) left for \(category.name) this month"
    }

    private func read(_ image: UIImage) async {
        isReading = true
        defer { isReading = false }
        guard let data = image.jpegData(compressionQuality: 0.9) else { return fail("That receipt could not be read.") }
        let receipt = await ReceiptReader.read(data, currency: pad.currency)
        if let lifted = try? await PhotoLifter.lift(data, findsObject: false), let photo = try? await model.shelf.add(lifted) { photos = [photo] + photos }
        if reason.isEmpty, let shop = receipt.shop { reason = shop }
        guard let total = receipt.total else { return fail("The total could not be read. Type it in.") }
        withAnimation(.snappy) { pad = AmountEntry(total, currency: pad.currency) }
        problem = nil
        model.feel.settle()
    }

    private func save() {
        var spent: Move?
        let chosen = LocalDay(day, in: .current)
        guard let amount = model.inBook(pad) else { return fail("There is no exchange rate for this yet.") }
        var entry = model.entry(amount, reason: reason, photos: photos, on: chosen)
        if pad.currency != model.book.currency {
            entry.original = Original(amount: pad.money, currency: pad.currency)
        } else if amount == editing?.amount {
            entry.original = editing?.original
        }
        let trouble = model.change { book throws(BookProblem) in
            if let editing {
                try book.change(editing.id, to: entry, category: category)
            } else if let cadence {
                try book.add(Schedule(kind: isIncome ? .income : .expense(category), amount: entry.amount, reason: entry.reason, cadence: cadence, start: chosen))
            } else if isIncome {
                try book.earn(entry)
            } else {
                spent = try book.spend(entry, on: category)
            }
        }
        if let trouble {
            if trouble == .reasonMissing { isTyping = true }
            return fail(trouble.message(model.format))
        }
        model.feel.settle()
        dismiss()
        if cadence != nil { model.wake() }
        if let spent { model.warnAboutLimit(spent) }
    }

    private func delete() {
        guard let editing else { return }
        model.change { book throws(BookProblem) in try book.remove(editing.id) }
        model.feel.settle()
        dismiss()
    }

    private func fail(_ message: String) {
        problem = message
        model.feel.refuse()
    }
}

extension Cadence {
    var repeats: String {
        switch self {
        case .weekly: "Every week"
        case .everyTwoWeeks: "Every two weeks"
        case .monthly: "Every month"
        }
    }
}
