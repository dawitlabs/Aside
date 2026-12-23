import AsideCore
import Foundation
import Observation

/// Daily exchange rates, kept in a file so they also work offline.
@Observable
final class Exchange {
    enum Status { case idle, loading, failed }

    private(set) var rates: Rates?
    private(set) var status = Status.idle
    @ObservationIgnored private let file: URL
    @ObservationIgnored private var hasOpened = false

    static let provider = URL(string: "https://www.exchangerate-api.com")
    private static let source = URL(string: "https://open.er-api.com/v6/latest/USD")
    private static let freshFor: TimeInterval = 24 * 60 * 60 + 30 * 60

    init(file: URL) { self.file = file }

    func open() async {
        guard !hasOpened else { return }
        hasOpened = true
        let saved = await Self.read(file)
        if rates == nil { rates = saved }
    }

    func refresh() async {
        await open()
        guard status != .loading, rates.map({ Date.now.timeIntervalSince($0.updatedAt) > Self.freshFor }) ?? true else { return }
        status = .loading
        do {
            rates = try await Self.download(to: file)
            status = .idle
        } catch {
            status = .failed
        }
    }

    @concurrent
    private static func read(_ file: URL) async -> Rates? {
        (try? Data(contentsOf: file)).flatMap { try? Rates(response: $0) }
    }

    @concurrent
    private static func download(to file: URL) async throws -> Rates {
        guard let source = await source else { throw URLError(.badURL) }
        let request = URLRequest(url: source, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
        let (data, response) = try await URLSession(configuration: .ephemeral).data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        let rates = try Rates(response: data)
        try? data.write(to: file, options: .atomic)
        return rates
    }
}
