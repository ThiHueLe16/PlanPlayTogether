import Foundation
import Observation

/// The event form, for a new event or an edit. An edit sends only what changed, with the version it started
/// from; when someone else changed the event meanwhile, their version is taken and the user's edits kept on top.
@MainActor
@Observable
final class EventFormViewModel {
    var draft: EventDraft {
        didSet { clearServerProblems(changedFrom: oldValue) }
    }
    let context: PlanContext
    /// The event as the form last loaded it (edit only): what the changes are measured against.
    private(set) var event: EventDetail?
    /// To choose who's going (new events only).
    private(set) var members: AsyncState<[PlanMember]> = .idle
    private(set) var isSaving = false
    private(set) var saveProblem: String?
    private(set) var conflictNotice: String?
    private(set) var showsValidation = false
    private(set) var serverProblems: [EventField: String] = [:]

    @ObservationIgnored private let repository: any ItineraryRepository
    @ObservationIgnored private let onSaved: @MainActor (EventDetail) async -> Void

    init(
        mode: EventFormMode,
        context: PlanContext,
        repository: any ItineraryRepository,
        onSaved: @escaping @MainActor (EventDetail) async -> Void
    ) {
        self.context = context
        self.repository = repository
        self.onSaved = onSaved
        switch mode {
        case .create(let dayDate):
            draft = EventDraft(dayDate: dayDate)
        case .edit(let event):
            self.event = event
            draft = EventDraft(event: event)
        }
    }

    var isEditing: Bool { event != nil }
    var canSave: Bool { !isSaving }

    var hasChanges: Bool {
        guard let event else { return draft != EventDraft(dayDate: draft.dayDate) }
        return !UpdateEventBody(from: event, to: draft).isEmpty
    }

    func problem(for field: EventField) -> String? {
        serverProblems[field] ?? (showsValidation ? currentProblems[field] : nil)
    }

    /// The draft's own problems; an edited event's current day stays acceptable.
    private var currentProblems: [EventField: String] {
        draft.problems(planDays: context.days, keptDay: event?.summary.dayDate)
    }

    /// The days to choose from: the plan's, plus the day the event is on if this screen doesn't know it.
    var selectableDays: [CalendarDate] {
        guard let day = event?.summary.dayDate, !context.days.contains(day) else { return context.days }
        return (context.days + [day]).sorted()
    }

    // MARK: Editing

    /// A start time set or taken away; without one there can be no end time.
    func setStartTime(_ time: ClockTime?) {
        draft.startTime = time
        if time == nil { draft.endTime = nil }
    }

    func addLink() {
        guard draft.links.count < EventDraft.maxLinks else { return }
        draft.links.append(EventLinkDraft())
    }

    func removeLink(id: UUID) {
        draft.links.removeAll { $0.id == id }
    }

    var canAddLink: Bool { draft.links.count < EventDraft.maxLinks }

    /// Who's going, on a new event: tapping a member adds or takes them out.
    func toggleAttendee(_ userId: String) {
        let ids = members.value?.map(\.id) ?? []
        draft.attendees = draft.attendees.toggling(userId, among: ids)
    }

    /// Turning "everyone" off lists all members to start from; not before they are known (that would be nobody).
    func setEveryoneGoing(_ everyone: Bool) {
        if everyone {
            draft.attendees = .everyone
        } else if let members = members.value {
            draft.attendees = .only(Set(members.map(\.id)))
        }
    }

    func loadMembers() async {
        guard !isEditing else { return }
        if members.value == nil { members = .loading }
        do {
            members = .loaded(try await repository.members(planId: context.planId))
        } catch {
            guard members.value == nil, let presentation = ErrorPresentation(error) else { return }
            members = .failed(presentation)
        }
    }

    // MARK: Saving

    func save() async {
        guard canSave else { return }
        showsValidation = true
        saveProblem = nil
        guard currentProblems.isEmpty else { return }
        isSaving = true
        defer { isSaving = false }

        if let event {
            await saveEdit(of: event)
        } else {
            await saveNew()
        }
    }

