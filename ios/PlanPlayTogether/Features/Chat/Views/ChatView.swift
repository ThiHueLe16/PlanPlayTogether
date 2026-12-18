import PhotosUI
import SwiftUI

/// A plan's chat: messages by day, newest at the bottom, older ones on demand; writing, photos, who's typing.
struct ChatView: View {
    static let maxPhotosAtOnce = 5

    @State private var viewModel: ChatViewModel
    @State private var viewedImage: ChatMessage?
    @State private var isPickingPhotos = false
    @State private var pickedPhotos: [PhotosPickerItem] = []
    @State private var photoProblem: String?

    init(viewModel: ChatViewModel) {
        _viewModel = State(initialValue: viewModel)
    }

    var body: some View {
        AsyncStateView(viewModel.state, retry: { await viewModel.load() }) { _ in
            conversation
        }
        .navigationTitle("Chat")
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if viewModel.state.value != nil {
                bottomBar
            }
        }
        .sheet(item: $viewedImage) { ChatImageSheet(message: $0) }
        .photosPicker(isPresented: $isPickingPhotos, selection: $pickedPhotos,
                      maxSelectionCount: Self.maxPhotosAtOnce, matching: .images)
        .onChange(of: pickedPhotos) { _, items in
            guard !items.isEmpty else { return }
            pickedPhotos = []
            Task { await sendPhotos(items) }
        }
        .alert(
            "Photos not sent",
            isPresented: Binding(get: { photoProblem != nil }, set: { if !$0 { photoProblem = nil } })
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(photoProblem ?? "")
        }
        .task {
            await viewModel.load()
            await viewModel.run()
        }
        .onDisappear { viewModel.leave() }
    }

    private var conversation: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 4) {
                    olderMessages(proxy)
                    // Not AsyncStateView's empty state: the composer must stay to write the first message.
                    if viewModel.rows.isEmpty {
                        ContentUnavailableView(
                            "No messages yet", systemImage: "bubble.left.and.bubble.right",
                            description: Text("Say hello to everyone in \(viewModel.context.title)."))
                            .padding(.top, 48)
                    }
                    ForEach(viewModel.rows) { row in
                        rowView(row).id(row.id)
                    }
                    if let typing = viewModel.typingText {
                        Text(typing)
                            .font(.caption)
                            .italic()
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.leading, ChatMessageRow.avatarSize + 8)
                            .id("typing")
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
            }
            .defaultScrollAnchor(.bottom)
            .scrollDismissesKeyboard(.interactively)
            .safeAreaInset(edge: .top, spacing: 0) { statusBanner }
            .onChange(of: viewModel.rows.last?.id) { _, last in
                guard let last else { return }
                withAnimation { proxy.scrollTo(last, anchor: .bottom) }
            }
        }
    }

    @ViewBuilder
    private func rowView(_ row: ChatRow) -> some View {
        switch row {
        case .day(let day):
            ChatDayHeader(day: day)
        case .message(let message, let isMine, let showsSender):
            ChatMessageRow(message: message, isMine: isMine, showsSender: showsSender) { viewedImage = $0 }
        case .system(let message):
            SystemMessageRow(message: message)
        case .outgoing(let message):
            OutgoingMessageRow(
                message: message,
                onRetry: { Task { await viewModel.retry(message.clientMsgId) } },
                onDiscard: { viewModel.discard(message.clientMsgId) })
        }
    }

    @ViewBuilder
    private func olderMessages(_ proxy: ScrollViewProxy) -> some View {
        if viewModel.isLoadingOlder {
            ProgressView().padding()
        } else if viewModel.state.value?.hasOlder == true {
            VStack(spacing: 4) {
                if let problem = viewModel.olderProblem {
                    Text(problem).font(.caption).foregroundStyle(.secondary)
                }
                Button("Load earlier messages") {
                    Task { await loadOlder(proxy) }
                }
                .font(.footnote)
            }
            .padding()
        } else if viewModel.state.value?.isEmpty == false {
            Text("This is the beginning of the chat.")
                .font(.caption)
                .foregroundStyle(.tertiary)
                .padding()
        }
    }

    /// Loads the page before the oldest message and keeps that message where it was on screen.
    private func loadOlder(_ proxy: ScrollViewProxy) async {
        let anchor = viewModel.rows.first { !$0.isDay }?.id
        await viewModel.loadOlder()
        if let anchor {
            proxy.scrollTo(anchor, anchor: .top)
        }
    }

    @ViewBuilder
    private var statusBanner: some View {
        if let problem = viewModel.refreshProblem {
            banner(problem, systemImage: "exclamationmark.triangle")
        } else if viewModel.connection == .connecting || viewModel.connection == .reconnecting {
            banner(String(localized: "Connecting…"), systemImage: "antenna.radiowaves.left.and.right")
        }
    }

    private func banner(_ text: String, systemImage: String) -> some View {
        Label(text, systemImage: systemImage)
            .font(.caption)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 6)
            .background(.bar)
    }

    @ViewBuilder
    private var bottomBar: some View {
        if viewModel.isUnavailable {
            Label("You can't send messages: this plan was deleted, or you're no longer a member.",
                  systemImage: "lock")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity)
                .padding()
                .background(.bar)
        } else {
            ChatComposer(
                text: $viewModel.draft, canSend: viewModel.canSend, remaining: viewModel.remainingCharacters,
                onSend: { Task { await viewModel.send() } },
                onPickPhotos: { isPickingPhotos = true })
        }
    }

    /// Copies the picked photos out of the library as temporary files (never whole into memory), then sends them
    /// in order.
    private func sendPhotos(_ items: [PhotosPickerItem]) async {
        var files: [URL] = []
        for item in items {
            if let picked = try? await item.loadTransferable(type: PickedImageFile.self) { files.append(picked.url) }
        }
        if files.count < items.count {
            photoProblem = String(localized: "Some photos couldn't be read from your library.")
        }
        guard !files.isEmpty else { return }
        await viewModel.sendImages(files)
    }
}

#Preview("Chat") {
    NavigationStack {
        ChatView(viewModel: ChatViewModel(context: ChatFixtures.context, services: .preview))
    }
}

#Preview("Empty") {
    NavigationStack {
        ChatView(viewModel: ChatViewModel(
            context: ChatFixtures.context,
            services: ChatServices(
                repository: PreviewChatRepository(page: CursorPage(items: [], nextCursor: nil)),
                realtime: OfflineRealtimeClient(), currentUser: PreviewCurrentUserProvider(),
                uploader: PreviewMediaUploader())))
    }
}
