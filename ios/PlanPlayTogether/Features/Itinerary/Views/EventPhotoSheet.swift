import SwiftUI

/// One event photo, full size, with who added it; deletable by them or the plan's owner.
struct EventPhotoSheet: View {
    let photo: EventPhoto
    let canDelete: Bool
    let onDelete: () -> Void

    @State private var isConfirmingDelete = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            AsyncImage(url: photo.url) { phase in
                switch phase {
                case .success(let image):
                    image.resizable().scaledToFit()
                case .failure:
                    ContentUnavailableView("Photo not available", systemImage: "photo",
                                           description: Text("Close and open it again."))
                default:
                    ProgressView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(.black)
            .navigationTitle(photo.uploadedBy.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }
                }
                if canDelete {
                    ToolbarItem(placement: .destructiveAction) {
                        Button("Delete photo", systemImage: "trash", role: .destructive) { isConfirmingDelete = true }
                    }
                }
            }
            .confirmationDialog("Delete this photo?", isPresented: $isConfirmingDelete, titleVisibility: .visible) {
                Button("Delete photo", role: .destructive) {
                    onDelete()
                    dismiss()
                }
            } message: {
                Text("It's removed for everyone in the plan.")
            }
        }
    }
}

#Preview {
    EventPhotoSheet(photo: ItineraryFixtures.dinnerDetail.photos[0], canDelete: true, onDelete: {})
}
