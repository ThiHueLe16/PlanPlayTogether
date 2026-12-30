import SwiftUI

/// Explains notifications before iOS asks: shown once, after the first plan is created or joined.
struct NotificationPrePromptSheet: View {
    let registrar: PushRegistrar
    let done: @MainActor () -> Void

    @State private var isAsking = false

    var body: some View {
        VStack(spacing: 24) {
            Spacer()
            Image(systemName: "bell.badge")
                .font(.system(size: 56))
                .foregroundStyle(.tint)
                .accessibilityHidden(true)
            VStack(spacing: 8) {
                Text("Stay in the loop")
                    .font(.title2.bold())
                Text("Get a notification when your friends write in the chat, add to the itinerary, log an expense or pay you back. You can mute any plan later.")
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            VStack(spacing: 12) {
                Button {
                    isAsking = true
                    Task {
                        await registrar.requestPermission()
                        done()
                    }
                } label: {
                    Text("Turn on notifications").frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .disabled(isAsking)
                Button("Not now") { done() }
                    .disabled(isAsking)
            }
        }
        .padding(24)
        .presentationDetents([.medium, .large])
        .interactiveDismissDisabled(isAsking)
    }
}

#Preview {
    Color.clear.sheet(isPresented: .constant(true)) {
        NotificationPrePromptSheet(
            registrar: PushRegistrar(
                repository: PreviewNotificationsRepository(), center: PreviewNotificationCenter(.notDetermined),
                remote: NoRemoteNotificationRegistration()),
            done: {})
    }
}
