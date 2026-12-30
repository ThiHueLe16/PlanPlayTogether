import SwiftUI

/// A chat photo full size, with who sent it and when.
struct ChatImageSheet: View {
    let message: ChatMessage

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            AsyncImage(url: message.imageUrl) { phase in
                switch phase {
                case .success(let image):
                    image.resizable().scaledToFit()
                case .failure:
                    ContentUnavailableView("Photo not available", systemImage: "photo",
                                           description: Text("Close the chat and open it again."))
                default:
                    ProgressView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(.black)
            .navigationTitle(message.sender?.name ?? "")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }
                }
                ToolbarItem(placement: .status) {
                    Text(message.createdAt.formatted(date: .abbreviated, time: .shortened))
                        .font(.caption)
                }
            }
        }
    }
}

#Preview {
    ChatImageSheet(message: ChatFixtures.photo)
}
