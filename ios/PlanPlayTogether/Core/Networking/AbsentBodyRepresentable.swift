/// A response type that has a value for "no body": an endpoint typed `Endpoint<Thing?>` reads `204` as `nil`.
protocol AbsentBodyRepresentable {
    static var absent: Self { get }
}

extension Optional: AbsentBodyRepresentable {
    static var absent: Self { nil }
}
