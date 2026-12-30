import SwiftUI

/// A plan's cover photo, or a neutral tile while there is none.
struct PlanCoverView: View {
    let url: URL?
    var cornerRadius: CGFloat = 10

    var body: some View {
        ZStack {
            Rectangle().fill(.tint.opacity(0.15))
            if let url {
                AsyncImage(url: url) { phase in
                    if let image = phase.image {
                        image.resizable().scaledToFill()
                    } else {
                        placeholder
                    }
                }
            } else {
                placeholder
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius))
        .accessibilityHidden(true)
    }

    private var placeholder: some View {
        Image(systemName: "map")
            .font(.title2)
            .foregroundStyle(.tint)
    }
}

#Preview {
    PlanCoverView(url: nil)
        .frame(width: 120, height: 80)
}
