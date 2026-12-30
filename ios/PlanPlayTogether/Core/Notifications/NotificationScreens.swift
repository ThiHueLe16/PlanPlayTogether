import SwiftUI

/// The notification screens other features show: explaining them before the system prompt, the app-wide settings
/// and a plan's mute switch. The app's composition root provides them through the environment; one that isn't
/// provided is not offered.
struct NotificationScreens: Sendable {
    /// `done`: the sheet's work is over (allowed or not), close it.
    var prePrompt: (@MainActor @Sendable (_ done: @escaping @MainActor @Sendable () -> Void) -> AnyView)?
    var settings: (@MainActor @Sendable () -> AnyView)?
    /// A section for a plan's settings screen.
    var planMute: (@MainActor @Sendable (_ planId: String) -> AnyView)?
}

extension EnvironmentValues {
    @Entry var notificationScreens = NotificationScreens()
}
