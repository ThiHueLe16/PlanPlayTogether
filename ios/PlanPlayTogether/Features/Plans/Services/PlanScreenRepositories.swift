/// What a plan's screens (detail, invites, settings) need to reach the server.
struct PlanScreenRepositories: Sendable {
    let plans: any PlansRepository
    let invites: any InvitesRepository
    let settings: any PlanSettingsRepository
    let uploader: any MediaUploader
    /// New messages and change signals, for the badges on the plan screen; `nil` in previews.
    var realtime: (any RealtimeClient)? = nil
    /// Who I am (who may rename or remove a guest); `nil` in previews.
    var currentUser: (any CurrentUserProvider)? = nil

    static let preview = PlanScreenRepositories(
        plans: PreviewPlansRepository(), invites: PreviewInvitesRepository(),
        settings: PreviewPlanSettingsRepository(), uploader: PreviewMediaUploader())
}
