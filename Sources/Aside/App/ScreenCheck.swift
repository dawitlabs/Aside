#if DEBUG
import AsideCore
import SwiftUI

/// Opens the app with made-up money in a throwaway folder, for screenshots. Real money is never read or written.
enum ScreenCheck {
    /// The screen asked for, such as `home`, `month` or `home/spend` for a sheet on top of it.
    private static let asked = ProcessInfo.processInfo.environment["ASIDE_SCREEN"]?.split(separator: "/").map(String.init) ?? []

    static var sheet: String? { asked.count > 1 ? asked[1] : nil }

    /// Which page of the recap to open on, as in `month/recap/2`.
    static var page: Int { asked.count > 2 ? Int(asked[2]) ?? 0 : 0 }

    static var scheme: ColorScheme? {
        let asked = ProcessInfo.processInfo.environment
        return asked["ASIDE_DARK"] != nil ? .dark : asked["ASIDE_LIGHT"] != nil ? .light : nil
    }

    static func model() -> AppModel? {
        guard let screen = asked.first else { return nil }
        let folder = URL.temporaryDirectory.appending(path: "screen-check-\(UUID().uuidString)", directoryHint: .isDirectory)
        let model = AppModel(folder: folder, shared: folder.appending(path: "Shared", directoryHint: .isDirectory))
        guard screen != "start" else { return model }
        Task {
            while model.launch == .loading { try? await Task.sleep(for: .milliseconds(40)) }
            model.updateNotices { $0.isOn = false }
            model.start(with: Money(minor: 6_240_000))
            guard screen != "empty" else { return }
            await fill(model)
            switch screen {
            case "thing": model.path = model.openPlans.first.map { [.thing($0.id)] } ?? []
            case "doubt": model.path = model.openPlans.last.map { [.thing($0.id)] } ?? []
            case "month": model.path = [.month]
            case "graphs":
                addHistory(model)
                model.tab = .graphs
            case "settings": model.tab = .more
            case "loans": model.path = [.loans]
            case "bank":
                if sheet != "new" { model.take(bankMessages) }
                model.tab = .bank
            case "convert": model.path = [.converter]
            case "bought": model.path = [.bought]
            default: addHistory(model)
            }
        }
        return model
    }

    private static let bankMessages = [
        "Dear Lily your Account 1*****4321 has been debited with ETB 1,250.00 to Corner Coffee House. Your Current Balance is ETB 28,430.55. Thank you for Banking with CBE!",
        "Dear Lily You have transferred ETB 250.00 to Anna Field (2519****0000). Your transaction number is DBB2BBBB2B. The service fee is ETB 1.74 and 15% VAT on the service fee is ETB 0.26. Your current E-Money Account balance is ETB 1,468.16. Thank you for using telebirr",
        "Dear Customer, your account 12****345 has been credited with ETB 3,500.00 from Tom Rivers. Ref: 2700311B1B. Available balance: ETB 7,710.00. -Bank of Abyssinia",
    ].map { IncomingMessage(text: $0) }

    private static func addHistory(_ model: AppModel) {
        let shops: [(String, Int, AsideCore.Category)] = [("Corner Market", 145_000, .groceries), ("Blue Cafe", 38_000, .eatingOut), ("City Taxi", 26_000, .transport), ("Green Pharmacy", 61_000, .health)]
        model.change { book throws(BookProblem) in
            for week in 0..<30 {
                let day = model.today.adding(days: -week * 7 - week % 5)
                for (place, shop) in shops.enumerated() where (week + place) % 3 != 0 {
                    try book.spend(model.entry(Money(minor: shop.1 + week % 4 * 9_000), reason: shop.0, on: day.adding(days: -place)), on: shop.2)
                }
                if week % 4 == 0 { try book.earn(model.entry(Money(minor: 700_000 + week * 10_000), reason: "Salary", on: day)) }
            }
        }
    }

    private static func fill(_ model: AppModel) async {
        let today = model.today
        let isPayday = sheet == "split"
        let loans = [
            Loan(direction: .lent, person: "Sam", reason: "Train ticket", day: today.adding(days: 6), createdOn: today),
            Loan(direction: .borrowed, person: "Noor", reason: "", day: nil, createdOn: today),
        ]
        model.change { book throws(BookProblem) in
            let day = isPayday ? today : today.adding(days: 12)
            try book.setSalary(Money(minor: 4_500_000), reason: "Salary", dayOfMonth: day.day, after: today.adding(days: isPayday ? -1 : 0))
            for loan in loans { try book.add(loan, of: model.entry(Money(minor: 120_000))) }
            try book.add(Schedule(kind: .expense(.home), amount: Money(minor: 1_400_000), reason: "Rent", cadence: .monthly, start: today.adding(days: 5)))
            book.setLimit(Money(minor: 300_000), for: .eatingOut)
        }
        let things: [(String, String, UIColor, String, Int, Int, Int?, Int)] = [
            ("Tent", "tent.fill", .systemGreen, "To sleep outside more often this year.", 12_400, 12_400, nil, 20),
            ("Desk lamp", "lamp.desk.fill", .systemOrange, "The room is too dark to read in after four.", 3_200, 640, nil, 9),
            ("Backpack", "backpack.fill", .systemBlue, "One bag for work and weekends.", 6_800, 1_500, 40, 3),
            ("Running shoes", "shoe.fill", .systemRed, "My old pair has worn through, and the 10k is in spring.", 8_500, 5_100, 17, 2),
        ]
        for (name, symbol, colour, reason, price, held, days, age) in things {
            let config = UIImage.SymbolConfiguration(pointSize: 300)
            let image = UIImage(systemName: symbol, withConfiguration: config)?.withTintColor(colour, renderingMode: .alwaysOriginal)
            // Real photos show the look better, but are not ours to publish, so they are copied to the phone by hand.
            let real = try? Data(contentsOf: .documentsDirectory.appending(path: "\(name).png"))
            let data = real ?? image?.pngData() ?? Data()
            let photo = try? await model.shelf.add(LiftedPhoto(jpeg: data, cutout: data, objectFrame: nil))
            let plan = Plan(
                name: name, price: Money(minor: price * 100), reason: reason, day: days.map { today.adding(days: $0) },
                photos: photo.map { [$0] } ?? [], createdOn: today.adding(days: -age)
            )
            let spent = model.entry(Money(minor: price * 9), reason: "Lunch with the team", on: today.adding(days: -age))
            model.change { book throws(BookProblem) in
                try book.add(plan)
                try book.setAside(model.entry(Money(minor: held * 100)), for: plan.id)
                try book.spend(spent, on: name == "Tent" ? .groceries : .eatingOut)
                if name == "Tent" { try book.buy(plan.id, paying: model.entry(Money(minor: 1_190_000))) }
            }
        }
        model.wake()
    }
}
#endif
