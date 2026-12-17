import SwiftUI

/// Something that happened in the plan (an expense added, someone joined …), written by the server.
struct SystemMessageRow: View {
    let message: ChatMessage

    var body: some View {
        Label {
            Text(message.body ?? "")
        } icon: {
            Image(systemName: symbol)
        }
        .font(.footnote)
        .foregroundStyle(.secondary)
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 6)
        .padding(.horizontal, 24)
    }

    private var symbol: String {
        switch message.ref?.type {
        case "EVENT": "calendar"
        case "EXPENSE": "banknote"
        case "SETTLEMENT": "arrow.left.arrow.right"
        case "MEMBER": "person"
        default: "info.circle"
        }
    }
}

#Preview {
    VStack {
        SystemMessageRow(message: ChatFixtures.joined)
        SystemMessageRow(message: ChatFixtures.expense)
    }
}
