import SwiftUI

/// A member of a plan with their role; a guest (no account yet) says so.
struct MemberRowView: View {
    let member: PlanMember

    var body: some View {
        HStack(spacing: 12) {
            AvatarView(user: member.user, size: 36)
            VStack(alignment: .leading, spacing: 2) {
                Text(member.user.name)
                if let handle = member.user.handle {
                    Text("@\(handle)")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer()
            if member.user.isGuest {
                Text("Guest")
                    .font(.caption.bold())
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 2)
                    .background(.quaternary, in: Capsule())
                    .accessibilityIdentifier("guest-badge")
            }
            if member.role == .owner {
                Text("Owner")
                    .font(.caption.bold())
                    .foregroundStyle(.secondary)
            }
        }
    }
}

#Preview {
    List(PlanFixtures.members + [PlanFixtures.guest]) { MemberRowView(member: $0) }
}
