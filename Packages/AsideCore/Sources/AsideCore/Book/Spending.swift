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

extension Book {
    /// Money that really left. Setting it aside does not count, because it is still yours.
    public func spending(from first: LocalDay, through last: LocalDay) -> Spending {
        var groups: [Spending.Group: Money] = [:]
        var days: [LocalDay: Money] = [:]
        for move in moves where move.day >= first && move.day <= last {
            let group: Spending.Group
            switch move.kind {
            case .expense(let category): group = .category(category)
            case .purchase: group = .plans
            case .income, .setAside, .putBack, .correction, .loanOut, .loanIn, .borrowed, .repaid: continue
            }
            groups[group, default: .zero] += move.amount
            days[move.day, default: .zero] += move.amount
        }
        let shares = groups.map { Spending.Share(group: $0.key, amount: $0.value) }
        return Spending(
            total: groups.values.total(),
            shares: shares.sorted { ($0.amount, "\($1.group)") > ($1.amount, "\($0.group)") },
            byDay: days
        )
    }
}
