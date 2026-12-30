import SwiftUI

/// A round photo of a person, or their initials while there is none (or it is still loading).
struct AvatarView: View {
    let user: UserSummary
    var size: CGFloat = 32

    var body: some View {
        Group {
            if let url = user.avatarUrl {
                AsyncImage(url: url) { phase in
                    if let image = phase.image {
                        image.resizable().scaledToFill()
                    } else {
                        initials
                    }
                }
            } else {
                initials
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .opacity(user.isFormerMember ? 0.5 : 1)
        .accessibilityLabel(user.name)
    }

    private var initials: some View {
        ZStack {
            Circle().fill(.tint.opacity(0.2))
            Text(user.initials)
                .font(.system(size: size * 0.4, weight: .semibold))
                .foregroundStyle(.tint)
        }
    }
}

#Preview {
    HStack {
        AvatarView(user: UserSummary(id: "1", handle: "anna_s", displayName: "Anna Schmidt"))
        AvatarView(user: UserSummary(id: "2", displayName: "Ben"), size: 48)
        AvatarView(user: UserSummary(id: "3"))
        AvatarView(user: UserSummary(id: "4", displayName: "Maya Former", isFormerMember: true))
    }
}
