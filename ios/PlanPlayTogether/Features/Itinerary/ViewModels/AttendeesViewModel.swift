import Foundation
import Observation

/// "Who's going" to one event: everyone, or exactly the people picked.
@MainActor
@Observable
final class AttendeesViewModel {
    /// Reloaded when the sheet opens: the list replaces the whole one, so it starts from the newest.
    private(set) var event: EventDetail
    private(set) var members: AsyncState<[PlanMember]> = .idle
    private(set) var choice: AttendeeChoice
    private(set) var isSaving = false
    private(set) var saveProblem: String?

    @ObservationIgnored private let context: PlanContext
    @ObservationIgnored private let repository: any ItineraryRepository
    @ObservationIgnored private let onSaved: @MainActor (EventDetail) -> Void
    /// The user changed the choice: a reload no longer resets it.
    @ObservationIgnored private var isTouched = false

    init(
        event: EventDetail,
        context: PlanContext,
        repository: any ItineraryRepository,
        onSaved: @escaping @MainActor (EventDetail) -> Void
    ) {
        self.event = event
        self.context = context
        self.repository = repository
        self.onSaved = onSaved
        choice = event.summary.everyoneGoing ? .everyone : .only(Set(event.attendees.map(\.id)))
    }

    var isEveryone: Bool { choice == .everyone }

    /// Listed people who have left the plan: they stay on the event until the list is saved without them.
    var formerAttendees: [UserSummary] { event.attendees.filter(\.isFormerMember) }

    var hasChanges: Bool { savedChoice != initialChoice }

    func isGoing(_ member: PlanMember) -> Bool { choice.contains(member.id) }

    func load() async {
        if members.value == nil { members = .loading }
        if let fresh = try? await repository.event(id: event.id) {
            event = fresh
            if !isTouched { choice = initialChoice }
        }
        do {
            members = .loaded(try await repository.members(planId: context.planId))
        } catch {
            guard members.value == nil, let presentation = ErrorPresentation(error) else { return }
            members = .failed(presentation)
        }
    }

    func setEveryone(_ everyone: Bool) {
        guard !isSaving else { return }
        choice = everyone ? .everyone : .only(Set(activeIds))
        isTouched = true
        saveProblem = nil
    }

    func toggle(_ member: PlanMember) {
        guard !isSaving else { return }
        choice = choice.toggling(member.id, among: activeIds)
        isTouched = true
        saveProblem = nil
    }

    func save() async {
        guard !isSaving, members.value != nil else { return }
        isSaving = true
        defer { isSaving = false }
        saveProblem = nil
        do {
            let updated = try await repository.setAttendees(eventId: event.id, savedChoice)
            onSaved(updated)
        } catch where error.code == .participantNotMember {
            saveProblem = String(localized: "Someone picked has left the plan. The list was updated: check it and save again.")
            await load()
            if case .only(let ids) = choice { choice = .only(ids.intersection(activeIds)) }
        } catch {
            saveProblem = switch error.code {
            case .eventNotFound: String(localized: "This event was deleted meanwhile.")
            default: ErrorPresentation(error)?.message
            }
        }
    }

    private var activeIds: [String] { members.value?.map(\.id) ?? [] }

    /// Only ACTIVE members can be sent (a former member would be refused).
    private var savedChoice: AttendeeChoice {
        guard case .only(let ids) = choice, members.value != nil else { return choice }
        return .only(ids.intersection(activeIds))
    }

    /// As the event has it now, people who left included: saving without them is a change.
    private var initialChoice: AttendeeChoice {
        event.summary.everyoneGoing ? .everyone : .only(Set(event.attendees.map(\.id)))
    }
}
