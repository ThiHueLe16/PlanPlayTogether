import Foundation
import Testing
@testable import PlanPlayTogether

@MainActor
struct PushRegistrarTests {
    private let token = Data([0xAB, 0x01, 0xFF, 0x10])
    private let hex = "ab01ff10"
    private let defaults = UserDefaults(suiteName: "PushRegistrarTests-\(UUID().uuidString)")!

    private func makeRegistrar(
        _ repository: MockNotificationsRepository, _ center: MockNotificationCenter,
        _ remote: MockRemoteNotificationRegistration = MockRemoteNotificationRegistration(),
        timeout: Duration = .seconds(2)
    ) -> PushRegistrar {
        PushRegistrar(
            repository: repository, center: center, remote: remote, defaults: defaults,
            environment: .sandbox, signOutTimeout: timeout)
    }

    @Test func registersTheTokenAsHexWhenAllowed() async {
        let repository = MockNotificationsRepository()
        let remote = MockRemoteNotificationRegistration()
        let registrar = makeRegistrar(repository, MockNotificationCenter(.allowed), remote)

        await registrar.signedIn()
        #expect(remote.registrations == 1)
        await registrar.received(deviceToken: token)

        #expect(repository.log == [.register(hex, .sandbox)])
    }

    @Test func nothingIsSentWhileSignedOut() async {
        let repository = MockNotificationsRepository()
        let remote = MockRemoteNotificationRegistration()
        let registrar = makeRegistrar(repository, MockNotificationCenter(.allowed), remote)

        await registrar.refresh()
        await registrar.received(deviceToken: token)

        #expect(remote.registrations == 0)
        #expect(repository.log.isEmpty)
        #expect(registrar.permission == .allowed, "the settings screen still shows the permission")
    }

    @Test func theSameTokenIsSentOnlyOnce() async {
        let repository = MockNotificationsRepository()
        let registrar = makeRegistrar(repository, MockNotificationCenter(.allowed))

        await registrar.signedIn()
        await registrar.received(deviceToken: token)
        await registrar.refresh()
        await registrar.received(deviceToken: token)

        #expect(repository.log == [.register(hex, .sandbox)])
    }

    @Test func aNewTokenIsRegistered() async {
        let repository = MockNotificationsRepository()
        let registrar = makeRegistrar(repository, MockNotificationCenter(.allowed))

        await registrar.signedIn()
        await registrar.received(deviceToken: token)
        await registrar.received(deviceToken: Data([0x01]))

        #expect(repository.log == [.register(hex, .sandbox), .register("01", .sandbox)])
    }

    @Test func turnedOffInSettingsUnregistersOnTheNextActivation() async {
        let repository = MockNotificationsRepository()
        let center = MockNotificationCenter(.allowed)
        let registrar = makeRegistrar(repository, center)
        await registrar.signedIn()
        await registrar.received(deviceToken: token)

        center.change(to: .denied)
        await registrar.refresh()

        #expect(repository.log == [.register(hex, .sandbox), .unregister(hex)])
        #expect(registrar.permission == .denied)
    }

    @Test func notAllowedTellsTheServerToStop() async {
        // A token registered before (another launch) must not keep receiving pushes.
        let repository = MockNotificationsRepository()
        let registrar = makeRegistrar(repository, MockNotificationCenter(.denied))

        await registrar.signedIn()
        await registrar.received(deviceToken: token)

        #expect(repository.log == [.unregister(hex)])
    }

    @Test func aFailedRegistrationIsTriedAgainOnTheNextActivation() async {
        let failures = CallCounter()
        let repository = MockNotificationsRepository(onRegister: { () throws(APIError) in
            if failures.value == 0 {
                failures.increment()
                throw .transport(.notConnectedToInternet)
            }
        })
        let registrar = makeRegistrar(repository, MockNotificationCenter(.allowed))

        await registrar.signedIn()
        await registrar.received(deviceToken: token)
        await registrar.refresh()

        #expect(repository.log == [.register(hex, .sandbox), .register(hex, .sandbox)])
    }

    @Test func allowingInThePromptRegisters() async {
        let repository = MockNotificationsRepository()
        let center = MockNotificationCenter(.notDetermined, answer: .allowed)
        let registrar = makeRegistrar(repository, center)
        await registrar.signedIn()
        await registrar.received(deviceToken: token)
        #expect(repository.log == [.unregister(hex)])

        await registrar.requestPermission()

        #expect(center.prompts == 1)
        #expect(registrar.permission == .allowed)
        #expect(repository.log == [.unregister(hex), .register(hex, .sandbox)])
    }

