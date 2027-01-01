import Foundation
import Observation

/// One plan's screen: its details and members, and what's new in itinerary, chat and expenses (badges that follow
/// the plan live and clear when a section is opened).
@MainActor
@Observable
final class PlanDetailViewModel {
    let planId: String
    private(set) var detail: AsyncState<PlanDetail>
    private(set) var members: AsyncState<[PlanMember]> = .idle

    @ObservationIgnored private let repository: any PlansRepository
    /// Adding guests from the members list; `nil`: not offered (previews).
    @ObservationIgnored private let settings: (any PlanSettingsRepository)?
    @ObservationIgnored private let onUnavailable: @MainActor (String) -> Void
    @ObservationIgnored private let onLoaded: @MainActor (PlanDetail) -> Void
    @ObservationIgnored private let realtime: (any RealtimeClient)?
    @ObservationIgnored private let refresher = CoalescedRefresh()
    /// Seen markers go out one after the other; a reload waits for them, so it can't bring a cleared badge back.
    @ObservationIgnored private var pendingSeen: Task<Void, Never>?
    /// Bumped by every detail load and on leaving a section: an older answer that arrives later is dropped.
    @ObservationIgnored private var generation = 0
    /// Sections on screen right now: an answer the server gave before they were marked seen can't bring their badge
    /// back.
    @ObservationIgnored private var openSections: Set<PlanSectionRoute> = []

    /// What changes the badges, the balance or the members on this screen.
    static let refetchSignals: Set<PlanActivityType> = [
        .eventChanged, .expenseChanged, .balancesChanged, .settlementChanged, .memberChanged, .planDeleted,
    ]

    /// - Parameters:
    ///   - preloaded: shown at once (just created or joined) while the screen refreshes.
    ///   - onUnavailable: the plan is gone for me (deleted, or I'm no longer a member).
    ///   - onLoaded: fresher data for the plan's row in the list.
    ///   - realtime: new messages and change signals; without it the badges update on reload only.
    init(
        planId: String,
        preloaded: PlanDetail? = nil,
        repository: any PlansRepository,
        settings: (any PlanSettingsRepository)? = nil,
        realtime: (any RealtimeClient)? = nil,
        onUnavailable: @escaping @MainActor (String) -> Void = { _ in },
        onLoaded: @escaping @MainActor (PlanDetail) -> Void = { _ in }
    ) {
        self.planId = planId
        self.repository = repository
        self.settings = settings
        self.realtime = realtime
        self.onUnavailable = onUnavailable
        self.onLoaded = onLoaded
        detail = preloaded.map(AsyncState.loaded) ?? .idle
    }

    func load() async {
        async let detailDone: Void = refreshDetail()
        async let membersDone: Void = loadMembers()
        _ = await (detailDone, membersDone)
    }

    /// One detail load at a time, however many reasons arrive (a return, signals, messages).
    private func refreshDetail() async {
        await refresher.run { await self.loadDetail() }
    }

    /// A section was opened, or closed again: its badge clears at once, and on the server for itinerary and expenses
    /// (chat moves its own read marker). On the way back it is marked again — what came in meanwhile was seen there
    /// — and the plan reloads after that, for what is still new elsewhere.
    func viewed(_ route: PlanSectionRoute, leaving: Bool = false) {
        if leaving {
            openSections.remove(route)
            generation += 1   // answers from before this second marker may still count what was seen inside
        } else {
            openSections.insert(route)
        }
        if let plan = detail.value {
            let cleared = plan.with(unread: plan.unread.clearing(route))
            if cleared != plan {
                detail = .loaded(cleared)
                onLoaded(cleared)
            }
        }
        guard let section = PlanSeenSection(route) else {
            if leaving { Task { await self.refreshDetail() } }
            return
        }
        let previous = pendingSeen
        let repository = repository
        let planId = planId
        pendingSeen = Task {
            await previous?.value
            try? await repository.markSeen(planId: planId, section: section)   // a lost marker only keeps a badge
        }
        if leaving { Task { await self.refreshDetail() } }
    }

    /// Reloads when someone changes the plan or writes in the chat, and after every (re)subscription for what was
    /// missed meanwhile. Returns when the calling task is cancelled (the screen is covered or gone).
    func followActivity() async {
        guard let realtime else { return }
        await withTaskGroup(of: Void.self) { group in
            group.addTask { await self.follow(realtime, PlanTopics.activity(planId: self.planId), signals: true) }
            group.addTask { await self.follow(realtime, PlanTopics.messages(planId: self.planId), signals: false) }
        }
    }

    /// The first subscription needs no reload (the screen's own load runs alongside); a re-subscription does, for
    /// what was missed. Members reload only when they changed.
    private func follow(_ realtime: any RealtimeClient, _ topic: String, signals: Bool) async {
        let stream = await realtime.subscribe(topic)
        var subscribedBefore = false
        do {
            for try await event in stream {
                switch event {
                case .subscribed:
                    guard subscribedBefore else {
                        subscribedBefore = true
                        continue
                    }
                case .message(let data):
                    if signals {
                        guard let signal = PlanActivity.decode(data), Self.refetchSignals.contains(signal.type) else {
                            continue
                        }
                        if signal.type == .memberChanged {
                            Task { await self.loadMembers() }
                        }
                    }
                }
                // Not awaited: events keep being read, and a burst while loading costs one more load.
                Task { await self.refreshDetail() }
            }
        } catch {
            // Refused (no longer a member) or signed out: the next load says so.
        }
    }

    /// A fresher plan from its settings (an edit, a transfer, a removal).
    func apply(_ plan: PlanDetail) {
        detail = .loaded(plan)
        onLoaded(plan)
    }

    /// Any member may add a guest (contract §6), so everyone who sees the members list may.
    var canAddGuests: Bool { settings != nil && members.value != nil }

    /// - Returns: a problem to show in the name sheet, or `nil` when the guest was added (and is in the list).
    func addGuest(named name: String) async -> String? {
        guard let settings else { return nil }
        do {
            let guest = try await settings.addGuest(
                planId: planId, displayName: name.trimmingCharacters(in: .whitespacesAndNewlines))
            if let current = members.value {
                members = .loaded(current + [guest])   // at once; others see it through the member signal
            } else {
                await loadMembers()
            }
            await refreshDetail()   // the member count
            return nil
        } catch {
            return GuestNameProblem.message(for: error)
        }
    }

    func loadMembers() async {
        if members.value == nil { members = .loading }
        do {
            members = .loaded(try await repository.members(planId: planId))
        } catch {
            guard members.value == nil, let presentation = ErrorPresentation(error) else { return }
            members = .failed(presentation)
        }
    }

    private func loadDetail() async {
        await pendingSeen?.value
        generation += 1
        let started = generation
        if detail.value == nil { detail = .loading }
        do {
            let plan = try await repository.plan(id: planId)
            guard started == generation else { return }
            let shown = plan.with(unread: openSections.reduce(plan.unread) { $0.clearing($1) })
            detail = .loaded(shown)
            onLoaded(shown)
        } catch {
            guard started == generation else { return }
            if [.notPlanMember, .planNotFound, .planPurged].contains(error.code) {
                detail = .failed(ErrorPresentation(
                    title: String(localized: "Plan not available"),
                    message: String(localized: "This plan was deleted, or you're no longer a member."),
                    canRetry: false))
                onUnavailable(planId)
                return
            }
            // A preloaded plan stays on screen when only the refresh failed.
            guard detail.value == nil, let presentation = ErrorPresentation(error) else { return }
            detail = .failed(presentation)
        }
    }
}
