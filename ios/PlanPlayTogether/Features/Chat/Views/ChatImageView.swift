import SwiftUI

/// A photo in the chat, at bubble size. Its URL is short-lived: when it fails, reopening the chat fetches a new one.
struct ChatImageView: View {
    static let side: CGFloat = 220

    let url: URL?

    var body: some View {
        AsyncImage(url: url) { phase in
            switch phase {
            case .success(let image):
                image.resizable().scaledToFill()
            case .failure:
                placeholder(systemImage: "photo", text: "Photo not available")
            default:
                if url == nil {
                    placeholder(systemImage: "photo", text: "Photo not available")
                } else {
                    ProgressView()
                }
            }
        }
        .frame(width: Self.side, height: Self.side)
        .background(.fill.tertiary)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private func placeholder(systemImage: String, text: LocalizedStringKey) -> some View {
        VStack(spacing: 6) {
            Image(systemName: systemImage).font(.title2)
            Text(text).font(.caption)
        }
        .foregroundStyle(.secondary)
    }
}

#Preview {
    HStack {
        ChatImageView(url: URL(string: "https://example.com/preview.jpg"))
        ChatImageView(url: nil)
    }
}
