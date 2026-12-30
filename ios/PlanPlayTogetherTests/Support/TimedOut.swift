/// Thrown by `eventually` when its condition never held.
struct TimedOut: Error, CustomStringConvertible {
    let description: String
}
