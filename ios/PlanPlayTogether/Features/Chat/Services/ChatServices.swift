/// What the chat screen needs: REST, the socket, who I am, and image uploads.
struct ChatServices: Sendable {
    let repository: any ChatRepository
    let realtime: any RealtimeClient
    let currentUser: any CurrentUserProvider
    let uploader: any MediaUploader

    static let preview = ChatServices(
        repository: PreviewChatRepository(), realtime: OfflineRealtimeClient(),
        currentUser: PreviewCurrentUserProvider(), uploader: PreviewMediaUploader())
}