    @Test func thePrePromptIsOfferedOnceAndOnlyWhileTheSystemCanStillAsk() async {
        let registrar = makeRegistrar(MockNotificationsRepository(), MockNotificationCenter(.notDetermined))
        #expect(!registrar.shouldOfferPrompt, "permission not read yet")

        await registrar.signedIn()
        #expect(registrar.shouldOfferPrompt)

        registrar.markPrePromptShown()
        #expect(!registrar.shouldOfferPrompt)

        let decided = makeRegistrar(MockNotificationsRepository(), MockNotificationCenter(.denied))
        await decided.signedIn()
        #expect(!decided.shouldOfferPrompt)
    }

    @Test func signingOutUnregistersThenRetiresTheToken() async {
        let repository = MockNotificationsRepository()
        let center = MockNotificationCenter(.allowed)
        let remote = MockRemoteNotificationRegistration()
        let registrar = makeRegistrar(repository, center, remote)
        await registrar.signedIn()
        await registrar.received(deviceToken: token)

        await registrar.unregisterBeforeSignOut()
        await registrar.signedOut()

        #expect(repository.log == [.register(hex, .sandbox), .unregister(hex)])
        #expect(remote.unregistrations == 1)
        #expect(center.badges == [0])
        #expect(center.removals == 1, "the previous user's notifications leave Notification Center")
        #expect(!registrar.isSignedIn)
    }

    @Test func aTokenArrivingAfterSignOutIsNotKeptForTheNextSignIn() async {
        let repository = MockNotificationsRepository()
        let registrar = makeRegistrar(repository, MockNotificationCenter(.allowed))
        await registrar.signedIn()
        await registrar.signedOut()

        await registrar.received(deviceToken: token)   // late, for the retired registration
        await registrar.signedIn()

        #expect(repository.log.isEmpty, "only the fresh token iOS hands out after signing in is sent")
    }

    @Test func signingOutUnregistersAlsoWhenThisLaunchsRegistrationFailed() async {
        // An earlier launch may have registered the token: the server must still hear to stop.
        let repository = MockNotificationsRepository(onRegister: { () throws(APIError) in
            throw .transport(.notConnectedToInternet)
        })
        let registrar = makeRegistrar(repository, MockNotificationCenter(.allowed))
        await registrar.signedIn()
        await registrar.received(deviceToken: token)

        await registrar.unregisterBeforeSignOut()

        #expect(repository.log == [.register(hex, .sandbox), .unregister(hex)])
    }

    @Test func turnedOffAndOnAgainRegistersAgain() async {
        let repository = MockNotificationsRepository()
        let center = MockNotificationCenter(.allowed)
        let registrar = makeRegistrar(repository, center)
        await registrar.signedIn()
        await registrar.received(deviceToken: token)

        center.change(to: .denied)
        await registrar.refresh()
        center.change(to: .allowed)
        await registrar.refresh()

        #expect(repository.log == [.register(hex, .sandbox), .unregister(hex), .register(hex, .sandbox)])
    }

    @Test func signingOutDoesNotWaitLongForTheServer() async {
        let repository = MockNotificationsRepository(onUnregister: {
            try? await Task.sleep(for: .seconds(30))
        })
        let registrar = makeRegistrar(repository, MockNotificationCenter(.allowed), timeout: .milliseconds(50))
        await registrar.signedIn()
        await registrar.received(deviceToken: token)

        let started = ContinuousClock.now
        await registrar.unregisterBeforeSignOut()

        #expect(ContinuousClock.now - started < .seconds(5))
    }

    @Test func signingOutWithoutARegisteredTokenCallsNothing() async {
        let repository = MockNotificationsRepository()
        let registrar = makeRegistrar(repository, MockNotificationCenter(.allowed))
        await registrar.signedIn()

        await registrar.unregisterBeforeSignOut()

        #expect(repository.log.isEmpty)
    }

    @Test func theIconBadgeShowsTheUnreadTotalOnlyWhileSignedIn() async {
        let center = MockNotificationCenter(.allowed)
        let registrar = makeRegistrar(MockNotificationsRepository(), center)

        await registrar.showUnreadTotal(3)
        await registrar.signedIn()
        await registrar.showUnreadTotal(5)
        await registrar.showUnreadTotal(-1)

        #expect(center.badges == [5, 0])
    }
}
