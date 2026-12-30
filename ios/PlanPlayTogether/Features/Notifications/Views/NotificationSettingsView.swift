import SwiftUI
import UIKit

/// The app's notification settings: whether iOS lets the app notify, and how to change it.
struct NotificationSettingsView: View {
    let registrar: PushRegistrar

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var isAsking = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    LabeledContent("Notifications", value: status)
                        .accessibilityIdentifier("notification-status")
                    switch registrar.permission {
                    case .notDetermined:
                        Button("Turn on notifications") {
                            isAsking = true
                            Task {
                                await registrar.requestPermission()
                                isAsking = false
                            }
                        }
                        .disabled(isAsking)
                    case .denied:
                        Button("Open Settings") {
                            if let url = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(url) }
                        }
                    case .allowed, nil:
                        EmptyView()
                    }
                } footer: {
                    Text(footer)
                }
            }
            .navigationTitle("Notifications")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            // The app becoming active (back from Settings) refreshes the permission too, see `RootView`.
            .task { await registrar.refresh() }
        }
    }

    private var status: String {
        switch registrar.permission {
        case .allowed: String(localized: "On")
        case .denied: String(localized: "Off")
        case .notDetermined: String(localized: "Not set up")
        case nil: ""
        }
    }

    private var footer: LocalizedStringKey {
        switch registrar.permission {
        case .allowed:
            "You get a notification when someone in your plans writes, adds or changes something, or pays you. Mute a single plan in its settings. To hide what notifications say on the lock screen, use Show Previews in iOS Settings."
        case .denied:
            "Notifications are turned off for this app. Turn them on in iOS Settings → Notifications."
        case .notDetermined:
            "Get a notification when someone in your plans writes, adds or changes something, or pays you."
        case nil:
            ""
        }
    }
}

#Preview("Off") {
    NotificationSettingsView(registrar: PushRegistrar(
        repository: PreviewNotificationsRepository(), center: PreviewNotificationCenter(.denied),
        remote: NoRemoteNotificationRegistration()))
}

#Preview("Not set up") {
    NotificationSettingsView(registrar: PushRegistrar(
        repository: PreviewNotificationsRepository(), center: PreviewNotificationCenter(.notDetermined),
        remote: NoRemoteNotificationRegistration()))
}
