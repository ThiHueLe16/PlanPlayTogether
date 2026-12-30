/// One field of a PATCH body (contract §1): left out (unchanged), set to a value, or sent as `null` (cleared).
enum PatchValue<Value: Encodable & Hashable & Sendable>: Hashable, Sendable {
    case unchanged
    case set(Value)
    case clear

    /// The change from `old` to `new`; `nil` on either side means "no value".
    static func change(from old: Value?, to new: Value?) -> PatchValue {
        switch (old, new) {
        case let (old, new?) where old == new: .unchanged
        case (_, let new?): .set(new)
        case (nil, nil): .unchanged
        case (_?, nil): .clear
        }
    }

    var isUnchanged: Bool { self == .unchanged }
}

extension KeyedEncodingContainer {
    /// Encodes `value` as PATCH wants it: nothing, the value, or `null`.
    mutating func encode<Value>(_ value: PatchValue<Value>, forKey key: Key) throws {
        switch value {
        case .unchanged: break
        case .set(let wrapped): try encode(wrapped, forKey: key)
        case .clear: try encodeNil(forKey: key)
        }
    }
}
