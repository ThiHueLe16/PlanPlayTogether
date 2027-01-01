import Foundation
import Testing
@testable import PlanPlayTogether

/// Guests: people added by name, without an account yet (contract §6 "Guests").
@MainActor
struct GuestMembersTests {
    private var carla: PlanMember { PlanFixtures.guest }

    private func makeViewModel(
        plan: PlanDetail = PlanFixtures.lisbonDetail,
        members: [PlanMember] = PlanFixtures.members + [PlanFixtures.guest],
        settings: MockPlanSettingsRepository = MockPlanSettingsRepository(),
        me: String? = PlanFixtures.anna.id
    ) -> PlanSettingsViewModel {
        PlanSettingsViewModel(
            plan: plan, settings: settings,
            plans: MockPlansRepository(
                onPlan: { _ throws(APIError) in plan }, onMembers: { _ throws(APIError) in members }),
            currentUser: MockCurrentUser(id: me), onChanged: { _ in }, onExit: { _ in })
    }

    // MARK: Decoding

    @Test func theServerSendsIsGuestOnlyForGuests() throws {
        let decoder = JSONDecoder()
        let guest = try decoder.decode(UserSummary.self, from: Data(
            #"{"id":"g-1","displayName":"Anna","isFormerMember":false,"isGuest":true}"#.utf8))
        let regular = try decoder.decode(UserSummary.self, from: Data(
            #"{"id":"u-1","handle":"ben","displayName":"Ben","isFormerMember":false}"#.utf8))

        #expect(guest.isGuest)
        #expect(guest.handle == nil)
        #expect(!regular.isGuest)
    }

    // MARK: Who may do what

    @Test func guestsAreNeitherHandedThePlanNorRemovedLikeMembers() async {
        let viewModel = makeViewModel()
        await viewModel.load()

        #expect(!viewModel.otherMembers.contains { $0.user.isGuest })
        #expect(viewModel.otherMembers.map(\.id) == ["u-ben", "u-maya", "u-new"])
    }

    @Test func theOwnerAndWhoeverAddedTheGuestManageIt() async {
        let owner = makeViewModel(me: "u-someone")
        await owner.load()
        #expect(owner.canManage(carla))
        #expect(!owner.canManage(PlanFixtures.members[1]), "a real member is no guest")

        let memberPlan = PlanSettingsFixtures.plan(myRole: .member)
        let adder = makeViewModel(plan: memberPlan, me: PlanFixtures.anna.id)
        await adder.load()
        #expect(adder.canManage(carla))

        let other = makeViewModel(plan: memberPlan, me: "u-ben")
        await other.load()
        #expect(!other.canManage(carla))
    }

    @Test func withOnlyGuestsLeftLeavingDeletesThePlan() async {
        let viewModel = makeViewModel(members: [PlanFixtures.members[0], PlanFixtures.guest])
        await viewModel.load()

        #expect(viewModel.isLastMember)
        #expect(!viewModel.mustTransferBeforeLeaving)
        #expect(viewModel.leaveImpact.contains("Only guests are left"))
    }

    // MARK: Changes

    @Test func addingAGuestShowsThemAtOnce() async {
        let settings = MockPlanSettingsRepository()
        let viewModel = makeViewModel(members: PlanFixtures.members, settings: settings)
        await viewModel.load()

        let problem = await viewModel.addGuest(named: "  Dora ")

        #expect(problem == nil)
        #expect(settings.calls.guestsAdded == ["Dora"])
        #expect(viewModel.members.value?.last?.user.displayName == "Dora")
        #expect(viewModel.members.value?.last?.user.isGuest == true)
    }

    @Test func aRefusedNameStaysInTheSheet() async {
        let settings = MockPlanSettingsRepository(
            onAddGuest: { _ throws(APIError) in throw ServerErrors.invalidField("displayName") })
        let viewModel = makeViewModel(settings: settings)
        await viewModel.load()

        let problem = await viewModel.addGuest(named: "x")

        #expect(problem == "Enter a name of up to 60 characters.")
        #expect(viewModel.members.value?.count == PlanFixtures.members.count + 1)
    }

    @Test func renamingReplacesTheGuest() async {
        let settings = MockPlanSettingsRepository()
        let viewModel = makeViewModel(settings: settings)
        await viewModel.load()

        let problem = await viewModel.rename(carla, to: "Carla M.")

        #expect(problem == nil)
        #expect(settings.calls.guestRenames == ["g-carla=Carla M."])
        #expect(viewModel.members.value?.first { $0.id == "g-carla" }?.user.displayName == "Carla M.")
    }

    @Test func aGuestInExpensesStays() async {
        let settings = MockPlanSettingsRepository(onRemoveGuest: { _ throws(APIError) in
            throw ServerErrors.make(.guestInUse, status: 409, details: .object(["expenseCount": .number(2)]))
        })
        let viewModel = makeViewModel(settings: settings)
        await viewModel.load()

        await viewModel.removeGuest(carla)

        #expect(viewModel.problem == "Carla is in 2 expenses. Take them out of those first.")
        #expect(viewModel.members.value?.contains { $0.id == "g-carla" } == true)
    }

    @Test func removingAGuestDropsThem() async {
        let settings = MockPlanSettingsRepository()
        let viewModel = makeViewModel(settings: settings)
        await viewModel.load()

        await viewModel.removeGuest(carla)

        #expect(settings.calls.guestRemovals == ["g-carla"])
        #expect(viewModel.members.value?.contains { $0.id == "g-carla" } == false)
    }

    // MARK: From the plan screen

    @Test func thePlanScreenAddsAGuestToItsMembersList() async {
        let settings = MockPlanSettingsRepository()
        var reloads = 0
        let plans = MockPlansRepository(onPlan: { _ throws(APIError) in PlanFixtures.lisbonDetail })
        let viewModel = PlanDetailViewModel(
            planId: PlanFixtures.lisbon.id, repository: plans, settings: settings, onLoaded: { _ in reloads += 1 })
        #expect(!viewModel.canAddGuests, "not before the members are there")
        await viewModel.load()
        #expect(viewModel.canAddGuests)
        let before = reloads

        let problem = await viewModel.addGuest(named: " Dora ")

        #expect(problem == nil)
        #expect(settings.calls.guestsAdded == ["Dora"])
        #expect(viewModel.members.value?.last?.user.displayName == "Dora")
        #expect(reloads > before, "the member count is refreshed")
    }

    @Test func thePlanScreenKeepsARefusedNameInTheSheet() async {
        let settings = MockPlanSettingsRepository(
            onAddGuest: { _ throws(APIError) in throw ServerErrors.invalidField("displayName") })
        let viewModel = PlanDetailViewModel(
            planId: PlanFixtures.lisbon.id, repository: MockPlansRepository(), settings: settings)
        await viewModel.load()

        #expect(await viewModel.addGuest(named: "x") == "Enter a name of up to 60 characters.")
        #expect(viewModel.members.value == PlanFixtures.members)
    }

    @Test func withoutSettingsThePlanScreenOffersNoGuests() async {
        let viewModel = PlanDetailViewModel(planId: PlanFixtures.lisbon.id, repository: MockPlansRepository())
        await viewModel.load()
        #expect(!viewModel.canAddGuests)
    }

    // MARK: Settling up

    @Test func settlingUpWithAGuestWaitsUntilTheyJoin() async {
        let guest = UserSummary(id: "g-carla", displayName: "Carla", isGuest: true)
        let repository = MockSettlementsRepository(onPair: { _ throws(APIError) in
            PairwiseBalance(with: guest, net: SettlementFixtures.eur(-500), items: [])
        })
        let viewModel = PairwiseBalanceViewModel(
            context: SettlementFixtures.context, counterparty: guest,
            services: SettlementTestData.services(repository: repository))

        await viewModel.load()

        #expect(viewModel.owed == SettlementFixtures.eur(500))
        #expect(!viewModel.canSettleUp)
        #expect(viewModel.settleUpBlocker == "Carla hasn't joined yet. Invite them to settle up.")
    }
}
