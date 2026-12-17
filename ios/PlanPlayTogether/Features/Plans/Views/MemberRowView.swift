import SwiftUI

/// A member of a plan with their role.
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
            if member.role == .owner {
                Text("Owner")
                    .font(.caption.bold())
                    .foregroundStyle(.secondary)
            }
        }
    }
}

#Preview {
    List(PlanFixtures.members) { MemberRowView(member: $0) }
}
