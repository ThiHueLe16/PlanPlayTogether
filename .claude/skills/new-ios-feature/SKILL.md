---
name: new-ios-feature
description: Scaffold or extend a PlanPlayTogether iOS feature under ios/PlanPlayTogether/Features/<Feature> with Models, a repository protocol + live implementation, an @Observable ViewModel, SwiftUI views with previews, and tests. Use when adding a screen, sheet or feature to the iOS app.
---

# Adding iOS functionality

Follow CLAUDE.md. The Xcode project uses synchronized folders: any file placed under `ios/PlanPlayTogether/` or
`ios/PlanPlayTogetherTests/` is compiled automatically — never edit `project.pbxproj` to add files.

## 1. Check the contract
- Read the endpoints and shapes in `docs/api-contract.md`. Model types must match JSON exactly (camelCase).

## 2. Layout (one primary type per file)
```
Features/<Feature>/
├── Models/<Thing>.swift                  # Codable, Sendable, Equatable structs; money = Money (Int64 minor units)
├── Services/<Thing>Repository.swift      # protocol: async throws methods, Sendable
├── Services/Live<Thing>Repository.swift  # uses Core/Networking APIClient + Endpoint
├── ViewModels/<Screen>ViewModel.swift    # @MainActor @Observable final class; owns state + intents
└── Views/<Screen>View.swift / <Thing>Sheet.swift / <Thing>RowView.swift
```
- Views never call networking; they read ViewModel state and call its intent methods.
- ViewModels depend on the repository **protocol**, injected from `App/DependencyContainer.swift`.
- Features never import another feature's types; shared pieces go to `Core/` (DesignSystem, Money, Networking, Storage).
- Async screens model state as `AsyncState<T>` (idle / loading / loaded / empty / failed) and render with `AsyncStateView` (error has Retry).
- Money: `Money` + `MoneyFormatter` / `MoneyText`; rates are `Decimal`; colors owed-to-me green, I-owe red, settled grey.
- Destructive actions use `.confirmationDialog` / confirmation screens that state the impact.
- Mutating requests that need it send an `Idempotency-Key` from `IdempotencyKeyFactory`.

## 3. Previews and tests
- Every View has `#Preview` using fixture data and a `Preview<Thing>Repository` (in `Features/<Feature>/Services/`).
- `ios/PlanPlayTogetherTests/<Feature>/<Screen>ViewModelTests.swift` with Swift Testing (`@Test`, `#expect`) and a mock repository: loading → loaded, empty, error → retry, and the screen's key rules.

## 4. Verify
- `xcodebuild test -project PlanPlayTogether.xcodeproj -scheme PlanPlayTogether -destination 'platform=iOS Simulator,name=iPhone 16' -quiet` (from `ios/`), plus `swiftlint`.
- Use the `code-reviewer` agent before reporting done.
