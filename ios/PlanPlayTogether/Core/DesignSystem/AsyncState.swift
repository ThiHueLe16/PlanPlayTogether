/// The state of something a screen loads. ViewModels expose one per async section; `AsyncStateView` renders it.
enum AsyncState<Value> {
    case idle
    case loading
    case loaded(Value)
    case failed(ErrorPresentation)

    var value: Value? {
        guard case .loaded(let value) = self else { return nil }
        return value
    }

    var isLoading: Bool {
        guard case .loading = self else { return false }
        return true
    }
}

extension AsyncState: Sendable where Value: Sendable {}
extension AsyncState: Equatable where Value: Equatable {}
