import Foundation
import Observation

/// A plan's itinerary: every day with its events, then the Ideas not on a day yet.
@MainActor
@Observable
final class ItineraryViewModel {
    let context: PlanContext
    private(set) var state: AsyncState<Itinerary> = .idle
    /// A failed refresh while the itinerary is shown: it stays, this says why it didn't update.
    private(set) var refreshProblem: String?
    /// Said after an event was deleted (alert).
    var notice: String?

    @ObservationIgnored private let repository: any ItineraryRepository
    @ObservationIgnored private let realtime: (any RealtimeClient)?
    @ObservationIgnored private let refresher = CoalescedRefresh()
    /// Bumped by every load: an older answer that arrives later is dropped.
    @ObservationIgnored private var generation = 0

    /// The signals that change what the itinerary shows (events, their expense totals, who's in the plan).
    static let refetchSignals: Set<PlanActivityType> = [.eventChanged, .expenseChanged, .memberChanged, .planDeleted]

    /// - Parameter realtime: change signals; without it the list only refreshes when asked.
    init(context: PlanContext, repository: any ItineraryRepository, realtime: (any RealtimeClient)? = nil) {
        self.context = context
        self.repository = repository
        self.realtime = realtime
    }

    func load() async {
        generation += 1
        let started = generation
        if state.value == nil { state = .loading }
        do {
            let itinerary = try await repository.itinerary(planId: context.planId)
            guard started == generation else { return }
            refreshProblem = nil
            state = .loaded(itinerary)
        } catch {
            guard started == generation else { return }
            if [.notPlanMember, .planNotFound, .planPurged].contains(error.code) {
                state = .failed(ErrorPresentation(
                    title: String(localized: "Plan not available"),
                    message: String(localized: "This plan was deleted, or you're no longer a member."),
                    canRetry: false))
                return
            }
            guard let presentation = ErrorPresentation(error) else { return }
            if state.value == nil {
                state = .failed(presentation)
            } else {
                refreshProblem = presentation.message
            }
        }
    }

    /// Refetches when someone changes the plan, and after every (re)subscription for what was missed meanwhile.
    /// Returns when the calling task is cancelled or the subscription is refused.
    func followActivity() async {
        guard let realtime else { return }
        let stream = await realtime.subscribe(PlanTopics.activity(planId: context.planId))
        do {
            for try await event in stream {
                switch event {
                case .subscribed:
                    // Even during the first load: its answer may predate the subscription (the older answer is
                    // dropped by the generation check).
                    break
                case .message(let data):
                    guard let signal = PlanActivity.decode(data), Self.refetchSignals.contains(signal.type) else { continue }
                }
                // Not awaited: signals keep being read, and a burst while loading costs one more load.
                Task { await refresher.run { await self.load() } }
            }
        } catch {
            // Refused (no longer a member) or signed out: the next load says so.
        }
    }

    /// The plan as the latest itinerary shows it: its days come from the server with every load, so a plan
    /// whose dates changed since this screen opened is not judged by the old ones.
    var currentContext: PlanContext {
        guard let days = state.value?.days.map(\.date), let first = days.first, let last = days.last else {
            return context
        }
        return PlanContext(
            planId: context.planId, title: context.title, currency: context.currency, startDate: first,
            endDate: last, days: days, myRole: context.myRole)
    }

    /// "Day 2" for the plan's second day.
    func dayNumber(of date: CalendarDate) -> Int? {
        currentContext.days.firstIndex(of: date).map { $0 + 1 }
    }

    /// Someone else deleted an event while it was open.
    func eventGone(id: String, title: String) async {
        notice = String(localized: "\u{201C}\(title)\u{201D} was deleted by someone else.")
        await load()
    }

    /// An event was deleted from its screen: gone from the list at once, then the list reloads.
    func eventDeleted(id: String, title: String, result: EventDeletionResult) async {
        if let itinerary = state.value {
            state = .loaded(Itinerary(
                days: itinerary.days.map { day in
                    ItineraryDay(date: day.date, events: day.events.filter { $0.id != id })
                },
                ideas: itinerary.ideas.filter { $0.id != id }))
        }
        notice = Self.deletionNotice(title: title, result: result)
        await load()
    }

    /// What happened to the event's expenses, when it had any.
    static func deletionNotice(title: String, result: EventDeletionResult) -> String? {
        switch (result.deletedExpenseCount, result.movedExpenseCount) {
        case (0, 0):
            return nil
        case (0, let moved):
            return String(localized: "\u{201C}\(title)\u{201D} was deleted. Its expenses (\(moved)) are now plan expenses.")
        case (let deleted, 0):
            return String(localized: "\u{201C}\(title)\u{201D} was deleted with its expenses (\(deleted)).")
        case (let deleted, let moved):
            return String(localized: "\u{201C}\(title)\u{201D} was deleted with \(deleted) of its expenses. \(moved) you may not delete are now plan expenses.")
        }
    }
}
