import Foundation

/// Loads routes from a server and keeps the newest copy of each.
public actor RouteStore {
    public enum Failure: Error, Equatable {
        case offline
        case badStatus(Int)
        case notFound(UUID)
    }

    public protocol Transport: Sendable {
        func data(from url: URL) async throws -> (Data, Int)
    }

    private let base: URL
    private let transport: any Transport
    private var routes: [UUID: Route] = [:]
    private var inFlight: [UUID: Task<Route, Error>] = [:]

    public init(base: URL, transport: some Transport) {
        self.base = base
        self.transport = transport
    }

    // MARK: - Loading

    /// Returns the cached route, or fetches it once however many callers ask.
    public func route(_ id: UUID) async throws -> Route {
        if let cached = routes[id] {
            return cached
        }
        if let task = inFlight[id] {
            return try await task.value
        }
        let task = Task { try await fetch(id) }
        inFlight[id] = task
        defer { inFlight[id] = nil }

        let route = try await task.value
        routes[id] = route
        return route
    }

    private func fetch(_ id: UUID) async throws -> Route {
        let url = base.appending(path: "routes/\(id.uuidString)")
        let (data, status) = try await transport.data(from: url)
        switch status {
        case 200..<300:
            return try JSONDecoder().decode(Route.self, from: data)
        case 404:
            throw Failure.notFound(id)
        default:
            throw Failure.badStatus(status)
        }
    }

    // MARK: - Statistics

    /// Total climb in metres, ignoring dips smaller than `threshold`.
    public func climb(of id: UUID, threshold: Double = 2.5) -> Double? {
        guard let points = routes[id]?.waypoints, var low = points.first?.elevation else {
            return nil
        }
        var total = 0.0
        for point in points.dropFirst() {
            let gain = point.elevation - low
            if gain >= threshold {
                total += gain
                low = point.elevation
            } else if gain < 0 {
                low = point.elevation
            }
        }
        return total
    }
}
