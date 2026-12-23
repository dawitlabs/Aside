import AsideCore
import Observation
import SwiftUI

enum Route: Hashable {
    case thing(Plan.ID)
    case month, settings, bought, converter, loans, bank
}

@Observable
final class AppModel {
    enum Launch: Equatable {
        case loading, ready
        case blocked(String)
    }

    private(set) var launch = Launch.loading
    private(set) var state = AppState(book: Book(currency: .birr))
    private(set) var today = LocalDay(.now, in: .current)
    var path: [Route] = []
    var shownThing: Plan.ID?
    var recoveryMessage: String?
    private(set) var couldNotSave = false

    let shelf: PhotoShelf
    let feel = Feel()
    let exchange: Exchange
    let lock = Lock()
    @ObservationIgnored private let store: StateStore
    @ObservationIgnored private let notifier = Notifier()
    @ObservationIgnored private var pendingSave: AppState?
    @ObservationIgnored private var saving: Task<Void, Never>?
    @ObservationIgnored private let inbox: BankInbox
    @ObservationIgnored private var readFiles: [URL] = []
    private(set) var isReadingBank = false
    /// How many messages the last sync brought, and how many entries they made. Nil until there was one.
    private(set) var lastSync: (messages: Int, entries: Int)?
    private(set) var couldNotSync = false

    /// `shared` is the only folder other apps can see.
    init(folder: URL, shared: URL) {
        inbox = BankInbox(folder: shared.appending(path: "Bank messages", directoryHint: .isDirectory), taken: folder.appending(path: "Bank messages", directoryHint: .isDirectory))
        store = StateStore(directory: folder, currency: .birr)
        shelf = PhotoShelf(files: PhotoFiles(directory: folder.appending(path: "Photos", directoryHint: .isDirectory)))
        exchange = Exchange(file: folder.appending(path: "rates.json"))
        notifier.onOpen = { [weak self] in self?.open($0) }
    }

    var book: Book { state.book }
    var free: Money { book.balances.free }
    var openPlans: [Plan] { book.plans.filter(\.isOpen).reversed() }
    var format: MoneyFormat { MoneyFormat(currency: book.currency, locale: .current) }

    func text(_ money: Money, in currency: AsideCore.Currency? = nil) -> String {
        currency.map { MoneyFormat(currency: $0, locale: .current).string(money) } ?? format.string(money)
    }

    /// What was typed, in the book's own currency. Nil while there is no rate for it.
    func inBook(_ pad: AmountEntry) -> Money? {
        exchange.rates?.convert(pad.money, from: pad.currency, to: book.currency) ?? (pad.currency == book.currency ? pad.money : nil)
    }

    func remember(_ currency: AsideCore.Currency) {
        guard currency != book.currency, currency != state.otherCurrency else { return }
        state.otherCurrency = currency
        save()
    }

    /// Only someone who uses other currencies needs fresh rates without asking.
    private func refreshRates() async {
        await exchange.open()
        if state.otherCurrency != nil { await exchange.refresh() }
    }

    func load() async {
        do {
            let loaded = try await store.load()
            state = loaded.state
            switch loaded.origin {
            case .fresh, .saved: break
            case .recoveredFromBackup: recoveryMessage = "The last save was damaged, so Aside opened the one before it. Check your latest change."
            case .startedOver: recoveryMessage = "Your saved money could not be read, so Aside started again. The old file was kept on this iPhone."
            }
            lock.start(isOn: state.asksForFace ?? false)
            launch = .ready
            shownThing = openPlans.first?.id
            wake()
            await refreshRates()
            await shelf.sweep(keeping: book.photos)
        } catch StateStoreProblem.madeByNewerVersion {
            launch = .blocked("Your money was saved by a newer version of Aside. Update the app to open it.")
        } catch {
            launch = .blocked("Aside could not read its file. Restart your iPhone, then open Aside again. Nothing has been changed.")
        }
    }

