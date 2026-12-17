import SwiftUI

/// Renders an `AsyncState`: a spinner while loading, an empty state, an error with "Try again", or the content.
struct AsyncStateView<Value, Content: View>: View {
    private let state: AsyncState<Value>
    private let empty: EmptyStateContent?
    private let isEmpty: (Value) -> Bool
    private let retry: () async -> Void
    private let content: (Value) -> Content

    /// - Parameters:
    ///   - empty: shown instead of `content` when `isEmpty` is true for the loaded value.
    ///   - retry: called by "Try again" (and should set the state back to `.loading`).
    init(
        _ state: AsyncState<Value>,
        empty: EmptyStateContent? = nil,
        isEmpty: @escaping (Value) -> Bool = { _ in false },
        retry: @escaping () async -> Void,
        @ViewBuilder content: @escaping (Value) -> Content
    ) {
        self.state = state
        self.empty = empty
        self.isEmpty = isEmpty
        self.retry = retry
        self.content = content
    }

    var body: some View {
        switch state {
        case .idle, .loading:
            ProgressView()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .failed(let error):
            ContentUnavailableView {
                Label(error.title, systemImage: "exclamationmark.triangle")
            } description: {
                Text(error.message)
            } actions: {
                if error.canRetry {
                    Button("Try again") { Task { await retry() } }
                        .buttonStyle(.borderedProminent)
                }
            }
        case .loaded(let value):
            if let empty, isEmpty(value) {
                ContentUnavailableView(
                    empty.title, systemImage: empty.systemImage,
                    description: empty.message.isEmpty ? nil : Text(empty.message))
            } else {
                content(value)
            }
        }
    }
}

extension AsyncStateView where Value: Collection {
    /// For lists: empty when the loaded collection has no elements.
    init(
        _ state: AsyncState<Value>,
        empty: EmptyStateContent,
        retry: @escaping () async -> Void,
        @ViewBuilder content: @escaping (Value) -> Content
    ) {
        self.init(state, empty: empty, isEmpty: { $0.isEmpty }, retry: retry, content: content)
    }
}

#Preview("Loaded") {
    AsyncStateView(.loaded(["Lisbon", "Porto"]), empty: EmptyStateContent("No plans", systemImage: "map"),
                   retry: {}) { plans in
        List(plans, id: \.self) { Text($0) }
    }
}

#Preview("Empty") {
    AsyncStateView(
        AsyncState<[String]>.loaded([]),
        empty: EmptyStateContent("No plans yet", systemImage: "map", message: "Create one or open an invite link."),
        retry: {}) { plans in
        List(plans, id: \.self) { Text($0) }
    }
}

#Preview("Error") {
    AsyncStateView(
        AsyncState<[String]>.failed(ErrorPresentation(APIError.transport(.notConnectedToInternet))!),
        empty: EmptyStateContent("No plans", systemImage: "map"), retry: {}) { plans in
        List(plans, id: \.self) { Text($0) }
    }
}

#Preview("Loading") {
    AsyncStateView(AsyncState<[String]>.loading, empty: EmptyStateContent("No plans", systemImage: "map"),
                   retry: {}) { plans in
        List(plans, id: \.self) { Text($0) }
    }
}
