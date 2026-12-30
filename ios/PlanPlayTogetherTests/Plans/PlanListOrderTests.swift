import Foundation
import Testing
@testable import PlanPlayTogether

/// The app's copy of the server's list order (used to place a new plan) must match the server: these are the same
/// plans and expectations as the backend's `PlanListOrderIT`.
struct PlanListOrderTests {
    private static let today = CalendarDate("2030-06-15")!

    private static func plan(_ id: String, _ start: String, _ end: String) -> PlanSummary {
        PlanSummary(
            id: id, title: id, destination: nil, startDate: CalendarDate(start)!, endDate: CalendarDate(end)!,
            currency: "EUR", coverUrl: nil, memberAvatars: [], memberCount: 1, unread: .zero,
            myNetBalance: .zero("EUR"))
    }

    private static let plans = [
        plan("past-old", "2030-01-01", "2030-01-03"),
        plan("past-yesterday", "2030-06-10", "2030-06-14"),
        plan("ongoing", "2030-06-10", "2030-06-20"),
        plan("ongoing-today", "2030-06-15", "2030-06-15"),
        plan("upcoming-tomorrow", "2030-06-16", "2030-06-18"),
        plan("tie-a", "2030-07-01", "2030-07-02"),
        plan("tie-b", "2030-07-01", "2030-07-02"),
        plan("upcoming-later", "2030-09-01", "2030-09-05"),
    ].shuffled()

    private func listed(_ sort: PlanListSort, _ status: PlanStatusFilter = .all, today: CalendarDate = Self.today) -> [String] {
        let order = PlanListOrder(sort: sort, status: status, today: today)
        return Self.plans.filter(order.includes).sorted(by: order.isOrdered).map(\.id)
    }

    @Test func smartIsOngoingAndUpcomingSoonestFirstThenPastMostRecentFirst() {
        #expect(listed(.smart) == [
            "ongoing", "ongoing-today", "upcoming-tomorrow", "tie-a", "tie-b", "upcoming-later", "past-yesterday",
            "past-old",
        ])
    }

    @Test func oldestAndNewestFirstGoByStartDate() {
        #expect(listed(.oldestFirst) == [
            "past-old", "past-yesterday", "ongoing", "ongoing-today", "upcoming-tomorrow", "tie-a", "tie-b",
            "upcoming-later",
        ])
        #expect(listed(.newestFirst) == [
            "upcoming-later", "tie-a", "tie-b", "upcoming-tomorrow", "ongoing-today", "ongoing", "past-yesterday",
            "past-old",
        ])
    }

    @Test func statusComparesWholeDays() {
        #expect(listed(.smart, .ongoing) == ["ongoing", "ongoing-today"])
        #expect(listed(.smart, .upcoming) == ["upcoming-tomorrow", "tie-a", "tie-b", "upcoming-later"])
        #expect(listed(.smart, .past) == ["past-yesterday", "past-old"])
        #expect(listed(.oldestFirst, .past) == ["past-old", "past-yesterday"])

        let tomorrow = CalendarDate("2030-06-16")!
        #expect(listed(.smart, .ongoing, today: tomorrow) == ["ongoing", "upcoming-tomorrow"])
        #expect(listed(.smart, .past, today: tomorrow) == ["ongoing-today", "past-yesterday", "past-old"])
    }

    @Test func todayIsTheLocalCalendarDay() {
        // 23:30 in Munich on 15 June is already the 16th in UTC: the plan's "today" is still the 15th.
        let munich = TimeZone(identifier: "Europe/Berlin")!
        let lateEvening = ISO8601DateFormatter().date(from: "2030-06-15T21:30:00Z")!
        #expect(CalendarDate(lateEvening, timeZone: munich) == Self.today)
    }

    @Test func sendsSortStatusAndTodayToTheServer() {
        let order = PlanListOrder(sort: .newestFirst, status: .upcoming, today: Self.today)

        #expect(order.queryItems == [
            URLQueryItem(name: "sort", value: "NEWEST_FIRST"), URLQueryItem(name: "status", value: "UPCOMING"),
            URLQueryItem(name: "today", value: "2030-06-15"),
        ])
        #expect(PlanEndpoints.plans(PageRequest(cursor: "c1"), order: order).query
            == PageRequest(cursor: "c1").queryItems + order.queryItems)
    }
}
