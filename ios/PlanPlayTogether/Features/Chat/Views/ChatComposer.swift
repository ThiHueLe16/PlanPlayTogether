import SwiftUI

/// Writing a message: text (up to a few lines tall), a photo button and Send.
struct ChatComposer: View {
    @Binding var text: String
    let canSend: Bool
    /// Characters left, shown near the limit.
    let remaining: Int?
    let onSend: () -> Void
    let onPickPhotos: () -> Void

    @FocusState private var isFocused: Bool

    var body: some View {
        HStack(alignment: .bottom, spacing: 8) {
            Button(action: onPickPhotos) {
                Image(systemName: "photo.on.rectangle")
                    .font(.title3)
                    .frame(width: 36, height: 36)
            }
            .accessibilityLabel("Send photos")

            TextField("Message", text: $text, axis: .vertical)
                .lineLimit(1...5)
                .focused($isFocused)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(.fill.tertiary, in: RoundedRectangle(cornerRadius: 18, style: .continuous))

            VStack(spacing: 2) {
                if let remaining {
                    Text("\(remaining)")
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(remaining < 0 ? .red : .secondary)
                        .accessibilityLabel("\(remaining) characters left")
                }
                Button(action: onSend) {
                    Image(systemName: "arrow.up.circle.fill")
                        .font(.title)
                        .frame(width: 36, height: 36)
                }
                .disabled(!canSend)
                .accessibilityLabel("Send")
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(.bar)
    }
}

#Preview {
    @Previewable @State var text = "See you at 9!"
    VStack {
        Spacer()
        ChatComposer(text: $text, canSend: true, remaining: nil, onSend: {}, onPickPhotos: {})
    }
}
