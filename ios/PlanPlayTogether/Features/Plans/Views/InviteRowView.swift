import SwiftUI

/// An open invite: its code, until when it works, and how many joined with it.
struct InviteRowView: View {
    let invite: InviteSummary
    var isRevoking = false

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(invite.joinCode)
                    .font(.body.monospaced())
                Text("Expires \(invite.expiresAt, format: .relative(presentation: .named))")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if isRevoking {
                ProgressView()
            } else if let maxUses = invite.maxUses {
                Text("\(invite.useCount) of \(maxUses) joined")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } else {
                Text("\(invite.useCount) joined")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

#Preview {
    List(PlanFixtures.invites) { InviteRowView(invite: $0) }
}
