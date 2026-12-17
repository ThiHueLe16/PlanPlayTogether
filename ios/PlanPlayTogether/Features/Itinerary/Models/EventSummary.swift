import Foundation

/// An event as the itinerary lists it (contract §7 `EventSummary`).
struct EventSummary: Decodable, Hashable, Sendable, Identifiable {
    let id: String
    /// `nil`: in Ideas, not on a day yet.
    let dayDate: CalendarDate?
    let startTime: ClockTime?
    let endTime: ClockTime?
    let title: String
    let placeName: String?
    let address: String?
    /// Exact as sent (rounded to 6 decimals by the server); only for maps.
    let lat: Decimal?
    let lng: Decimal?
    let linkCount: Int
    let photoCount: Int
    /// Sum of the event's expenses in the plan currency; `nil` when it has none.
    let expenseTotal: Money?
    /// ACTIVE members going (all of them when `everyoneGoing`).
    let attendeeCount: Int
    let everyoneGoing: Bool
    let version: Int

    /// Apple Maps at the coordinates, else a search for the place and address; `nil` without either.
    var mapsURL: URL? {
        var components = URLComponents(string: "https://maps.apple.com/")
        let name = [placeName, address].compactMap { $0 }.joined(separator: ", ")
        if let lat, let lng {
            components?.queryItems = [URLQueryItem(name: "ll", value: "\(Self.sixDecimals(lat)),\(Self.sixDecimals(lng))")]
            if !name.isEmpty { components?.queryItems?.append(URLQueryItem(name: "q", value: name)) }
        } else if !name.isEmpty {
            components?.queryItems = [URLQueryItem(name: "q", value: name)]
        } else {
            return nil
        }
        return components?.url
    }

    /// The server keeps 6 decimals; decoding may pass through a `Double` and add noise beyond them.
    private static func sixDecimals(_ value: Decimal) -> Decimal {
        var value = value
        var rounded = Decimal()
        NSDecimalRound(&rounded, &value, 6, .plain)
        return rounded
    }
}
