/// What the itinerary screens need to reach the server and know who I am.
struct ItineraryServices: Sendable {
    let repository: any ItineraryRepository
    /// Change signals: screens refetch when someone else changes the plan.
    let realtime: any RealtimeClient
    let currentUser: any CurrentUserProvider
    let uploader: any MediaUploader

    static let preview = ItineraryServices(
        repository: PreviewItineraryRepository(), realtime: OfflineRealtimeClient(), currentUser: PreviewCurrentUserProvider(),
        uploader: PreviewMediaUploader())
}
