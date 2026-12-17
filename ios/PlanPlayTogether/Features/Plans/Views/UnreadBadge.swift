import SwiftUI

/// Unread chat messages; the server caps the count at 100, shown as "99+".
struct UnreadBadge: View {
    let count: Int

    var body: some View {
        if count > 0 {
            Text(count > 99 ? "99+" : "\(count)")
                .font(.caption2.bold())
                .monospacedDigit()
                .foregroundStyle(.white)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(Capsule().fill(.tint))
                .accessibilityLabel(Text("\(count) unread messages"))
        }
    }
}

#Preview {
    HStack {
        UnreadBadge(count: 3)
        UnreadBadge(count: 100)
        UnreadBadge(count: 0)
    }
}
