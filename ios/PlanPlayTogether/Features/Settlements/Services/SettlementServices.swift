/// What the payment screens need: the server, the socket for change signals, who I am, and proof uploads.
struct SettlementServices: Sendable {
    let repository: any SettlementsRepository
    let realtime: any RealtimeClient
    let currentUser: any CurrentUserProvider
    let uploader: any MediaUploader

    static let preview = SettlementServices(
        repository: PreviewSettlementsRepository(), realtime: OfflineRealtimeClient(),
        currentUser: PreviewCurrentUserProvider(id: SettlementFixtures.anna.id), uploader: PreviewMediaUploader())
}
