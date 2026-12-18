import SwiftUI
import Testing
@testable import PlanPlayTogether

@MainActor
struct PlanNavigationTests {
    @Test func linksAndRoutesStackOnOnePath() {
        let navigation = PlanNavigation()

        navigation.push(PlanRoute.plan(id: "p1", preloaded: nil))
        navigation.push(PlanSectionRoute.itinerary)
        navigation.open(.eventExpenses(eventId: "ev-1", eventTitle: "Dinner"))

        #expect(navigation.path.count == 3)
    }

    @Test func goingHomeEmptiesThePath() {
        let navigation = PlanNavigation()
        navigation.push(PlanRoute.plan(id: "p1", preloaded: nil))
        navigation.open(.expense(id: "e1"))

        navigation.popToRoot()

        #expect(navigation.path.isEmpty)
    }

    @Test func onlyProvidedLinksAreOffered() {
        var links = PlanLinks()
        links.expense = { _, _ in AnyView(EmptyView()) }

        #expect(links.offers(.expense(id: "e1")))
        #expect(!links.offers(.event(id: "ev-1")))
        #expect(!links.offers(.eventExpenses(eventId: "ev-1", eventTitle: "Dinner")))
        #expect(!links.offers(.balanceWith(user: UserSummary(id: "u-1"))))
        #expect(!links.offers(.payments))
    }

    @Test func balancesAndPaymentsAreOfferedOnceProvided() {
        var links = PlanLinks()
        links.balanceWith = { _, _ in AnyView(EmptyView()) }
        links.payments = { _ in AnyView(EmptyView()) }

        #expect(links.offers(.balanceWith(user: UserSummary(id: "u-1"))))
        #expect(links.offers(.payments))
        #expect(!links.offers(.expense(id: "e1")))
    }

    @Test func theBalanceLinkHandsOverItsPerson() {
        var links = PlanLinks()
        let opened = OpenedUser()
        links.balanceWith = { _, user in
            opened.user = user
            return AnyView(EmptyView())
        }

        _ = links.view(for: .balanceWith(user: UserSummary(id: "u-maya", displayName: "Maya")), in: ExpenseFixtures.context)

        #expect(opened.user?.id == "u-maya")
    }

    @MainActor
    private final class OpenedUser {
        var user: UserSummary?
    }
}
