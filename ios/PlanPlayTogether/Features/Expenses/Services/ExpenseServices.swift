/// What the expense screens need: the server, the socket for change signals, who I am, and receipt uploads.
struct ExpenseServices: Sendable {
    let repository: any ExpensesRepository
    let realtime: any RealtimeClient
    let currentUser: any CurrentUserProvider
    let uploader: any MediaUploader

    static let preview = ExpenseServices(
        repository: PreviewExpensesRepository(), realtime: OfflineRealtimeClient(),
        currentUser: PreviewCurrentUserProvider(), uploader: PreviewMediaUploader())
}
