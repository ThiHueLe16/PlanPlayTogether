import SwiftUI

/// A payment's proof screenshot, full size. The URL is signed and short-lived: shown, never kept.
struct ProofSheet: View {
    let url: URL

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            AsyncImage(url: url) { phase in
                switch phase {
                case .success(let image):
                    image.resizable().scaledToFit()
                case .failure:
                    ContentUnavailableView("Proof not available", systemImage: "photo",
                                           description: Text("Its link has expired. Close this and tap Reload proof on the payment."))
                default:
                    ProgressView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(.black)
            .navigationTitle("Proof of payment")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}

#Preview {
    ProofSheet(url: SettlementFixtures.proofUrl)
}
