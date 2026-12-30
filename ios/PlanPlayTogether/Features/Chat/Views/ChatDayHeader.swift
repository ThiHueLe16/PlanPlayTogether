import SwiftUI

/// "Wednesday, 16 December" above the first message of a day.
struct ChatDayHeader: View {
    let day: Date

    var body: some View {
        Text(day.formatted(.dateTime.weekday(.wide).day().month(.wide)))
            .font(.caption.weight(.medium))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(.fill.tertiary, in: Capsule())
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .accessibilityAddTraits(.isHeader)
    }
}

#Preview {
    ChatDayHeader(day: ChatFixtures.time(0))
}
