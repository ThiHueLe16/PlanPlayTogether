import SwiftUI
import UIKit

/// Switches the whole screen on the coordinator's root state.
struct RootView: View {
    let container: DependencyContainer
    /// A tapped notification, until the plans screen opens it.
    var router = NotificationRouter()
    /// The chat on screen, whose messages show no banner.
    var chatOnScreen = ChatOnScreen()

    @Environment(\.scenePhase) private var scenePhase
    /// The last lifecycle step; each new one waits for it, so a quick background → active can't run out of order.
    @State private var lifecycle: Task<Void, Never>?
    /// A sign-in link the app was opened with, kept until the sign-in screen can take it (e.g. after launching).
    @State private var magicLinkToken: String?
    /// An invite link the app was opened with, kept until the plans home can show it (also across signing in).
    @State private var pendingInvite: InviteReference?

    var body: some View {
        Group {
            switch container.coordinator.root {
            case .launching:
                LaunchView()
            case .signedOut:
                AuthFlowView(repository: container.authRepository, magicLinkToken: $magicLinkToken) { result in
                    await container.coordinator.didSignIn(result.tokens, profileComplete: result.profile.profileComplete)
                }
            case .needsProfile:
                ProfileSetupView(viewModel: ProfileSetupViewModel(
                    repository: container.profileSetupRepository, uploader: container.mediaUploader,
                    onComplete: { container.coordinator.didCompleteProfile() },
                    onSignOut: { await container.coordinator.signOut() }))
            case .signedIn:
                PlansHomeView(
                    repositories: container.planScreenRepositories, sections: planSections,
                    pendingInvite: $pendingInvite,
                    onSignOut: { await container.coordinator.signOut() })
                    .environment(\.planLinks, planLinks)
                    .environment(\.notificationScreens, notificationScreens)
            }
        }
        .environment(router)
        .environment(chatOnScreen)
        .environment(container.pushRegistrar)
        .onChange(of: container.coordinator.root, initial: true) { _, root in
            // A link that arrived while launching is moot once a stored session was restored.
            if root == .signedIn || root == .needsProfile { magicLinkToken = nil }
            if root == .signedIn {
                runInOrder { await container.pushRegistrar.signedIn() }
            }
            if root == .signedOut { router.clear() }
        }
        .onChange(of: router.pending) { _, pending in
            // A notification for the previous user, tapped while signed out, isn't for whoever signs in next.
            if pending != nil, container.coordinator.root == .signedOut { router.clear() }
        }
        .onOpenURL { url in
            if let invite = InviteReference(url: url) {
                // Joining always asks first, so a link opened while signed out may wait for the sign-in.
                pendingInvite = invite
                return
            }
            // Only someone signing in needs the link; when already signed in it is ignored.
            guard let token = MagicLink.token(from: url),
                  [.launching, .signedOut].contains(container.coordinator.root) else { return }
            magicLinkToken = token
        }
        .task { await container.coordinator.start() }
        // A launch before the first unlock can't read the Keychain yet: try again once it can.
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.protectedDataDidBecomeAvailableNotification)) { _ in
            Task { await container.coordinator.start() }
        }
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .active:
                runInOrder {
                    await container.coordinator.start()
                    await container.webSocket.resume()
                    // The permission may have changed in Settings meanwhile.
                    await container.pushRegistrar.refresh()
                }
            case .background:
                runInOrder { await container.webSocket.suspend() }
            default:
                break
            }
        }
    }
}

extension RootView {
    /// The plan's sections, each from its own feature.
    private var planSections: PlanSections {
        let itinerary = container.itineraryServices
        let chat = container.chatServices
        let expenses = container.expenseServices
        return PlanSections(
            itinerary: { context in
                AnyView(ItineraryView(
                    viewModel: ItineraryViewModel(
                        context: context, repository: itinerary.repository, realtime: itinerary.realtime),
                    services: itinerary))
            },
            chat: { context in
                AnyView(ChatView(viewModel: ChatViewModel(context: context, services: chat)))
            },
            expenses: { context in
                AnyView(ExpensesView(
                    viewModel: ExpensesViewModel(
                        context: context, repository: expenses.repository, realtime: expenses.realtime),
                    services: expenses))
            })
    }

    /// The notification screens, from the Notifications feature.
    private var notificationScreens: NotificationScreens {
        let registrar = container.pushRegistrar
        let repository = container.notificationsRepository
        return NotificationScreens(
            prePrompt: { done in AnyView(NotificationPrePromptSheet(registrar: registrar, done: done)) },
            settings: { AnyView(NotificationSettingsView(registrar: registrar)) },
            planMute: { planId in
                AnyView(PlanNotificationsSection(viewModel: PlanNotificationsViewModel(
                    planId: planId, repository: repository)))
            })
    }

    /// Screens one feature opens in another (chat lines, an event's expenses, balances and payments).
    private var planLinks: PlanLinks {
        let itinerary = container.itineraryServices
        let expenses = container.expenseServices
        let settlements = container.settlementServices
        return PlanLinks(
            // Opened from an old chat line, the target may be deleted already: say so instead of closing.
            expense: { context, expenseId in
                AnyView(ExpenseDetailView(
                    viewModel: ExpenseDetailViewModel(
                        expenseId: expenseId, context: context, repository: expenses.repository,
                        currentUser: expenses.currentUser, realtime: expenses.realtime, closesWhenGone: false),
                    services: expenses))
            },
            event: { context, eventId in
                AnyView(EventDetailView(
                    viewModel: EventDetailViewModel(
                        eventId: eventId, context: context, repository: itinerary.repository,
                        currentUser: itinerary.currentUser, uploader: itinerary.uploader, realtime: itinerary.realtime,
                        closesWhenGone: false),
                    services: itinerary))
            },
            eventExpenses: { context, eventId, eventTitle in
                AnyView(ExpensesView(
                    viewModel: ExpensesViewModel(
                        context: context, eventId: eventId, repository: expenses.repository,
                        realtime: expenses.realtime),
                    services: expenses, eventTitle: eventTitle))
            },
            balanceWith: { context, user in
                AnyView(PairwiseBalanceView(
                    viewModel: PairwiseBalanceViewModel(context: context, counterparty: user, services: settlements),
                    services: settlements))
            },
            payments: { context in
                AnyView(SettlementsView(
                    viewModel: SettlementsViewModel(context: context, services: settlements),
                    services: settlements))
            })
    }

    private func runInOrder(_ step: @escaping @MainActor () async -> Void) {
        let previous = lifecycle
        lifecycle = Task {
            await previous?.value
            await step()
        }
    }
}

#Preview("Signed out") {
    RootView(container: .preview())
}

#Preview("Signed in") {
    RootView(container: .preview(tokens: AuthTokens(
        accessToken: "preview", refreshToken: "preview", accessTokenExpiresAt: .distantFuture)))
}
