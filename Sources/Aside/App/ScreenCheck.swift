#if DEBUG
import AsideCore
import SwiftUI

/// Opens the app with made-up money in a throwaway folder, for screenshots. Real money is never read or written.
enum ScreenCheck {
    static func model() -> AppModel? {
        guard let screen = ProcessInfo.processInfo.environment["ASIDE_SCREEN"] else { return nil }
        let model = AppModel(folder: .temporaryDirectory.appending(path: "screen-check-\(UUID().uuidString)", directoryHint: .isDirectory))
        guard screen != "start" else { return model }
        Task {
            while model.launch == .loading { try? await Task.sleep(for: .milliseconds(40)) }
            model.updateNotices { $0.isOn = false }
            model.start(with: Money(minor: 171_500))
            guard screen != "empty" else { return }
            await fill(model)
            switch screen {
            case "thing": model.path = model.openPlans.first.map { [.thing($0.id)] } ?? []
            case "month": model.path = [.month]
            case "settings": model.path = [.settings]
            case "loans": model.path = [.loans]
            case "convert": model.path = [.converter]
            default: break
            }
        }
        return model
    }

    private static func fill(_ model: AppModel) async {
        let loan = Loan(direction: .lent, person: "Sam", reason: "Train ticket", day: model.today.adding(days: 6), createdOn: model.today)
        model.change { book throws(BookProblem) in
            try book.setSalary(Money(minor: 90_000), reason: "Salary", dayOfMonth: model.today.adding(days: 12).day, after: model.today)
            try book.add(loan, of: model.entry(Money(minor: 4_000)))
            book.setLimit(Money(minor: 8_000), for: .eatingOut)
        }
        let things: [(String, String, String, Int, Int, Int?)] = [
            ("Desk lamp", "lamp.desk.fill", "The room is too dark to read in after four.", 65, 65, 5),
            ("Backpack", "backpack.fill", "One bag for work and weekends.", 95, 19, nil),
            ("Running shoes", "shoe.fill", "My old pair has worn through, and the 10k is in spring.", 120, 72, 17),
        ]
        for (name, symbol, reason, price, held, days) in things {
            let config = UIImage.SymbolConfiguration(pointSize: 300)
            let image = UIImage(systemName: symbol, withConfiguration: config)?.withTintColor(.systemRed, renderingMode: .alwaysOriginal)
            let data = image?.pngData() ?? Data()
            let photo = try? await model.shelf.add(LiftedPhoto(jpeg: data, cutout: data, objectFrame: nil))
            let plan = Plan(
                name: name, price: Money(minor: price * 100), reason: reason,
                day: days.map { model.today.adding(days: $0) }, photos: photo.map { [$0] } ?? [], createdOn: model.today
            )
            model.change { book throws(BookProblem) in
                try book.add(plan)
                try book.setAside(model.entry(Money(minor: held * 100)), for: plan.id)
                try book.spend(model.entry(Money(minor: price * 21), reason: "Lunch", on: model.today.adding(days: -(days ?? 2))), on: .eatingOut)
            }
            model.shownThing = plan.id
        }
    }
}
#endif
