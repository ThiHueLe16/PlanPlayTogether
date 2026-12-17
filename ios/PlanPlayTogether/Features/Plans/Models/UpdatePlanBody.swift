/// Body of `PATCH /plans/{planId}`: the `version` it is based on plus only the fields that changed (contract §1, §6).
struct UpdatePlanBody: Encodable, Hashable, Sendable {
    let version: Int
    var title: PatchValue<String> = .unchanged
    var description: PatchValue<String> = .unchanged
    var destination: PatchValue<String> = .unchanged
    var startDate: PatchValue<CalendarDate> = .unchanged
    var endDate: PatchValue<CalendarDate> = .unchanged
    var currency: PatchValue<String> = .unchanged
    /// An id replaces the cover, `.clear` removes it.
    var coverMediaId: PatchValue<String> = .unchanged

    private enum CodingKeys: String, CodingKey {
        case version, title, description, destination, startDate, endDate, currency, coverMediaId
    }

    init(version: Int) {
        self.version = version
    }

    /// What turns `plan` into `draft` (already valid), plus the cover change.
    init(from plan: PlanDetail, to draft: PlanDraft, cover: PatchValue<String> = .unchanged) {
        version = plan.version
        title = .change(from: plan.title, to: draft.normalizedTitle)
        description = .change(from: plan.description, to: draft.normalizedDescription)
        destination = .change(from: plan.destination, to: draft.normalizedDestination)
        startDate = .change(from: plan.startDate, to: draft.startDate)
        endDate = .change(from: plan.endDate, to: draft.endDate)
        currency = .change(from: plan.currency, to: draft.currency)
        coverMediaId = cover
    }

    /// The draft fields this body changes (the cover isn't one).
    var changedFields: Set<PlanField> {
        let fields: [(PlanField, Bool)] = [
            (.title, title.isUnchanged), (.description, description.isUnchanged),
            (.destination, destination.isUnchanged), (.startDate, startDate.isUnchanged),
            (.endDate, endDate.isUnchanged), (.currency, currency.isUnchanged),
        ]
        return Set(fields.filter { !$0.1 }.map(\.0))
    }

    /// Nothing but the version: sending it would change nothing.
    var isEmpty: Bool {
        [title, description, destination, currency, coverMediaId].allSatisfy(\.isUnchanged)
            && startDate.isUnchanged && endDate.isUnchanged
    }

    func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(version, forKey: .version)
        try container.encode(title, forKey: .title)
        try container.encode(description, forKey: .description)
        try container.encode(destination, forKey: .destination)
        try container.encode(startDate, forKey: .startDate)
        try container.encode(endDate, forKey: .endDate)
        try container.encode(currency, forKey: .currency)
        try container.encode(coverMediaId, forKey: .coverMediaId)
    }
}
