public struct Spending: Equatable, Sendable {
    public enum Group: Hashable, Sendable {
        case category(Category)
        case plans
    }

    public struct Share: Equatable, Sendable {
        public let group: Group
        public let amount: Money
    }

    public let total: Money
    public let shares: [Share]
    public let byDay: [LocalDay: Money]
}

extension Spending {
    init(of moves: some Sequence<Move>) {
        var groups: [Group: Money] = [:], days: [LocalDay: Money] = [:]
        for move in moves {
            let group: Group
            switch move.kind {
            case .expense(let category): group = .category(category)
            case .purchase: group = .plans
            case .income, .setAside, .putBack, .correction, .loanOut, .loanIn, .borrowed, .repaid: continue
            }
            groups[group, default: .zero] += move.amount
            days[move.day, default: .zero] += move.amount
        }
        total = groups.values.total()
        shares = groups.map { Share(group: $0.key, amount: $0.value) }.sorted { ($0.amount, "\($1.group)") > ($1.amount, "\($0.group)") }
        byDay = days
    }
}

extension Book {
    /// Money that really left. Setting it aside does not count, because it is still yours.
    public func spending(from first: LocalDay, through last: LocalDay) -> Spending {
        Spending(of: moves.lazy.filter { $0.day >= first && $0.day <= last })
    }
}
