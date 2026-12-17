/// A weak reference filled in after construction, for two objects that call each other.
@MainActor
final class WeakBox<Object: AnyObject> {
    weak var value: Object?
}
