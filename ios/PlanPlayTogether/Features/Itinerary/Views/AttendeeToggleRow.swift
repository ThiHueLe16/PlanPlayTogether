import SwiftUI

/// A member with a checkmark when they're going; tapping toggles it.
struct AttendeeToggleRow: View {
    let user: UserSummary
    let isGoing: Bool
    let toggle: () -> Void

    var body: some View {
        Button(action: toggle) {
            HStack(spacing: 12) {
                AvatarView(user: user, size: 32)
                Text(user.name)
                Spacer()
                Image(systemName: isGoing ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(isGoing ? Color.accentColor : Color.secondary)
                    .imageScale(.large)
            }
        }
        .tint(.primary)
        .accessibilityAddTraits(isGoing ? .isSelected : [])
    }
}

#Preview {
    List {
        AttendeeToggleRow(user: ItineraryFixtures.anna, isGoing: true, toggle: {})
        AttendeeToggleRow(user: ItineraryFixtures.ben, isGoing: false, toggle: {})
    }
}