    private func saveNew() async {
        guard let body = draft.createBody(planDays: context.days) else { return }
        do {
            let created = try await repository.createEvent(planId: context.planId, body)
            await onSaved(created)
        } catch {
            await show(error)
        }
    }

    private func saveEdit(of event: EventDetail) async {
        let body = UpdateEventBody(from: event, to: draft)
        guard !body.isEmpty else {
            await onSaved(event)
            return
        }
        do {
            let updated = try await repository.updateEvent(id: event.id, body)
            conflictNotice = nil
            await onSaved(updated)
        } catch where error.code == .versionConflict {
            await rebaseOnLatest(of: event)
        } catch {
            await show(error)
        }
    }

    /// Someone saved the event first: their version becomes the base, the fields this form really changes keep
    /// the user's values, and the user checks and saves again.
    private func rebaseOnLatest(of event: EventDetail) async {
        let latest: EventDetail
        do {
            latest = try await repository.event(id: event.id)
        } catch {
            saveProblem = error.code == .eventNotFound
                ? String(localized: "This event was deleted meanwhile.")
                : String(localized: "Someone else changed this event meanwhile, and it couldn't be reloaded. Try again.")
            return
        }
        var merged = EventDraft(event: latest)
        for field in UpdateEventBody(from: event, to: draft).changedFields {
            merged.take(field, from: draft)
        }
        self.event = latest
        draft = merged
        conflictNotice = String(localized: "Someone else changed this event meanwhile. The form now shows their version with your changes on top: check it and save again.")
    }

    private func clearServerProblems(changedFrom old: EventDraft) {
        let changed = draft.changedFields(from: old)
        for field in changed {
            serverProblems[field] = nil
        }
        if changed.contains(.startTime) { serverProblems[.endTime] = nil }
        if changed.contains(.links) {
            serverProblems = serverProblems.filter { field, _ in
                if case .link = field { return false }
                return true
            }
        }
    }

    private func show(_ error: APIError) async {
        guard let server = error.serverError else {
            saveProblem = ErrorPresentation(error)?.message
            return
        }
        switch server.code {
        case .validationFailed where !server.fieldErrors.isEmpty:
            for fieldError in server.fieldErrors {
                if let field = field(named: fieldError.field) {
                    serverProblems[field] = fieldError.message
                } else {
                    saveProblem = server.message
                }
            }
        case .eventOutsidePlanDates:
            serverProblems[.dayDate] = String(localized: "This day isn't part of the plan any more. Pick another one, or Ideas.")
        case .participantNotMember:
            serverProblems[.attendees] = String(localized: "Some of the people picked are no longer members.")
            await reloadMembersDroppingFormer()
        case .eventNotFound:
            saveProblem = String(localized: "This event was deleted meanwhile.")
        case .notPlanMember, .planNotFound:
            saveProblem = String(localized: "This plan was deleted, or you're no longer a member.")
        default:
            saveProblem = ErrorPresentation(error)?.message
        }
    }

    /// The form field a server `fieldErrors` entry names: `links[2].url` is the third link row that was sent.
    private func field(named name: String) -> EventField? {
        switch name {
        case "title": return .title
        case "dayDate": return .dayDate
        case "startTime": return .startTime
        case "endTime": return .endTime
        case "placeName": return .placeName
        case "address": return .address
        case "notes": return .notes
        case "links": return .links
        case "attendeeIds": return .attendees
        default:
            guard name.hasPrefix("links["), let close = name.firstIndex(of: "]"),
                  let index = Int(name[name.index(name.startIndex, offsetBy: 6)..<close]) else { return nil }
            let rows = draft.sentLinkRows
            return rows.indices.contains(index) ? .link(rows[index].id) : .links
        }
    }

    private func reloadMembersDroppingFormer() async {
        do {
            let fresh = try await repository.members(planId: context.planId)
            members = .loaded(fresh)
            if case .only(let ids) = draft.attendees {
                let active = Set(fresh.map(\.id))
                let problem = serverProblems[.attendees]
                draft.attendees = .only(ids.intersection(active))
                serverProblems[.attendees] = problem   // keep saying why the list changed
            }
        } catch {
            // The problem stays shown; the user can pick again.
        }
    }
}
