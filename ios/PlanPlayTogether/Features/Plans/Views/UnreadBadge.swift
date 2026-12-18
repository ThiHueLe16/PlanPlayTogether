import SwiftUI

/// Something new to look at; the server caps each count at 100, shown as "99+".
struct UnreadBadge: View {
    /// What the count is, for VoiceOver.
    enum Kind {
        case messages
        case updates
        case news
    }

    let count: Int
    var kind: Kind = .messages

    var body: some View {
        if count > 0 {
            Text(count > 99 ? "99+" : "\(count)")
                .font(.caption2.bold())
                .monospacedDigit()
                .foregroundStyle(.white)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(Capsule().fill(.tint))
                .accessibilityLabel(label)
        }
    }

    private var label: Text {
        switch kind {
        case .messages: Text("^[\(count) unread message](inflect: true)")
        case .updates: Text("^[\(count) new update](inflect: true)")
        case .news: Text("^[\(count) new item](inflect: true)")
        }
    }
}

#Preview {
    HStack {
        UnreadBadge(count: 3)
        UnreadBadge(count: 100, kind: .updates)
        UnreadBadge(count: 0)
    }
}
