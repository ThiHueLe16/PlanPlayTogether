import SwiftUI

/// Something that happened in the plan (an expense added, someone joined …), written by the server.
/// A line about an expense, event or payment opens it when `onOpen` is given.
struct SystemMessageRow: View {
    let message: ChatMessage
    var onOpen: (() -> Void)?

    var body: some View {
        if let onOpen {
            Button(action: onOpen) { line(linked: true) }
                .buttonStyle(.plain)
                .accessibilityLabel(message.body ?? "")   // without the chevron ("Forward")
                .accessibilityIdentifier("system-line-\(message.id)")
                .accessibilityHint(hint)
        } else {
            line(linked: false)
        }
    }

    private var hint: String {
        switch message.ref?.type {
        case "EVENT": String(localized: "Opens the event")
        case "SETTLEMENT": String(localized: "Opens the payments")
        default: String(localized: "Opens the expense")
        }
    }

    private func line(linked: Bool) -> some View {
        Label {
            if linked {
                Text("\(message.body ?? "") \(Image(systemName: "chevron.right"))")
            } else {
                Text(message.body ?? "")
            }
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
        SystemMessageRow(message: ChatFixtures.expense, onOpen: {})
    }
}
