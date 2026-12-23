import AsideCore

extension AsideCore.Category {
    var symbol: String {
        switch self {
        case .groceries: "cart"
        case .eatingOut: "fork.knife"
        case .transport: "car"
        case .home: "house"
        case .bills: "bolt"
        case .health: "cross.case"
        case .fun: "gamecontroller"
        case .clothes: "tshirt"
        case .gifts: "gift"
        case .other: "bag"
        }
    }
}

extension Move {
    var symbol: String {
        switch kind {
        case .income: "arrow.down.left"
        case .expense(let category): category.symbol
        case .setAside: "arrow.down.to.line"
        case .putBack: "arrow.uturn.backward"
        case .purchase: "checkmark"
        case .loanOut, .loanIn, .borrowed, .repaid: "person"
        case .correction: "equal"
        }
    }
}

extension Plan {
    /// What stands in for a photo, guessed from the name.
    static func symbol(for name: String) -> String {
        let known: [(String, [String])] = [
            ("laptopcomputer", ["laptop", "macbook", "notebook"]), ("desktopcomputer", ["pc", "computer", "desktop", "imac", "monitor"]),
            ("iphone", ["phone", "iphone", "samsung", "pixel"]), ("applewatch", ["watch"]), ("headphones", ["headphone", "headphones", "earbuds", "airpods"]),
            ("camera", ["camera"]), ("tv", ["tv", "television"]), ("gamecontroller", ["game", "games", "playstation", "ps5", "xbox", "console"]),
            ("car", ["car"]), ("bicycle", ["bike", "bicycle"]), ("airplane", ["trip", "flight", "travel", "holiday", "vacation"]),
            ("house", ["house", "home", "apartment"]), ("sofa", ["sofa", "couch"]), ("chair", ["chair"]), ("bed.double", ["bed", "mattress"]), ("lamp.desk", ["lamp"]),
            ("shoe", ["shoe", "shoes", "sneakers", "boots", "nike"]), ("tshirt", ["shirt", "clothes", "jacket", "suit", "dress"]), ("eyeglasses", ["glasses", "sunglasses"]),
            ("backpack", ["backpack"]), ("handbag", ["bag", "handbag"]), ("book", ["book", "books"]), ("graduationcap", ["school", "course", "university"]),
            ("guitars", ["guitar"]), ("gift", ["gift", "present"]), ("tent", ["tent"]),
        ]
        let words = Set(name.lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init))
        return known.first { !words.isDisjoint(with: $0.1) }?.0 ?? "shippingbox"
    }
}
