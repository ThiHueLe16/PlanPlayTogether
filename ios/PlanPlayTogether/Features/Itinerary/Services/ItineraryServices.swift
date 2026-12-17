/// What the itinerary screens need to reach the server and know who I am.
struct ItineraryServices: Sendable {
    let repository: any ItineraryRepository
    let currentUser: any CurrentUserProvider
    let uploader: any MediaUploader

    static let preview = ItineraryServices(
        repository: PreviewItineraryRepository(), currentUser: PreviewCurrentUserProvider(),
        uploader: PreviewMediaUploader())
}
