import SwiftUI

/// One of my messages the server hasn't confirmed: faded while sending; when it failed, why, with "Try again"
/// (when that can work) and "Remove".
struct OutgoingMessageRow: View {
    let message: OutgoingMessage
    let onRetry: () -> Void
    let onDiscard: () -> Void

    @State private var thumbnail: UIImage?
    @State private var isConfirmingDiscard = false
    @Environment(\.displayScale) private var displayScale

    var body: some View {
        VStack(alignment: .trailing, spacing: 4) {
            HStack {
                Spacer(minLength: 48)
                bubble
                    .opacity(message.isFailed ? 1 : 0.6)
            }
            status
        }
        .confirmationDialog("Remove this message?", isPresented: $isConfirmingDiscard, titleVisibility: .visible) {
            Button("Remove", role: .destructive, action: onDiscard)
        } message: {
            Text("It was never sent, so nobody else will see it.")
        }
        .task(id: message.file) { await loadThumbnail() }
    }

    @ViewBuilder
    private var bubble: some View {
        switch message.content {
        case .text(let text):
            Text(verbatim: text)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .foregroundStyle(.white)
                .background(.tint, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        case .image:
            Group {
                if let thumbnail {
                    Image(uiImage: thumbnail).resizable().scaledToFill()
                } else {
                    ProgressView()
                }
            }
            .frame(width: ChatImageView.side, height: ChatImageView.side)
            .background(.fill.tertiary)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
    }

    @ViewBuilder
    private var status: some View {
        switch message.status {
        case .sending:
            Text("Sending…")
                .font(.caption2)
                .foregroundStyle(.secondary)
        case .failed(let reason, let canRetry):
            VStack(alignment: .trailing, spacing: 4) {
                Label(reason, systemImage: "exclamationmark.circle.fill")
                    .font(.caption)
                    .foregroundStyle(.red)
                    .multilineTextAlignment(.trailing)
                HStack(spacing: 16) {
                    if canRetry {
                        Button("Try again", action: onRetry)
                    }
                    Button("Remove", role: .destructive) { isConfirmingDiscard = true }
                }
                .font(.caption.weight(.semibold))
                .buttonStyle(.borderless)
            }
        }
    }

    /// A preview of the picked photo, read off the main thread.
    private func loadThumbnail() async {
        guard let file = message.file, thumbnail == nil else { return }
        let data = await Task.detached(priority: .userInitiated) { try? Data(contentsOf: file) }.value
        guard let data else { return }
        thumbnail = await PhotoThumbnail.make(from: data, points: ChatImageView.side, scale: displayScale)
    }
}

#Preview {
    VStack(spacing: 12) {
        OutgoingMessageRow(message: OutgoingMessage(content: .text("On my way!")), onRetry: {}, onDiscard: {})
        OutgoingMessageRow(
            message: OutgoingMessage(
                content: .text("See you at the tram stop"),
                status: .failed("You're offline. Check your connection and try again.", canRetry: true)),
            onRetry: {}, onDiscard: {})
    }
    .padding()
}
