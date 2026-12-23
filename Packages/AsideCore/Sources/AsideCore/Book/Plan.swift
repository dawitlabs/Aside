import Foundation

public struct Photo: Identifiable, Codable, Hashable, Sendable {
    public let id: UUID

    public init(id: UUID = UUID()) { self.id = id }
}

public struct Plan: Identifiable, Codable, Hashable, Sendable {
    public enum Status: Codable, Hashable, Sendable {
        case open
        case bought(LocalDay)
        case letGo(LocalDay)
    }

    public let id: UUID
    public var name: String
    public var price: Money
    public var reason: String
    /// The day to buy it. A goal with no deadline has none.
    public var day: LocalDay?
    public var photos: [Photo]
    public let createdOn: LocalDay
    public internal(set) var status: Status
    /// When its owner last said they still want it.
    public internal(set) var keptOn: LocalDay?

    public init(
        id: UUID = UUID(), name: String, price: Money, reason: String,
        day: LocalDay? = nil, photos: [Photo] = [], createdOn: LocalDay
    ) {
        self.id = id
        self.name = name
        self.price = price
        self.reason = reason
        self.day = day
        self.photos = photos
        self.createdOn = createdOn
        status = .open
    }

    public var isOpen: Bool { status == .open }

    /// The day to ask whether it is still wanted: after a week, then every 30 days.
    public var askAgainOn: LocalDay { keptOn?.adding(days: 30) ?? createdOn.adding(days: 7) }
}
