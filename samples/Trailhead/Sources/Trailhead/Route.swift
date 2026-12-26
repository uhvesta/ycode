import Foundation

public struct Waypoint: Codable, Hashable, Sendable {
    public var latitude: Double
    public var longitude: Double
    public var elevation: Double
}

public struct Route: Codable, Identifiable, Sendable {
    public let id: UUID
    public var name: String
    public var waypoints: [Waypoint]
}
