import SwiftUI

/// A message by a person: mine on the right, others' on the left with their name and photo on the first of a run.
struct ChatMessageRow: View {
    static let avatarSize: CGFloat = 28

    let message: ChatMessage
    let isMine: Bool
    let showsSender: Bool
    var onOpenImage: (ChatMessage) -> Void = { _ in }

    var body: some View {
        HStack(alignment: .bottom, spacing: 8) {
            if isMine {
                Spacer(minLength: 48)
            } else if showsSender, let sender = message.sender {
                AvatarView(user: sender, size: Self.avatarSize)
            } else {
                Color.clear.frame(width: Self.avatarSize, height: 1)
            }
            VStack(alignment: isMine ? .trailing : .leading, spacing: 2) {
                if showsSender, !isMine, let sender = message.sender {
                    Text(sender.name)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .padding(.leading, 4)
                }
                bubble
            }
            if !isMine {
                Spacer(minLength: 48)
            }
        }
        .padding(.top, showsSender ? 8 : 0)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var bubble: some View {
        VStack(alignment: .leading, spacing: 6) {
            if message.type == .image {
                ChatImageView(url: message.imageUrl)
                    .onTapGesture { onOpenImage(message) }
                    .accessibilityAddTraits(.isButton)
                    .accessibilityLabel("Photo")
            }
            if let body = message.body, !body.isEmpty {
                Text(verbatim: body)
                    .textSelection(.enabled)
            } else if message.type != .text, message.type != .image {
                Text("This message can't be shown. Updating the app may help.")
                    .italic()
            }
            Text(message.createdAt.formatted(date: .omitted, time: .shortened))
                .font(.caption2)
                .foregroundStyle(isMine ? AnyShapeStyle(.white.opacity(0.8)) : AnyShapeStyle(.secondary))
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .foregroundStyle(isMine ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
        .background(
            isMine ? AnyShapeStyle(.tint) : AnyShapeStyle(.fill.secondary),
            in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .fixedSize(horizontal: false, vertical: true)
    }
}

#Preview {
    VStack(spacing: 4) {
        ChatMessageRow(message: ChatFixtures.hello, isMine: false, showsSender: true)
        ChatMessageRow(message: ChatFixtures.reply, isMine: true, showsSender: false)
        ChatMessageRow(message: ChatFixtures.photo, isMine: false, showsSender: true)
        ChatMessageRow(message: ChatFixtures.mayaText, isMine: false, showsSender: false)
    }
    .padding()
}
