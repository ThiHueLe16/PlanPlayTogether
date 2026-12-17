import SwiftUI

/// Overlapping member avatars, with "+N" for the rest.
struct AvatarStackView: View {
    let users: [UserSummary]
    let total: Int
    var size: CGFloat = 24

    var body: some View {
        HStack(spacing: -size * 0.3) {
            ForEach(users.prefix(4)) { user in
                AvatarView(user: user, size: size)
                    .overlay(Circle().stroke(Color(.systemBackground), lineWidth: 2))
            }
            if total > users.prefix(4).count {
                Text("+\(total - users.prefix(4).count)")
                    .font(.caption2.bold())
                    .foregroundStyle(.secondary)
                    .padding(.leading, size * 0.4)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("^[\(total) member](inflect: true)"))
    }
}

#Preview {
    VStack(alignment: .leading, spacing: 12) {
        AvatarStackView(users: PlanFixtures.lisbon.memberAvatars, total: 5)
        AvatarStackView(users: [PlanFixtures.anna], total: 1, size: 32)
    }
}