    /// Runs whatever fell due while the app was closed.
    func wake() {
        guard launch == .ready else { return }
        feel.warmUp()
        today = LocalDay(.now, in: .current)
        var next = state
        let results = next.book.run(through: today, at: .now)
        if !results.isEmpty {
            state = next
            save()
            notifier.show(planner.now(results, in: book, at: .now), pictures: picture)
        }
        plan()
        Task { await readBank() }
    }

    /// The banks then say what the balance is, so nobody types it.
    var readsBank: Bool { book.currency == .birr }
    var needsBank: Bool { readsBank && state.banks.accounts.isEmpty }

    private func readBank() async {
        guard !isReadingBank else { return }
        isReadingBank = true
        defer { isReadingBank = false }
        guard state.hasStarted, readsBank, let drops = try? await inbox.collect(), !drops.isEmpty else {
            try? await inbox.open()
            return
        }
        var next = state, seen: AppState, new: [Move] = [], old: [Move] = []
        // Thousands of old messages take a while. If something was changed meanwhile, start again from that.
        repeat {
            seen = state
            (next, new, old) = await Self.reading(drops, into: seen, today: today)
        } while state != seen
        state = next
        readFiles = drops.map(\.file)
        save()
        plan()
        new.forEach(warnAboutLimit)
        if drops.contains(where: \.isHistory) {
            let messages = drops.filter(\.isHistory).flatMap { IncomingMessage.all(in: $0.text, today: today) }
            // One without a day is only a header, with nothing written under it.
            lastSync = (messages.count { $0.day != nil }, old.count)
            couldNotSync = false
            feel.settle()
        }
    }

    /// Runs the shortcut that finds the bank messages. Shortcuts then opens Aside again.
    static let syncLink: URL? = {
        var link = URLComponents(string: "shortcuts://x-callback-url/run-shortcut")
        link?.queryItems = [
            URLQueryItem(name: "name", value: "Aside Old Messages"), URLQueryItem(name: "x-success", value: "dev.dawit.aside://synced"),
            URLQueryItem(name: "x-cancel", value: "dev.dawit.aside://stopped"), URLQueryItem(name: "x-error", value: "dev.dawit.aside://failed"),
        ]
        return link?.url
    }()

    func returned(from link: URL) {
        guard link.host() == "failed" else { return }
        couldNotSync = true
        path = [.bank]
    }

    @concurrent
    private nonisolated static func reading(_ drops: [BankInbox.Drop], into state: AppState, today: LocalDay) async -> (AppState, [Move], [Move]) {
        var next = state
        let split = [false, true].map { isHistory in
            let messages = drops.filter { $0.isHistory == isHistory }.flatMap { IncomingMessage.all(in: $0.text, today: today) }
            return next.take(messages, areHistory: isHistory, today: today, at: .now)
        }
        return (next, split[0], split[1])
    }

    @discardableResult
    func take(_ messages: [IncomingMessage]) -> [Move] {
        let made = state.take(messages, today: today, at: .now)
        save()
        plan()
        made.forEach(warnAboutLimit)
        return made
    }

    func forgetAccount(_ id: BankAccount.ID) {
        state.forgetAccount(id, today: today, at: .now)
        save()
        plan()
    }

    @discardableResult
    func change(_ edit: (inout Book) throws(BookProblem) -> Void) -> BookProblem? {
        var next = state
        do throws(BookProblem) { try edit(&next.book) } catch { return error }
        guard next != state else { return nil }
        state = next
        save()
        plan()
        return nil
    }

    func entry(_ amount: Money, reason: String = "", photos: [Photo] = [], on day: LocalDay? = nil) -> Entry {
        Entry(amount, reason: reason, photos: photos, day: day ?? today, at: .now)
    }

