/// Body of `POST /events/{eventId}/photos`: a READY `EVENT_PHOTO` upload of mine.
struct AddPhotoBody: Encodable, Hashable, Sendable {
    let mediaId: String
}
