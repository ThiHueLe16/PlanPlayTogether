import Observation
import SwiftUI

/// The signed-in navigation path, shared through the environment so any screen can open a `PlanLink`.
/// Every push is a value on this path: a screen pushed any other way (a destination-only `NavigationLink`,
/// `navigationDestination(isPresented:)`) is dropped by SwiftUI as soon as a value is appended, together with the
/// destinations it declared.
@MainActor
@Observable
final class PlanNavigation {
    var path = NavigationPath()

    func open(_ link: PlanLink) {
        path.append(link)
    }

    func push(_ value: some Hashable) {
        path.append(value)
    }

    func popToRoot() {
        path = NavigationPath()
    }
}