    /// Moves money in or out of a plan so that it holds `amount`, and says so in a notification.
    func hold(_ amount: Money, for plan: Plan) {
        let held = book.balances.setAside(for: plan.id)
        guard amount != held else { return }
        var move: Move?
        change { book throws(BookProblem) in
            move = amount > held
                ? try book.setAside(entry(amount - held), for: plan.id)
                : try book.putBack(entry(held - amount), from: plan.id)
        }
        guard let move else { return feel.refuse() }
        if amount == plan.price { feel.complete() } else { feel.settle() }
        announce(move)
    }

    func announce(_ move: Move) {
        Task {
            guard state.notices.isOn, await notifier.askPermission() else { return }
            plan()
            if let notice = planner.now(move, in: book) { notifier.show([notice], pictures: picture) }
        }
    }

    /// The salary that just came in, while there is still something to give it to.
    var salaryToShare: Move? {
        guard let salary = book.recentSalary(today: today), salary.id != state.sharedSalary, free > .zero else { return nil }
        let balances = book.balances
        return openPlans.contains { balances.setAside(for: $0.id) < $0.price } ? salary : nil
    }

    /// An empty list means "not this time". Both answers end the question until the next salary.
    func shareSalary(_ parts: [SplitPart]) -> Bool {
        let salary = salaryToShare?.id
        var moves: [Move] = []
        guard change({ book throws(BookProblem) in moves = try book.share(parts, day: today, at: .now) }) == nil else { return false }
        state.sharedSalary = salary
        save()
        tell { $0.shared(moves, in: $1) }
        return true
    }

    func warnAboutLimit(_ move: Move) {
        guard case .expense(let category) = move.kind else { return }
        tell { $0.limitCrossed(by: move, in: $1, named: category.name) }
    }

    func askForNotices() {
        Task { if state.notices.isOn, await notifier.askPermission() { plan() } }
    }

    private func tell(_ make: (NoticePlanner, Book) -> Notice?) {
        guard let notice = make(planner, book) else { return }
        Task { if await notifier.askPermission() { notifier.show([notice], pictures: picture) } }
    }

    /// False if the owner was not recognised.
    func lockWithFace(_ on: Bool) async -> Bool {
        guard await lock.turn(on: on) else { return false }
        state.asksForFace = on
        save()
        return true
    }

    func use(_ backup: OpenedBackup) async throws {
        try await shelf.takeIn(backup.photos)
        var next = backup.state
        next.asksForFace = state.asksForFace
        next.hasStarted = true
        state = next
        path = []
        shownThing = openPlans.first?.id
        save()
        wake()
    }

    func start(with amount: Money) {
        change { book throws(BookProblem) in _ = try book.correctFree(to: entry(amount, reason: "What I had at the start")) }
        state.hasStarted = true
        save()
        Task { try? await inbox.open() }
    }

    func updateNotices(_ edit: (inout NoticeSettings) -> Void) {
        edit(&state.notices)
        save()
        plan()
    }

    func notificationsRefused() async -> Bool { await notifier.isRefused() }

    func retrySave() { save() }

    private var planner: NoticePlanner { NoticePlanner(format: format, settings: state.notices, calendar: .current) }

    private func plan() { notifier.replaceUpcoming(planner.upcoming(book, after: .now)) }

    private func picture(_ id: Plan.ID?) -> URL? {
        id.flatMap(book.plan)?.photos.first.map(shelf.noticePicture)
    }

    private func open(_ id: Plan.ID) {
        guard let plan = book.plan(id), plan.isOpen else { return }
        shownThing = id
        path = [.thing(id)]
    }

    private func save() {
        pendingSave = state
        guard saving == nil else { return }
        saving = Task {
            while let next = pendingSave {
                pendingSave = nil
                let done = readFiles
                do {
                    try await store.save(next)
                    couldNotSave = false
                    readFiles.removeAll(where: done.contains)
                    await inbox.clear(done)
                } catch {
                    if pendingSave == nil { pendingSave = next }
                    couldNotSave = true
                    break
                }
            }
            saving = nil
        }
    }
}
