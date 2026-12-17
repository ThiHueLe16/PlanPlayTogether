/// What a plan's screens (detail, invites, settings) need to reach the server.
struct PlanScreenRepositories: Sendable {
    let plans: any PlansRepository
    let invites: any InvitesRepository
    let settings: any PlanSettingsRepository
    let uploader: any MediaUploader

    static let preview = PlanScreenRepositories(
        plans: PreviewPlansRepository(), invites: PreviewInvitesRepository(),
        settings: PreviewPlanSettingsRepository(), uploader: PreviewMediaUploader())
}
